-- Covers: T-361 to T-366 (MED1, RFC-0011 §C.3 MED-M1, migration 20261105120001; D-061). RFC-0011's test plan puts
-- them "after the §F.6 block" (T-347..T-360, 2900_restart_program.sql).
-- Helpers `tests.ms_*` are plpgsql; every subject is synthetic, so the tests do not depend on the imported curation.

create or replace function tests.ms_manifest() returns jsonb language sql immutable as $$
  select jsonb_build_object('content_version', 'test', 'change_note', 'pgTAP MED1')
$$;

-- A published synthetic workout (one squat item); listed for free workouts when p_listed. Its workout id.
create or replace function tests.ms_workout(p_slug text, p_listed boolean default false) returns uuid language plpgsql as $$
declare
  v_rel uuid := tests.make_workout_release(p_slug, tests.release_squat());
  v_w uuid := (select workout_id from public.workout_releases where id = v_rel);
begin
  update public.workout_releases set status = 'published', estimated_duration_seconds = 600 where id = v_rel;
  if p_listed then
    insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order)
    values (v_w, 'core', 'advanced',
            (select coalesce(max(l.sort_order), 0) + 1 from public.free_workout_listings l where l.focus = 'core' and l.difficulty = 'advanced'));
  end if;
  return v_w;
end $$;

-- A published synthetic programme scheduling p_workout's published release; listed in family p_family when given.
create or replace function tests.ms_program(p_slug text, p_workout uuid, p_family text default null) returns uuid language plpgsql as $$
declare
  v_rel uuid := tests.make_program_release(p_slug,
    (select r.id from public.workout_releases r where r.workout_id = p_workout and r.status = 'published'));
  v_p uuid := (select program_id from public.program_releases where id = v_rel);
begin
  update public.program_releases set status = 'published' where id = v_rel;
  if p_family is not null then
    insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order)
    values (v_p, p_family, (array['beginner', 'intermediate', 'advanced'])[(select count(*) from public.program_listings where family_key = p_family) + 1]::public.fitness_level, 'full_body', 'week_grid',
            (select coalesce(max(l.sort_order), 0) + 1 from public.program_listings l));
  end if;
  return v_p;
end $$;

-- A synthetic section on the search surface, listed unless p_listed is false.
create or replace function tests.ms_section(p_key text, p_listed boolean default true) returns uuid language plpgsql as $$
declare
  v_id uuid;
begin
  insert into public.content_sections (key, surface, layout, sort_order, unlisted_at)
  values (p_key, 'search', 'banner',
          (select coalesce(max(s.sort_order), 0) + 1 from public.content_sections s where s.surface = 'search' and s.parent_section_id is null),
          case when p_listed then null else now() end)
  returning id into v_id;
  return v_id;
end $$;

-- An image asset row at p_path (as postgres).
create or replace function tests.ms_asset(p_path text, p_kind public.media_kind default 'image') returns uuid language plpgsql as $$
declare
  v_id uuid;
begin
  insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference)
  values ('supabase_storage', 'exercise-media', p_path, p_kind, case when p_kind = 'video' then 'video/mp4' else 'image/webp' end,
          'azm_proprietary', 'AZM-MEDIA-RIGHTS-TEST')
  returning id into v_id;
  return v_id;
end $$;

-- A content slot entry of the manifest's `content` block.
create or replace function tests.ms_entry(p_kind text, p_name text, p_role text default 'hero', p_variant text default 'neutral',
  p_approved text default '2026-11-05T12:00:00Z', p_path text default null, p_rights text default 'AZM-MEDIA-RIGHTS-TEST')
returns jsonb language plpgsql as $$
begin
  return jsonb_build_object(p_kind, p_name, 'model_variant', p_variant, 'media_role', p_role, 'approved_at', p_approved,
    'asset', jsonb_build_object(
      'object_path', coalesce(p_path, 'content/' || p_kind || '/' || p_name || '/' || p_variant || '/' || p_role || '-v01.webp'),
      'media_kind', 'image', 'mime_type', 'image/webp', 'rights_reference', p_rights));
end $$;

create or replace function tests.ms_import(p_content jsonb, p_dry_run boolean default false) returns text language plpgsql as $$
begin
  return (select detail from private.import_content_media_slots(tests.ms_manifest(), jsonb_build_object('content', p_content), p_dry_run)
          where scope = 'summary');
end $$;

create or replace function tests.ms_insert_sql(p_column text, p_subject uuid, p_asset uuid, p_role text default 'hero',
  p_variant text default 'neutral') returns text language sql immutable as $$
  select format('insert into public.content_media_slots (%I, media_role, model_variant, media_asset_id, approved_at) values (%L, %L, %L, %L, now())',
    p_column, p_subject, p_role, p_variant, p_asset)
$$;

-- The count p_sql returns for the current role, or 0 when the role may not read the table at all.
create or replace function tests.ms_count_or_zero(p_sql text) returns bigint language plpgsql as $$
declare
  v_n bigint;
begin
  execute p_sql into v_n;
  return v_n;
exception when insufficient_privilege then
  return 0;
end $$;

-- T-361: table constraints -------------------------------------------------------------------------------------------------------
create or replace function tests.test_t361_content_slot_constraints() returns setof text language plpgsql as $$
declare
  v_w uuid := tests.ms_workout('t361-w', true);
  v_s uuid := tests.ms_section('t361-s');
  v_hero uuid := tests.ms_asset('content/workout/t361-w/neutral/hero-v01.webp');
begin
  return next throws_ok(format('insert into public.content_media_slots (media_role, media_asset_id, approved_at) values (''hero'', %L, now())', v_hero),
    '23514', null, 'T-361 a slot without a subject is refused');
  return next throws_ok(format('insert into public.content_media_slots (workout_id, section_id, media_role, media_asset_id, approved_at) values (%L, %L, ''hero'', %L, now())',
      v_w, v_s, v_hero), '23514', null, 'T-361 a slot with two subjects is refused');
  return next throws_ok(format('insert into public.content_media_slots (workout_id, media_role, media_asset_id) values (%L, ''hero'', %L)', v_w, v_hero),
    '23502', null, 'T-361 approved_at is required');
  return next lives_ok(tests.ms_insert_sql('workout_id', v_w, v_hero), 'T-361 one workout hero binds (model_variant defaults to neutral)');
  return next throws_ok(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/workout/t361-w/neutral/hero-v02.webp')),
    '23505', null, 'T-361 one slot per subject, role and variant');
  return next lives_ok(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/workout/t361-w/female/hero-v01.webp'), 'hero', 'female'),
    'T-361 another variant of the same role binds');
  return next throws_ok(format('delete from public.media_assets where id = %L', v_hero), '23503', null, 'T-361 a bound asset cannot be deleted');
end $$;

-- T-362: the check trigger and the path convention -----------------------------------------------------------------------------
create or replace function tests.test_t362_content_slot_check() returns setof text language plpgsql as $$
declare
  v_w uuid := tests.ms_workout('t362-w', true);
  v_other uuid := tests.ms_workout('t362-other', true);
  v_p uuid := tests.ms_program('t362-p', v_w, 't362-family');
  v_placeholder uuid;
begin
  insert into public.media_assets (storage_provider, placeholder_key, media_kind, mime_type, license_kind)
  values ('bundled_placeholder', 'ph_t362', 'image', 'image/png', 'development_placeholder') returning id into v_placeholder;
  return next throws_like(tests.ms_insert_sql('workout_id', v_w, v_placeholder), '%MEDIA_SLOT_INVALID%',
    'T-362 a development placeholder (wrong licence, no rights reference) cannot be bound');
  return next throws_ok($q$insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind)
      values ('supabase_storage', 'exercise-media', 'content/workout/t362-w/neutral/banner-v01.webp', 'image', 'image/webp', 'azm_proprietary')$q$,
    '23514', null, 'T-362 a proprietary asset without a rights reference cannot exist (S11), so none reaches a slot');
  return next throws_like(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/workout/t362-other/neutral/hero-v01.webp')),
    '%MEDIA_SLOT_INVALID%', 'T-362 another workout''s path is refused');
  return next throws_like(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/workout/t362-w/neutral/banner-v01.webp')),
    '%MEDIA_SLOT_INVALID%', 'T-362 a path of another role is refused');
  return next throws_like(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/workout/t362-w/male/hero-v01.webp')),
    '%MEDIA_SLOT_INVALID%', 'T-362 a path of another variant is refused');
  return next throws_like(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/program/t362-w/neutral/hero-v01.webp')),
    '%MEDIA_SLOT_INVALID%', 'T-362 a path of another subject kind is refused');
  return next throws_like(tests.ms_insert_sql('program_id', v_p, tests.ms_asset('exercises/ex-0002/neutral/poster-v01.webp')),
    '%MEDIA_SLOT_INVALID%', 'T-362 an exercise path is refused');
  return next throws_ok($q$select tests.ms_asset('content/workout/t362-w/neutral/hero-v01.mp4', 'video')$q$, '23514', null,
    'T-362 the widened path check refuses a non-webp content path');
  return next throws_ok($q$select tests.ms_asset('content/workout/t362-w/neutral/hero-v1.webp')$q$, '23514', null,
    'T-362 and a malformed version');
  -- A video asset at a valid content path cannot be built (the path check wants .webp); assert the trigger alone.
  alter table public.media_assets drop constraint media_assets_object_path_convention_ck;
  return next throws_like(tests.ms_insert_sql('workout_id', v_w, tests.ms_asset('content/workout/t362-w/neutral/row_image-v01.webp', 'video'), 'row_image'),
    '%MEDIA_SLOT_INVALID%', 'T-362 a video asset is refused for an image role');
  return next lives_ok(tests.ms_insert_sql('program_id', v_p, tests.ms_asset('content/program/t362-p/neutral/hero-v01.webp')),
    'T-362 a programme hero at its own slug binds');
  return next lives_ok(tests.ms_insert_sql('program_id', v_p, tests.ms_asset('content/program/t362-family/neutral/banner-v01.webp'), 'banner'),
    'T-362 a programme also binds at its listing''s family key (MED1-D02)');
  return next lives_ok(tests.ms_insert_sql('workout_id', v_other, tests.ms_asset('content/workout/t362-other/neutral/card_figure-v01.webp'), 'card_figure'),
    'T-362 a card figure at the workout''s own path binds');
end $$;

-- T-363: RLS on the slots ---------------------------------------------------------------------------------------------------------
create or replace function tests.test_t363_content_slot_rls() returns setof text language plpgsql as $$
declare
  v_listed uuid := tests.ms_workout('t363-listed', true);
  v_scheduled uuid := tests.ms_workout('t363-scheduled');
  v_hidden uuid := tests.ms_workout('t363-hidden');
  v_prog uuid := tests.ms_program('t363-prog', v_scheduled, 't363-family');
  v_unlisted_prog uuid := tests.ms_program('t363-unlisted-prog', v_scheduled);
  v_sec uuid := tests.ms_section('t363-sec');
  v_hidden_sec uuid := tests.ms_section('t363-hidden-sec', false);
  v_male uuid;
begin
  -- The unlisted programme schedules t363-scheduled too, so that workout stays visible after t363-prog is unlisted.
  perform tests.ms_import(jsonb_build_array(
    tests.ms_entry('workout', 't363-listed'), tests.ms_entry('workout', 't363-scheduled'), tests.ms_entry('workout', 't363-hidden'),
    tests.ms_entry('program', 't363-prog'), tests.ms_entry('program', 't363-unlisted-prog'),
    tests.ms_entry('section', 't363-sec', 'banner'), tests.ms_entry('section', 't363-hidden-sec', 'banner')));
  v_male := tests.ms_asset('content/workout/t363-listed/male/hero-v01.webp');
  perform tests.as_user(tests.user_a());
  return next is((select string_agg(coalesce(w.slug, p.slug, s.key), ',' order by coalesce(w.slug, p.slug, s.key))
                  from public.content_media_slots c
                  left join public.workouts w on w.id = c.workout_id
                  left join public.programs p on p.id = c.program_id
                  left join public.content_sections s on s.id = c.section_id),
    't363-listed,t363-prog,t363-scheduled,t363-sec',
    'T-363 authenticated reads the slots of a listed workout, a workout of a published programme, a listed programme and a listed section only');
  return next throws_ok(tests.ms_insert_sql('workout_id', v_listed, v_male, 'hero', 'male'),
    '42501', null, 'T-363 authenticated cannot bind media');
  return next throws_ok('delete from public.content_media_slots', '42501', null, 'T-363 authenticated cannot unbind media');
  perform tests.as_postgres();
  update public.free_workout_listings set unlisted_at = now() where workout_id = v_listed;
  update public.program_listings set unlisted_at = now() where program_id = v_prog;
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.content_media_slots where workout_id = v_listed or program_id = v_prog), 0::bigint,
    'T-363 unlisting a workout or a programme hides its slots');
  return next is((select count(*) from public.content_media_slots where workout_id = v_scheduled), 1::bigint,
    'T-363 a workout of a published programme stays visible without a listing');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.content_media_slots', '42501', null, 'T-363 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-364: the bound asset and its Storage object ------------------------------------------------------------------------------------
create or replace function tests.test_t364_content_slot_assets() returns setof text language plpgsql as $$
declare
  v_listed uuid := tests.ms_workout('t364-listed', true);
  v_hidden uuid := tests.ms_workout('t364-hidden');
  v_loose uuid := tests.ms_asset('content/workout/t364-listed/female/hero-v01.webp');
begin
  perform tests.ms_import(jsonb_build_array(tests.ms_entry('workout', 't364-listed'), tests.ms_entry('workout', 't364-hidden')));
  insert into storage.objects (bucket_id, name) values
    ('exercise-media', 'content/workout/t364-listed/neutral/hero-v01.webp'),
    ('exercise-media', 'content/workout/t364-hidden/neutral/hero-v01.webp'),
    ('exercise-media', 'content/workout/t364-listed/female/hero-v01.webp');
  perform tests.as_user(tests.user_a());
  return next is((select string_agg(object_path, ',' order by object_path) from public.media_assets where object_path like 'content/%'),
    'content/workout/t364-listed/neutral/hero-v01.webp', 'T-364 only the asset bound by a visible slot is readable');
  return next results_eq($q$select name from storage.objects where bucket_id = 'exercise-media' and name like 'content/%' order by name$q$,
    array['content/workout/t364-listed/neutral/hero-v01.webp'],
    'T-364 Storage serves only that file (hidden-bound and unbound files stay unreadable)');
  return next is((select count(*) from public.media_assets where id = v_loose), 0::bigint, 'T-364 an unbound asset is unreadable');
  perform tests.as_anon();
  return next is(tests.ms_count_or_zero($q$select count(*) from public.media_assets where object_path like 'content/%'$q$), 0::bigint,
    'T-364 anon reads no asset');
  return next is(tests.ms_count_or_zero($q$select count(*) from storage.objects where bucket_id = 'exercise-media' and name like 'content/%'$q$), 0::bigint,
    'T-364 anon reads no Storage object');
  perform tests.as_postgres();
  return next is((select count(*) from pg_policies where schemaname = 'public' and tablename = 'media_assets' and cmd = 'SELECT'), 1::bigint,
    'T-364 media_assets keeps one select policy (advisor 0006)');
  return next is((select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'exercise_media_select_slotted'), 1::bigint,
    'T-364 Storage keeps one slotted policy, widened');
end $$;

-- T-365: the import ---------------------------------------------------------------------------------------------------------------------
create or replace function tests.test_t365_content_slot_import() returns setof text language plpgsql as $$
declare
  v_w uuid := tests.ms_workout('t365-w', true);
  v_p1 uuid := tests.ms_program('t365-beginner', v_w, 't365-family');
  v_p2 uuid := tests.ms_program('t365-intermediate', v_w, 't365-family');
  v_s uuid := tests.ms_section('t365-s');
  v_set jsonb := jsonb_build_array(
    tests.ms_entry('workout', 't365-w'),
    tests.ms_entry('program', 't365-beginner', p_path => 'content/program/t365-family/neutral/hero-v01.webp'),
    tests.ms_entry('program', 't365-intermediate', p_path => 'content/program/t365-family/neutral/hero-v01.webp'),
    tests.ms_entry('section', 't365-s', 'banner'));
begin
  return next is(tests.ms_import('[]'::jsonb), 'content slots created=0 updated=0 skipped=0 unbound=0',
    'T-365 the committed empty payload binds nothing');
  return next is(tests.ms_import(v_set, true), 'content slots created=4 updated=0 skipped=0 unbound=0', 'T-365 the dry run plans four binds');
  return next is((select count(*) from public.content_media_slots) + (select count(*) from public.media_assets where object_path like 'content/%'),
    0::bigint, 'T-365 the dry run wrote no slot and no asset');
  return next is(tests.ms_import(v_set), 'content slots created=4 updated=0 skipped=0 unbound=0', 'T-365 the real run binds all four');
  return next is((select count(*) from public.media_assets where object_path like 'content/%' and license_kind = 'azm_proprietary'), 3::bigint,
    'T-365 three proprietary asset rows: one family hero bound by both levels');
  return next is((select count(distinct media_asset_id) from public.content_media_slots where program_id in (v_p1, v_p2)), 1::bigint,
    'T-365 both family levels bind the same asset');
  return next is(tests.ms_import(v_set), 'content slots created=0 updated=0 skipped=4 unbound=0', 'T-365 the replay is skipped');
  return next is(tests.ms_import(jsonb_build_array(
      tests.ms_entry('workout', 't365-w', p_approved => '2026-11-06T12:00:00Z'),
      tests.ms_entry('section', 't365-s', 'banner', p_path => 'content/section/t365-s/neutral/banner-v02.webp'))),
    'content slots created=0 updated=2 skipped=0 unbound=2', 'T-365 a re-approval and a new file version are updates; absent slots are unbound');
  return next is((select count(*) from public.media_assets where object_path = 'content/program/t365-family/neutral/hero-v01.webp'), 1::bigint,
    'T-365 the unbound asset row is kept for audit');
  return next is((select a.object_path from public.content_media_slots c join public.media_assets a on a.id = c.media_asset_id where c.section_id = v_s),
    'content/section/t365-s/neutral/banner-v02.webp', 'T-365 the section now binds v02');
  return next is(tests.ms_import('[]'::jsonb, true), 'content slots created=0 updated=0 skipped=0 unbound=2',
    'T-365 an empty payload would unbind the rest (dry run)');
end $$;

-- T-366: import refusals ----------------------------------------------------------------------------------------------------------------
create or replace function tests.test_t366_content_slot_import_refusals() returns setof text language plpgsql as $$
declare
  v_w uuid := tests.ms_workout('t366-w', true);
begin
  perform tests.ms_section('t366-s');
  return next throws_like($q$select * from private.import_content_media_slots(tests.ms_manifest(), '{"slots": []}'::jsonb, true)$q$,
    '%CONTENT_IMPORT_INVALID: a manifest object and a payload with a content array%', 'T-366 a payload without a content array is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-w') || '{"section": "t366-s"}'::jsonb)),
    '%CONTENT_IMPORT_INVALID: malformed content slots%', 'T-366 an entry with two subjects is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-w', p_rights => ''))),
    '%CONTENT_IMPORT_INVALID: malformed content slots%', 'T-366 an entry without a rights reference is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(jsonb_set(tests.ms_entry('workout', 't366-w'), '{asset,media_kind}', '"video"'))),
    '%CONTENT_IMPORT_INVALID: malformed content slots%', 'T-366 a video asset is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-w', 'poster'))),
    '%CONTENT_IMPORT_INVALID: malformed content slots%', 'T-366 an exercise role is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-w') - 'approved_at')),
    '%CONTENT_IMPORT_INVALID: malformed content slots%', 'T-366 an entry without an approval date is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-w'), tests.ms_entry('workout', 't366-w'))),
    '%CONTENT_IMPORT_INVALID: duplicate content slot%', 'T-366 a duplicate slot is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-missing'))),
    '%CONTENT_REFERENCE_MISSING%', 'T-366 an unknown workout is refused');
  perform tests.make_workout_release('t366-draft', tests.release_squat());
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('workout', 't366-draft'))),
    '%CONTENT_REFERENCE_MISSING%', 'T-366 a workout with only a draft is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(tests.ms_entry('section', 't366-nope', 'banner'))),
    '%CONTENT_REFERENCE_MISSING%', 'T-366 an unknown section is refused');
  return next throws_like(format('select tests.ms_import(%L, true)', jsonb_build_array(
      tests.ms_entry('workout', 't366-w', p_path => 'content/workout/t366-s/neutral/hero-v01.webp'))),
    '%CONTENT_IMPORT_INVALID: content slots whose asset path%', 'T-366 a path naming another subject is refused');
  perform tests.as_user(tests.user_a());
  return next throws_ok($q$select * from private.import_content_media_slots('{}'::jsonb, '{"content": []}'::jsonb, true)$q$, '42501', null,
    'T-366 authenticated cannot run the import');
  perform tests.as_postgres();
  return next ok(not has_function_privilege('authenticated', 'private.content_media_slot_check()', 'EXECUTE'),
    'T-366 the check trigger function is not executable by a client role');
end $$;
