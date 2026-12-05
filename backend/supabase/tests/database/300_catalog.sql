-- Covers: T-010, T-011, T-012, T-013, T-014 (docs/architecture/ACCESS_MATRIX.md).

create or replace function tests.test_t010_release_visibility() returns setof text language plpgsql as $$
declare
  v_draft uuid;
  v_retired uuid;
begin
  v_draft := tests.make_exercise_release('draft-only-exercise');
  v_retired := tests.make_exercise_release('retired-exercise');
  update public.exercise_releases set status = 'published' where id = v_retired;
  update public.exercise_releases set status = 'retired' where id = v_retired;
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.exercise_releases where status = 'draft'), 0::bigint, 'T-010 no draft release is visible');
  return next is((select count(*) from public.exercise_releases where id = v_retired and status = 'retired'), 1::bigint, 'T-010 retired releases stay readable');
  return next cmp_ok((select count(*) from public.exercise_releases where status = 'published'), '>=', 4::bigint, 'T-010 published releases are visible');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t011_draft_children_hidden() returns setof text language plpgsql as $$
declare
  v_draft uuid;
  v_asset uuid;
begin
  v_draft := tests.make_exercise_release('draft-with-children');
  insert into public.exercise_equipment (exercise_release_id, equipment_id, requirement) values (v_draft, '20000000-0000-4000-8000-000000000001', 'optional');
  insert into public.exercise_alternatives (exercise_release_id, alternative_exercise_id, sort_order) values (v_draft, tests.exercise_plank(), 1);
  select media_asset_id into v_asset from public.exercise_media where exercise_release_id = v_draft;
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.exercise_translations where exercise_release_id = v_draft), 0::bigint, 'T-011 draft translations hidden');
  return next is((select count(*) from public.exercise_equipment where exercise_release_id = v_draft), 0::bigint, 'T-011 draft equipment hidden');
  return next is((select count(*) from public.exercise_muscles where exercise_release_id = v_draft), 0::bigint, 'T-011 draft muscles hidden');
  return next is((select count(*) from public.exercise_alternatives where exercise_release_id = v_draft), 0::bigint, 'T-011 draft alternatives hidden');
  return next is((select count(*) from public.exercise_media where exercise_release_id = v_draft), 0::bigint, 'T-011 draft media rows hidden');
  return next is((select count(*) from public.media_assets where id = v_asset), 0::bigint, 'T-011 draft media asset hidden');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t012_catalog_is_read_only() returns setof text language plpgsql as $$
begin
  perform tests.as_user(tests.user_a());
  return next throws_ok($q$insert into public.exercises (slug) values ('hacked')$q$, '42501', null, 'T-012 cannot insert exercises');
  return next throws_ok($q$update public.exercise_releases set difficulty = 'advanced'$q$, '42501', null, 'T-012 cannot update releases');
  return next throws_ok('delete from public.goals', '42501', null, 'T-012 cannot delete reference rows');
  return next throws_ok($q$insert into public.media_assets (storage_provider, placeholder_key, media_kind, mime_type, license_kind) values ('bundled_placeholder', 'x', 'image', 'image/png', 'development_placeholder')$q$, '42501', null, 'T-012 cannot insert media assets');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t013_identity_rows_follow_releases() returns setof text language plpgsql as $$
declare
  v_draft uuid;
begin
  v_draft := tests.make_exercise_release('identity-draft-only');
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.exercises where slug = 'identity-draft-only'), 0::bigint, 'T-013 an exercise with only a draft release is hidden');
  return next is((select count(*) from public.exercises where id = tests.exercise_squat()), 1::bigint, 'T-013 a published exercise identity is visible');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t014_schedule_children_follow_releases() returns setof text language plpgsql as $$
declare
  v_w uuid;
  v_p uuid;
begin
  v_w := tests.make_workout_release('draft-workout', tests.release_squat());
  v_p := tests.make_program_release('draft-program', tests.workout_release_a());
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.workout_blocks where workout_release_id = v_w), 0::bigint, 'T-014 draft workout blocks hidden');
  return next is((select count(*) from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id where b.workout_release_id = v_w), 0::bigint, 'T-014 draft workout items hidden');
  return next is((select count(*) from public.program_days where program_release_id = v_p), 0::bigint, 'T-014 draft program days hidden');
  return next cmp_ok((select count(*) from public.program_days where program_release_id = tests.program_release()), '=', 2::bigint, 'T-014 published program days visible');
  return next cmp_ok((select count(*) from public.workout_blocks where workout_release_id = tests.workout_release_a()), '=', 3::bigint, 'T-014 published workout blocks visible');
  perform tests.as_postgres();
end $$;
