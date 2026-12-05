-- Covers: T-256 to T-277 (CNT3b, RFC-0009 M2–M9, migrations 20261029200001..200008; D-056).
-- Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Runs as postgres unless a test switches role.
-- Helpers are plpgsql: this file loads before 800_content_import.sql and 900_program_runtime.sql (C order), whose
-- helpers (tests.content_manifest(), tests.workout_entry(), ...) it calls at run time.

-- Helpers ------------------------------------------------------------------------------------------------------------
create or replace function tests.cp_manifest() returns jsonb language sql immutable as $$
  select jsonb_build_object('content_version', 'test', 'change_note', 'pgTAP CNT3b')
$$;

-- CNT6: development now holds the imported programme listings and sections (RFC-0009 §D.4), so the tests of their
-- import and constraints start from empty tables, as they did before the import. Runs inside the per-test savepoint.
create or replace function tests.cp_clear_curation() returns void language plpgsql as $$
begin
  delete from public.content_section_items;
  delete from public.content_section_translations;
  delete from public.content_sections where parent_section_id is not null;
  delete from public.content_sections;
  delete from public.program_listings;
end $$;

-- The current listings, as the listing import's payload (topics included).
create or replace function tests.cp_listing_payload() returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('listings', (
    select jsonb_agg(jsonb_build_object(
      'workout', w.slug, 'focus', l.focus, 'difficulty', l.difficulty, 'sort_order', l.sort_order,
      'entitlement', d.key, 'area', l.area,
      'topics', (select coalesce(jsonb_agg(t.topic order by t.topic), '[]'::jsonb)
                 from public.free_workout_listing_topics t where t.workout_id = l.workout_id))
      order by l.focus, l.difficulty, l.sort_order)
    from public.free_workout_listings l
    join public.workouts w on w.id = l.workout_id
    left join public.entitlement_definitions d on d.id = l.entitlement_id
    where l.unlisted_at is null));
end $$;

-- Replaces one listing's field in a listing payload.
create or replace function tests.cp_listing_set(p_payload jsonb, p_workout text, p_key text, p_value jsonb) returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('listings', (
    select jsonb_agg(case when e ->> 'workout' = p_workout then jsonb_set(e, array[p_key], p_value) else e end order by n)
    from jsonb_array_elements(p_payload -> 'listings') with ordinality x(e, n)));
end $$;

-- The current library as a v2 payload.
create or replace function tests.cp_library_v2() returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('entries', (
    select jsonb_agg(jsonb_build_object(
      'exercise', x.slug, 'library_kind', c.library_kind, 'library_area', c.library_area,
      'default_target_kind', c.default_target_kind, 'default_reps', c.default_reps,
      'default_duration_seconds', c.default_duration_seconds, 'recommended_rank', c.recommended_rank) order by x.slug)
    from public.custom_library_entries c join public.exercises x on x.id = c.exercise_id
    where c.unlisted_at is null));
end $$;

create or replace function tests.cp_library_set(p_payload jsonb, p_exercise text, p_patch jsonb) returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('entries', (
    select jsonb_agg(case when e ->> 'exercise' = p_exercise then e || p_patch else e end order by n)
    from jsonb_array_elements(p_payload -> 'entries') with ordinality x(e, n)));
end $$;

-- A programme listing payload for the eight seeded programmes, one family per programme except the two
-- challenges, which share `challenge` at one level each would collide (both beginner), so they stay separate.
create or replace function tests.cp_program_listings() returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('listings', jsonb_build_array(
    jsonb_build_object('program', 'full-body-challenge', 'family_key', 'full-body-challenge', 'level', 'beginner', 'focus', 'full_body', 'map_style', 'week_grid', 'sort_order', 1),
    jsonb_build_object('program', 'lower-body-challenge', 'family_key', 'lower-body-challenge', 'level', 'beginner', 'focus', 'lower_body', 'map_style', 'week_grid', 'sort_order', 2),
    jsonb_build_object('program', 'home-start', 'family_key', 'home-start', 'level', 'beginner', 'focus', 'full_body', 'map_style', 'week_grid', 'sort_order', 3),
    jsonb_build_object('program', 'dumbbell-strength', 'family_key', 'dumbbell-strength', 'level', 'intermediate', 'focus', 'upper_body', 'map_style', 'day_list', 'sort_order', 4)));
end $$;

create or replace function tests.cp_import_program_listings(p_payload jsonb, p_dry_run boolean default false) returns text language plpgsql as $$
begin
  return (select detail from private.import_program_listings(tests.cp_manifest(), p_payload, p_dry_run) where scope = 'summary');
end $$;

-- A section payload: a Discover rows section with two listed workouts and a programme, a tabs section with one child.
create or replace function tests.cp_sections() returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('sections', jsonb_build_array(
    jsonb_build_object('key', 'cp-picked', 'surface', 'discover', 'layout', 'rows', 'sort_order', 1, 'parent', null,
      'translations', jsonb_build_object('ar', jsonb_build_object('title', 'مختارة لك', 'subtitle', null),
                                         'en', jsonb_build_object('title', 'Picked for you', 'subtitle', 'Two workouts')),
      'items', jsonb_build_array(jsonb_build_object('workout', 'full-body-a'), jsonb_build_object('workout', 'core-foundations'),
                                 jsonb_build_object('program', 'home-start'))),
    jsonb_build_object('key', 'cp-goals', 'surface', 'home', 'layout', 'tabs', 'sort_order', 1, 'parent', null,
      'translations', jsonb_build_object('ar', jsonb_build_object('title', 'أهداف', 'subtitle', null),
                                         'en', jsonb_build_object('title', 'Goals', 'subtitle', null)),
      'items', '[]'::jsonb),
    jsonb_build_object('key', 'cp-goals-keep-fit', 'surface', 'home', 'layout', 'rows', 'sort_order', 1, 'parent', 'cp-goals',
      'translations', jsonb_build_object('ar', jsonb_build_object('title', 'لياقة', 'subtitle', null),
                                         'en', jsonb_build_object('title', 'Keep fit', 'subtitle', null)),
      'items', jsonb_build_array(jsonb_build_object('workout_area', 'abs'), jsonb_build_object('workout_area', 'glute')))));
end $$;

create or replace function tests.cp_import_sections(p_payload jsonb, p_dry_run boolean default false) returns text language plpgsql as $$
begin
  return (select detail from private.import_content_sections(tests.cp_manifest(), p_payload, p_dry_run) where scope = 'summary');
end $$;

-- A Storage asset row on the §F path (or any path given).
create or replace function tests.cp_asset(p_path text, p_kind public.media_kind default 'image', p_rights text default 'AZM-MEDIA-RIGHTS-TEST')
returns uuid language plpgsql as $$
declare
  v_id uuid;
begin
  insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference)
  values ('supabase_storage', 'exercise-media', p_path, p_kind, case when p_kind = 'video' then 'video/mp4' else 'image/webp' end,
          'azm_proprietary', p_rights)
  returning id into v_id;
  return v_id;
end $$;

create or replace function tests.cp_exercise(p_slug text) returns uuid language sql stable as $$
  select id from public.exercises where slug = p_slug
$$;

create or replace function tests.cp_key(p_slug text) returns text language sql stable as $$
  select media_key from public.exercises where slug = p_slug
$$;

-- A video slot without a poster, then the deferred poster check forced now.
create or replace function tests.cp_video_without_poster() returns void language plpgsql as $$
begin
  insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at)
  values (tests.cp_exercise('push-up'), 'male', 'primary_video',
          tests.cp_asset('exercises/' || tests.cp_key('push-up') || '/male/primary_video-v01.mp4', 'video'), now());
  set constraints public.trg_exercise_media_slots_poster immediate;
end $$;

create or replace function tests.cp_slot(p_slug text, p_variant text, p_role text, p_approved text default '2026-10-29T12:00:00Z',
  p_rights text default 'AZM-MEDIA-RIGHTS-TEST', p_path text default null) returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('exercise', p_slug, 'model_variant', p_variant, 'media_role', p_role, 'approved_at', p_approved,
    'asset', jsonb_build_object(
      'object_path', coalesce(p_path, 'exercises/' || tests.cp_key(p_slug) || '/' || p_variant || '/' || p_role || '-v01.'
                                       || case when p_role = 'primary_video' then 'mp4' else 'webp' end),
      'media_kind', case when p_role = 'primary_video' then 'video' else 'image' end,
      'mime_type', case when p_role = 'primary_video' then 'video/mp4' else 'image/webp' end,
      'rights_reference', p_rights));
end $$;

create or replace function tests.cp_import_slots(p_slots jsonb, p_dry_run boolean default false) returns text language plpgsql as $$
begin
  return (select detail from private.import_media_slots(tests.cp_manifest(), jsonb_build_object('slots', p_slots), p_dry_run)
          where scope = 'summary');
end $$;

-- T-256: M2, the two body-focus areas and the poster role ---------------------------------------------------------
create or replace function tests.test_t256_workout_area_and_poster() returns setof text language plpgsql as $$
declare
  v_payload jsonb := tests.cp_listing_payload();
  v_workout text := (select w.slug from public.free_workout_listings l join public.workouts w on w.id = l.workout_id
                     where l.unlisted_at is null order by w.slug limit 1);
begin
  return next is(enum_range(null::public.workout_area)::text, '{abs,arm,chest,leg,shoulder_back,forearm,glute}',
    'T-256 workout_area holds the seven body-focus tabs (forearm and glute appended)');
  return next is(enum_range(null::public.media_role)::text, '{primary_image,primary_video,thumbnail,poster}',
    'T-256 media_role gains poster (RFC-0001 §E as amended)');
  return next is((select detail from private.import_free_workout_listings(tests.cp_manifest(),
      tests.cp_listing_set(v_payload, v_workout, 'area', '"glute"'), true) where scope = 'summary'),
    'listings created=0 updated=1 skipped=' || (jsonb_array_length(v_payload -> 'listings') - 1) || ' unlisted=0',
    'T-256 the listing import accepts the new glute area (dry run)');
  return next throws_like(format('select * from private.import_free_workout_listings(%L, %L, true)', tests.cp_manifest(),
      tests.cp_listing_set(v_payload, v_workout, 'area', '"forearms"')),
    '%CONTENT_IMPORT_INVALID: malformed listing entries%', 'T-256 a value outside the enum is still refused');
end $$;

-- T-257: M3, the stored area and both defaults ----------------------------------------------------------------------------
create or replace function tests.test_t257_library_area_and_defaults() returns setof text language plpgsql as $$
declare
  v_ex uuid := tests.cp_exercise('push-up');
begin
  return next is(enum_range(null::public.exercise_area)::text, '{abs,chest,back,arm,shoulder,leg,glute,full_body}',
    'T-257 exercise_area is the library''s seven tiles plus full_body');
  return next is((select is_nullable from information_schema.columns where table_schema = 'public'
      and table_name = 'custom_library_entries' and column_name = 'library_area'), 'NO', 'T-257 library_area is not null');
  -- CNT6: the v2 library import stores the shard's coach-chosen area (RFC-0009 Q-3), so the derivation now binds only the
  -- rows of exercises that no format-v2 import has published (none on development since CNT6).
  return next is((select count(*) from public.custom_library_entries c
      where c.library_area <> private.exercise_library_area_v1(c.exercise_id)
        and not exists (select 1 from public.exercise_releases r where r.exercise_id = c.exercise_id and r.status = 'published'
                          and r.published_by like 'content-import 2.%')), 0::bigint,
    'T-257 the backfill wrote the data-access 1.6.0 derivation for every row no v2 import has placed');
  return next is((select library_area::text from public.custom_library_entries where exercise_id = v_ex), 'chest',
    'T-257 push-up (primary chest) is in the chest area');
  return next is((select count(*) from public.custom_library_entries c
      where (c.default_target_kind = 'reps' and c.default_reps is distinct from c.default_target)
         or (c.default_target_kind = 'duration' and c.default_duration_seconds is distinct from c.default_target)), 0::bigint,
    'T-257 the named default equals default_target on every row');
  return next throws_ok(format('update public.custom_library_entries set default_reps = null, default_duration_seconds = null where exercise_id = %L', v_ex),
    '23514', null, 'T-257 at least one default must be set');
  return next throws_ok(format('update public.custom_library_entries set default_reps = 101 where exercise_id = %L', v_ex),
    '23514', null, 'T-257 default_reps is 1-100');
  return next throws_ok(format('update public.custom_library_entries set default_duration_seconds = 4 where exercise_id = %L', v_ex),
    '23514', null, 'T-257 default_duration_seconds is 5-600');
  return next throws_ok(format('update public.custom_library_entries set default_target_kind = ''duration'', default_duration_seconds = null where exercise_id = %L', v_ex),
    '23514', null, 'T-257 default_target_kind must name a set default');
  return next lives_ok(format('update public.custom_library_entries set default_duration_seconds = 30 where exercise_id = %L', v_ex),
    'T-257 the other default may be set alongside');
  return next ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'custom_library_entries_area_kind_idx'
      and indexdef like '%WHERE (unlisted_at IS NULL)%'), 'T-257 the partial (library_area, library_kind) index exists');
end $$;

-- T-258: M3, the v2 library import writes, replays and keeps v1 replays skipped ------------------------------------------
create or replace function tests.test_t258_library_import_v2() returns setof text language plpgsql as $$
declare
  v_listed bigint := (select count(*) from public.custom_library_entries where unlisted_at is null);
  v_v1 jsonb;
  v_v2 jsonb;
  -- CNT6: the v2 shard gives push-up both defaults, so the dry run is checked against the stored value.
  v_push_seconds smallint := (select default_duration_seconds from public.custom_library_entries where exercise_id = tests.cp_exercise('push-up'));
begin
  -- CNT6: seed 040 is the v2 payload (RFC-0009 Q-13); the live library replays skipped in that shape. The v1 shape is
  -- covered by T-255.
  v_v1 := tests.cp_library_v2();
  return next is((select detail from private.import_custom_library(tests.cp_manifest(), v_v1, false) where scope = 'summary'),
    format('library created=0 updated=0 skipped=%s unlisted=0', v_listed), 'T-258 the live library replays skipped as a v2 payload');
  -- v2: an area change and a second default are updates.
  v_v2 := tests.cp_library_set(tests.cp_library_set(tests.cp_library_v2(), 'jumping-jack', '{"library_area": "full_body"}'),
                               'push-up', '{"default_duration_seconds": 40}');
  return next is((select detail from private.import_custom_library(tests.cp_manifest(), v_v2, true) where scope = 'summary'),
    format('library created=0 updated=%s skipped=%s unlisted=0',
      case when (select library_area from public.custom_library_entries where exercise_id = tests.cp_exercise('jumping-jack')) = 'full_body' then 1 else 2 end,
      v_listed - case when (select library_area from public.custom_library_entries where exercise_id = tests.cp_exercise('jumping-jack')) = 'full_body' then 1 else 2 end),
    'T-258 the v2 dry run reports the changed entries');
  return next is((select default_duration_seconds from public.custom_library_entries where exercise_id = tests.cp_exercise('push-up')), v_push_seconds,
    'T-258 the dry run wrote nothing');
  perform private.import_custom_library(tests.cp_manifest(), v_v2, false);
  return next is((select library_area::text || '/' || default_reps || '/' || default_duration_seconds
                  from public.custom_library_entries where exercise_id = tests.cp_exercise('push-up')),
    'chest/' || (select default_target from public.custom_library_entries where exercise_id = tests.cp_exercise('push-up')) || '/40',
    'T-258 the real run writes the area and both defaults');
  return next is((select library_area::text from public.custom_library_entries where exercise_id = tests.cp_exercise('jumping-jack')),
    'full_body', 'T-258 a stored area overrides the muscle derivation');
  return next is((select detail from private.import_custom_library(tests.cp_manifest(), v_v2, false) where scope = 'summary'),
    format('library created=0 updated=0 skipped=%s unlisted=0', v_listed), 'T-258 the v2 replay is skipped');
end $$;

-- T-259: M3, library import refusals and access -----------------------------------------------------------------------------
create or replace function tests.test_t259_library_import_refusals() returns setof text language plpgsql as $$
declare
  v_base jsonb := tests.cp_library_v2();
begin
  return next throws_like(format('select * from private.import_custom_library(%L, %L, true)', tests.cp_manifest(),
      tests.cp_library_set(v_base, 'push-up', '{"library_area": "legs"}')),
    '%CONTENT_IMPORT_INVALID: malformed library entries: push-up%', 'T-259 an area outside exercise_area is refused');
  return next throws_like(format('select * from private.import_custom_library(%L, %L, true)', tests.cp_manifest(),
      tests.cp_library_set(v_base, 'push-up', '{"default_target_kind": "duration", "default_duration_seconds": null}')),
    '%CONTENT_IMPORT_INVALID: malformed library entries: push-up%', 'T-259 the named default must be present');
  return next throws_like(format('select * from private.import_custom_library(%L, %L, true)', tests.cp_manifest(),
      tests.cp_library_set(v_base, 'push-up', '{"default_reps": 0}')),
    '%CONTENT_IMPORT_INVALID: malformed library entries: push-up%', 'T-259 default_reps below 1 is refused');
  return next throws_like(format('select * from private.import_custom_library(%L, %L, true)', tests.cp_manifest(),
      tests.cp_library_set(v_base, 'push-up', '{"default_duration_seconds": 601}')),
    '%CONTENT_IMPORT_INVALID: malformed library entries: push-up%', 'T-259 default_duration_seconds above 600 is refused');
  return next throws_like(format('select * from private.import_custom_library(%L, %L, true)', tests.cp_manifest(),
      tests.cp_library_set(v_base, 'push-up', '{"default_target": 99}')),
    '%CONTENT_IMPORT_INVALID: malformed library entries: push-up%', 'T-259 a stated default_target must equal the named default');
  perform tests.as_user(tests.user_a());
  return next ok((select count(*) from public.custom_library_entries where library_area is not null) > 0,
    'T-259 authenticated reads library_area and the defaults');
  return next throws_ok('update public.custom_library_entries set library_area = ''abs''', '42501', null,
    'T-259 authenticated cannot change the area');
  perform tests.as_postgres();
end $$;

-- T-260: M4, topics RLS ------------------------------------------------------------------------------------------------------
create or replace function tests.test_t260_listing_topics_rls() returns setof text language plpgsql as $$
declare
  v_listed uuid := (select workout_id from public.free_workout_listings where unlisted_at is null order by workout_id limit 1);
  v_other uuid := (select workout_id from public.free_workout_listings where unlisted_at is null order by workout_id offset 1 limit 1);
begin
  delete from public.free_workout_listing_topics; -- CNT6: the imported listings carry topics (RFC-0009 §D.4)
  insert into public.free_workout_listing_topics (workout_id, topic) values (v_listed, 'fat_burn'), (v_listed, 'hiit'), (v_other, 'stretch');
  update public.free_workout_listings set unlisted_at = now() where workout_id = v_other;
  return next throws_ok(format('insert into public.free_workout_listing_topics (workout_id, topic) values (%L, ''sprint'')', v_listed),
    '22P02', null, 'T-260 a topic outside workout_topic is refused');
  perform tests.as_user(tests.user_a());
  return next is((select string_agg(topic::text, ',' order by topic) from public.free_workout_listing_topics), 'fat_burn,hiit',
    'T-260 authenticated reads the topics of listed listings only');
  return next throws_ok(format('insert into public.free_workout_listing_topics (workout_id, topic) values (%L, ''mobility'')', v_listed),
    '42501', null, 'T-260 authenticated cannot write topics');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.free_workout_listing_topics', '42501', null, 'T-260 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-261: M4, the listing import writes topics ------------------------------------------------------------------------------
create or replace function tests.test_t261_listing_import_topics() returns setof text language plpgsql as $$
declare
  v_payload jsonb := tests.cp_listing_payload();
  v_n integer := jsonb_array_length(tests.cp_listing_payload() -> 'listings');
  v_workout text := (select w.slug from public.free_workout_listings l join public.workouts w on w.id = l.workout_id
                     where l.unlisted_at is null order by w.slug limit 1);
  v_with jsonb;
  v_topics bigint := (select count(*) from public.free_workout_listing_topics);
begin
  return next is((select detail from private.import_free_workout_listings(tests.cp_manifest(), v_payload, false) where scope = 'summary'),
    format('listings created=0 updated=0 skipped=%s unlisted=0', v_n), 'T-261 the current listings (with their topics) replay skipped');
  v_with := tests.cp_listing_set(v_payload, v_workout, 'topics', '["hiit", "fat_burn"]');
  return next is((select detail from private.import_free_workout_listings(tests.cp_manifest(), v_with, true) where scope = 'summary'),
    format('listings created=0 updated=1 skipped=%s unlisted=0', v_n - 1), 'T-261 a topic change is an update (dry run)');
  return next is((select count(*) from public.free_workout_listing_topics), v_topics, 'T-261 the dry run wrote no topic');
  perform private.import_free_workout_listings(tests.cp_manifest(), v_with, false);
  return next is((select string_agg(t.topic::text, ',' order by t.topic) from public.free_workout_listing_topics t
                  join public.workouts w on w.id = t.workout_id where w.slug = v_workout), 'fat_burn,hiit', 'T-261 the topics are written');
  return next is((select detail from private.import_free_workout_listings(tests.cp_manifest(), v_with, false) where scope = 'summary'),
    format('listings created=0 updated=0 skipped=%s unlisted=0', v_n), 'T-261 the replay is skipped');
  perform private.import_free_workout_listings(tests.cp_manifest(), tests.cp_listing_set(v_payload, v_workout, 'topics', '["stretch"]'), false);
  return next is((select string_agg(t.topic::text, ',' order by t.topic) from public.free_workout_listing_topics t
                  join public.workouts w on w.id = t.workout_id where w.slug = v_workout), 'stretch', 'T-261 removed topics are deleted, new ones added');
  return next throws_like(format('select * from private.import_free_workout_listings(%L, %L, true)', tests.cp_manifest(),
      tests.cp_listing_set(v_payload, v_workout, 'topics', '["hiit", "hiit"]')),
    '%CONTENT_IMPORT_INVALID: malformed listing entries%', 'T-261 a duplicate topic is refused');
  return next throws_like(format('select * from private.import_free_workout_listings(%L, %L, true)', tests.cp_manifest(),
      tests.cp_listing_set(v_payload, v_workout, 'topics', '["quick"]')),
    '%CONTENT_IMPORT_INVALID: malformed listing entries%', 'T-261 a derived topic (quick) is not stored');
  return next throws_like(format('select * from private.import_free_workout_listings(%L, %L, true)', tests.cp_manifest(),
      tests.cp_listing_set(v_payload, v_workout, 'topics', '"hiit"')),
    '%CONTENT_IMPORT_INVALID: malformed listing entries%', 'T-261 topics must be an array');
end $$;

-- T-262: M5, programme listings RLS -----------------------------------------------------------------------------------------
create or replace function tests.test_t262_program_listings_rls() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.cp_program_listings());
  update public.program_listings set unlisted_at = now()
  where program_id = (select id from public.programs where slug = 'dumbbell-strength');
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.program_listings), 3::bigint, 'T-262 authenticated reads listed rows only');
  return next is((select string_agg(family_key || ':' || level || ':' || map_style, ',' order by sort_order) from public.program_listings),
    'full-body-challenge:beginner:week_grid,lower-body-challenge:beginner:week_grid,home-start:beginner:week_grid',
    'T-262 family, level and map style are readable in sort order');
  return next throws_ok('update public.program_listings set sort_order = 9', '42501', null, 'T-262 authenticated cannot update');
  return next throws_ok(format('insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order) values (%L, ''x'', ''beginner'', ''core'', ''day_list'', 9)',
      (select id from public.programs where slug = 'endurance-builder')), '42501', null, 'T-262 authenticated cannot insert');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.program_listings', '42501', null, 'T-262 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-263: M5, the programme listing import ---------------------------------------------------------------------------------
create or replace function tests.test_t263_program_listings_import() returns setof text language plpgsql as $$
declare
  v_payload jsonb := tests.cp_program_listings();
begin
  perform tests.cp_clear_curation();
  return next is(tests.cp_import_program_listings(v_payload, true), 'programme listings created=4 updated=0 skipped=0 unlisted=0',
    'T-263 the dry run plans four creates');
  return next is((select count(*) from public.program_listings), 0::bigint, 'T-263 the dry run wrote nothing');
  return next is(tests.cp_import_program_listings(v_payload), 'programme listings created=4 updated=0 skipped=0 unlisted=0',
    'T-263 the real run creates four rows');
  return next is(tests.cp_import_program_listings(v_payload), 'programme listings created=0 updated=0 skipped=4 unlisted=0',
    'T-263 the replay is skipped');
  -- Swap two positions (deferred key) and drop one programme.
  v_payload := jsonb_build_object('listings', jsonb_build_array(
    jsonb_set(v_payload #> '{listings,0}', '{sort_order}', '2'), jsonb_set(v_payload #> '{listings,1}', '{sort_order}', '1'),
    v_payload #> '{listings,2}'));
  return next is(tests.cp_import_program_listings(v_payload), 'programme listings created=0 updated=2 skipped=1 unlisted=1',
    'T-263 a swap is two updates and an absent programme is unlisted');
  return next is((select unlisted_at is not null from public.program_listings where program_id = (select id from public.programs where slug = 'dumbbell-strength')),
    true, 'T-263 the unlisted row is kept');
end $$;

-- T-264: M5, programme listing import preconditions ----------------------------------------------------------------------
create or replace function tests.test_t264_program_listings_refusals() returns setof text language plpgsql as $$
declare
  v_one jsonb := tests.cp_program_listings() #> '{listings,0}';
begin
  perform tests.cp_clear_curation();
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{level}', '"advanced"')))),
    '%CONTENT_IMPORT_INVALID: listing level differs from the published programme difficulty%', 'T-264 the level must be the programme''s difficulty');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{program}', '"no-such-programme"')))),
    '%CONTENT_REFERENCE_MISSING%', 'T-264 an unknown programme is refused');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(v_one, jsonb_set(jsonb_set(v_one, '{program}', '"home-start"'), '{sort_order}', '2')))),
    '%duplicate programme, position or family level%', 'T-264 two programmes cannot share a family level');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(v_one, jsonb_set(jsonb_set(v_one, '{program}', '"home-start"'), '{family_key}', '"home-start"')))),
    '%duplicate programme, position or family level%', 'T-264 two programmes cannot share a position');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{map_style}', '"carousel"')))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-264 an unknown map style is refused');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{family_key}', '"Full Body"')))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-264 a family key must be a slug');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{focus}', '"arms"')))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-264 an unknown focus is refused');
end $$;

-- T-265: M5, table constraints --------------------------------------------------------------------------------------------
-- PI1a: the family key became an exclusion constraint that ignores personal-plan rows (CNT5d-F04), so a duplicate
-- reports 23P01 (exclusion_violation) instead of 23505; the rule for unmarked rows is unchanged.
create or replace function tests.test_t265_program_listings_constraints() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.cp_program_listings());
  return next throws_ok(format('insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order) values (%L, ''home-start'', ''beginner'', ''core'', ''day_list'', 9)',
      (select id from public.programs where slug = 'endurance-builder')), '23P01', null, 'T-265 unique (family_key, level)');
  return next throws_ok(format('insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order) values (%L, ''endurance'', ''beginner'', ''core'', ''day_list'', 1)',
      (select id from public.programs where slug = 'endurance-builder')), '23505', null, 'T-265 unique sort_order');
  return next throws_ok(format('insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order) values (%L, ''endurance'', ''beginner'', ''core'', ''day_list'', 0)',
      (select id from public.programs where slug = 'endurance-builder')), '23514', null, 'T-265 sort_order >= 1');
  return next throws_ok(format('insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order) values (%L, ''endurance'', ''beginner'', ''core'', ''list'', 9)',
      (select id from public.programs where slug = 'endurance-builder')), '23514', null, 'T-265 map_style is week_grid or day_list');
end $$;

-- T-266: M6, section constraints ------------------------------------------------------------------------------------------
create or replace function tests.test_t266_sections_constraints() returns setof text language plpgsql as $$
declare
  v_s uuid;
begin
  perform tests.cp_clear_curation();
  insert into public.content_sections (key, surface, layout, sort_order) values ('t266-a', 'home', 'rows', 1) returning id into v_s;
  return next throws_ok('insert into public.content_sections (key, surface, layout, sort_order) values (''t266-b'', ''home'', ''rows'', 1)',
    '23505', null, 'T-266 two top-level sections of one surface cannot share a position (nulls not distinct)');
  return next lives_ok('insert into public.content_sections (key, surface, layout, sort_order) values (''t266-c'', ''discover'', ''rows'', 1)',
    'T-266 another surface may use the same position');
  return next throws_ok('insert into public.content_sections (key, surface, layout, sort_order) values (''T266 D'', ''home'', ''rows'', 2)',
    '23514', null, 'T-266 the key is a slug');
  return next throws_ok(format('insert into public.content_section_items (section_id, sort_order, workout_area, program_id) values (%L, 1, ''abs'', %L)',
      v_s, (select id from public.programs where slug = 'home-start')), '23514', null, 'T-266 an item names exactly one target');
  return next throws_ok(format('insert into public.content_section_items (section_id, sort_order) values (%L, 1)', v_s),
    '23514', null, 'T-266 an item names at least one target');
  return next throws_ok(format('insert into public.content_section_translations (section_id, locale, title) values (%L, ''ar'', %L)', v_s, repeat('x', 81)),
    '23514', null, 'T-266 a title is at most 80 characters');
end $$;

-- T-267: M6, section RLS ----------------------------------------------------------------------------------------------------
create or replace function tests.test_t267_sections_rls() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.cp_program_listings());
  perform tests.cp_import_sections(tests.cp_sections());
  update public.content_sections set unlisted_at = now() where key = 'cp-goals-keep-fit';
  perform tests.as_user(tests.user_a());
  return next is((select string_agg(key, ',' order by key) from public.content_sections), 'cp-goals,cp-picked',
    'T-267 authenticated reads listed sections only');
  return next is((select count(*) from public.content_section_items), 3::bigint, 'T-267 items of listed sections only');
  return next is((select count(*) from public.content_section_translations), 4::bigint, 'T-267 translations of listed sections only');
  return next throws_ok('delete from public.content_sections', '42501', null, 'T-267 authenticated cannot delete sections');
  return next throws_ok('update public.content_section_translations set title = ''x''', '42501', null, 'T-267 authenticated cannot edit titles');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.content_sections', '42501', null, 'T-267 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-268: M6, import create, dry run and replay ----------------------------------------------------------------------------
create or replace function tests.test_t268_sections_import() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.cp_program_listings());
  return next is(tests.cp_import_sections(tests.cp_sections(), true), 'sections created=3 updated=0 skipped=0 unlisted=0',
    'T-268 the dry run plans three creates');
  return next is((select count(*) from public.content_sections), 0::bigint, 'T-268 the dry run wrote nothing');
  return next is(tests.cp_import_sections(tests.cp_sections()), 'sections created=3 updated=0 skipped=0 unlisted=0',
    'T-268 the real run creates three sections');
  return next is((select p.key from public.content_sections s join public.content_sections p on p.id = s.parent_section_id
                  where s.key = 'cp-goals-keep-fit'), 'cp-goals', 'T-268 the child points at its tabs parent');
  return next is((select string_agg(coalesce(w.slug, p.slug, i.workout_area::text), ',' order by i.sort_order)
                  from public.content_section_items i join public.content_sections s on s.id = i.section_id
                  left join public.workouts w on w.id = i.workout_id left join public.programs p on p.id = i.program_id
                  where s.key = 'cp-picked'), 'full-body-a,core-foundations,home-start', 'T-268 items keep the payload order');
  return next is(tests.cp_import_sections(tests.cp_sections()), 'sections created=0 updated=0 skipped=3 unlisted=0',
    'T-268 the replay is skipped');
end $$;

-- T-269: M6, update and unlist ----------------------------------------------------------------------------------------------
create or replace function tests.test_t269_sections_update_unlist() returns setof text language plpgsql as $$
declare
  v_payload jsonb;
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.cp_program_listings());
  perform tests.cp_import_sections(tests.cp_sections());
  -- Reorder the picked items, retitle it, and drop the tabs pair.
  v_payload := jsonb_build_object('sections', jsonb_build_array(
    jsonb_set(jsonb_set(tests.cp_sections() #> '{sections,0}', '{items}', '[{"program": "home-start"}, {"workout": "full-body-a"}]'),
              '{translations,en,title}', '"Chosen for you"')));
  return next is(tests.cp_import_sections(v_payload), 'sections created=0 updated=1 skipped=0 unlisted=2',
    'T-269 a changed section is updated and absent sections are unlisted');
  return next is((select string_agg(coalesce(w.slug, p.slug), ',' order by i.sort_order)
                  from public.content_section_items i join public.content_sections s on s.id = i.section_id
                  left join public.workouts w on w.id = i.workout_id left join public.programs p on p.id = i.program_id
                  where s.key = 'cp-picked'), 'home-start,full-body-a', 'T-269 the items are replaced');
  return next is((select title from public.content_section_translations t join public.content_sections s on s.id = t.section_id
                  where s.key = 'cp-picked' and t.locale = 'en'), 'Chosen for you', 'T-269 the title is replaced');
  return next is((select count(*) from public.content_sections where unlisted_at is not null), 2::bigint,
    'T-269 unlisted sections are kept, never deleted');
  return next is(tests.cp_import_sections(tests.cp_sections()), 'sections created=0 updated=3 skipped=0 unlisted=0',
    'T-269 re-importing the first payload re-lists and restores them');
end $$;

-- T-270: M6, import refusals ------------------------------------------------------------------------------------------------
create or replace function tests.test_t270_sections_refusals() returns setof text language plpgsql as $$
declare
  v_picked jsonb := tests.cp_sections() #> '{sections,0}';
  v_child jsonb := tests.cp_sections() #> '{sections,2}';
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.cp_program_listings());
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(v_picked, v_child))),
    '%parent is not a top-level tabs section%', 'T-270 a child needs a tabs parent in the payload');
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(
      jsonb_set(v_picked, '{items}', '[{"program": "endurance-builder"}]')))),
    '%CONTENT_REFERENCE_MISSING: section items whose workout or programme is not listed%', 'T-270 an unlisted programme is refused');
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(
      jsonb_set(v_picked, '{items}', '[{"workout": "no-such-workout"}]')))),
    '%CONTENT_REFERENCE_MISSING%', 'T-270 an unknown workout is refused');
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(
      jsonb_set(v_picked, '{items}', '[{"workout_area": "glutes"}]')))),
    '%CONTENT_IMPORT_INVALID: malformed section entries%', 'T-270 an unknown workout area is refused');
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(
      jsonb_set(v_picked, '{items}', '[{"workout": "full-body-a", "program": "home-start"}]')))),
    '%CONTENT_IMPORT_INVALID: malformed section entries%', 'T-270 an item with two targets is refused');
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(
      v_picked #- '{translations,en}'))),
    '%CONTENT_IMPORT_INVALID: malformed section entries%', 'T-270 both locales are required');
  return next throws_like(format('select tests.cp_import_sections(%L, true)', jsonb_build_object('sections', jsonb_build_array(
      v_picked, jsonb_set(v_picked, '{sort_order}', '2')))),
    '%duplicate section key or position%', 'T-270 a duplicate key is refused');
end $$;

-- T-271: M7, media keys ------------------------------------------------------------------------------------------------------
create or replace function tests.test_t271_media_keys() returns setof text language plpgsql as $$
begin
  return next is((select count(*) from public.exercises where media_key = 'ex-' || right(id::text, 4)
                  and id::text like '60000000-0000-4000-8000-0000000000%' and media_key between 'ex-0001' and 'ex-0030'), 30::bigint,
    'T-271 the 30 content 1.1.0 exercises carry ex-0001..ex-0030 from their ids');
  return next is((select media_key from public.exercises where slug = 'push-up'), 'ex-0002', 'T-271 push-up is ex-0002');
  return next throws_like('update public.exercises set media_key = ''ex-0999'' where slug = ''push-up''',
    '%MEDIA_KEY_IMMUTABLE%', 'T-271 a media key never changes');
  return next lives_ok('update public.exercises set slug = slug where slug = ''push-up''', 'T-271 other updates leave the key alone');
  return next throws_like('insert into public.exercises (slug) values (''t271-random-id'')',
    '%MEDIA_KEY_REQUIRED%', 'T-271 an id without the ex-NNNN suffix must state its key');
  insert into public.exercises (id, slug) values ('60000000-0000-4000-8000-000000008881', 't271-derived');
  return next is((select media_key from public.exercises where slug = 't271-derived'), 'ex-8881', 'T-271 a pattern id derives its key');
  return next throws_ok('insert into public.exercises (id, slug, media_key) values (gen_random_uuid(), ''t271-dup'', ''ex-0001'')',
    '23505', null, 'T-271 a media key is unique');
  return next throws_ok('insert into public.exercises (id, slug, media_key) values (gen_random_uuid(), ''t271-bad'', ''ex-12'')',
    '23514', null, 'T-271 a media key is ex-NNNN');
  perform tests.as_user(tests.user_a());
  return next is((select media_key from public.exercises where slug = 'push-up'), 'ex-0002', 'T-271 authenticated reads the key');
  perform tests.as_postgres();
end $$;

-- T-272: M7, slot rules and the poster rule ------------------------------------------------------------------------------
create or replace function tests.test_t272_slot_rules() returns setof text language plpgsql as $$
declare
  v_ex uuid := tests.cp_exercise('push-up');
  v_key text := tests.cp_key('push-up');
  v_placeholder uuid := (select em.media_asset_id from public.exercise_media em
                         where em.exercise_release_id = tests.published_exercise('push-up') limit 1);
begin
  return next throws_like(format('insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at) values (%L, ''neutral'', ''poster'', %L, now())',
      v_ex, v_placeholder), '%MEDIA_SLOT_INVALID%', 'T-272 a development placeholder cannot be bound');
  return next throws_like(format('insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at) values (%L, ''neutral'', ''poster'', %L, now())',
      v_ex, tests.cp_asset('exercises/ex-0001/neutral/poster-v01.webp')), '%MEDIA_SLOT_INVALID%', 'T-272 another exercise''s path is refused');
  return next throws_like(format('insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at) values (%L, ''female'', ''primary_video'', %L, now())',
      v_ex, tests.cp_asset('exercises/' || v_key || '/female/primary_video-v01.webp')), '%MEDIA_SLOT_INVALID%', 'T-272 a video role needs a video asset');
  return next throws_ok(format('insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id) values (%L, ''neutral'', ''poster'', %L)',
      v_ex, tests.cp_asset('exercises/' || v_key || '/neutral/poster-v02.webp')), '23502', null, 'T-272 approved_at is required');
  return next throws_like('select tests.cp_video_without_poster()', '%MEDIA_POSTER_MISSING%',
    'T-272 a variant with a primary_video and no poster fails at commit (RFC-0001 §E)');
  return next lives_ok(format($q$
    insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at) values
      (%L, 'neutral', 'poster', %L, now()), (%L, 'neutral', 'primary_video', %L, now())
    $q$, v_ex, tests.cp_asset('exercises/' || v_key || '/neutral/poster-v01.webp'),
         v_ex, tests.cp_asset('exercises/' || v_key || '/neutral/primary_video-v01.mp4', 'video')),
    'T-272 a poster and a video of one variant bind');
  return next lives_ok('set constraints public.trg_exercise_media_slots_poster immediate', 'T-272 the poster rule holds for them');
  return next throws_ok(format('insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference) values (''supabase_storage'', ''exercise-media'', %L, ''image'', ''image/webp'', ''azm_proprietary'', ''R'')',
      'exercises/' || v_key || '/neutral/poster-v1.webp'), '23514', null, 'T-272 the widened path check still refuses a malformed path');
  return next lives_ok(format('insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference) values (''supabase_storage'', ''exercise-media'', %L, ''image'', ''image/jpeg'', ''azm_proprietary'', ''R'')',
      'exercises/push-up/2/primary_image.jpg'), 'T-272 the S11 release path is still accepted');
end $$;

-- T-273: M7, slot and asset visibility, Storage negative -------------------------------------------------------------------
create or replace function tests.test_t273_slot_visibility() returns setof text language plpgsql as $$
declare
  v_key text := tests.cp_key('push-up');
  v_draft uuid := tests.make_exercise_release('t273-draft');
  v_draft_ex uuid := (select exercise_id from public.exercise_releases where id = v_draft);
  v_draft_key text := (select media_key from public.exercises where id = (select exercise_id from public.exercise_releases where id = v_draft));
  v_bound uuid := tests.cp_asset('exercises/' || tests.cp_key('push-up') || '/neutral/poster-v01.webp');
  v_hidden uuid;
  v_loose uuid := tests.cp_asset('exercises/ex-0003/neutral/poster-v01.webp');
begin
  v_hidden := tests.cp_asset('exercises/' || v_draft_key || '/neutral/poster-v01.webp');
  insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at) values
    (tests.cp_exercise('push-up'), 'neutral', 'poster', v_bound, now()),
    (v_draft_ex, 'neutral', 'poster', v_hidden, now());
  insert into storage.objects (bucket_id, name) values
    ('exercise-media', 'exercises/' || v_key || '/neutral/poster-v01.webp'),
    ('exercise-media', 'exercises/' || v_draft_key || '/neutral/poster-v01.webp'),
    ('exercise-media', 'exercises/ex-0003/neutral/poster-v01.webp');
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.exercise_media_slots), 1::bigint, 'T-273 only the slot of a published exercise is readable');
  return next is((select count(*) from public.media_assets where id = v_bound), 1::bigint, 'T-273 its asset is readable');
  return next is((select count(*) from public.media_assets where id in (v_hidden, v_loose)), 0::bigint,
    'T-273 a draft-bound or unbound asset stays unreadable');
  return next results_eq($q$select name from storage.objects where bucket_id = 'exercise-media' and name like 'exercises/ex-%' order by name$q$,
    array['exercises/' || v_key || '/neutral/poster-v01.webp'], 'T-273 Storage serves only the slotted file of a published exercise');
  return next throws_ok(format('insert into public.exercise_media_slots (exercise_id, model_variant, media_role, media_asset_id, approved_at) values (%L, ''male'', ''poster'', %L, now())',
      tests.cp_exercise('push-up'), v_loose), '42501', null, 'T-273 authenticated cannot bind media');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.exercise_media_slots', '42501', null, 'T-273 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-274: M7, the slot import ------------------------------------------------------------------------------------------------
create or replace function tests.test_t274_slot_import() returns setof text language plpgsql as $$
declare
  v_pair jsonb := jsonb_build_array(tests.cp_slot('push-up', 'neutral', 'poster'), tests.cp_slot('push-up', 'neutral', 'primary_video'));
begin
  return next is(tests.cp_import_slots(v_pair, true), 'slots created=2 updated=0 skipped=0 unbound=0', 'T-274 the dry run plans two binds');
  return next is((select count(*) from public.exercise_media_slots) + (select count(*) from public.media_assets where object_path like 'exercises/ex-%'),
    0::bigint, 'T-274 the dry run wrote no slot and no asset');
  return next is(tests.cp_import_slots(v_pair), 'slots created=2 updated=0 skipped=0 unbound=0', 'T-274 the real run binds both');
  return next is((select count(*) from public.media_assets where object_path like 'exercises/ex-0002/neutral/%' and license_kind = 'azm_proprietary'),
    2::bigint, 'T-274 the import created the two proprietary asset rows');
  return next is(tests.cp_import_slots(v_pair), 'slots created=0 updated=0 skipped=2 unbound=0', 'T-274 the replay is skipped');
  return next is(tests.cp_import_slots(jsonb_build_array(tests.cp_slot('push-up', 'neutral', 'poster', '2026-10-30T12:00:00Z'))),
    'slots created=0 updated=1 skipped=0 unbound=1', 'T-274 a re-approval is an update and an absent slot is unbound');
  return next is((select count(*) from public.media_assets where object_path = 'exercises/ex-0002/neutral/primary_video-v01.mp4'), 1::bigint,
    'T-274 the unbound asset row is kept for audit');
  return next throws_like(format('select tests.cp_import_slots(%L, true)', jsonb_build_array(tests.cp_slot('push-up', 'male', 'primary_video'))),
    '%MEDIA_POSTER_MISSING%', 'T-274 a video without a poster is refused');
  return next throws_like(format('select tests.cp_import_slots(%L, true)', jsonb_build_array(
      tests.cp_slot('push-up', 'neutral', 'poster', p_path => 'exercises/push-up/neutral/poster-v01.webp'))),
    '%CONTENT_IMPORT_INVALID: slots whose asset path%', 'T-274 a path outside exercises/<media_key>/... is refused');
  return next throws_like(format('select tests.cp_import_slots(%L, true)', jsonb_build_array(tests.cp_slot('push-up', 'neutral', 'poster', p_rights => ''))),
    '%CONTENT_IMPORT_INVALID: malformed slots%', 'T-274 a slot without a rights reference is refused');
  return next throws_like(format('select tests.cp_import_slots(%L, true)', jsonb_build_array(tests.cp_slot('push-up', 'neutral', 'poster') - 'approved_at')),
    '%CONTENT_IMPORT_INVALID: malformed slots%', 'T-274 a slot without an approval date is refused');
  perform tests.make_exercise_release('t274-draft');
  return next throws_like(format('select tests.cp_import_slots(%L, true)', jsonb_build_array(tests.cp_slot('t274-draft', 'neutral', 'poster'))),
    '%CONTENT_REFERENCE_MISSING%', 'T-274 an exercise with no published release is refused');
end $$;

-- T-275: M8, a re-released exercise re-releases its workouts and programmes (DOC7-F01) --------------------------------
create or replace function tests.test_t275_exercise_rerelease_cascades() returns setof text language plpgsql as $$
declare
  v_ex jsonb := tests.v2_entry('t275-move');
  v_w1 jsonb := tests.workout_entry('t275-uses', 't275-move');
  v_w2 jsonb := tests.workout_entry('t275-other', 'bodyweight-squat');
  v_p jsonb := tests.program_entry('t275-prog', 't275-uses');
  v_payload jsonb;
begin
  perform private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(v_ex), false, false);
  v_payload := tests.program_payload(jsonb_build_array(v_w1, v_w2), jsonb_build_array(v_p));
  perform private.import_program_catalog(tests.program_manifest(), v_payload, false, false);
  return next is((select detail from private.import_program_catalog(tests.program_manifest(), v_payload, true, false) where scope = 'summary'),
    'workouts created=0 updated=0 skipped=2; programs created=0 updated=0 skipped=1; blocked=0',
    'T-275 unchanged content replays skipped');
  -- Re-release the exercise (a new name) under the flag, as CNT6 step 1 will.
  perform private.import_exercise_catalog(tests.content_manifest(),
    jsonb_build_array(jsonb_set(v_ex, '{translations,en,name}', '"t275 renamed"')), false, true);
  return next is((select release_number from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
                  where x.slug = 't275-move' and r.status = 'published'), 2, 'T-275 the exercise is now release 2');
  return next is((select string_agg(item || ':' || action, ',' order by item) from private.import_program_catalog(tests.program_manifest(), v_payload, true, false)
                  where scope in ('workout', 'program')),
    't275-other:skipped,t275-prog:blocked,t275-uses:blocked',
    'T-275 without the flag the workout using it and its programme are blocked (no longer skipped onto the retired release)');
  return next is((select detail from private.import_program_catalog(tests.program_manifest(), v_payload, false, true) where scope = 'summary' and item = 'plan'),
    'workouts created=0 updated=1 skipped=1; programs created=0 updated=1 skipped=0; blocked=0',
    'T-275 with the flag the workout and its programme are re-released, the other workout is skipped');
  return next is((select er.release_number from public.workout_items i
                  join public.workout_blocks b on b.id = i.workout_block_id
                  join public.workout_releases wr on wr.id = b.workout_release_id and wr.status = 'published'
                  join public.workouts w on w.id = wr.workout_id and w.slug = 't275-uses'
                  join public.exercise_releases er on er.id = i.exercise_release_id), 2,
    'T-275 the new workout release points at exercise release 2');
  return next is((select count(*) from public.program_days d join public.program_releases pr on pr.id = d.program_release_id and pr.status = 'published'
                  join public.programs p on p.id = pr.program_id and p.slug = 't275-prog'
                  join public.workout_releases wr on wr.id = d.workout_release_id and wr.status = 'published'), 1::bigint,
    'T-275 the new programme release schedules the new workout release');
  return next is((select detail from private.import_program_catalog(tests.program_manifest(), v_payload, true, false) where scope = 'summary'),
    'workouts created=0 updated=0 skipped=2; programs created=0 updated=0 skipped=1; blocked=0', 'T-275 the replay is skipped again');
end $$;

-- T-276: M8, the fingerprint and the invariant on the seeded catalog ------------------------------------------------------
create or replace function tests.test_t276_fingerprint_invariant() returns setof text language plpgsql as $$
begin
  return next is((select count(*) from public.workout_items i
                  join public.workout_blocks b on b.id = i.workout_block_id
                  join public.workout_releases wr on wr.id = b.workout_release_id and wr.status = 'published'
                  join public.exercise_releases er on er.id = i.exercise_release_id
                  where er.status <> 'published'), 0::bigint,
    'T-276 no published workout points at a retired exercise release (DOC7-F01)');
  return next is((select count(*) from public.workout_releases wr where wr.status = 'published'
                  and not (private.workout_release_canonical(wr.id) #> '{blocks,0,items,0}' ? 'exercise_release_number')), 0::bigint,
    'T-276 every published workout fingerprint carries the exercise release number');
  return next is((select count(*) from public.workout_releases wr where wr.status = 'published'
                  and private.workout_release_canonical(wr.id) #>> '{blocks,0,items,0,exercise_release_number}' is null), 0::bigint,
    'T-276 the number resolves for every published workout');
  return next is((select provolatile::text from pg_proc where oid = 'private.workout_payload_canonical(jsonb)'::regprocedure), 's',
    'T-276 the payload canonical shape is stable (it reads the published exercise release)');
end $$;

-- T-277: M9, search_text -----------------------------------------------------------------------------------------------------
create or replace function tests.test_t277_search_text() returns setof text language plpgsql as $$
declare
  v_rel uuid;
  v_query text := private.search_normalize('سكوات');
begin
  return next is(private.search_normalize('تَمارِينُ  البَطْن'), 'تمارين البطن', 'T-277 tashkīl removed and spaces collapsed');
  return next is(private.search_normalize('تمـــرين'), 'تمرين', 'T-277 tatweel removed');
  return next is(private.search_normalize('أإآ مستشفى تمرينة'), 'ااا مستشفي تمرينه', 'T-277 alef forms, alef maqsura and taa marbuta folded');
  return next is(private.search_normalize('  Plank HOLD '), 'plank hold', 'T-277 Latin lower-cased and trimmed');
  return next is((select count(*) from public.exercise_translations t
                  where t.search_text <> private.exercise_search_text(t.name, t.summary, t.search_aliases)), 0::bigint,
    'T-277 every translation''s search_text is the normalised name, summary and aliases');
  return next is((select count(*) from public.exercise_translations where search_text = ''), 0::bigint, 'T-277 the backfill left no empty search_text');
  perform private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(tests.v2_entry('t277-move')), false, false);
  return next ok((select search_text like '%اسم بديل%' from public.exercise_translations
                  where exercise_release_id = tests.published_exercise('t277-move') and locale = 'ar'),
    'T-277 the import writes search_text with the aliases');
  v_rel := tests.published_exercise('push-up');
  return next throws_like(format('update public.exercise_translations set search_text = ''x'' where exercise_release_id = %L', v_rel),
    '%RELEASE_IMMUTABLE%', 'T-277 search_text of a published release never changes');
  perform tests.as_user(tests.user_a());
  return next ok((select count(*) from public.exercise_translations where locale = 'ar'
                  and search_text ilike '%' || v_query || '%') >= 1,
    'T-277 authenticated filters on search_text with the normalised query');
  perform tests.as_postgres();
end $$;
