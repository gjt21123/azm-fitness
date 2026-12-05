// AZM content format v2 renderers (CNT3b, RFC-0009 §D.1–§D.4). Shared by catalog.mjs and programs.mjs; no
// dependency. The full v2 validation (RFC-0009 §D.2 rules 1–7) is `catalog.mjs check` (CNT4a); this module checks
// only what rendering needs (identities, the media-key rule, references inside the payload) and renders the seed
// SQL that stages a payload and calls the reviewed import function. Every rule is enforced again by the database.

import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

export const sqlString = (value) => `'${String(value).replaceAll("'", "''")}'`;
const MEDIA_KEY = /^ex-([0-9]{4})$/;
const ID_PREFIX = { exercise_id: '60', release_id: '61', media_asset_id: '62' };
const KIND_ORDER = ['regression', 'progression', 'similar', 'no_equipment_swap', 'joint_friendly_swap'];

// One staged payload: a manifest table, an ordinal payload table and the import call. `call` receives the
// SQL expression of the aggregated payload array.
export function renderStaged({ header, table, manifest, entries, call }) {
  const lines = [...header.map((line) => (line === '' ? '--' : `-- ${line}`)), ''];
  lines.push(`drop table if exists pg_temp.${table}_manifest;`);
  lines.push(`create temporary table ${table}_manifest (manifest jsonb not null);`);
  lines.push(`insert into ${table}_manifest (manifest) values (${sqlString(JSON.stringify(manifest))}::jsonb);`);
  lines.push('');
  lines.push(`drop table if exists pg_temp.${table}_payload;`);
  lines.push(`create temporary table ${table}_payload (ordinal integer primary key, entry jsonb not null);`);
  lines.push(`insert into ${table}_payload (ordinal, entry) values`);
  entries.forEach((entry, index) => {
    lines.push(`  (${index + 1}, ${sqlString(JSON.stringify(entry))}::jsonb)${index === entries.length - 1 ? ';' : ','}`);
  });
  lines.push('');
  lines.push(...call(`(select manifest from ${table}_manifest)`, `(select jsonb_agg(entry order by ordinal) from ${table}_payload)`));
  lines.push('');
  return lines.join('\n');
}

export const digestOf = (value) => createHash('sha256').update(JSON.stringify(value)).digest('hex');

// Shards: every *.v2.json in `dir`, in file-name order. Returns the docs and the entries in media-key order.
export function loadShards(dir, fail) {
  if (!existsSync(dir)) return { files: [], docs: [], entries: [] };
  const files = readdirSync(dir).filter((name) => name.endsWith('.v2.json')).sort();
  const docs = files.map((name) => ({ name, doc: JSON.parse(readFileSync(join(dir, name), 'utf8')) }));
  const entries = [];
  for (const { name, doc } of docs) {
    if (doc.format !== 2) fail(`${name}: format must be 2`);
    if (!Array.isArray(doc.entries)) { fail(`${name}: entries must be an array`); continue; }
    for (const entry of doc.entries) entries.push({ ...entry, _shard: name });
  }
  entries.sort((a, b) => String(a.media_key).localeCompare(String(b.media_key)));
  return { files, docs, entries };
}

// What rendering needs: unique identities, the media-key rule (RFC-0009 §D.1: the key is the 4-digit id suffix of
// every id, which the database's media-key trigger relies on), one content version, and relation targets that
// exist in the payload or in the published v1 catalog.
export function checkRenderable(shards, v1Slugs, fail) {
  const seen = new Map();
  const versions = new Set(shards.docs.map(({ doc }) => doc.content_version));
  if (versions.size > 1) fail(`shards disagree on content_version: ${[...versions].join(', ')}`);
  const slugs = new Set(shards.entries.map((e) => e.slug));
  for (const entry of shards.entries) {
    const at = `${entry._shard} ${entry.slug}`;
    for (const key of ['slug', 'media_key', 'exercise_id', 'release_id', 'media_asset_id']) {
      const value = entry[key];
      if (seen.has(`${key}:${value}`)) fail(`${at}: duplicate ${key} ${value} (also ${seen.get(`${key}:${value}`)})`);
      seen.set(`${key}:${value}`, at);
    }
    const match = MEDIA_KEY.exec(entry.media_key ?? '');
    if (!match) {
      fail(`${at}: media_key must be ex-NNNN`);
    } else {
      for (const [key, prefix] of Object.entries(ID_PREFIX)) {
        if (entry[key] !== `${prefix}000000-0000-4000-8000-00000000${match[1]}`) fail(`${at}: ${key} is not ${prefix}…${match[1]} (the media-key rule)`);
      }
    }
    for (const kind of Object.keys(entry.relations ?? {})) {
      if (!KIND_ORDER.includes(kind)) fail(`${at}: unknown relation kind ${kind}`);
      for (const target of entry.relations[kind]) {
        if (!slugs.has(target) && !v1Slugs.has(target)) fail(`${at}: relation ${kind} -> ${target} is in no shard; list it in pending_relations`);
      }
    }
  }
  return [...versions][0] ?? null;
}

// The exercise import payload entry (private.import_exercise_catalog(), CNT3a contract; CNT8/D-058 adds `hold`). Media follow RFC-0009 §F:
// one development placeholder per release keyed `placeholder_<area>_<library_kind>`, and the proprietary variant on
// the §F object path with no release number.
export function exerciseEntryV2(entry, media) {
  const sortedBy = (key) => (a, b) => a[key].localeCompare(b[key]);
  const relations = {};
  for (const kind of KIND_ORDER) {
    const targets = entry.relations?.[kind] ?? [];
    if (targets.length > 0) relations[kind] = targets;
  }
  const digits = MEDIA_KEY.exec(entry.media_key)[1];
  return {
    slug: entry.slug,
    exercise_id: entry.exercise_id,
    release_id: entry.release_id,
    difficulty: entry.difficulty,
    impact: entry.impact,
    noise: entry.noise,
    space: entry.space,
    per_side: entry.per_side,
    hold: entry.hold,
    pregnancy_safe: entry.pregnancy_safe ?? null,
    joint_loads: [...(entry.joint_loads ?? [])].sort(),
    relations,
    review: {
      coach_reviewed_by: entry.review?.coach_reviewed_by ?? null,
      physio_reviewed_by: entry.review?.physio_reviewed_by ?? null,
    },
    translations: Object.fromEntries(['ar', 'en'].map((locale) => {
      const t = entry.translations[locale];
      return [locale, {
        name: t.name,
        summary: t.summary ?? null,
        instruction_steps: t.instruction_steps,
        coaching_cues: t.coaching_cues ?? [],
        breathing_cue: t.breathing_cue ?? null,
        common_mistakes: t.common_mistakes ?? [],
        search_aliases: t.search_aliases ?? [],
      }];
    })),
    muscles: entry.muscles.map((m) => ({ code: m.code, role: m.role })).sort((a, b) => a.code.localeCompare(b.code) || a.role.localeCompare(b.role)),
    equipment: entry.equipment.map((e) => ({ code: e.code, requirement: e.requirement })).sort(sortedBy('code')),
    media: {
      placeholder: [{
        media_role: 'primary_image',
        storage_provider: 'bundled_placeholder',
        media_kind: media.placeholder.media_kind,
        mime_type: media.placeholder.mime_type,
        license_kind: media.placeholder.license_kind,
        placeholder_key: `placeholder_${entry.area}_${entry.library_kind}`,
        bucket_id: null,
        object_path: null,
        rights_reference: null,
        media_asset_id: entry.media_asset_id,
      }],
      proprietary: [{
        media_role: 'primary_image',
        storage_provider: 'supabase_storage',
        media_kind: media.proprietary.media_kind,
        mime_type: media.proprietary.mime_type,
        license_kind: media.proprietary.license_kind,
        placeholder_key: null,
        bucket_id: media.bucket_id,
        object_path: `exercises/${entry.media_key}/neutral/primary_image-v01.${media.proprietary.extension}`,
        rights_reference: `${media.rights_reference_prefix}${digits}`,
        media_asset_id: entry.media_asset_id.replace(/^62/, '63'),
      }],
    },
  };
}

// The library import payload entry (private.import_custom_library(), M3 contract), written from the same shard
// entry so the library cannot drift from the catalog (RFC-0009 §B.5).
export function libraryEntryV2(entry) {
  const mode = entry.defaults?.mode;
  return {
    exercise: entry.slug,
    library_kind: entry.library_kind,
    library_area: entry.area,
    default_target_kind: mode === 'seconds' ? 'duration' : 'reps',
    default_reps: entry.defaults?.reps ?? null,
    default_duration_seconds: entry.defaults?.seconds ?? null,
    recommended_rank: entry.recommended_rank ?? null,
  };
}

// The pgTAP expectations T-090 and T-238 read (RFC-0009 §C.3: "derived from the payload").
export function renderCounts({ source, exercises, library, holds }) {
  return [
    '-- GENERATED FILE. Do not edit by hand.',
    `-- Source:    ${source}`,
    '-- Generator: node backend/scripts/catalog.mjs build (the v2 shards; CNT6 retired the v1 render)',
    '-- Verify:    node backend/scripts/catalog.mjs check',
    '--',
    '-- The payload counts of the generated seeds 010 and 040, so T-090 and T-238 assert what the seed publishes',
    '-- instead of a typed number (CNT3b, RFC-0009 §C.3), and the static holds of seed 010, which T-344 asserts (CNT8,',
    '-- D-058). Loaded by the pgTAP harness after 000_setup.sql.',
    '',
    `create or replace function tests.expected_published_exercises() returns bigint language sql immutable as $$ select ${exercises}::bigint $$;`,
    `create or replace function tests.expected_library_entries() returns bigint language sql immutable as $$ select ${library}::bigint $$;`,
    `create or replace function tests.expected_hold_exercises() returns bigint language sql immutable as $$ select ${holds}::bigint $$;`,
    '',
  ].join('\n');
}

// Per-side flags for duration estimates (programs.mjs). The v2 shards are the source once they exist; until then
// the reviewed 1.1.0 mapping in the CNT3a migration (private.exercise_v1_tags(), the one the database backfilled)
// is read, so programs.mjs keeps no list of its own.
export function perSideBySlug(backend) {
  const result = new Map();
  const migration = readFileSync(join(backend, 'supabase', 'migrations', '20261029180002_rfc0001_exercise_tags_relations.sql'), 'utf8');
  const row = /\('([a-z0-9-]+)',\s*'(?:none|low|high)',\s*'[a-z]+',\s*'[a-z_]+',\s*(true|false),/g;
  for (const match of migration.matchAll(row)) result.set(match[1], match[2] === 'true');
  const shards = loadShards(join(backend, 'content', 'exercises'), () => {});
  for (const entry of shards.entries) result.set(entry.slug, entry.per_side === true);
  return result;
}
