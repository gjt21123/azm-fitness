#!/usr/bin/env node
// AZM exercise catalog tooling (S11). Zero runtime dependencies except `pg`, which is only
// loaded by the `import` subcommand.
//
//   node backend/scripts/catalog.mjs check          validate the v2 shards and prove the committed SQL matches their render
//   node backend/scripts/catalog.mjs build          re-render seeds 010 and 040 and the pgTAP counts (the same as build-v2)
//   node backend/scripts/catalog.mjs import --dry-run   analyse against a database and print the report, writing nothing
//   node backend/scripts/catalog.mjs import --apply      run the import for real and commit
//   add --library to `import` to run the custom-workout library import (CW1a) instead of the catalog
//
// CW1a (RFC-0008 §C.1): seed 040_custom_library.sql calls private.import_custom_library() with the coach-curated
// allow-list a user may build a custom workout from; since CNT6 it is rendered from the v2 shards (RFC-0009 §B.5).
//
// CNT4a (RFC-0009 §D.2): `check` also validates the v2 exercise shards in backend/content/exercises/*.v2.json
// against rules 1-7 and prints the count table.
//   node backend/scripts/catalog.mjs check --strict      rule 6 quota warnings fail too (pending relations stay warnings)
//   node backend/scripts/catalog.mjs check --fixtures    every fixture under backend/scripts/fixtures/v2 fails as expected
// CNT3b (RFC-0009 §D.2–§D.4): `build` and `check` also cover backend/supabase/tests/database/001_content_counts.sql,
// the payload counts T-090 and T-238 assert. `build-v2` renders the format-v2 seeds from the exercise shards
// (backend/content/exercises/*.v2.json, or --shards <dir>): 010 (exercises, content 2.0.0) and 040 (the library,
// written from the same entries) into --out <dir> (default backend/supabase/seed) and the counts into --tests-out
// <dir> (default backend/supabase/tests/database).
//   node backend/scripts/catalog.mjs build-v2 [--shards <dir>] [--out <dir>] [--tests-out <dir>]
//
// CNT6 (RFC-0009 Q-13): the v1 files are retired. The shards are the only source of seeds 010 and 040 and of
// 001_content_counts.sql; `check` compares the committed files with the v2 render. exercise-catalog.v1.json stays
// as the frozen 1.1.0 baseline (rule 2 pins core-1-1's ids to it, and its media and provenance block feed the
// renderer); custom-library.v1.json is a frozen 1.0.0 record that nothing reads.
//
// `import` needs SUPABASE_DB_URL (a trusted-admin connection string, S04-D02). It is read from the
// environment only and is never written to the repository, a log line or a handoff.
// On the development project the same generated file is applied by `supabase db reset --linked --yes`
// as a seed file, which is the reviewed path this host uses (ADR-0006, no Docker).

import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkRenderable, digestOf, exerciseEntryV2, libraryEntryV2, loadShards as loadShardsV2, renderCounts, renderStaged } from './content-v2.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const backend = dirname(here);
const CONTENT = join(backend, 'content', 'exercise-catalog.v1.json');
const OUTPUT = join(backend, 'supabase', 'seed', '010_exercise_catalog.sql');
const LIBRARY_OUTPUT = join(backend, 'supabase', 'seed', '040_custom_library.sql');
const COUNTS_OUTPUT = join(backend, 'supabase', 'tests', 'database', '001_content_counts.sql');
const SHARDS = join(backend, 'content', 'exercises');
const LIBRARY_KINDS = ['training', 'warmup', 'stretch'];

// Reference codes shipped by the S06 `reference_data` migration and seed (S04-D18). The import
// re-checks them against the database; this list keeps `check` useful without a connection.
const MUSCLE_CODES = ['chest', 'back', 'shoulders', 'biceps', 'triceps', 'core', 'glutes', 'quadriceps', 'hamstrings', 'calves', 'full_body'];
const EQUIPMENT_CODES = ['mat', 'dumbbells', 'resistance_band', 'kettlebell', 'pull_up_bar', 'bench', 'jump_rope', 'chair'];
const DIFFICULTIES = ['beginner', 'intermediate', 'advanced'];
const MUSCLE_ROLES = ['primary', 'secondary'];
const REQUIREMENTS = ['required', 'optional'];
const SLUG = /^[a-z0-9]+(-[a-z0-9]+)*$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

const problems = [];
const fail = (message) => problems.push(message);

function loadContent() {
  const raw = readFileSync(CONTENT, 'utf8');
  const doc = JSON.parse(raw);
  const seen = { slug: new Set(), exercise_id: new Set(), release_id: new Set(), media_asset_id: new Set() };
  const slugs = new Set(doc.exercises.map((e) => e.slug));

  for (const [index, exercise] of doc.exercises.entries()) {
    const at = `exercise ${index + 1} (${exercise.slug})`;
    if (!SLUG.test(exercise.slug ?? '')) fail(`${at}: slug does not match the exercises.slug check`);
    for (const key of ['slug', 'exercise_id', 'release_id', 'media_asset_id']) {
      if (key !== 'slug' && !UUID.test(exercise[key] ?? '')) fail(`${at}: ${key} is not a lowercase UUID`);
      if (seen[key].has(exercise[key])) fail(`${at}: duplicate ${key}`);
      seen[key].add(exercise[key]);
    }
    if (!DIFFICULTIES.includes(exercise.difficulty)) fail(`${at}: unknown difficulty`);

    const primaries = exercise.muscles.filter((m) => m.role === 'primary');
    if (primaries.length < 1) fail(`${at}: no primary muscle, which blocks publishing`);
    const muscleKeys = new Set();
    for (const muscle of exercise.muscles) {
      if (!MUSCLE_CODES.includes(muscle.code)) fail(`${at}: unknown muscle code ${muscle.code}`);
      if (!MUSCLE_ROLES.includes(muscle.role)) fail(`${at}: unknown muscle role ${muscle.role}`);
      if (muscleKeys.has(muscle.code)) fail(`${at}: muscle ${muscle.code} appears twice (the primary key forbids it)`);
      muscleKeys.add(muscle.code);
    }
    const equipmentKeys = new Set();
    for (const item of exercise.equipment) {
      if (!EQUIPMENT_CODES.includes(item.code)) fail(`${at}: unknown equipment code ${item.code}`);
      if (!REQUIREMENTS.includes(item.requirement)) fail(`${at}: unknown equipment requirement ${item.requirement}`);
      if (equipmentKeys.has(item.code)) fail(`${at}: equipment ${item.code} appears twice`);
      equipmentKeys.add(item.code);
    }
    const alternatives = new Set();
    for (const slug of exercise.alternatives) {
      if (slug === exercise.slug) fail(`${at}: alternative points at itself (ALTERNATIVE_INVALID)`);
      if (!slugs.has(slug)) fail(`${at}: alternative ${slug} is not part of the frozen list`);
      if (alternatives.has(slug)) fail(`${at}: alternative ${slug} appears twice`);
      alternatives.add(slug);
    }
    for (const locale of doc.locales) {
      const t = exercise.translations[locale];
      if (!t) { fail(`${at}: locale ${locale} is missing`); continue; }
      if (!t.name || t.name.length > 120) fail(`${at}/${locale}: name must be 1-120 characters`);
      if (t.summary && t.summary.length > 300) fail(`${at}/${locale}: summary must be at most 300 characters`);
      if (!Array.isArray(t.instruction_steps) || t.instruction_steps.length < 1 || t.instruction_steps.length > 20) {
        fail(`${at}/${locale}: instruction_steps must hold 1-20 ordered steps`);
      }
      if (!Array.isArray(t.coaching_cues) || t.coaching_cues.length > 10) fail(`${at}/${locale}: at most 10 coaching cues`);
      for (const value of [t.name, t.summary ?? '', ...t.instruction_steps, ...t.coaching_cues]) {
        if (/\\/.test(value) || value.includes(String.fromCharCode(0))) fail(`${at}/${locale}: text contains a backslash or NUL, which the SQL renderer refuses`);
      }
    }
    // Locale parity (SC1, coach audit 2.4 #6): the locales are translations of one another, so they
    // carry the same number of steps and cues. This cannot prove the meaning matches; review does.
    const [first, ...others] = doc.locales.map((locale) => [locale, exercise.translations[locale]]).filter(([, t]) => t);
    for (const [locale, t] of others) {
      for (const key of ['instruction_steps', 'coaching_cues']) {
        if (t[key]?.length !== first[1][key]?.length) fail(`${at}: ${locale} has ${t[key]?.length} ${key} but ${first[0]} has ${first[1][key]?.length}`);
      }
    }
  }
  return doc;
}

function report(rows) {
  const width = (key) => Math.max(...rows.map((row) => String(row[key] ?? '').length), key.length);
  const widths = { scope: width('scope'), item: width('item'), action: width('action') };
  const line = (row) => [
    String(row.scope ?? '').padEnd(widths.scope),
    String(row.item ?? '').padEnd(widths.item),
    String(row.action ?? '').padEnd(widths.action),
    String(row.detail ?? ''),
  ].join('  ');
  console.log(line({ scope: 'scope', item: 'item', action: 'action', detail: 'detail' }));
  for (const row of rows) console.log(line(row));
}

async function runImport({ apply, file }) {
  const url = process.env.SUPABASE_DB_URL;
  if (!url) {
    console.error('SUPABASE_DB_URL is required and is never stored in the repository.');
    process.exit(2);
  }
  const { default: pg } = await import('pg');
  const client = new pg.Client({
    connectionString: url,
    ssl: /localhost|127\.0\.0\.1/.test(url) ? false : { rejectUnauthorized: Boolean(process.env.PGSSLROOTCERT) },
  });
  await client.connect();
  let code = 1;
  try {
    await client.query('begin');
    await client.query(`set local azm.import_dry_run = '${apply ? 'off' : 'on'}'`);
    if (process.env.AZM_IMPORT_ALLOW_NEW_RELEASE === '1') await client.query("set local azm.import_allow_new_release = 'on'");
    const result = await client.query(readFileSync(file, 'utf8'));
    const rows = (Array.isArray(result) ? result.at(-1) : result).rows ?? [];
    report(rows);
    const blocked = rows.filter((row) => row.action === 'blocked');
    if (blocked.length > 0) {
      console.error(`RESULT: BLOCKED (${blocked.length} entries)`);
    } else {
      await client.query(apply ? 'commit' : 'rollback');
      console.log(apply ? 'RESULT: APPLIED (committed)' : 'RESULT: DRY RUN (rolled back, nothing written)');
      code = 0;
    }
  } catch (error) {
    console.error(error.message ?? error);
  } finally {
    try { await client.query('rollback'); } catch { /* already closed */ }
    await client.end();
  }
  process.exit(code);
}

// ---------------------------------------------------------------------------------------------------------
// Format v2 (CNT4a, RFC-0009 §D). One shard per authoring row; every problem names its §D.2 rule.

const FIXTURES = join(here, 'fixtures', 'v2');
const REFERENCE_UI = join(dirname(backend), 'docs', 'design', 'reference-ui');

// RFC-0009 §B.1 and §I: the planned shards, their rows, id blocks and quotas (planning numbers; REA3 may
// change them under Q-16, which is an edit of this table and the row briefs).
const PLAN = {
  'core-1-1': { row: 'CNT4a', block: [1, 999], converts_v1: true },
  abs: { row: 'CNT4a', block: [1001, 1999], areas: ['abs'], new: 50, required: ['diaphragmatic-breathing'] },
  chest: { row: 'CNT4b', block: [2001, 2999], areas: ['chest'], new: 44 },
  back: { row: 'CNT4c', block: [3001, 3999], areas: ['back'], new: 44 },
  arm: { row: 'CNT4d', block: [4001, 4999], areas: ['arm'], new: 46, equipment_free: 12 },
  shoulder: { row: 'CNT4e', block: [5001, 5999], areas: ['shoulder'], new: 46, equipment_free: 15, neck_warmup: true },
  leg: { row: 'CNT4f', block: [6001, 6999], areas: ['leg'], new: 46 },
  'glute-fullbody': { row: 'CNT4g', block: [7001, 7999], areas: ['glute', 'full_body'], new: 44 },
};
const PLAN_TOTAL = 350;
const LEVEL_SPLIT = { beginner: 0.40, intermediate: 0.37, advanced: 0.23 };
const LEVEL_TOLERANCE = 5;
const MIN_STRETCH = 6;
const MIN_WARMUP = 4;

const V2 = {
  areas: ['abs', 'chest', 'back', 'arm', 'shoulder', 'leg', 'glute', 'full_body'],
  // S06 codes + RFC-0001 §C + the RFC-0009 §C.1 amendment (`back` stays as the parent, RFC-0001 Q-4).
  muscles: [...MUSCLE_CODES, 'obliques', 'hip_flexors', 'adductors', 'glute_medius', 'lats', 'upper_back', 'lower_back', 'forearms', 'neck'],
  impact: ['none', 'low', 'high'],
  noise: ['quiet', 'moderate', 'loud'],
  space: ['mat', 'two_metres', 'large'],
  joints: ['knee', 'hip', 'ankle', 'lower_back', 'shoulder', 'wrist', 'neck'],
  relations: ['regression', 'progression', 'similar', 'no_equipment_swap', 'joint_friendly_swap'],
  entryKeys: ['slug', 'media_key', 'exercise_id', 'release_id', 'media_asset_id', 'area', 'library_kind', 'difficulty', 'hold',
    'impact', 'noise', 'space', 'per_side', 'pregnancy_safe', 'joint_loads', 'muscles', 'equipment', 'defaults',
    'recommended_rank', 'library_exclusion', 'relations', 'pending_relations', 'review', 'translations'],
  optionalKeys: ['library_exclusion', 'pending_relations'],
  headerKeys: ['format', 'shard', 'row', 'id_block', 'content_version', 'locales', 'review', 'change_note', 'notes', 'entries'],
  textKeys: ['name', 'summary', 'instruction_steps', 'coaching_cues', 'breathing_cue', 'common_mistakes', 'search_aliases'],
};
const MEDIA_KEY = /^ex-([0-9]{4})$/;
const ID_PREFIX = { exercise_id: '60', release_id: '61', media_asset_id: '62' };
const PER_SIDE_WORDING = { ar: /لكل (جهة|جانب|ساق|ذراع)/, en: /\bper (side|leg|arm)\b/i };
// Unit symbols allowed in Arabic copy (RFC-0009 §D.1); anything else in Latin script is refused.
const AR_UNITS = /\b(kg|cm|m|s|min|km)\b/g;
const isInt = (value, min, max) => Number.isInteger(value) && value >= min && value <= max;
const LEVEL_RANK = { beginner: 1, intermediate: 2, advanced: 3 };

// Rule 2 and 5 normalisation: case-folded, tashkīl and tatweel removed, alef/yaa/taa-marbuta folded (§C.3.6),
// punctuation collapsed to single spaces, so "Push-up" and "Push up" compare equal.
function normalizeText(value) {
  return String(value).normalize('NFKC').toLowerCase()
    .replace(/[ً-ٰٟۖ-ۭـ]/g, '')
    .replace(/[أإآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه')
    .replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
}

function decodeXml(value) {
  return value.replace(/&#(\d+);/g, (_, code) => String.fromCodePoint(Number(code)))
    .replace(/&#x([0-9a-f]+);/gi, (_, code) => String.fromCodePoint(parseInt(code, 16)))
    .replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
}

// Rule 5: every UI string of 25 characters or more in the 1.8.0 capture dumps, normalised.
function referenceStrings() {
  if (!existsSync(REFERENCE_UI)) return null;
  const found = new Set();
  for (const file of readdirSync(REFERENCE_UI).filter((name) => name.endsWith('.xml')).sort()) {
    const xml = readFileSync(join(REFERENCE_UI, file), 'utf8');
    for (const match of xml.matchAll(/\b(?:text|content-desc|hint)="([^"]*)"/g)) {
      const value = decodeXml(match[1]);
      if (value.length >= 25) found.add(normalizeText(value));
    }
  }
  return [...found].filter((value) => value.length > 0);
}

function loadShards(dir) {
  const shards = [];
  for (const file of readdirSync(dir).filter((name) => name.endsWith('.v2.json')).sort()) {
    const path = join(dir, file);
    let doc = null;
    try { doc = JSON.parse(readFileSync(path, 'utf8')); } catch (error) { doc = { parseError: error.message }; }
    shards.push({ file, path, doc });
  }
  return shards;
}

function checkV2(dir, v1) {
  const errors = [];
  const warnings = [];
  const err = (rule, at, message) => errors.push({ rule, text: `[rule ${rule}] ${at}: ${message}` });
  const warn = (rule, at, message) => warnings.push({ rule, text: `[rule ${rule}] ${at}: ${message}` });
  const v1BySlug = new Map(v1.exercises.map((e) => [e.slug, e]));
  const shards = existsSync(dir) ? loadShards(dir) : [];
  const entries = [];

  // Rule 1 (header) and rule 3 (blocks).
  for (const shard of shards) {
    const { doc, file } = shard;
    if (doc.parseError) { err(1, file, `not valid JSON (${doc.parseError})`); continue; }
    for (const key of Object.keys(doc)) if (!V2.headerKeys.includes(key)) err(1, file, `unknown header key ${key}`);
    if (doc.format !== 2) err(1, `${file}/format`, 'must be 2');
    const plan = PLAN[doc.shard];
    if (!plan) { err(1, `${file}/shard`, `${doc.shard} is not a planned shard (${Object.keys(PLAN).join(', ')})`); continue; }
    shard.plan = plan;
    if (file !== `${doc.shard}.v2.json`) err(1, file, `file name must be ${doc.shard}.v2.json`);
    if (doc.row !== plan.row) err(1, `${file}/row`, `must be ${plan.row}`);
    if (doc.content_version !== '2.0.0') err(1, `${file}/content_version`, 'must be 2.0.0 (RFC-0009 §D.3)');
    if (JSON.stringify(doc.locales) !== '["ar","en"]') err(1, `${file}/locales`, 'must be ["ar","en"]');
    if (doc.review?.status !== 'unapproved') err(1, `${file}/review/status`, 'must be "unapproved" in an authoring row (§E)');
    if (typeof doc.change_note !== 'string' || doc.change_note.trim() === '') err(1, `${file}/change_note`, 'is required');
    if (!Array.isArray(doc.entries)) { err(1, `${file}/entries`, 'must be an array'); continue; }
    const block = doc.id_block;
    if (!block || block.from !== plan.block[0] || block.to !== plan.block[1]) {
      err(3, `${file}/id_block`, `must be {"from": ${plan.block[0]}, "to": ${plan.block[1]}} for row ${plan.row}`);
    }
    doc.entries.forEach((entry, index) => entries.push({ entry, shard, at: `${file}/entries/${index} (${entry?.slug})` }));
  }

  const bySlug = new Map();
  for (const item of entries) if (item.entry?.slug && !bySlug.has(item.entry.slug)) bySlug.set(item.entry.slug, item.entry);
  const exists = (slug) => bySlug.has(slug) || v1BySlug.has(slug);

  // Rule 1: structure of every entry.
  for (const { entry, shard, at } of entries) {
    if (entry === null || typeof entry !== 'object') { err(1, at, 'entry must be an object'); continue; }
    for (const key of Object.keys(entry)) if (!V2.entryKeys.includes(key)) err(1, at, `unknown key ${key}`);
    for (const key of V2.entryKeys) if (!V2.optionalKeys.includes(key) && !(key in entry)) err(1, `${at}/${key}`, 'is missing');
    if (!SLUG.test(entry.slug ?? '') || entry.slug.length > 80) err(1, `${at}/slug`, 'must be lower-case kebab, at most 80 characters');
    const key = MEDIA_KEY.exec(entry.media_key ?? '');
    if (!key) {
      err(1, `${at}/media_key`, 'must be ex-NNNN');
    } else {
      const number = Number(key[1]);
      for (const [field, prefix] of Object.entries(ID_PREFIX)) {
        const expected = `${prefix}000000-0000-4000-8000-00000000${key[1]}`;
        if (entry[field] !== expected) err(1, `${at}/${field}`, `must be ${expected} (prefix ${prefix}, suffix of ${entry.media_key})`);
      }
      const [from, to] = shard.plan.block;
      if (number < from || number > to) err(3, `${at}/media_key`, `${entry.media_key} is outside id_block ${from}-${to} of ${shard.doc.shard}`);
    }
    if (!V2.areas.includes(entry.area)) err(1, `${at}/area`, `unknown exercise_area ${entry.area}`);
    if (!LIBRARY_KINDS.includes(entry.library_kind)) err(1, `${at}/library_kind`, `unknown library_kind ${entry.library_kind}`);
    if (!DIFFICULTIES.includes(entry.difficulty)) err(1, `${at}/difficulty`, `unknown difficulty ${entry.difficulty}`);
    if (typeof entry.hold !== 'boolean') err(1, `${at}/hold`, 'must be true (a static hold) or false');
    for (const field of ['impact', 'noise', 'space']) if (!V2[field].includes(entry[field])) err(1, `${at}/${field}`, `unknown ${field} ${entry[field]}`);
    if (typeof entry.per_side !== 'boolean') err(1, `${at}/per_side`, 'must be a boolean');
    if (!Array.isArray(entry.joint_loads)) {
      err(1, `${at}/joint_loads`, 'must be an array');
    } else {
      for (const joint of entry.joint_loads) if (!V2.joints.includes(joint)) err(1, `${at}/joint_loads`, `unknown joint ${joint}`);
      if (new Set(entry.joint_loads).size !== entry.joint_loads.length) err(1, `${at}/joint_loads`, 'duplicate joint');
    }
    const muscles = Array.isArray(entry.muscles) ? entry.muscles : [];
    if (!Array.isArray(entry.muscles)) err(1, `${at}/muscles`, 'must be an array');
    if (!muscles.some((m) => m.role === 'primary')) err(1, `${at}/muscles`, 'needs at least one primary muscle');
    const muscleCodes = new Set();
    for (const m of muscles) {
      if (!V2.muscles.includes(m.code)) err(1, `${at}/muscles`, `unknown muscle code ${m.code}`);
      if (!MUSCLE_ROLES.includes(m.role)) err(1, `${at}/muscles`, `unknown muscle role ${m.role}`);
      if (muscleCodes.has(m.code)) err(1, `${at}/muscles`, `muscle ${m.code} appears twice`);
      muscleCodes.add(m.code);
    }
    const equipment = Array.isArray(entry.equipment) ? entry.equipment : [];
    if (!Array.isArray(entry.equipment)) err(1, `${at}/equipment`, 'must be an array');
    const equipmentCodes = new Set();
    for (const e of equipment) {
      if (!EQUIPMENT_CODES.includes(e.code)) err(1, `${at}/equipment`, `unknown equipment code ${e.code}`);
      if (!REQUIREMENTS.includes(e.requirement)) err(1, `${at}/equipment`, `unknown requirement ${e.requirement}`);
      if (equipmentCodes.has(e.code)) err(1, `${at}/equipment`, `equipment ${e.code} appears twice`);
      equipmentCodes.add(e.code);
    }
    const d = entry.defaults ?? {};
    if (Object.keys(d).sort().join() !== 'mode,reps,seconds') err(1, `${at}/defaults`, 'must hold exactly mode, reps and seconds');
    if (!['reps', 'seconds'].includes(d.mode)) err(1, `${at}/defaults/mode`, 'must be reps or seconds');
    if (!isInt(d.reps, 1, 100)) err(1, `${at}/defaults/reps`, 'must be an integer 1-100 (both defaults are stored, RFC-0009 §B.5)');
    if (!isInt(d.seconds, 5, 600)) err(1, `${at}/defaults/seconds`, 'must be an integer 5-600 (both defaults are stored, RFC-0009 §B.5)');
    if (entry.library_kind === 'stretch' && d.mode !== 'seconds') err(1, `${at}/defaults/mode`, 'a stretch defaults to seconds');
    if (entry.hold === true && d.mode !== 'seconds') err(1, `${at}/defaults/mode`, 'a static hold defaults to seconds');
    if (entry.recommended_rank !== null && !isInt(entry.recommended_rank, 1, 9999)) err(1, `${at}/recommended_rank`, 'must be null or an integer >= 1');
    if ('library_exclusion' in entry && (typeof entry.library_exclusion !== 'string' || entry.library_exclusion.trim() === '')) {
      err(1, `${at}/library_exclusion`, 'when present, must be the written reason (RFC-0009 §B.5)');
    }
    if (entry.library_exclusion && entry.recommended_rank !== null) err(1, `${at}/recommended_rank`, 'an excluded exercise cannot be recommended');
    const relations = entry.relations ?? {};
    if (Object.keys(relations).sort().join() !== [...V2.relations].sort().join()) err(1, `${at}/relations`, `must hold exactly ${V2.relations.join(', ')}`);
    for (const kind of V2.relations) {
      const list = relations[kind];
      if (!Array.isArray(list)) { err(1, `${at}/relations/${kind}`, 'must be an array'); continue; }
      if (new Set(list).size !== list.length) err(1, `${at}/relations/${kind}`, 'duplicate target');
    }
    if ('pending_relations' in entry) {
      if (!Array.isArray(entry.pending_relations)) err(1, `${at}/pending_relations`, 'must be an array');
      for (const p of entry.pending_relations ?? []) {
        if (!V2.relations.includes(p.kind) || !SLUG.test(p.slug ?? '') || typeof p.row !== 'string') {
          err(1, `${at}/pending_relations`, 'each item is {"kind", "slug", "row"} with a relation kind and the row expected to author it');
        }
      }
    }
    const review = entry.review ?? {};
    if (review.status !== 'unapproved') err(1, `${at}/review/status`, 'must be "unapproved" (§E: only the import row writes signers)');
    if (typeof review.physio_required !== 'boolean') err(1, `${at}/review/physio_required`, 'must be a boolean');
    if (review.note !== undefined && typeof review.note !== 'string') err(1, `${at}/review/note`, 'must be a string');
    for (const extra of Object.keys(review)) if (!['status', 'physio_required', 'note'].includes(extra)) err(1, `${at}/review`, `unknown key ${extra}`);
    const translations = entry.translations ?? {};
    if (Object.keys(translations).sort().join() !== 'ar,en') err(1, `${at}/translations`, 'must hold exactly ar and en');
    for (const locale of ['ar', 'en']) {
      const t = translations[locale];
      if (!t) continue;
      const tat = `${at}/translations/${locale}`;
      if (Object.keys(t).sort().join() !== [...V2.textKeys].sort().join()) err(1, tat, `must hold exactly ${V2.textKeys.join(', ')}`);
      if (typeof t.name !== 'string' || t.name.trim() === '' || t.name.length > 120) err(1, `${tat}/name`, 'must be 1-120 characters');
      if (typeof t.summary !== 'string' || t.summary.trim() === '' || t.summary.length > 300) err(1, `${tat}/summary`, 'must be 1-300 characters');
      if (typeof t.breathing_cue !== 'string' || t.breathing_cue.trim() === '' || t.breathing_cue.length > 200) err(1, `${tat}/breathing_cue`, 'must be 1-200 characters');
      const counts = { instruction_steps: [3, 5], coaching_cues: [2, 4], common_mistakes: [2, 3], search_aliases: [0, 5] };
      for (const [list, [min, max]] of Object.entries(counts)) {
        const value = t[list];
        if (!Array.isArray(value) || value.length < min || value.length > max) err(1, `${tat}/${list}`, `must hold ${min}-${max} items`);
        else if (value.some((s) => typeof s !== 'string' || s.trim() === '')) err(1, `${tat}/${list}`, 'items must be non-empty strings');
      }
      for (const value of textsOf(t)) {
        if (/\\/.test(value) || value.includes(String.fromCharCode(0))) err(1, tat, 'text contains a backslash or NUL, which the SQL renderer refuses');
        if (value !== value.trim() || /\s{2,}/.test(value)) err(1, tat, `stray whitespace in "${value}"`);
        if (locale === 'ar' && /[A-Za-z]/.test(value.replace(AR_UNITS, ''))) err(1, tat, `Latin letters in Arabic copy: "${value}"`);
      }
    }
    if (translations.ar && translations.en) {
      for (const list of ['instruction_steps', 'coaching_cues', 'common_mistakes']) {
        if (translations.ar[list]?.length !== translations.en[list]?.length) err(1, `${at}/translations`, `ar and en differ in the number of ${list}`);
      }
    }
  }

  // Rule 2: uniqueness across every shard (and the v1 file for ids it does not convert).
  const seen = { slug: new Map(), media_key: new Map(), id: new Map(), ar: new Map(), en: new Map(), rank: new Map() };
  const claim = (map, value, at, what) => {
    if (value === undefined || value === null || value === '') return;
    if (map.has(value)) err(2, at, `${what} ${value} is already used by ${map.get(value)}`);
    else map.set(value, at);
  };
  for (const { entry, at } of entries) {
    if (!entry || typeof entry !== 'object') continue;
    claim(seen.slug, entry.slug, at, 'slug');
    claim(seen.media_key, entry.media_key, at, 'media_key');
    for (const field of Object.keys(ID_PREFIX)) claim(seen.id, entry[field], at, field);
    for (const locale of ['ar', 'en']) {
      const name = entry.translations?.[locale]?.name;
      if (typeof name === 'string') claim(seen[locale], normalizeText(name), `${at}/${locale}`, 'normalized name');
    }
    if (entry.recommended_rank !== null) claim(seen.rank, entry.recommended_rank, at, 'recommended_rank');
    const original = v1BySlug.get(entry.slug);
    if (original) {
      for (const field of Object.keys(ID_PREFIX)) {
        if (entry[field] !== original[field]) err(2, `${at}/${field}`, `converts v1 ${entry.slug}, so it must keep the v1 id ${original[field]}`);
      }
    } else {
      for (const v1Entry of v1.exercises) {
        for (const field of Object.keys(ID_PREFIX)) if (v1Entry[field] === entry[field]) err(2, `${at}/${field}`, `collides with v1 ${v1Entry.slug}`);
      }
    }
  }
  for (const shard of shards) {
    if (!shard.plan?.converts_v1) continue;
    const slugs = new Set(shard.doc.entries.map((e) => e?.slug));
    for (const v1Entry of v1.exercises) if (!slugs.has(v1Entry.slug)) err(2, shard.file, `does not convert v1 exercise ${v1Entry.slug}`);
    for (const e of shard.doc.entries) if (e?.slug && !v1BySlug.has(e.slug)) err(2, shard.file, `${e.slug} is not a v1 exercise; new entries go to an area shard`);
  }

  // Rule 4: relation integrity across shards and v1.
  for (const { entry, at } of entries) {
    if (!entry?.relations || typeof entry.relations !== 'object') continue;
    for (const kind of V2.relations) {
      for (const target of Array.isArray(entry.relations[kind]) ? entry.relations[kind] : []) {
        const rat = `${at}/relations/${kind}`;
        if (target === entry.slug) { err(4, rat, 'points at itself'); continue; }
        if (!exists(target)) { err(4, rat, `${target} does not exist in any shard or v1; use pending_relations`); continue; }
        const other = bySlug.get(target) ?? v1BySlug.get(target);
        if (kind === 'regression' && LEVEL_RANK[other.difficulty] > LEVEL_RANK[entry.difficulty]) err(4, rat, `${target} is harder (${other.difficulty})`);
        if (kind === 'progression' && LEVEL_RANK[other.difficulty] < LEVEL_RANK[entry.difficulty]) err(4, rat, `${target} is easier (${other.difficulty})`);
        if (kind === 'no_equipment_swap' && (other.equipment ?? []).some((e) => e.requirement === 'required')) err(4, rat, `${target} requires equipment`);
      }
    }
    for (const pending of Array.isArray(entry.pending_relations) ? entry.pending_relations : []) {
      if (pending.slug === entry.slug) err(4, `${at}/pending_relations`, 'points at itself');
      else if (exists(pending.slug)) warn(4, `${at}/pending_relations`, `${pending.slug} exists now; move it into relations.${pending.kind}`);
      else warn(4, `${at}/pending_relations`, `${pending.kind} ${pending.slug} waits for ${pending.row} and is not imported until it exists`);
    }
    const original = v1BySlug.get(entry.slug);
    if (original) {
      const union = new Set(V2.relations.flatMap((kind) => entry.relations[kind] ?? []));
      for (const alternative of original.alternatives) {
        if (!union.has(alternative)) err(4, `${at}/relations`, `drops v1 alternative ${alternative} (exercise_alternatives compatibility, RFC-0009 data §)`);
      }
    }
  }
  // Progression chains are acyclic: an edge runs from the easier to the harder exercise.
  const harder = new Map();
  const edge = (from, to) => { if (!harder.has(from)) harder.set(from, new Set()); harder.get(from).add(to); };
  for (const { entry } of entries) {
    for (const target of entry?.relations?.progression ?? []) edge(entry.slug, target);
    for (const target of entry?.relations?.regression ?? []) edge(target, entry.slug);
  }
  const state = new Map();
  const visit = (slug, path) => {
    if (state.get(slug) === 'done') return;
    if (state.get(slug) === 'open') { err(4, slug, `progression cycle ${[...path, slug].join(' -> ')}`); return; }
    state.set(slug, 'open');
    for (const next of harder.get(slug) ?? []) visit(next, [...path, slug]);
    state.set(slug, 'done');
  };
  for (const slug of [...harder.keys()].sort()) visit(slug, []);

  // Rule 5: no copied text.
  const references = referenceStrings();
  if (references === null) {
    warn(5, REFERENCE_UI, 'reference dumps not found; the no-copied-text check did not run');
  } else {
    for (const { entry, at } of entries) {
      for (const locale of ['ar', 'en']) {
        const t = entry?.translations?.[locale];
        if (!t) continue;
        for (const value of textsOf(t)) {
          const authored = normalizeText(value);
          if (!authored) continue;
          const hit = references.find((reference) => authored.includes(reference) || (authored.length >= 25 && reference.includes(authored)));
          if (hit) err(5, `${at}/${locale}`, `"${value}" matches the reference UI string "${hit}"`);
        }
      }
    }
  }

  // Rule 7: the measurable CONTENT_PLAN_V2 safety rules.
  for (const { entry, at } of entries) {
    if (!entry || typeof entry !== 'object') continue;
    if (entry.pregnancy_safe !== null) err(7, `${at}/pregnancy_safe`, 'must be null; only a physiotherapist review sets it (RFC-0001 §A)');
    if (entry.hold === true && entry.library_kind === 'warmup') err(7, `${at}/library_kind`, 'a static hold is never a warm-up (CONTENT_PLAN_V2 rule 1)');
    if (entry.impact === 'high') {
      const swaps = [...(entry.relations?.joint_friendly_swap ?? []), ...(entry.relations?.regression ?? [])];
      const ok = swaps.some((slug) => {
        const other = bySlug.get(slug);
        return other && other.impact && other.impact !== 'high';
      });
      if (!ok) err(7, `${at}/relations`, 'impact high needs a joint_friendly_swap or regression whose v2 entry is not high impact (CONTENT_PLAN_V2 rule 7)');
    }
    if (entry.per_side === true) {
      for (const locale of ['ar', 'en']) {
        const last = entry.translations?.[locale]?.instruction_steps?.at(-1) ?? '';
        if (!PER_SIDE_WORDING[locale].test(last)) err(7, `${at}/translations/${locale}/instruction_steps`, 'a one-sided entry names the side in its last step ("لكل جهة/ساق/ذراع", "per side/leg/arm")');
      }
    }
    if (Array.isArray(entry.joint_loads) && entry.joint_loads.length > 0 && entry.review?.physio_required !== true) {
      err(7, `${at}/review/physio_required`, 'an entry with a joint load is signed by the physiotherapist too (CONTENT_PLAN_V2 gate)');
    }
    if ((entry.area === 'back' || (entry.muscles ?? []).some((m) => m.code === 'neck')) && entry.review?.physio_required !== true) {
      err(7, `${at}/review/physio_required`, 'every back and neck entry is signed by the physiotherapist too (RFC-0009 §E)');
    }
  }

  // Rule 6: count report and quota warnings.
  const valid = entries.filter(({ entry }) => entry && typeof entry === 'object');
  for (const shard of shards) {
    const plan = shard.plan;
    if (!plan || plan.converts_v1 || !Array.isArray(shard.doc.entries)) continue;
    const list = shard.doc.entries.filter((e) => e && typeof e === 'object');
    const at = shard.file;
    if (list.length !== plan.new) warn(6, at, `${list.length} entries; the plan says ${plan.new}`);
    for (const [level, share] of Object.entries(LEVEL_SPLIT)) {
      const count = list.filter((e) => e.difficulty === level).length;
      const target = share * list.length;
      if (Math.abs(count - target) > LEVEL_TOLERANCE) warn(6, at, `${count} ${level}; the plan is ${target.toFixed(1)} ± ${LEVEL_TOLERANCE}`);
    }
    const kinds = (kind) => list.filter((e) => e.library_kind === kind).length;
    if (kinds('stretch') < MIN_STRETCH) warn(6, at, `${kinds('stretch')} stretches; at least ${MIN_STRETCH}`);
    if (kinds('warmup') < MIN_WARMUP) warn(6, at, `${kinds('warmup')} warm-ups; at least ${MIN_WARMUP}`);
    for (const e of list) if (plan.areas && !plan.areas.includes(e.area)) warn(6, at, `${e.slug} has area ${e.area}, outside ${plan.areas.join('/')}`);
    for (const slug of plan.required ?? []) if (!list.some((e) => e.slug === slug)) warn(6, at, `the plan requires ${slug}`);
    const free = list.filter((e) => !(e.equipment ?? []).some((q) => q.requirement === 'required')).length;
    if (plan.equipment_free && free < plan.equipment_free) warn(6, at, `${free} equipment-free entries; at least ${plan.equipment_free}`);
    if (plan.neck_warmup && !list.some((e) => e.library_kind === 'warmup' && (e.muscles ?? []).some((m) => m.code === 'neck'))) warn(6, at, 'the plan requires a neck mobility warm-up');
  }
  const free = valid.filter(({ entry }) => !(entry.equipment ?? []).some((q) => q.requirement === 'required')).length;
  if (valid.length > 0 && free < 0.8 * valid.length) warn(6, 'catalog', `${free} of ${valid.length} entries are equipment-free; the plan is at least 80 %`);
  if (shards.length === Object.keys(PLAN).length && valid.length !== PLAN_TOTAL) warn(6, 'catalog', `${valid.length} entries; the plan is ${PLAN_TOTAL}`);

  return { errors, warnings, table: countTable(valid.map(({ entry }) => entry)), count: valid.length, shards: shards.length, free };
}

function textsOf(t) {
  return [t.name, t.summary, t.breathing_cue, ...(t.instruction_steps ?? []), ...(t.coaching_cues ?? []), ...(t.common_mistakes ?? []), ...(t.search_aliases ?? [])]
    .filter((value) => typeof value === 'string');
}

function countTable(list) {
  const columns = ['beginner', 'intermediate', 'advanced', 'training', 'warmup', 'stretch', 'equipment_free', 'total'];
  const header = ['area', 'B', 'I', 'A', 'train', 'warm', 'stretch', 'eq-free', 'total'];
  const rows = [];
  const tally = (subset) => columns.map((column) => {
    if (column === 'total') return subset.length;
    if (column === 'equipment_free') return subset.filter((e) => !(e.equipment ?? []).some((q) => q.requirement === 'required')).length;
    if (DIFFICULTIES.includes(column)) return subset.filter((e) => e.difficulty === column).length;
    return subset.filter((e) => e.library_kind === column).length;
  });
  for (const area of V2.areas) {
    const subset = list.filter((e) => e.area === area);
    if (subset.length > 0) rows.push([area, ...tally(subset)]);
  }
  rows.push(['all', ...tally(list)]);
  const widths = header.map((h, i) => Math.max(h.length, ...rows.map((r) => String(r[i]).length)));
  const line = (r) => r.map((v, i) => (i === 0 ? String(v).padEnd(widths[i]) : String(v).padStart(widths[i]))).join('  ');
  return [line(header), ...rows.map(line)].join('\n');
}

// Each fixture is a case file that patches a copy of the valid base shards; it must produce at least one
// error of its own rule and none of another rule, and the unpatched base must pass.
function runFixtures(v1) {
  const base = join(FIXTURES, 'base');
  const cases = readdirSync(join(FIXTURES, 'cases')).filter((name) => name.endsWith('.json')).sort();
  let failed = 0;
  const run = (patches) => {
    const files = Object.fromEntries(readdirSync(base).filter((f) => f.endsWith('.v2.json')).map((f) => [f, JSON.parse(readFileSync(join(base, f), 'utf8'))]));
    for (const patch of patches) {
      if (patch.rename) { files[patch.rename.to] = files[patch.rename.from]; delete files[patch.rename.from]; continue; }
      let node = files[patch.file];
      for (const key of patch.path.slice(0, -1)) node = node[key];
      const last = patch.path.at(-1);
      if (patch.delete) delete node[last]; else node[last] = structuredClone(patch.value);
    }
    return checkV2Files(files, v1);
  };
  const baseResult = run([]);
  if (baseResult.errors.length > 0) {
    failed += 1;
    console.error(`FIXTURE base: expected PASS, got ${baseResult.errors.length} errors`);
    for (const e of baseResult.errors) console.error(`  ${e.text}`);
  } else {
    console.log('fixture base: PASS as expected');
  }
  for (const name of cases) {
    const spec = JSON.parse(readFileSync(join(FIXTURES, 'cases', name), 'utf8'));
    const result = run(spec.patch);
    const failing = spec.strict ? [...result.errors, ...result.warnings.filter((w) => w.rule === 6)] : result.errors;
    const own = failing.filter((e) => e.rule === spec.rule && e.text.includes(spec.expect));
    const foreign = result.errors.filter((e) => e.rule !== spec.rule);
    if (own.length === 0 || foreign.length > 0) {
      failed += 1;
      console.error(`FIXTURE ${name}: expected a rule ${spec.rule} failure containing "${spec.expect}" and nothing else`);
      for (const e of failing) console.error(`  ${e.text}`);
    } else {
      console.log(`fixture ${name}: FAIL as expected (rule ${spec.rule}${spec.strict ? ', --strict' : ''}): ${own[0].text}`);
    }
  }
  return { failed, total: cases.length + 1 };
}

// The checker reads a directory, so each patched case is written to a fresh temporary directory.
function checkV2Files(files, v1) {
  const dir = mkdtempSync(join(tmpdir(), 'azm-v2-fixture-'));
  for (const [name, doc] of Object.entries(files)) writeFileSync(join(dir, name), JSON.stringify(doc), 'utf8');
  try { return checkV2(dir, v1); } finally { rmSync(dir, { recursive: true, force: true }); }
}

function printV2(result, strict) {
  for (const w of result.warnings) console.warn(`warning: ${w.text}`);
  for (const e of result.errors) console.error(`invalid: ${e.text}`);
  console.log(result.table);
  const quota = result.warnings.filter((w) => w.rule === 6).length;
  const failing = result.errors.length + (strict ? quota : 0);
  if (failing > 0) {
    console.error(`RESULT: FAIL (v2: ${result.errors.length} errors, ${quota} quota warnings${strict ? ' failing under --strict' : ''}, in ${result.shards} shards)`);
    return false;
  }
  console.log(`RESULT: PASS (v2: ${result.count} exercises in ${result.shards} shards, ${result.free} equipment-free; table above; ${result.warnings.length} warnings)`);
  return true;
}

// CNT3b: render the v2 seeds from the shards. Writes nothing when a problem is found.
function renderV2(v1doc, flags) {
  const option = (name, fallback) => {
    const at = flags.indexOf(name);
    return at >= 0 && flags[at + 1] ? resolve(flags[at + 1]) : fallback;
  };
  const shardDir = option('--shards', SHARDS);
  const outDir = option('--out', dirname(OUTPUT));
  const testsDir = option('--tests-out', dirname(COUNTS_OUTPUT));
  const v2problems = [];
  const shards = loadShardsV2(shardDir, (m) => v2problems.push(m));
  if (shards.entries.length === 0) v2problems.push(`no *.v2.json shard in ${shardDir}`);
  const version = checkRenderable(shards, new Set(v1doc.exercises.map((e) => e.slug)), (m) => v2problems.push(m));
  const library = shards.entries.filter((entry) => !entry.library_exclusion).map(libraryEntryV2);
  const ranks = library.filter((e) => e.recommended_rank !== null).map((e) => e.recommended_rank);
  if (new Set(ranks).size !== ranks.length) v2problems.push('duplicate recommended_rank across shards');
  if (v2problems.length > 0) {
    for (const problem of v2problems) console.error(`invalid: ${problem}`);
    console.error(`RESULT: FAIL (${v2problems.length} problems; nothing written)`);
    process.exit(1);
  }
  const entries = shards.entries.map((entry) => exerciseEntryV2(entry, v1doc.media));
  const source = `backend/content/exercises/{${shards.files.join(',')}} (format v2)`;
  const manifest = {
    content_version: version,
    decision: 'D-056',
    change_note: `RFC-0009 format v2 from ${shards.files.length} shards (${shards.files.join(', ')})`,
    source_kind: v1doc.provenance.source_kind,
    source_reference: 'backend/content/exercises/*.v2.json',
    reviewed_by: v1doc.provenance.reviewed_by,
    approved_by: v1doc.provenance.approved_by,
    published_by: `content-import ${version}`,
  };
  const digest = digestOf({ manifest, entries });
  const sql = renderStaged({
    header: [
      'GENERATED FILE. Do not edit by hand.',
      `Source:    ${source}`,
      'Generator: node backend/scripts/catalog.mjs build-v2',
      'Verify:    node backend/scripts/catalog.mjs check (CNT4a rules 1-7) and build-v2',
      `Content:   version ${version}, ${entries.length} exercises, unapproved until signed (RFC-0009 §E)`,
      `Digest:    sha256 ${digest}`,
      '',
      'This file only stages the payload; every rule and every write lives in private.import_exercise_catalog()',
      '(migrations 20261029180004 and 20261030140001 (`hold`, D-058) and, for the media key and search text,',
      '20261029200006 and 20261029200008).',
      'Re-releasing an existing exercise needs azm.import_allow_new_release (RFC-0009 §D.4 step 1).',
    ],
    table: 'azm_content',
    manifest,
    entries,
    call: (m, p) => [
      'select * from private.import_exercise_catalog(',
      `  ${m},`,
      `  ${p},`,
      "  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'),",
      "  coalesce(current_setting('azm.import_allow_new_release', true), 'off') in ('on', 'true', '1'));",
    ],
  });
  const libraryManifest = {
    content_version: '2.0.0',
    decision: 'D-056',
    exercise_catalog: version,
    status: 'unapproved',
    change_note: 'RFC-0009 §B.5: every published exercise unless excluded; area and both defaults from the shards',
  };
  const libraryDigest = digestOf({ manifest: libraryManifest, entries: library });
  const excluded = shards.entries.filter((entry) => entry.library_exclusion).map((entry) => entry.slug);
  const librarySql = renderStaged({
    header: [
      'GENERATED FILE. Do not edit by hand.',
      `Source:    ${source}`,
      'Generator: node backend/scripts/catalog.mjs build-v2',
      `Content:   custom-library 2.0.0, ${library.length} entries, excluded: ${excluded.join(', ') || 'none'}, unapproved`,
      `Digest:    sha256 ${libraryDigest}`,
      '',
      'This file only stages the payload; every rule and every write lives in private.import_custom_library()',
      '(migration 20261029200002). It runs after 010 because every entry names a published exercise.',
    ],
    table: 'azm_library',
    manifest: libraryManifest,
    entries: library,
    call: (m, p) => [
      'select * from private.import_custom_library(',
      `  ${m},`,
      `  jsonb_build_object('entries', ${p}),`,
      "  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'));",
    ],
  });
  const byShard = Object.fromEntries(shards.files.map((f) => [f, shards.entries.filter((e) => e._shard === f).length]));
  return {
    files: [
      [join(outDir, '010_exercise_catalog.sql'), sql],
      [join(outDir, '040_custom_library.sql'), librarySql],
      [join(testsDir, '001_content_counts.sql'), renderCounts({ source, exercises: entries.length, library: library.length, holds: entries.filter((e) => e.hold === true).length })],
    ],
    summary: `v2 ${version}: ${entries.length} exercises ${JSON.stringify(byShard)}, digest ${digest}; `
      + `${library.length} library entries, digest ${libraryDigest}`,
  };
}

const [command, ...flags] = process.argv.slice(2);
const doc = loadContent();
if (problems.length > 0) {
  for (const problem of problems) console.error(`invalid: ${problem}`);
  console.error(`RESULT: FAIL (${problems.length} problems in the frozen baseline ${CONTENT})`);
  process.exit(1);
}

if (command === 'build' || command === 'build-v2') {
  const { files, summary } = renderV2(doc, flags);
  for (const [path, text] of files) {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, text, 'utf8');
    console.log(`wrote ${path}`);
  }
  console.log(`RESULT: PASS (${summary})`);
} else if (command === 'check') {
  if (flags.includes('--fixtures')) {
    const { failed, total } = runFixtures(doc);
    if (failed > 0) {
      console.error(`RESULT: FAIL (fixtures: ${failed} of ${total} did not behave as expected)`);
      process.exit(1);
    }
    console.log(`RESULT: PASS (fixtures: ${total} behaved as expected)`);
  } else {
    if (!printV2(checkV2(SHARDS, doc), flags.includes('--strict'))) process.exit(1);
    const { files, summary } = renderV2(doc, []);
    const drifted = files.filter(([path, text]) => !existsSync(path) || readFileSync(path, 'utf8') !== text);
    if (drifted.length > 0) {
      for (const [path] of drifted) console.error(`invalid: ${path} does not match the v2 shards; run "catalog.mjs build"`);
      console.error('RESULT: FAIL (generated SQL has drifted)');
      process.exit(1);
    }
    console.log(`RESULT: PASS (${summary}; generated SQL matches)`);
  }
} else if (command === 'import') {
  await runImport({ apply: flags.includes('--apply'), file: flags.includes('--library') ? LIBRARY_OUTPUT : OUTPUT });
} else {
  console.error('usage: catalog.mjs check [--strict|--fixtures] | build | build-v2 [--shards <dir>] [--out <dir>] [--tests-out <dir>] | import [--dry-run|--apply] [--library]');
  process.exit(2);
}
