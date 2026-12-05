-- Covers: T-090 to T-099 (S11 content freeze, import path and proprietary media metadata).
-- Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Runs as postgres unless a test switches role.

-- Payload helpers -----------------------------------------------------------------------------
create or replace function tests.content_manifest() returns jsonb language sql immutable as $$
  select jsonb_build_object(
    'content_version', 'test',
    'change_note', 'pgTAP content import',
    'source_kind', 'authored',
    'source_reference', 'tests',
    'reviewed_by', 'tests-editor',
    'approved_by', 'tests-owner',
    'published_by', 'tests-import')
$$;

-- One canonical payload entry. The shape matches what backend/scripts/catalog.mjs renders.
create or replace function tests.content_entry(
  p_slug text,
  p_difficulty text default 'beginner',
  p_muscles jsonb default '[{"code": "core", "role": "primary"}]'::jsonb,
  p_alternatives jsonb default '[]'::jsonb,
  p_name_suffix text default '')
returns jsonb language sql as $$
  select jsonb_build_object(
    'slug', p_slug,
    'exercise_id', tests.fixture_exercise_id(),
    'release_id', gen_random_uuid(),
    'difficulty', p_difficulty,
    -- CNT3a: RFC-0001 §A tags and a coach review (content_version 'test' is not 1.x, so nothing is backfilled).
    'impact', 'none', 'noise', 'quiet', 'space', 'mat', 'per_side', false, 'pregnancy_safe', null,
    'joint_loads', '[]'::jsonb,
    'review', jsonb_build_object('coach_reviewed_by', 'tests-coach', 'physio_reviewed_by', null),
    'translations', jsonb_build_object(
      'ar', jsonb_build_object('name', p_slug || ' ar' || p_name_suffix, 'summary', null,
                               'instruction_steps', jsonb_build_array('خطوة'), 'coaching_cues', jsonb_build_array()),
      'en', jsonb_build_object('name', p_slug || ' en' || p_name_suffix, 'summary', null,
                               'instruction_steps', jsonb_build_array('step'), 'coaching_cues', jsonb_build_array())),
    'muscles', p_muscles,
    'equipment', '[]'::jsonb,
    'alternatives', p_alternatives,
    'media', jsonb_build_object(
      'placeholder', jsonb_build_array(jsonb_build_object(
        'media_role', 'primary_image', 'storage_provider', 'bundled_placeholder',
        'media_kind', 'image', 'mime_type', 'image/png', 'license_kind', 'development_placeholder',
        'placeholder_key', 'placeholder_' || replace(p_slug, '-', '_'),
        'bucket_id', null, 'object_path', null, 'rights_reference', null,
        'media_asset_id', gen_random_uuid())),
      'proprietary', jsonb_build_array(jsonb_build_object(
        'media_role', 'primary_image', 'storage_provider', 'supabase_storage',
        'media_kind', 'image', 'mime_type', 'image/jpeg', 'license_kind', 'azm_proprietary',
        'placeholder_key', null, 'bucket_id', 'exercise-media',
        'object_path', 'exercises/' || p_slug || '/1/primary_image.jpg',
        'rights_reference', 'AZM-MEDIA-RIGHTS-TEST',
        'media_asset_id', gen_random_uuid()))))
$$;

-- T-090: the frozen D-010 launch catalog is what the development project actually holds ---------
create or replace function tests.test_t090_frozen_catalog_invariants() returns setof text language plpgsql as $$
begin
  -- CNT3b (RFC-0009 §C.3): the count is the payload's, read from 001_content_counts.sql, which catalog.mjs renders
  -- from the same source as seed/010_exercise_catalog.sql (`catalog.mjs check` fails if they drift).
  return next is((select count(*) from public.exercise_releases where status = 'published'), tests.expected_published_exercises(),
    format('T-090 the seeded catalog publishes exactly the payload''s %s exercise releases', tests.expected_published_exercises()));
  return next is((select count(distinct exercise_id) from public.exercise_releases where status = 'published'), tests.expected_published_exercises(),
    'T-090 one published release per exercise identity');
  -- CNT6: the v2 import re-released the 1.1.0 entries (RFC-0009 §D.4 step 1), so a retired release is allowed when a
  -- later release of the same identity is published (ADR-0003).
  return next is((select count(*) from public.exercise_releases r where r.status <> 'published'
    and not (r.status = 'retired' and exists (select 1 from public.exercise_releases n where n.exercise_id = r.exercise_id
                                               and n.release_number > r.release_number and n.status = 'published'))), 0::bigint,
    'T-090 the import leaves no draft release, and every retired release is superseded by a published one');
  return next is((select count(*) from public.exercise_releases r where r.status = 'published'
    and (select count(*) from public.exercise_translations t
         where t.exercise_release_id = r.id and t.approved_at is not null and t.approved_by is not null
           and t.locale in ('ar', 'en')) <> 2), 0::bigint,
    'T-090 every published release carries both approved locales');
  return next is((select count(*) from public.exercise_releases r where r.status = 'published'
    and not exists (select 1 from public.exercise_muscles m where m.exercise_release_id = r.id and m.role = 'primary')), 0::bigint,
    'T-090 every published release has a primary muscle');
  return next is((select count(*) from public.exercise_releases r where r.status = 'published'
    and (select count(*) from public.exercise_media em where em.exercise_release_id = r.id and em.media_role = 'primary_image') <> 1), 0::bigint,
    'T-090 every published release has exactly one primary image');
  return next is((select count(*) from public.exercise_translations t
    where t.source_kind <> 'authored' or t.source_reference is null), 0::bigint,
    'T-090 every translation records its authored provenance');
  -- The four identities the S06 seed shipped keep their ids, so fixtures and workouts still resolve.
  return next is((select count(*) from public.exercises where id in (
      tests.exercise_squat(), '60000000-0000-4000-8000-000000000002',
      tests.exercise_glute_bridge(), tests.exercise_plank())), 4::bigint,
    'T-090 the four S06 exercise identities survive the freeze');
  return next is((select status::text from public.exercise_releases where id = tests.release_squat()), 'published',
    'T-090 the squat release id the fixtures name is still the published one');
  -- Every alternative points at an exercise that a user can actually reach.
  return next is((select count(*) from public.exercise_alternatives a
    where not exists (select 1 from public.exercise_releases r
                      where r.exercise_id = a.alternative_exercise_id and r.status = 'published')), 0::bigint,
    'T-090 every alternative resolves to a published exercise');
  return next cmp_ok((select count(distinct difficulty) from public.exercise_releases where status = 'published'), '>=', 3::bigint,
    'T-090 the catalog spans every difficulty the filter offers');
end $$;

-- T-091: the development placeholder boundary holds for the whole frozen catalog ----------------
create or replace function tests.test_t091_placeholder_boundary() returns setof text language plpgsql as $$
declare
  v_rel uuid;
begin
  return next is(private.environment(), 'development', 'T-091 the project is marked development');
  return next is((select count(*) from public.media_assets where storage_provider <> 'bundled_placeholder'), 0::bigint,
    'T-091 development holds no Storage-backed asset: no proprietary file is uploaded');
  return next is((select count(*) from public.media_assets
    where license_kind <> 'development_placeholder' or placeholder_key is null or object_path is not null), 0::bigint,
    'T-091 every development asset is a bundled placeholder under the development licence');
  return next is((select count(*) from public.media_assets ma
    where ma.placeholder_key !~ '^placeholder_[a-z0-9_]+$'), 0::bigint,
    'T-091 placeholder keys follow the frozen naming rule');
  -- The environment guard still refuses to publish placeholder media outside development.
  v_rel := tests.make_exercise_release('t091-placeholder');
  update private.runtime_config set value = 'production' where key = 'environment';
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_rel),
    'P0001', 'PLACEHOLDER_MEDIA_FORBIDDEN', 'T-091 private.environment() still blocks placeholder publishing outside development');
  update private.runtime_config set value = 'development' where key = 'environment';
  return next lives_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_rel),
    'T-091 the same release publishes once the environment is development again');
end $$;

-- T-092: the import publishes only through the guarded state machine ----------------------------
create or replace function tests.test_t092_import_uses_the_state_machine() returns setof text language plpgsql as $$
declare
  v_report jsonb;
  v_rel uuid;
begin
  select jsonb_agg(jsonb_build_object('item', item, 'action', action))
  into v_report
  from private.import_exercise_catalog(tests.content_manifest(),
    jsonb_build_array(tests.content_entry('t092-alpha'), tests.content_entry('t092-beta', 'advanced')), false, false);

  return next is((select count(*) from jsonb_array_elements(v_report) e where e ->> 'action' = 'created'), 2::bigint,
    'T-092 both entries are reported created');
  select r.id into v_rel from public.exercise_releases r join public.exercises x on x.id = r.exercise_id where x.slug = 't092-alpha';
  return next is((select status::text from public.exercise_releases where id = v_rel), 'published', 'T-092 the release is published');
  return next ok((select published_at is not null and retired_at is null from public.exercise_releases where id = v_rel),
    'T-092 published_at is stamped by the trigger and retired_at stays null');
  return next is((select published_by from public.exercise_releases where id = v_rel), 'tests-import',
    'T-092 published_by carries the import manifest actor, not the database user');
  return next is((select release_number from public.exercise_releases where id = v_rel), 1, 'T-092 the first release is number 1');
  return next results_eq(
    format($q$select coalesce(from_status::text, 'none') || '>' || to_status::text from private.release_events where release_id = %L order by id$q$, v_rel),
    array['none>draft', 'draft>published'],
    'T-092 the release event log shows draft then published, so nothing was inserted already published');
  return next is((select count(*) from public.exercise_translations where exercise_release_id = v_rel), 2::bigint, 'T-092 both locales are written');
  return next is((select count(*) from public.exercise_media where exercise_release_id = v_rel), 1::bigint, 'T-092 the primary image is attached');
  return next is((select count(*) from public.exercise_muscles where exercise_release_id = v_rel and role = 'primary'), 1::bigint, 'T-092 the primary muscle is attached');
end $$;

-- T-093: the import is idempotent and its dry run writes nothing --------------------------------
create or replace function tests.test_t093_import_is_idempotent() returns setof text language plpgsql as $$
declare
  v_payload jsonb := jsonb_build_array(tests.content_entry('t093-alpha'), tests.content_entry('t093-beta'));
  v_before bigint;
  v_summary text;
begin
  select count(*) into v_before from public.exercise_releases;

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(), v_payload, true, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=2 updated=0 skipped=0 blocked=0 variant=placeholder', 'T-093 the dry run plans two creations');
  return next is((select count(*) from public.exercise_releases), v_before, 'T-093 the dry run wrote no release');
  return next is((select count(*) from public.exercises where slug like 't093-%'), 0::bigint, 'T-093 the dry run wrote no exercise');
  return next is((select count(*) from public.media_assets where placeholder_key like 'placeholder_t093%'), 0::bigint, 'T-093 the dry run wrote no media asset');

  perform private.import_exercise_catalog(tests.content_manifest(), v_payload, false, false);
  return next is((select count(*) from public.exercise_releases), v_before + 2, 'T-093 the real run created two releases');

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(), v_payload, false, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=0 updated=0 skipped=2 blocked=0 variant=placeholder', 'T-093 replaying the same payload skips both entries');
  return next is((select count(*) from public.exercise_releases), v_before + 2, 'T-093 the replay created nothing');
  return next is((select count(*) from public.exercise_translations t
    join public.exercise_releases r on r.id = t.exercise_release_id
    join public.exercises x on x.id = r.exercise_id where x.slug like 't093-%'), 4::bigint,
    'T-093 the replay duplicated no translation');
end $$;

-- T-094: a changed entry is refused, and supersedes only when the caller asks ---------------------
create or replace function tests.test_t094_changed_entry_needs_a_new_release() returns setof text language plpgsql as $$
declare
  v_first jsonb := jsonb_build_array(tests.content_entry('t094-alpha'));
  v_changed jsonb := jsonb_build_array(tests.content_entry('t094-alpha', 'advanced'));
  v_old uuid;
  v_summary text;
begin
  perform private.import_exercise_catalog(tests.content_manifest(), v_first, false, false);
  select r.id into v_old from public.exercise_releases r join public.exercises x on x.id = r.exercise_id where x.slug = 't094-alpha';

  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t094-alpha', 'advanced')), false, false)$q$,
    'CONTENT_IMPORT_BLOCKED%', 'T-094 a changed entry is blocked by default');
  return next is((select difficulty::text from public.exercise_releases where id = v_old), 'beginner',
    'T-094 the published release is untouched after the block');

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(), v_changed, false, true)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=0 updated=1 skipped=0 blocked=0 variant=placeholder', 'T-094 allow_new_release reports one update');
  return next is((select status::text from public.exercise_releases where id = v_old), 'retired', 'T-094 the previous release is retired, never rewritten');
  return next is((select difficulty::text from public.exercise_releases where id = v_old), 'beginner', 'T-094 the retired release keeps its original content');
  return next is((select count(*) from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where x.slug = 't094-alpha' and r.status = 'published'), 1::bigint, 'T-094 exactly one published release remains');
  return next is((select r.release_number from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where x.slug = 't094-alpha' and r.status = 'published'), 2, 'T-094 the correction is release number 2');
  return next is((select r.difficulty::text from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where x.slug = 't094-alpha' and r.status = 'published'), 'advanced', 'T-094 the new release carries the new content');
end $$;

-- T-095: a draft release for the same identity stops the import ----------------------------------
create or replace function tests.test_t095_draft_blocks_the_import() returns setof text language plpgsql as $$
declare
  v_ex uuid;
begin
  insert into public.exercises (id, slug) values (tests.fixture_exercise_id(), 't095-alpha') returning id into v_ex;
  insert into public.exercise_releases (exercise_id, release_number, difficulty, impact, noise, space, per_side)
  values (v_ex, 1, 'beginner', 'none', 'quiet', 'mat', false);
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t095-alpha')), false, false)$q$,
    'CONTENT_IMPORT_BLOCKED%', 'T-095 an open draft blocks the import instead of racing the editor');
  return next is((select count(*) from public.exercise_releases where exercise_id = v_ex), 1::bigint,
    'T-095 nothing was written next to the draft');
end $$;

-- T-096: every payload precondition raises before anything is written ----------------------------
create or replace function tests.test_t096_import_preconditions() returns setof text language plpgsql as $$
declare
  v_before bigint;
begin
  select count(*) into v_before from public.exercise_releases;
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(), '[]'::jsonb)$q$,
    'CONTENT_IMPORT_INVALID%', 'T-096 an empty payload is refused');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t096-dup'), tests.content_entry('t096-dup')))$q$,
    'CONTENT_IMPORT_INVALID: duplicate payload keys%', 'T-096 duplicate slugs are refused');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t096-muscle', 'beginner', '[{"code": "gluteus_maximus", "role": "primary"}]'::jsonb)))$q$,
    'CONTENT_REFERENCE_MISSING: muscle group codes%', 'T-096 an invented muscle code is refused');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t096-self', 'beginner', '[{"code": "core", "role": "primary"}]'::jsonb, '["t096-self"]'::jsonb)))$q$,
    'CONTENT_IMPORT_INVALID: unresolved or self-referencing alternatives%', 'T-096 a self-referencing alternative is refused');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t096-dangling', 'beginner', '[{"code": "core", "role": "primary"}]'::jsonb, '["not-in-the-list"]'::jsonb)))$q$,
    'CONTENT_IMPORT_INVALID: unresolved or self-referencing alternatives%', 'T-096 an alternative outside the payload is refused');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t096-secondary', 'beginner', '[{"code": "core", "role": "secondary"}]'::jsonb)))$q$,
    'CONTENT_IMPORT_INVALID: entries without a primary muscle%', 'T-096 an entry without a primary muscle is refused');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(tests.content_entry('t096-onelocale') #- '{translations,en}'))$q$,
    'CONTENT_IMPORT_INVALID: entries without both locales%', 'T-096 a single-locale entry is refused (D-003 needs both approved)');
  return next throws_like($q$select private.import_exercise_catalog(tests.content_manifest(),
      jsonb_build_array(jsonb_set(tests.content_entry('t096-nomedia'), '{media,placeholder}', '[]'::jsonb)))$q$,
    'CONTENT_IMPORT_INVALID: entries without primary media%', 'T-096 an entry without primary media is refused');
  return next is((select count(*) from public.exercise_releases), v_before, 'T-096 no failed precondition wrote a row');
end $$;

-- T-097: the import is a trusted-admin path only (S04-D02) ---------------------------------------
create or replace function tests.test_t097_import_is_trusted_admin_only() returns setof text language plpgsql as $$
begin
  return next is(has_function_privilege('anon',
    'private.import_exercise_catalog(jsonb, jsonb, boolean, boolean)', 'EXECUTE'), false,
    'T-097 anon cannot execute the import function');
  return next is(has_function_privilege('authenticated',
    'private.import_exercise_catalog(jsonb, jsonb, boolean, boolean)', 'EXECUTE'), false,
    'T-097 authenticated cannot execute the import function');
  return next is((select prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' and p.proname = 'import_exercise_catalog'), false,
    'T-097 the import is security invoker, so it cannot lend its privileges to anyone');
  return next ok((select coalesce(array_to_string(p.proconfig, ','), '') like '%search_path=%'
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' and p.proname = 'import_exercise_catalog'),
    'T-097 the import pins an empty search_path');
  perform tests.as_user(tests.user_a());
  return next throws_ok($q$select private.import_exercise_catalog('{}'::jsonb, '[]'::jsonb)$q$,
    '42501', null, 'T-097 an authenticated caller is denied at the schema boundary');
  perform tests.as_postgres();
end $$;

-- T-098: proprietary media metadata is modelled and validated even though no file is uploaded -----
create or replace function tests.test_t098_proprietary_media_metadata() returns setof text language plpgsql as $$
declare
  v_id uuid;
begin
  insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference, duration_seconds)
  values ('supabase_storage', 'exercise-media', 'exercises/t098-alpha/1/primary_video.mp4', 'video', 'video/mp4', 'azm_proprietary', 'AZM-MEDIA-RIGHTS-2026-T098', 42.5)
  returning id into v_id;
  return next ok(v_id is not null, 'T-098 a complete proprietary video asset is accepted');

  return next throws_ok($q$insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind)
      values ('supabase_storage', 'exercise-media', 'exercises/t098-beta/1/primary_image.jpg', 'image', 'image/jpeg', 'azm_proprietary')$q$,
    '23514', null, 'T-098 a proprietary asset without a rights reference is refused');
  return next throws_ok($q$insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference)
      values ('supabase_storage', 'exercise-media', 'media/loose-file.jpg', 'image', 'image/jpeg', 'azm_proprietary', 'AZM-MEDIA-RIGHTS-2026-T098')$q$,
    '23514', null, 'T-098 an object path outside exercises/<slug>/<release>/<role>.<ext> is refused');
  return next throws_ok($q$insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference)
      values ('supabase_storage', 'exercise-media', 'exercises/t098-gamma/1/hero.jpg', 'image', 'image/jpeg', 'azm_proprietary', 'AZM-MEDIA-RIGHTS-2026-T098')$q$,
    '23514', null, 'T-098 an unknown media role in the object path is refused');
  return next throws_ok($q$insert into public.media_assets (storage_provider, bucket_id, object_path, placeholder_key, media_kind, mime_type, license_kind, rights_reference)
      values ('supabase_storage', 'exercise-media', 'exercises/t098-delta/1/primary_image.jpg', 'ph_t098', 'image', 'image/jpeg', 'azm_proprietary', 'AZM-MEDIA-RIGHTS-2026-T098')$q$,
    '23514', null, 'T-098 a Storage asset may not also claim a bundled placeholder key');
  return next throws_ok($q$insert into public.media_assets (storage_provider, placeholder_key, media_kind, mime_type, license_kind)
      values ('bundled_placeholder', 'ph_t098_licence', 'image', 'image/png', 'azm_proprietary')$q$,
    '23514', null, 'T-098 a bundled placeholder may not claim the proprietary licence');
  return next throws_ok(format($q$update public.media_assets set rights_reference = repeat('x', 201) where id = %L$q$, v_id),
    '23514', null, 'T-098 a rights reference longer than 200 characters is refused');
end $$;

-- T-099: outside development the import switches to the proprietary variant and gates it ---------
create or replace function tests.test_t099_environment_selects_the_media_variant() returns setof text language plpgsql as $$
declare
  v_detail text;
  v_rights jsonb := tests.content_entry('t099-alpha');
begin
  update private.runtime_config set value = 'staging' where key = 'environment';
  select detail into v_detail from private.import_exercise_catalog(tests.content_manifest(),
    jsonb_build_array(tests.content_entry('t099-probe')), true, false)
  where scope = 'precondition' and item = 'environment';
  return next is(v_detail, 'private.environment()=staging, media variant=proprietary',
    'T-099 a non-development environment selects the proprietary variant');

  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_rights, '{media,proprietary,0,rights_reference}', '""'::jsonb))),
    'CONTENT_MEDIA_RIGHTS_MISSING%', 'T-099 proprietary media without a rights reference is refused outside development');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(jsonb_set(v_rights, '{media,proprietary}', '[]'::jsonb))),
    'CONTENT_IMPORT_INVALID: entries without primary media in the proprietary variant%',
    'T-099 a payload with no proprietary media cannot be imported outside development');

  perform private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(v_rights), false, false);
  return next is((select ma.storage_provider::text from public.media_assets ma
    join public.exercise_media em on em.media_asset_id = ma.id
    join public.exercise_releases r on r.id = em.exercise_release_id
    join public.exercises x on x.id = r.exercise_id where x.slug = 't099-alpha'), 'supabase_storage',
    'T-099 the staging import inserts the Storage asset, not the bundled placeholder');
  return next is((select ma.object_path from public.media_assets ma
    join public.exercise_media em on em.media_asset_id = ma.id
    join public.exercise_releases r on r.id = em.exercise_release_id
    join public.exercises x on x.id = r.exercise_id where x.slug = 't099-alpha'),
    'exercises/t099-alpha/1/primary_image.jpg', 'T-099 the object path follows the frozen naming rule');
  update private.runtime_config set value = 'development' where key = 'environment';
end $$;
