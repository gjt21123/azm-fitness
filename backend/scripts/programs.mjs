#!/usr/bin/env node
// AZM program and workout catalog tooling (S14). Mirrors catalog.mjs (S11) for the second half of the
// launch content: the workouts and programs built from the exercise catalog.
//
//   node backend/scripts/programs.mjs check          validate the merged v2 content and prove the committed SQL matches it
//   node backend/scripts/programs.mjs build          re-render seeds 020, 030, 050 and 060 (the same as build-v2)
//   node backend/scripts/programs.mjs import --dry-run   analyse against a database and print the report, writing nothing
//   node backend/scripts/programs.mjs import --apply      run the import for real and commit
//   add --listings, --program-listings or --sections to `import` to run seed 030, 050 or 060 instead of 020
//
// FW1 (RFC-0003 §3): backend/content/free-workouts.v1.json holds the listings that place workouts in Discover
// outside a programme. They render into backend/supabase/seed/030_free_workout_listings.sql, which calls
// private.import_free_workout_listings().
//
// CNT3b (RFC-0009 §D.1–§D.4): per-side flags come from the v2 exercise shards, or from the reviewed 1.1.0 mapping
// the database was backfilled from (content-v2.mjs). Listings may carry `topics` (M4) and areas include `forearm`
// and `glute` (M2). `build-v2` merges the programme shards (backend/content/programs/*.v2.json, or --shards <dir>)
// into the catalog payload and renders 020 and 030, plus 050 (backend/content/program-listings.v1.json, M5) and
// 060 (backend/content/content-sections.v1.json, M6) when those files exist (or --program-listings /
// --content-sections <file>), into --out <dir> (default the seed dir).
//   node backend/scripts/programs.mjs build-v2 [--shards <dir>] [--out <dir>] [--program-listings <file>] [--content-sections <file>]
//
// CNT6 (RFC-0009 Q-13, CNT5d-F01/F02): the v1-only path is retired. `check` and `build` validate and render the
// merged v2 content (program-catalog.v1.json is the frozen 1.3.0 base the shards extend; it is no longer rendered
// alone), and `check` compares the committed seeds 020, 030, 050 and 060 with that render. A shard's `rereleases`
// replace the base workout with the same slug and workout_id (a new release of it).
//
// DR12 (RFC-0011 §E.3, §G, §H): a shard's `program_rereleases` replace the programme with the same slug and
// program_id, and a re-release (workout or programme) may replace a base or a shard entry, but must carry a new
// release_id. A shard with `"staged": true` is validated with everything else but kept out of the seeds until the
// coordinator's import row un-stages it. A shard with `"map_rules": "rfc-0011"` holds every programme it releases to
// the §E.3 rules (day-list title = span, declared rest days, light days, sessions_per_week and duration_weeks).
//   node backend/scripts/programs.mjs check --fixtures   every fixture under backend/scripts/fixtures/programs fails as expected
//
// DR13 (DR12-F01, migration 20261105200001): `loadContent` mirrors the import's schedule rule by the programme's listing
// (a `day_list` may end on a short week; every other programme carries sessions_per_week days every week), as
// `[schedule]` problems; a fixture's `also` lists tags the same mistake trips by design.
//
// `import` needs SUPABASE_DB_URL (a trusted-admin connection string, S04-D02). It is read from the
// environment only and is never written to the repository, a log line or a handoff. On the
// development project the generated files are applied by `supabase db reset --linked --yes` as seed
// files, after the exercise catalog they depend on (ADR-0006, no Docker).

import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { digestOf, loadShards, perSideBySlug, renderStaged } from './content-v2.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const backend = dirname(here);
const CONTENT = join(backend, 'content', 'program-catalog.v1.json');
const EXERCISES = join(backend, 'content', 'exercise-catalog.v1.json');
const OUTPUT = join(backend, 'supabase', 'seed', '020_programs_workouts.sql');
const LISTINGS = join(backend, 'content', 'free-workouts.v1.json');
const LISTINGS_OUTPUT = join(backend, 'supabase', 'seed', '030_free_workout_listings.sql');
// public.workout_focus (migration 20261021180001_free_workouts.sql); append-only.
const FOCUS_CODES = ['full_body', 'upper_body', 'lower_body', 'core', 'conditioning'];
// public.workout_area (migration 20261024120004_free_workout_area.sql, RFC-0007 §C.4); append-only.
// A listing's `area` is optional: absent or null keeps the workout out of every area tab.
const AREA_CODES = ['abs', 'arm', 'chest', 'leg', 'shoulder_back', 'forearm', 'glute'];
// public.workout_topic (CNT3b M4, 20261029200003); append-only. A listing's `topics` is optional.
const TOPIC_CODES = ['fat_burn', 'muscle_building', 'keep_fit', 'hiit', 'warm_up', 'stretch', 'mobility'];
const MAP_STYLES = ['week_grid', 'day_list'];
const SECTION_SURFACES = ['home', 'discover', 'search', 'topic'];
const SECTION_LAYOUTS = ['banner', 'carousel', 'rows', 'grid', 'tiles', 'tabs', 'card'];
const PROGRAM_SHARDS = join(backend, 'content', 'programs');
const PROGRAM_LISTINGS = join(backend, 'content', 'program-listings.v1.json');
const CONTENT_SECTIONS = join(backend, 'content', 'content-sections.v1.json');

// Reference codes shipped by the S06 seed (S04-D18); the import re-checks them against the database.
const GOAL_CODES = ['fat_loss', 'muscle_gain', 'general_fitness', 'endurance'];
const DIFFICULTIES = ['beginner', 'intermediate', 'advanced'];
const BLOCK_KINDS = ['warmup', 'straight', 'circuit', 'cooldown'];
const TARGET_KINDS = ['reps', 'duration', 'distance'];
// Entitlement keys a program may require (ADR-0009 §1: one entitlement, `premium`); the import re-checks
// the key against public.entitlement_definitions. Absent or null means the program is free.
const ENTITLEMENT_KEYS = ['premium'];
const SLUG = /^[a-z0-9]+(-[a-z0-9]+)*$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const TEMPO = /^[0-9X]{4}$/;

// Estimated duration (SC1, coach audit 3.2): derived from the recipe, never typed by hand. The walk
// mirrors the player's step builder (frontend/lib/features/workout/domain/workout_plan.dart): every
// set is a work step followed by the item's rest, except the last set of a non-final circuit round,
// which takes the block's rest between rounds. A rep is 3 s, changing exercise costs 10 s and a
// per-side exercise does the target on both sides with a 5 s switch.
const REP_SECONDS = 3;
const TRANSITION_SECONDS = 10;
const SIDE_SWITCH_SECONDS = 5;
// Per-side flags (RFC-0001 §A): an item's own `per_side` when stated, else its exercise's (CNT3b; content-v2.mjs).
const EXERCISE_PER_SIDE = perSideBySlug(backend);

function estimateSeconds(workout) {
  let total = 0;
  let previous = null;
  for (const block of workout.blocks) {
    for (let round = 1; round <= block.rounds; round += 1) {
      block.items.forEach((item, position) => {
        const sides = (item.per_side ?? EXERCISE_PER_SIDE.get(item.exercise)) === true ? 2 : 1;
        const reps = item.target_max === null ? item.target_min : (item.target_min + item.target_max) / 2;
        const work = item.target_kind === 'reps' ? reps * REP_SECONDS : item.target_min;
        for (let set = 1; set <= item.sets; set += 1) {
          if (previous !== null && previous !== item.id) total += TRANSITION_SECONDS;
          previous = item.id;
          total += work * sides + (sides - 1) * SIDE_SWITCH_SECONDS;
          const lastOfRound = set === item.sets && position === block.items.length - 1;
          total += lastOfRound && round < block.rounds && block.rest_between_rounds_seconds > 0
            ? block.rest_between_rounds_seconds
            : item.rest_seconds;
        }
      });
    }
  }
  return Math.ceil(total / 60) * 60;
}

const problems = [];
const fail = (message) => problems.push(message);
const warnings = [];
const isInt = (value, min, max) => Number.isInteger(value) && value >= min && value <= max;
const isNum = (value, min, max) => typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max;
const checkText = (at, value, max, required) => {
  if (value === null || value === undefined) {
    if (required) fail(`${at}: text is required`);
    return;
  }
  if (typeof value !== 'string' || value.length > max || (required && value.length === 0)) fail(`${at}: text must be 1-${max} characters`);
  if (/\\/.test(value) || value.includes(String.fromCharCode(0))) fail(`${at}: text contains a backslash or NUL, which the SQL renderer refuses`);
};

// The exercises a workout may name: the v1 catalog and every v2 shard entry (CNT3b).
function exerciseDifficulties() {
  const result = new Map(JSON.parse(readFileSync(EXERCISES, 'utf8')).exercises.map((e) => [e.slug, e.difficulty]));
  for (const entry of loadShards(join(backend, 'content', 'exercises'), () => {}).entries) result.set(entry.slug, entry.difficulty);
  return result;
}

// `mapStyles`: programme slug -> listing map_style. The import's schedule rule (migration 20261105200001, DR13) reads
// the programme's listing: a `day_list` may end on a short week, every other programme needs equal weeks.
function loadContent(doc = JSON.parse(readFileSync(CONTENT, 'utf8')), mapStyles = new Map()) {
  const exerciseSlugs = new Set(exerciseDifficulties().keys());
  const seen = new Map();
  const unique = (kind, value, at) => {
    if (!UUID.test(value ?? '') && kind.endsWith('id')) fail(`${at}: ${kind} is not a lowercase UUID`);
    const key = `${kind}:${value}`;
    if (seen.has(key)) fail(`${at}: duplicate ${kind} ${value}`);
    seen.set(key, at);
  };
  const workoutSlugs = new Set();

  for (const [index, workout] of doc.workouts.entries()) {
    const at = `workout ${index + 1} (${workout.slug})`;
    const problemsBefore = problems.length;
    if (!SLUG.test(workout.slug ?? '') || workout.slug.length > 80) fail(`${at}: slug does not match the workouts.slug check`);
    unique('workout slug', workout.slug, at);
    unique('workout_id', workout.workout_id, at);
    unique('workout release_id', workout.release_id, at);
    workoutSlugs.add(workout.slug);
    if (workout.estimated_duration_seconds !== null && !isInt(workout.estimated_duration_seconds, 60, 14400)) fail(`${at}: estimated_duration_seconds must be null or 60-14400`);
    for (const locale of doc.locales) {
      const t = workout.translations?.[locale];
      if (!t) { fail(`${at}: locale ${locale} is missing`); continue; }
      checkText(`${at}/${locale}/title`, t.title, 120, true);
      checkText(`${at}/${locale}/notes`, t.notes, 1000, false);
    }
    if (!Array.isArray(workout.blocks) || workout.blocks.length === 0) { fail(`${at}: at least one block is required to publish`); continue; }
    for (const [bIndex, block] of workout.blocks.entries()) {
      const bAt = `${at}/block ${bIndex + 1}`;
      unique('block id', block.id, bAt);
      if (!BLOCK_KINDS.includes(block.kind)) fail(`${bAt}: unknown block kind ${block.kind}`);
      if (!isInt(block.rounds, 1, 99)) fail(`${bAt}: rounds must be an integer >= 1`);
      if (block.rounds > 1 && block.kind !== 'circuit') fail(`${bAt}: rounds > 1 is allowed only for a circuit`);
      if (!isInt(block.rest_between_rounds_seconds, 0, 86400)) fail(`${bAt}: rest_between_rounds_seconds must be >= 0`);
      if (!Array.isArray(block.items) || block.items.length === 0) { fail(`${bAt}: a block needs at least one item to publish`); continue; }
      for (const [iIndex, item] of block.items.entries()) {
        const iAt = `${bAt}/item ${iIndex + 1}`;
        unique('item id', item.id, iAt);
        if (!exerciseSlugs.has(item.exercise)) fail(`${iAt}: exercise ${item.exercise} is not in the frozen exercise catalog`);
        if (!TARGET_KINDS.includes(item.target_kind)) fail(`${iAt}: unknown target kind ${item.target_kind}`);
        if (!isNum(item.target_min, 0, 999999.99)) fail(`${iAt}: target_min must be a number >= 0`);
        if (item.target_max !== null && (!isNum(item.target_max, 0, 999999.99) || item.target_max < item.target_min)) fail(`${iAt}: target_max must be null or >= target_min`);
        if (!isInt(item.sets, 1, 99)) fail(`${iAt}: sets must be an integer >= 1`);
        if (!isInt(item.rest_seconds, 0, 86400)) fail(`${iAt}: rest_seconds must be >= 0`);
        if (item.tempo !== null && !TEMPO.test(item.tempo ?? '')) fail(`${iAt}: tempo must be null or four characters of 0-9/X`);
        if (item.target_kind === 'distance') fail(`${iAt}: a distance target has no duration rule yet; add one before using it`);
        if (item.per_side !== undefined && typeof item.per_side !== 'boolean') fail(`${iAt}: per_side must be absent or a boolean`);
        if (item.per_side !== undefined && item.per_side !== EXERCISE_PER_SIDE.get(item.exercise) && item.per_side_override !== true) {
          fail(`${iAt}: per_side differs from the exercise's; add per_side_override: true (RFC-0001 §D)`);
        }
        if (item.target_rpe !== undefined && item.target_rpe !== null && !isInt(item.target_rpe, 1, 10)) fail(`${iAt}: target_rpe must be null or 1-10`);
      }
    }
    if (problems.length === problemsBefore && workout.estimated_duration_seconds !== null) {
      const derived = estimateSeconds(workout);
      if (workout.estimated_duration_seconds !== derived) fail(`${at}: estimated_duration_seconds is ${workout.estimated_duration_seconds} but the recipe derives ${derived}`);
    }
  }

  for (const [index, program] of doc.programs.entries()) {
    const at = `program ${index + 1} (${program.slug})`;
    if (!SLUG.test(program.slug ?? '') || program.slug.length > 80) fail(`${at}: slug does not match the programs.slug check`);
    unique('program slug', program.slug, at);
    unique('program_id', program.program_id, at);
    unique('program release_id', program.release_id, at);
    if (!GOAL_CODES.includes(program.goal)) fail(`${at}: unknown goal code ${program.goal}`);
    if (!DIFFICULTIES.includes(program.difficulty)) fail(`${at}: unknown difficulty`);
    if (!isInt(program.duration_weeks, 1, 52)) fail(`${at}: duration_weeks must be 1-52`);
    if (!isInt(program.sessions_per_week, 1, 7)) fail(`${at}: sessions_per_week must be 1-7`);
    if (program.entitlement !== undefined && program.entitlement !== null && !ENTITLEMENT_KEYS.includes(program.entitlement)) {
      fail(`${at}: entitlement must be absent, null or one of ${ENTITLEMENT_KEYS.join(', ')}`);
    }
    for (const locale of doc.locales) {
      const t = program.translations?.[locale];
      if (!t) { fail(`${at}: locale ${locale} is missing`); continue; }
      checkText(`${at}/${locale}/title`, t.title, 120, true);
      checkText(`${at}/${locale}/description`, t.description, 2000, true);
    }
    if (!Array.isArray(program.days) || program.days.length === 0) { fail(`${at}: at least one day is required to publish`); continue; }
    const perWeek = new Map();
    const positions = new Set();
    for (const [dIndex, day] of program.days.entries()) {
      const dAt = `${at}/day ${dIndex + 1}`;
      unique('day id', day.id, dAt);
      if (!isInt(day.week, 1, program.duration_weeks)) fail(`${dAt}: week ${day.week} is outside 1-${program.duration_weeks} (RELEASE_PUBLISH_BLOCKED week_within_duration)`);
      if (!isInt(day.day, 1, 7)) fail(`${dAt}: day must be 1-7`);
      if (!workoutSlugs.has(day.workout)) fail(`${dAt}: workout ${day.workout} is not in this list`);
      const position = `${day.week}:${day.day}`;
      if (positions.has(position)) fail(`${dAt}: week ${day.week} day ${day.day} appears twice (the unique key forbids it)`);
      positions.add(position);
      perWeek.set(day.week, (perWeek.get(day.week) ?? 0) + 1);
    }
    // RFC-0011 §E.3 rule 3 as the import enforces it: a day list's last week holds a day and sessions_per_week is its
    // days / weeks, rounded (a 30-day list ends on a two-day fifth week); a grid carries sessions_per_week every week.
    if (mapStyles.get(program.slug) === 'day_list') {
      if (!perWeek.has(program.duration_weeks)) fail(`[schedule] ${at}: day list: week ${program.duration_weeks}, the last, has no day; duration_weeks must be the span's weeks`);
      const rounded = Math.round(program.days.length / program.duration_weeks);
      if (program.sessions_per_week !== rounded) fail(`[schedule] ${at}: day list: sessions_per_week is ${program.sessions_per_week} but ${program.days.length} days over ${program.duration_weeks} weeks round to ${rounded}`);
    } else {
      for (let week = 1; week <= program.duration_weeks; week += 1) {
        if ((perWeek.get(week) ?? 0) !== program.sessions_per_week) fail(`[schedule] ${at}: week ${week} has ${perWeek.get(week) ?? 0} days, expected sessions_per_week = ${program.sessions_per_week}`);
      }
    }
  }
  return doc;
}

// Canonical entries: key order and array order are fixed here, because the import compares an md5
// of this shape against the same shape rebuilt from the database rows (private.*_canonical()).
function entriesFor(doc) {
  const workouts = doc.workouts.map((workout) => ({
    slug: workout.slug,
    workout_id: workout.workout_id,
    release_id: workout.release_id,
    estimated_duration_seconds: workout.estimated_duration_seconds,
    translations: Object.fromEntries(doc.locales.map((locale) => [locale, {
      title: workout.translations[locale].title,
      notes: workout.translations[locale].notes ?? null,
    }])),
    blocks: workout.blocks.map((block, bIndex) => ({
      id: block.id,
      sort_order: bIndex + 1,
      block_kind: block.kind,
      rounds: block.rounds,
      rest_between_rounds_seconds: block.rest_between_rounds_seconds,
      items: block.items.map((item, iIndex) => ({
        id: item.id,
        sort_order: iIndex + 1,
        exercise: item.exercise,
        target_kind: item.target_kind,
        target_min: item.target_min,
        target_max: item.target_max,
        sets: item.sets,
        rest_seconds: item.rest_seconds,
        tempo: item.tempo,
        // RFC-0001 §D (CNT3a import contract): emitted only when the source states them, so v1 output is unchanged.
        ...(item.per_side !== undefined ? { per_side: item.per_side } : {}),
        ...(item.per_side_override !== undefined ? { per_side_override: item.per_side_override } : {}),
        ...(item.target_rpe !== undefined ? { target_rpe: item.target_rpe } : {}),
      })),
    })),
  }));
  const programs = doc.programs.map((program) => ({
    slug: program.slug,
    program_id: program.program_id,
    release_id: program.release_id,
    goal: program.goal,
    difficulty: program.difficulty,
    duration_weeks: program.duration_weeks,
    sessions_per_week: program.sessions_per_week,
    entitlement: program.entitlement ?? null,
    translations: Object.fromEntries(doc.locales.map((locale) => [locale, {
      title: program.translations[locale].title,
      description: program.translations[locale].description,
    }])),
    days: [...program.days]
      .sort((a, b) => a.week - b.week || a.day - b.day)
      .map((day) => ({ id: day.id, week_number: day.week, day_number: day.day, workout: day.workout })),
  }));
  return { workouts, programs };
}

const sqlString = (value) => `'${String(value).replaceAll("'", "''")}'`;

function render(doc, source = 'backend/content/program-catalog.v1.json (the frozen D-010 launch programs and workouts)') {
  const entries = entriesFor(doc);
  const manifest = {
    content_version: doc.content_version,
    frozen_on: doc.frozen_on,
    decision: doc.decision,
    exercise_catalog: doc.exercise_catalog,
    change_note: doc.change_note,
    source_kind: doc.provenance.source_kind,
    source_reference: doc.provenance.source_reference,
    reviewed_by: doc.provenance.reviewed_by,
    approved_by: doc.provenance.approved_by,
    published_by: `program-import ${doc.content_version}`,
  };
  const digest = createHash('sha256').update(JSON.stringify({ manifest, entries })).digest('hex');

  const lines = [];
  lines.push('-- GENERATED FILE. Do not edit by hand.');
  lines.push(`-- Source:    ${source}`);
  lines.push('-- Generator: node backend/scripts/programs.mjs build (merged v2)');
  lines.push('-- Verify:    node backend/scripts/programs.mjs check');
  const gated = entries.programs.filter((program) => program.entitlement !== null);
  lines.push(`-- Content:   version ${doc.content_version}, frozen ${doc.frozen_on} (${doc.decision}), ${entries.workouts.length} workouts, ${entries.programs.length} programs`);
  lines.push(`-- Gated:     ${gated.length === 0 ? 'none' : gated.map((program) => `${program.slug} (${program.entitlement})`).join(', ')}`);
  lines.push(`-- Digest:    sha256 ${digest}`);
  lines.push('--');
  lines.push('-- This file only stages the payload; every rule and every write lives in');
  lines.push('-- private.import_program_catalog() (migration 20260905180001_program_import.sql).');
  lines.push('-- It runs after ./010_exercise_catalog.sql because every item names a published exercise.');
  lines.push('-- It is applied on the development project as a seed file by `supabase db reset --linked --yes`,');
  lines.push('-- and elsewhere by `node backend/scripts/programs.mjs import --apply`.');
  lines.push('-- Set azm.import_dry_run to analyse without writing, azm.import_allow_new_release to let a');
  lines.push('-- changed entry supersede its published release.');
  lines.push('');
  lines.push('drop table if exists pg_temp.azm_program_manifest;');
  lines.push('create temporary table azm_program_manifest (manifest jsonb not null);');
  lines.push(`insert into azm_program_manifest (manifest) values (${sqlString(JSON.stringify(manifest))}::jsonb);`);
  lines.push('');
  lines.push('drop table if exists pg_temp.azm_program_workouts;');
  lines.push('create temporary table azm_program_workouts (ordinal integer primary key, entry jsonb not null);');
  lines.push('insert into azm_program_workouts (ordinal, entry) values');
  entries.workouts.forEach((entry, index) => {
    const tail = index === entries.workouts.length - 1 ? ';' : ',';
    lines.push(`  (${index + 1}, ${sqlString(JSON.stringify(entry))}::jsonb)${tail}`);
  });
  lines.push('');
  lines.push('drop table if exists pg_temp.azm_program_programs;');
  lines.push('create temporary table azm_program_programs (ordinal integer primary key, entry jsonb not null);');
  lines.push('insert into azm_program_programs (ordinal, entry) values');
  entries.programs.forEach((entry, index) => {
    const tail = index === entries.programs.length - 1 ? ';' : ',';
    lines.push(`  (${index + 1}, ${sqlString(JSON.stringify(entry))}::jsonb)${tail}`);
  });
  lines.push('');
  lines.push('select * from private.import_program_catalog(');
  lines.push('  (select manifest from azm_program_manifest),');
  lines.push('  jsonb_build_object(');
  lines.push('    \'workouts\', (select jsonb_agg(entry order by ordinal) from azm_program_workouts),');
  lines.push('    \'programs\', (select jsonb_agg(entry order by ordinal) from azm_program_programs)),');
  lines.push("  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'),");
  lines.push("  coalesce(current_setting('azm.import_allow_new_release', true), 'off') in ('on', 'true', '1'));");
  lines.push('');
  return { sql: lines.join('\n'), digest, entries };
}

// FW1: validate the listings against the program catalog and the exercise catalog. The level rule
// (RFC-0003 §3.2) is the highest difficulty among the exercises of the main (non-warm-up,
// non-cool-down) blocks; a listing may differ only with a recorded `level_reason`.
function loadListings(programDoc) {
  const doc = JSON.parse(readFileSync(LISTINGS, 'utf8'));
  const exerciseDifficulty = exerciseDifficulties();
  const workouts = new Map(programDoc.workouts.map((workout) => [workout.slug, workout]));
  if (doc.program_catalog !== programDoc.content_version) fail(`${LISTINGS}: program_catalog ${doc.program_catalog} is not the program catalog's ${programDoc.content_version}`);
  if (!Array.isArray(doc.listings) || doc.listings.length === 0) fail(`${LISTINGS}: listings must be a non-empty array`);
  const slugs = new Set();
  const positions = new Set();
  for (const [index, listing] of (doc.listings ?? []).entries()) {
    const at = `listing ${index + 1} (${listing.workout})`;
    const workout = workouts.get(listing.workout);
    if (!workout) fail(`${at}: workout ${listing.workout} is not in the program catalog`);
    if (slugs.has(listing.workout)) fail(`${at}: duplicate workout`);
    slugs.add(listing.workout);
    if (!FOCUS_CODES.includes(listing.focus)) fail(`${at}: unknown focus ${listing.focus}`);
    if (!DIFFICULTIES.includes(listing.difficulty)) fail(`${at}: unknown difficulty ${listing.difficulty}`);
    if (listing.area !== undefined && listing.area !== null && !AREA_CODES.includes(listing.area)) {
      fail(`${at}: area must be absent, null or one of ${AREA_CODES.join(', ')}`);
    }
    if (!isInt(listing.sort_order, 1, 9999)) fail(`${at}: sort_order must be an integer >= 1`);
    if (listing.topics !== undefined && (!Array.isArray(listing.topics) || listing.topics.some((t) => !TOPIC_CODES.includes(t))
        || new Set(listing.topics).size !== listing.topics.length)) {
      fail(`${at}: topics must be absent or unique values of ${TOPIC_CODES.join(', ')}`);
    }
    const position = `${listing.focus}/${listing.difficulty}/${listing.sort_order}`;
    if (positions.has(position)) fail(`${at}: position ${position} appears twice (the unique key forbids it)`);
    positions.add(position);
    if (listing.entitlement !== null && !ENTITLEMENT_KEYS.includes(listing.entitlement)) {
      fail(`${at}: entitlement must be null or one of ${ENTITLEMENT_KEYS.join(', ')}`);
    }
    if (workout) {
      let level = -1;
      for (const block of workout.blocks) {
        if (block.kind === 'warmup' || block.kind === 'cooldown') continue;
        for (const item of block.items) level = Math.max(level, DIFFICULTIES.indexOf(exerciseDifficulty.get(item.exercise)));
      }
      const derived = DIFFICULTIES[level];
      const overridden = typeof listing.level_reason === 'string' && listing.level_reason.trim().length > 0;
      if (listing.difficulty !== derived && !overridden) {
        fail(`${at}: difficulty is ${listing.difficulty} but the level rule derives ${derived}; add a level_reason to override`);
      }
    }
  }
  return doc;
}

function renderListings(doc) {
  const manifest = {
    content_version: doc.content_version,
    frozen_on: doc.frozen_on,
    decision: doc.decision,
    program_catalog: doc.program_catalog,
    change_note: doc.change_note,
  };
  const listings = doc.listings.map((listing) => ({
    workout: listing.workout,
    focus: listing.focus,
    difficulty: listing.difficulty,
    sort_order: listing.sort_order,
    entitlement: listing.entitlement ?? null,
    area: listing.area ?? null,
    ...(listing.topics !== undefined ? { topics: listing.topics } : {}),
  }));
  const digest = createHash('sha256').update(JSON.stringify({ manifest, listings })).digest('hex');
  const premium = listings.filter((listing) => listing.entitlement !== null).length;

  const lines = [];
  lines.push('-- GENERATED FILE. Do not edit by hand.');
  lines.push('-- Source:    backend/content/free-workouts.v1.json (RFC-0003 free-workout listings)');
  lines.push('-- Generator: node backend/scripts/programs.mjs build (merged v2)');
  lines.push('-- Verify:    node backend/scripts/programs.mjs check');
  lines.push(`-- Content:   version ${doc.content_version}, frozen ${doc.frozen_on} (${doc.decision}), ${listings.length} listings, ${premium} premium`);
  lines.push(`-- Digest:    sha256 ${digest}`);
  lines.push('--');
  lines.push('-- This file only stages the payload; every rule and every write lives in');
  lines.push('-- private.import_free_workout_listings() (migrations 20261021180001_free_workouts.sql and');
  lines.push('-- 20261024120004_free_workout_area.sql, which added `area`).');
  lines.push('-- It runs after ./020_programs_workouts.sql because every listing names a published workout.');
  lines.push('-- Set azm.import_dry_run to analyse without writing.');
  lines.push('');
  lines.push('drop table if exists pg_temp.azm_listing_manifest;');
  lines.push('create temporary table azm_listing_manifest (manifest jsonb not null);');
  lines.push(`insert into azm_listing_manifest (manifest) values (${sqlString(JSON.stringify(manifest))}::jsonb);`);
  lines.push('');
  lines.push('drop table if exists pg_temp.azm_listing_entries;');
  lines.push('create temporary table azm_listing_entries (ordinal integer primary key, entry jsonb not null);');
  lines.push('insert into azm_listing_entries (ordinal, entry) values');
  listings.forEach((entry, index) => {
    const tail = index === listings.length - 1 ? ';' : ',';
    lines.push(`  (${index + 1}, ${sqlString(JSON.stringify(entry))}::jsonb)${tail}`);
  });
  lines.push('');
  lines.push('select * from private.import_free_workout_listings(');
  lines.push('  (select manifest from azm_listing_manifest),');
  lines.push("  jsonb_build_object('listings', (select jsonb_agg(entry order by ordinal) from azm_listing_entries)),");
  lines.push("  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'));");
  lines.push('');
  return { sql: lines.join('\n'), digest, listings };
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

// CNT3b: programme listings (M5) and sections (M6). Shape only; the import re-checks everything against the
// database (published releases, listed targets, the level equal to the programme's difficulty).
function loadProgramListings(file, programDoc) {
  const doc = JSON.parse(readFileSync(file, 'utf8'));
  const programs = new Map(programDoc.programs.map((program) => [program.slug, program]));
  const seen = new Set();
  for (const [index, listing] of (doc.listings ?? []).entries()) {
    const at = `programme listing ${index + 1} (${listing.program})`;
    const program = programs.get(listing.program);
    if (!program) fail(`${at}: programme ${listing.program} is not in the catalog`);
    if (!SLUG.test(listing.family_key ?? '') || listing.family_key.length > 80) fail(`${at}: family_key must be a slug of at most 80 characters`);
    if (program && listing.level !== program.difficulty) fail(`${at}: level ${listing.level} is not the programme's difficulty ${program.difficulty}`);
    if (!FOCUS_CODES.includes(listing.focus)) fail(`${at}: unknown focus ${listing.focus}`);
    if (!MAP_STYLES.includes(listing.map_style)) fail(`${at}: map_style must be ${MAP_STYLES.join(' or ')}`);
    if (!isInt(listing.sort_order, 1, 9999)) fail(`${at}: sort_order must be an integer >= 1`);
    // PI1a (RFC-0010 §G.1): personal_level and personal_focus mark a personal-plan template, both or neither; the
    // family/level key ignores marked listings (CNT5d-F04) and each marker pair is unique.
    const marked = listing.personal_level !== undefined && listing.personal_level !== null;
    if (marked !== (listing.personal_focus !== undefined && listing.personal_focus !== null)) fail(`${at}: personal_level and personal_focus are both set or both absent`);
    if (marked && !DIFFICULTIES.includes(listing.personal_level)) fail(`${at}: unknown personal_level ${listing.personal_level}`);
    if (marked && !FOCUS_CODES.includes(listing.personal_focus)) fail(`${at}: unknown personal_focus ${listing.personal_focus}`);
    // CNT7 (PI1a-F02): a template serves the plan pair its own level and focus describe; tooling only, no database check.
    if (marked && listing.personal_level !== listing.level) fail(`${at}: personal_level ${listing.personal_level} differs from level ${listing.level}`);
    if (marked && listing.personal_focus !== listing.focus) fail(`${at}: personal_focus ${listing.personal_focus} differs from focus ${listing.focus}`);
    const unique = [`p:${listing.program}`, `s:${listing.sort_order}`,
      marked ? `m:${listing.personal_level}/${listing.personal_focus}` : `f:${listing.family_key}/${listing.level}`];
    for (const key of unique) {
      if (seen.has(key)) fail(`${at}: duplicate ${key}`);
      seen.add(key);
    }
  }
  return doc;
}

// CNT7 (PI1a-F03): `templates` holds the slugs of the marked programme listings; RFC-0010 §G.1 shows a template only
// as the selected "Customised for you" card, so no section item may name one.
function loadSections(file, templates = new Set()) {
  const doc = JSON.parse(readFileSync(file, 'utf8'));
  const keys = new Map((doc.sections ?? []).map((section) => [section.key, section]));
  for (const [index, section] of (doc.sections ?? []).entries()) {
    const at = `section ${index + 1} (${section.key})`;
    if (!SLUG.test(section.key ?? '')) fail(`${at}: key must be a slug`);
    if (!SECTION_SURFACES.includes(section.surface)) fail(`${at}: unknown surface ${section.surface}`);
    if (!SECTION_LAYOUTS.includes(section.layout)) fail(`${at}: unknown layout ${section.layout}`);
    if (!isInt(section.sort_order, 1, 9999)) fail(`${at}: sort_order must be an integer >= 1`);
    if (section.parent !== undefined && section.parent !== null && keys.get(section.parent)?.layout !== 'tabs') fail(`${at}: a child needs a tabs parent`);
    for (const locale of ['ar', 'en']) checkText(`${at}/${locale}/title`, section.translations?.[locale]?.title, 80, true);
    for (const item of section.items ?? []) {
      if (Object.keys(item).length !== 1 || !['workout', 'program', 'workout_area'].includes(Object.keys(item)[0])) fail(`${at}: an item names exactly one workout, program or workout_area`);
      if (item.workout_area !== undefined && !AREA_CODES.includes(item.workout_area)) fail(`${at}: unknown workout_area ${item.workout_area}`);
      if (item.program !== undefined && templates.has(item.program)) fail(`${at}: ${item.program} is a personal-plan template, which no section may list`);
    }
  }
  return doc;
}

// DR12 (RFC-0011 §E.3). Light days are existing listed stretch, mobility or warm-up workouts within the cap.
const MAP_RULES = 'rfc-0011';
const LIGHT_TOPICS = ['stretch', 'mobility', 'warm_up'];
const LIGHT_CAP_SECONDS = { beginner: 600, intermediate: 900, advanced: 900 };
const ordinalOf = (day) => (day.week - 1) * 7 + day.day;
// Western and Arabic-Indic digits: «٣٠ يوماً» and "30 days" both name 30.
const titleNumbers = (title) => (String(title ?? '').replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660)).match(/\d+/g) ?? []).map(Number);

// A re-release replaces the base or earlier-shard entry with the same slug and id (CNT5d-F02 for workouts, DR12 for
// programmes); published content is immutable, so it must carry a new release_id.
function applyRerelease(list, entry, kind, name) {
  const key = `${kind}_id`;
  const index = list.findIndex((x) => x.slug === entry.slug && x[key] === entry[key]);
  if (index < 0) {
    fail(`[re-release] ${name}: re-release ${entry.slug}: no ${kind} with that slug and ${key}`);
    return list;
  }
  if (list[index].release_id === entry.release_id) fail(`[re-release] ${name}: re-release ${entry.slug} keeps release_id ${entry.release_id}; a new release needs a new release_id`);
  return list.with(index, entry);
}

// RFC-0011 §E.3 rules 1-3 for one programme of a `map_rules` shard. Rule 4 (light days are ordinary days) is the
// database's existing behaviour and has nothing to check here.
function checkMapRules(program, listing, freeListings, workouts, name) {
  const at = `${name}/${program.slug}`;
  const dayList = listing?.map_style === 'day_list';
  const spanRule = dayList ? 1 : 2;
  const rule = (n, message) => fail(`[E.3-${n}] ${at}: ${message}`);
  if (!listing) { rule(1, 'has no programme listing, so its map style is unknown'); return; }
  const declared = (field) => {
    const value = program[field] ?? [];
    if (!Array.isArray(value) || value.some((o) => !isInt(o, 1, 364)) || new Set(value).size !== value.length) {
      rule(spanRule, `${field} must be absent or an array of distinct day ordinals`);
      return new Set();
    }
    return new Set(value);
  };
  const rest = declared('rest_days');
  const light = declared('light_days');
  const byOrdinal = new Map(program.days.map((day) => [ordinalOf(day), day]));
  const last = Math.max(...byOrdinal.keys());
  // Rule 1: a day list's span is its last day, which its title names, so the last day is a workout day.
  const span = dayList ? last : 7 * program.duration_weeks;
  if (dayList) {
    for (const locale of ['ar', 'en']) {
      const numbers = titleNumbers(program.translations?.[locale]?.title);
      if (!numbers.includes(last)) rule(1, `the ${locale} title names ${numbers.join(', ') || 'no number'} but the last day is ${last}; a day list's title names its span`);
    }
  }
  // Rules 1 and 2: every slot of the span holds a day or is a declared (numbered) rest day.
  for (let ordinal = 1; ordinal <= span; ordinal += 1) {
    if (!byOrdinal.has(ordinal) && !rest.has(ordinal)) rule(spanRule, `day ${ordinal} has no workout and is not in rest_days; every slot of the ${span}-day span is a day or a numbered rest day`);
  }
  for (const ordinal of rest) {
    if (byOrdinal.has(ordinal)) rule(spanRule, `rest_days names day ${ordinal}, which is a workout day`);
    else if (ordinal > span) rule(spanRule, `rest_days names day ${ordinal}, outside the ${span}-day span`);
  }
  // Rule 2: a light day runs a listed stretch, mobility or warm-up workout within the level's cap.
  const cap = LIGHT_CAP_SECONDS[program.difficulty];
  for (const ordinal of light) {
    const day = byOrdinal.get(ordinal);
    if (!day) { rule(2, `light_days names day ${ordinal}, which has no workout`); continue; }
    const listingOf = freeListings.get(day.workout);
    if (!(listingOf?.topics ?? []).some((topic) => LIGHT_TOPICS.includes(topic))) {
      rule(2, `light day ${ordinal} runs ${day.workout}, which is not a listed stretch, mobility or warm-up workout`);
      continue;
    }
    const seconds = workouts.get(day.workout)?.estimated_duration_seconds;
    if (!(seconds <= cap)) rule(2, `light day ${ordinal} runs ${day.workout} (${seconds} s), over the ${cap} s light-day cap for ${program.difficulty}`);
  }
  // Rule 3: sessions_per_week is workout days / weeks, rounded; duration_weeks is ceil(span / 7).
  const perWeek = Math.round(program.days.length / program.duration_weeks);
  if (program.sessions_per_week !== perWeek) rule(3, `sessions_per_week is ${program.sessions_per_week} but ${program.days.length} workout days over ${program.duration_weeks} weeks round to ${perWeek}`);
  const weeks = Math.ceil(span / 7);
  if (program.duration_weeks !== weeks) rule(3, `duration_weeks is ${program.duration_weeks} but a ${span}-day span needs ${weeks}`);
}

// Merge the base and the shards (staged ones only with `includeStaged`) and validate everything; `patch` lets the
// fixtures change shard docs in memory. Problems go to `problems`; nothing is written.
function assemble({ shardDir, listingsFile, sectionsFile, includeStaged, patch }) {
  const base = JSON.parse(readFileSync(CONTENT, 'utf8'));
  const all = existsSync(shardDir) ? loadShards(shardDir, fail) : { files: [], docs: [] };
  if (patch) patch(all.docs);
  const staged = all.docs.filter(({ doc }) => doc.staged === true).map(({ name }) => name);
  const docs = all.docs.filter(({ doc }) => includeStaged || doc.staged !== true);
  const files = docs.map(({ name }) => name);
  const versions = new Set(docs.map(({ doc }) => doc.content_version));
  if (versions.size > 1) fail(`programme shards disagree on content_version: ${[...versions].join(', ')}`);
  let workouts = [...base.workouts, ...docs.flatMap(({ doc }) => doc.workouts ?? [])];
  let programs = [...base.programs, ...docs.flatMap(({ doc }) => doc.programs ?? [])];
  const counts = { workouts: 0, programs: 0 };
  const ruled = [];
  for (const { name, doc } of docs) {
    for (const entry of doc.rereleases ?? []) { workouts = applyRerelease(workouts, entry, 'workout', name); counts.workouts += 1; }
    for (const entry of doc.program_rereleases ?? []) { programs = applyRerelease(programs, entry, 'program', name); counts.programs += 1; }
    if (doc.map_rules !== undefined && doc.map_rules !== MAP_RULES) fail(`${name}: map_rules must be absent or ${MAP_RULES}`);
    if (doc.map_rules === MAP_RULES) {
      for (const program of [...(doc.programs ?? []), ...(doc.program_rereleases ?? [])]) ruled.push({ name, slug: program.slug, staged: doc.staged === true });
    }
  }
  const merged = {
    ...base,
    content_version: [...versions][0] ?? base.content_version,
    change_note: files.length > 0 ? `RFC-0009 programme shards merged (${files.join(', ')})` : base.change_note,
    exercise_catalog: 'backend/content/exercises/*.v2.json',
    workouts,
    programs,
  };
  const mapStyles = new Map(existsSync(listingsFile) ? (JSON.parse(readFileSync(listingsFile, 'utf8')).listings ?? []).map((l) => [l.program, l.map_style]) : []);
  loadContent(merged, mapStyles);
  const listingDoc = loadListings(merged);
  const programListings = existsSync(listingsFile) ? loadProgramListings(listingsFile, merged) : null;
  const templates = new Set((programListings?.listings ?? []).filter((l) => l.personal_level != null).map((l) => l.program));
  const sections = existsSync(sectionsFile) ? loadSections(sectionsFile, templates) : null;
  if (ruled.length > 0) {
    const listingBySlug = new Map((programListings?.listings ?? []).map((l) => [l.program, l]));
    const freeListings = new Map(listingDoc.listings.map((l) => [l.workout, l]));
    const workoutBySlug = new Map(merged.workouts.map((w) => [w.slug, w]));
    for (const { name, slug } of ruled) {
      const program = merged.programs.find((p) => p.slug === slug);
      if (program && Array.isArray(program.days) && program.days.length > 0) checkMapRules(program, listingBySlug.get(slug), freeListings, workoutBySlug, name);
    }
  }
  return { merged, listingDoc, programListings, sections, files, staged, counts, ruled };
}

function renderV2(flags) {
  const option = (name, fallback) => {
    const at = flags.indexOf(name);
    return at >= 0 && flags[at + 1] ? resolve(flags[at + 1]) : fallback;
  };
  const shardDir = option('--shards', PROGRAM_SHARDS);
  const outDir = option('--out', dirname(OUTPUT));
  const listingsFile = option('--program-listings', PROGRAM_LISTINGS);
  const sectionsFile = option('--content-sections', CONTENT_SECTIONS);
  const { merged, listingDoc, programListings, sections, files, staged, counts } = assemble({ shardDir, listingsFile, sectionsFile, includeStaged: false });
  if (problems.length > 0) {
    for (const problem of problems) console.error(`invalid: ${problem}`);
    console.error(`RESULT: FAIL (${problems.length} problems; nothing written)`);
    process.exit(1);
  }
  const shards = { files };
  const source = `backend/content/program-catalog.v1.json + programs/{${shards.files.join(',')}} (merged)`;
  const out = { '020_programs_workouts.sql': render(merged, source).sql, '030_free_workout_listings.sql': renderListings(listingDoc).sql };
  const call = (fn) => (m, p, key) => [`select * from private.${fn}(`, `  ${m},`, `  jsonb_build_object('${key}', ${p}),`,
    "  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'));"];
  if (programListings) {
    const manifest = { content_version: programListings.content_version, change_note: programListings.change_note ?? null };
    const entries = programListings.listings.map((l) => ({ program: l.program, family_key: l.family_key, level: l.level, focus: l.focus, map_style: l.map_style, sort_order: l.sort_order,
      ...(l.personal_level != null ? { personal_level: l.personal_level, personal_focus: l.personal_focus } : {}) }));
    out['050_program_listings.sql'] = renderStaged({
      header: ['GENERATED FILE. Do not edit by hand.', 'Source:    backend/content/program-listings.v1.json (RFC-0009 M5)',
        'Generator: node backend/scripts/programs.mjs build-v2',
        `Content:   version ${programListings.content_version}, ${entries.length} listings, ${new Set(entries.map((e) => e.family_key)).size} families, `
          + `${entries.filter((e) => e.personal_level).length} personal-plan templates`,
        `Digest:    sha256 ${digestOf({ manifest, entries })}`, '',
        'Stages the payload for private.import_program_listings() (migrations 20261029200004, 20261029230001); runs after 020.'],
      table: 'azm_program_listing', manifest, entries, call: (m, p) => call('import_program_listings')(m, p, 'listings'),
    });
  }
  if (sections) {
    const manifest = { content_version: sections.content_version, change_note: sections.change_note ?? null };
    const entries = sections.sections.map((x) => ({ key: x.key, surface: x.surface, layout: x.layout, sort_order: x.sort_order,
      parent: x.parent ?? null, translations: { ar: { title: x.translations.ar.title, subtitle: x.translations.ar.subtitle ?? null },
        en: { title: x.translations.en.title, subtitle: x.translations.en.subtitle ?? null } }, items: x.items ?? [] }));
    out['060_content_sections.sql'] = renderStaged({
      header: ['GENERATED FILE. Do not edit by hand.', 'Source:    backend/content/content-sections.v1.json (RFC-0009 M6)',
        'Generator: node backend/scripts/programs.mjs build-v2',
        `Content:   version ${sections.content_version}, ${entries.length} sections`,
        `Digest:    sha256 ${digestOf({ manifest, entries })}`, '',
        'Stages the payload for private.import_content_sections() (migration 20261029200005); runs after 030 and 050.'],
      table: 'azm_section', manifest, entries, call: (m, p) => call('import_content_sections')(m, p, 'sections'),
    });
  }
  const summary = `v2 ${merged.content_version}: ${merged.workouts.length} workouts (${counts.workouts} re-released), `
    + `${merged.programs.length} programmes (${counts.programs} re-released) from ${shards.files.length} shards; ${listingDoc.listings.length} listings; `
    + `${programListings ? programListings.listings.length : 'no'} programme listings; ${sections ? sections.sections.length : 'no'} sections`
    + `${staged.length > 0 ? `; staged, not rendered: ${staged.join(', ')}` : ''}`;
  return { out, outDir, summary, staged, shardDir, listingsFile, sectionsFile };
}

// `check` also validates the merged content with the staged shards included, writing and comparing nothing.
function validateStaged({ shardDir, listingsFile, sectionsFile }) {
  warnings.length = 0;
  const { counts, ruled, files } = assemble({ shardDir, listingsFile, sectionsFile, includeStaged: true });
  for (const warning of warnings) console.warn(`warning: ${warning}`);
  if (problems.length > 0) {
    for (const problem of problems) console.error(`invalid: ${problem}`);
    console.error(`RESULT: FAIL (${problems.length} problems with the staged shards included)`);
    process.exit(1);
  }
  return `with staged: ${files.length} shards, ${counts.workouts} workouts and ${counts.programs} programmes re-released, `
    + `${ruled.length} programmes under RFC-0011 §E.3, ${warnings.length} warnings`;
}

// Each fixture patches the shard docs in memory (staged shards included) and must produce at least one problem tagged
// with its rule and containing its `expect`, and no problem without that tag; the unpatched content must pass.
const PROGRAM_FIXTURES = join(here, 'fixtures', 'programs');
function runFixtures() {
  const options = { shardDir: PROGRAM_SHARDS, listingsFile: PROGRAM_LISTINGS, sectionsFile: CONTENT_SECTIONS, includeStaged: true };
  const run = (patches) => {
    problems.length = 0;
    warnings.length = 0;
    assemble({
      ...options,
      patch: (docs) => {
        for (const p of patches) {
          let node = docs.find(({ name }) => name === p.file)?.doc;
          if (!node) { fail(`fixture names ${p.file}, which is not a shard`); continue; }
          for (const key of p.path.slice(0, -1)) node = node[key];
          if (p.delete) delete node[p.path.at(-1)]; else node[p.path.at(-1)] = structuredClone(p.value);
        }
      },
    });
    return [...problems];
  };
  let failed = 0;
  const baseProblems = run([]);
  if (baseProblems.length > 0) {
    failed += 1;
    console.error(`FIXTURE base: expected PASS, got ${baseProblems.length} problems`);
    for (const problem of baseProblems) console.error(`  ${problem}`);
  } else {
    console.log('fixture base: PASS as expected');
  }
  const cases = existsSync(PROGRAM_FIXTURES) ? readdirSync(PROGRAM_FIXTURES).filter((n) => n.endsWith('.json')).sort() : [];
  for (const name of cases) {
    const spec = JSON.parse(readFileSync(join(PROGRAM_FIXTURES, name), 'utf8'));
    const tag = `[${spec.rule}]`;
    const found = run(spec.patch);
    // `also`: tags the same mistake trips by design (an E.3-3 count error is also an import schedule error).
    const allowed = [tag, ...(spec.also ?? []).map((t) => `[${t}]`)];
    const own = found.filter((p) => p.includes(tag) && p.includes(spec.expect));
    const foreign = found.filter((p) => !allowed.some((t) => p.includes(t)));
    if (own.length === 0 || foreign.length > 0) {
      failed += 1;
      console.error(`FIXTURE ${name}: expected a ${tag} problem containing "${spec.expect}" and nothing else`);
      for (const problem of found) console.error(`  ${problem}`);
    } else {
      console.log(`fixture ${name}: FAIL as expected ${tag}: ${own[0]}`);
    }
  }
  problems.length = 0;
  return { failed, total: cases.length + 1 };
}

const [command, ...flags] = process.argv.slice(2);
const SEED_DIR = dirname(OUTPUT);
if (command === 'build' || command === 'build-v2') {
  const { out, outDir, summary } = renderV2(flags);
  mkdirSync(outDir, { recursive: true });
  for (const [name, sql] of Object.entries(out)) {
    writeFileSync(join(outDir, name), sql, 'utf8');
    console.log(`wrote ${join(outDir, name)}`);
  }
  console.log(`RESULT: PASS (${summary})`);
} else if (command === 'check' && flags.includes('--fixtures')) {
  const { failed, total } = runFixtures();
  if (failed > 0) {
    console.error(`RESULT: FAIL (fixtures: ${failed} of ${total} did not behave as expected)`);
    process.exit(1);
  }
  console.log(`RESULT: PASS (fixtures: ${total} behaved as expected)`);
} else if (command === 'check') {
  const { out, summary, staged, ...dirs } = renderV2([]);
  const stagedSummary = staged.length > 0 ? `; ${validateStaged(dirs)}` : '';
  const drifted = Object.entries(out).filter(([name, sql]) => {
    const path = join(SEED_DIR, name);
    return !existsSync(path) || readFileSync(path, 'utf8') !== sql;
  });
  if (drifted.length > 0) {
    for (const [name] of drifted) console.error(`invalid: ${join(SEED_DIR, name)} does not match the merged v2 content; run "programs.mjs build"`);
    console.error('RESULT: FAIL (generated SQL has drifted)');
    process.exit(1);
  }
  const digests = Object.entries(out).map(([name, sql]) => `${name.slice(0, 3)} ${createHash('sha256').update(sql).digest('hex').slice(0, 8)}`);
  console.log(`RESULT: PASS (${summary}; generated SQL matches: ${digests.join(', ')}${stagedSummary})`);
} else if (command === 'import') {
  const file = flags.includes('--listings') ? LISTINGS_OUTPUT
    : flags.includes('--program-listings') ? join(SEED_DIR, '050_program_listings.sql')
      : flags.includes('--sections') ? join(SEED_DIR, '060_content_sections.sql') : OUTPUT;
  await runImport({ apply: flags.includes('--apply'), file });
} else {
  console.error('usage: programs.mjs check [--fixtures] | build | build-v2 [--shards <dir>] [--out <dir>] [--program-listings <file>] [--content-sections <file>] '
    + '| import [--dry-run|--apply] [--listings|--program-listings|--sections]');
  process.exit(2);
}
