-- Covers: T-050, T-051, T-052, T-053, T-054 (docs/architecture/DATA_MODEL.md release transition rules). Runs as postgres.

create or replace function tests.test_t050_release_state_machine() returns setof text language plpgsql as $$
declare
  v_pub uuid := tests.make_exercise_release('t050-published');
  v_draft uuid := tests.make_exercise_release('t050-draft');
begin
  update public.exercise_releases set status = 'published' where id = v_pub;
  return next throws_ok(format($q$update public.exercise_releases set difficulty = 'advanced' where id = %L$q$, v_pub),
    'P0001', 'RELEASE_IMMUTABLE', 'T-050 a published column cannot change');
  return next lives_ok(format($q$update public.exercise_releases set status = 'retired' where id = %L$q$, v_pub), 'T-050 published -> retired');
  return next ok((select retired_at is not null from public.exercise_releases where id = v_pub), 'T-050 retired_at is stamped');
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_pub),
    'P0001', 'RELEASE_IMMUTABLE', 'T-050 retired is terminal');
  return next throws_ok(format('delete from public.exercise_releases where id = %L', v_pub),
    'P0001', 'RELEASE_IMMUTABLE', 'T-050 a non-draft release cannot be deleted');
  return next throws_ok(format($q$update public.exercise_releases set status = 'retired' where id = %L$q$, v_draft),
    'P0001', 'RELEASE_TRANSITION_INVALID', 'T-050 draft -> retired is invalid');
  return next lives_ok(format('delete from public.exercise_releases where id = %L', v_draft), 'T-050 a draft can be deleted');
  return next is((select count(*) from public.exercise_translations where exercise_release_id = v_draft), 0::bigint, 'T-050 draft children cascade');
end $$;

create or replace function tests.test_t051_published_children_immutable() returns setof text language plpgsql as $$
declare
  v_pub uuid := tests.make_exercise_release('t051-published');
begin
  update public.exercise_releases set status = 'published' where id = v_pub;
  return next throws_ok(format($q$insert into public.exercise_equipment (exercise_release_id, equipment_id, requirement) values (%L, '20000000-0000-4000-8000-000000000001', 'optional')$q$, v_pub),
    'P0001', 'RELEASE_IMMUTABLE', 'T-051 cannot add a child to a published release');
  return next throws_ok(format($q$update public.exercise_translations set name = 'x' where exercise_release_id = %L$q$, v_pub),
    'P0001', 'RELEASE_IMMUTABLE', 'T-051 cannot update a child of a published release');
  return next throws_ok(format('delete from public.exercise_muscles where exercise_release_id = %L', v_pub),
    'P0001', 'RELEASE_IMMUTABLE', 'T-051 cannot delete a child of a published release');
end $$;

create or replace function tests.test_t052_publish_validations() returns setof text language plpgsql as $$
declare
  v_no_tr uuid := tests.make_exercise_release('t052-no-translations', false, true, true);
  v_no_muscle uuid := tests.make_exercise_release('t052-no-muscle', true, false, true);
  v_no_media uuid := tests.make_exercise_release('t052-no-media', true, true, false);
  v_draft_ex uuid := tests.make_exercise_release('t052-draft-ex');
  v_w uuid;
  v_w2 uuid;
  v_p uuid;
  v_second uuid;
  v_asset uuid;
begin
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_no_tr),
    'P0001', 'RELEASE_PUBLISH_BLOCKED', 'T-052 missing approved translations block publishing');
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_no_muscle),
    'P0001', 'RELEASE_PUBLISH_BLOCKED', 'T-052 a missing primary muscle blocks publishing');
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_no_media),
    'P0001', 'RELEASE_PUBLISH_BLOCKED', 'T-052 missing media blocks publishing');
  v_w := tests.make_workout_release('t052-workout-draft-ex', v_draft_ex);
  return next throws_ok(format($q$update public.workout_releases set status = 'published' where id = %L$q$, v_w),
    'P0001', 'RELEASE_PUBLISH_BLOCKED', 'T-052 a workout with an unpublished exercise cannot publish');
  v_w2 := tests.make_workout_release('t052-workout-unpublished', tests.release_squat());
  v_p := tests.make_program_release('t052-program', v_w2);
  return next throws_ok(format($q$update public.program_releases set status = 'published' where id = %L$q$, v_p),
    'P0001', 'RELEASE_PUBLISH_BLOCKED', 'T-052 a program with an unpublished workout cannot publish');
  insert into public.exercise_releases (exercise_id, release_number, difficulty, impact, noise, space, per_side)
  -- CNT6: the next release number, because development holds the squat's v2 release 2 (RFC-0009 §D.4).
  values (tests.exercise_squat(), (select max(release_number) + 1 from public.exercise_releases where exercise_id = tests.exercise_squat()),
          'beginner', 'none', 'quiet', 'mat', false) returning id into v_second;
  insert into public.exercise_translations (exercise_release_id, locale, name, instruction_steps, source_kind, approved_by, approved_at) values
    (v_second, 'ar', 'سكوات 2', array['خطوة'], 'authored', 'tests', now()),
    (v_second, 'en', 'Squat 2', array['step'], 'authored', 'tests', now());
  insert into public.exercise_muscles (exercise_release_id, muscle_group_id, role) values (v_second, '30000000-0000-4000-8000-000000000008', 'primary');
  insert into public.media_assets (storage_provider, placeholder_key, media_kind, mime_type, license_kind)
  values ('bundled_placeholder', 'ph_t052_second', 'image', 'image/png', 'development_placeholder') returning id into v_asset;
  insert into public.exercise_media (exercise_release_id, media_asset_id, media_role) values (v_second, v_asset, 'primary_image');
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_second),
    '23505', null, 'T-052 a second published release for one identity violates the partial unique index');
end $$;

create or replace function tests.test_t053_placeholder_environment_guard() returns setof text language plpgsql as $$
declare
  v_rel uuid := tests.make_exercise_release('t053-placeholder');
begin
  update private.runtime_config set value = 'production' where key = 'environment';
  return next throws_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_rel),
    'P0001', 'PLACEHOLDER_MEDIA_FORBIDDEN', 'T-053 placeholder media cannot publish in production');
  update private.runtime_config set value = 'development' where key = 'environment';
  return next lives_ok(format($q$update public.exercise_releases set status = 'published' where id = %L$q$, v_rel),
    'T-053 placeholder media publishes in development');
end $$;

create or replace function tests.test_t054_release_events_logged() returns setof text language plpgsql as $$
declare
  v_rel uuid := tests.make_exercise_release('t054-events');
begin
  update public.exercise_releases set status = 'published' where id = v_rel;
  update public.exercise_releases set status = 'retired' where id = v_rel;
  return next results_eq(
    format($q$select coalesce(from_status::text, 'none') || '>' || to_status::text from private.release_events where release_id = %L order by id$q$, v_rel),
    array['none>draft', 'draft>published', 'published>retired'],
    'T-054 every transition is logged');
  return next is((select release_kind from private.release_events where release_id = v_rel limit 1), 'exercise', 'T-054 the release kind is recorded');
end $$;
