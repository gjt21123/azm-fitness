-- Covers: T-060, T-070, T-071 (docs/architecture/ACCESS_MATRIX.md).

create or replace function tests.test_t060_storage_objects_follow_releases() returns setof text language plpgsql as $$
declare
  v_pub uuid;
  v_draft uuid;
  v_count bigint;
begin
  insert into storage.objects (bucket_id, name) values
    ('exercise-media', 'exercises/t060-pub/1/primary_image.png'),
    ('exercise-media', 'exercises/t060-draft/1/primary_image.png'),
    ('exercise-media', 'exercises/t060-unreferenced/1/primary_image.png');
  v_pub := tests.make_exercise_release('t060-pub', true, true, true, 'supabase_storage', 'exercises/t060-pub/1/primary_image.png');
  v_draft := tests.make_exercise_release('t060-draft', true, true, true, 'supabase_storage', 'exercises/t060-draft/1/primary_image.png');
  update public.exercise_releases set status = 'published' where id = v_pub;

  perform tests.as_user(tests.user_a());
  return next results_eq(
    $q$select name from storage.objects where bucket_id = 'exercise-media' order by name$q$,
    array['exercises/t060-pub/1/primary_image.png'],
    'T-060 only the object of a released asset is visible');
  return next throws_ok($q$insert into storage.objects (bucket_id, name) values ('exercise-media', 'exercises/hack.png')$q$,
    '42501', null, 'T-060 authenticated cannot upload through the Data API');
  begin
    with d as (delete from storage.objects where bucket_id = 'exercise-media' returning 1) select count(*) into v_count from d;
    return next is(v_count, 0::bigint, 'T-060 authenticated delete affects no row');
  exception when insufficient_privilege then
    return next pass('T-060 authenticated delete is denied');
  end;

  perform tests.as_anon();
  begin
    select count(*) into v_count from storage.objects where bucket_id = 'exercise-media';
    return next is(v_count, 0::bigint, 'T-060 anon sees no object');
  exception when insufficient_privilege then
    return next pass('T-060 anon is denied on storage.objects');
  end;
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t070_seed_invariants() returns setof text language plpgsql as $$
begin
  -- ADR-0009 §3 (SE1b): the only mappings are `premium` on the four Premium programmes (exact set: T-160).
  return next is((select count(*) from public.program_release_entitlements pre
    join public.entitlement_definitions e on e.id = pre.entitlement_id
    join public.program_releases r on r.id = pre.program_release_id
    join public.programs p on p.id = r.program_id
    where e.key <> 'premium' or p.slug not in ('fat-loss-circuits', 'dumbbell-strength', 'endurance-builder', 'advanced-conditioning')), 0::bigint,
    'T-070 the only entitlement mappings are premium on the four Premium programmes');
  return next is((select count(*) from public.user_entitlement_grants), 0::bigint, 'T-070 no MVP grant');
  return next is((select count(*) from public.entitlement_definitions where key = 'premium'), 1::bigint, 'T-070 premium definition exists');
  return next is((select count(*) from public.goals g where g.is_active
    and (select count(distinct locale) from public.goal_translations t where t.goal_id = g.id) < 2), 0::bigint, 'T-070 every active goal has ar and en');
  return next is((select count(*) from public.equipment e where e.is_active
    and (select count(distinct locale) from public.equipment_translations t where t.equipment_id = e.id) < 2), 0::bigint, 'T-070 every active equipment has ar and en');
  return next is((select count(*) from public.muscle_groups m where m.is_active
    and (select count(distinct locale) from public.muscle_group_translations t where t.muscle_group_id = m.id) < 2), 0::bigint, 'T-070 every active muscle group has ar and en');
  return next is((select count(*) from public.exercise_releases r where r.status = 'published'
    and (select count(distinct locale) from public.exercise_translations t where t.exercise_release_id = r.id and t.approved_at is not null) < 2), 0::bigint, 'T-070 published exercises are approved in both locales');
  return next is((select count(*) from public.workout_releases r where r.status = 'published'
    and (select count(distinct locale) from public.workout_release_translations t where t.workout_release_id = r.id and t.approved_at is not null) < 2), 0::bigint, 'T-070 published workouts are approved in both locales');
  return next is((select count(*) from public.program_releases r where r.status = 'published'
    and (select count(distinct locale) from public.program_translations t where t.program_release_id = r.id and t.approved_at is not null) < 2), 0::bigint, 'T-070 published programs are approved in both locales');
  return next cmp_ok((select count(*) from public.exercise_releases where status = 'published'), '>=', 3::bigint, 'T-070 at least three published exercises');
  return next is((select count(*) from public.program_days where program_release_id = tests.program_release()), 2::bigint, 'T-070 the seeded program has two days');
  return next is(private.environment(), 'development', 'T-070 runtime environment is development');
end $$;

create or replace function tests.test_t071_account_deletion_cascades() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_cid uuid;
  v_se uuid;
begin
  perform tests.onboard_user(v_g);
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (v_g, gen_random_uuid(), now(), 70);
  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference) values (v_g, tests.entitlement_premium(), 'manual_admin', 'T-071');
  v_cid := tests.start_session(v_g, gen_random_uuid());
  perform tests.as_user(v_g);
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.client_session_id = v_cid and e.sort_order = 1;
  perform public.record_set_logs(v_cid, jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se,
    'set_number', 1, 'completion_state', 'completed', 'duration_seconds', 30, 'performed_at', now())));
  perform tests.as_postgres();
  return next cmp_ok((select count(*) from public.set_logs l join public.workout_sessions s on s.id = l.session_id where s.user_id = v_g), '>=', 1::bigint, 'T-071 fixture rows exist');

  delete from auth.users where id = v_g;

  return next is((select count(*) from public.profiles where user_id = v_g), 0::bigint, 'T-071 profile removed');
  return next is((select count(*) from public.user_goals where user_id = v_g), 0::bigint, 'T-071 goals removed');
  return next is((select count(*) from public.user_consents where user_id = v_g), 0::bigint, 'T-071 consents removed');
  return next is((select count(*) from public.body_measurements where user_id = v_g), 0::bigint, 'T-071 measurements removed');
  return next is((select count(*) from public.user_entitlement_grants where user_id = v_g), 0::bigint, 'T-071 grants removed');
  return next is((select count(*) from public.program_enrollments where user_id = v_g), 0::bigint, 'T-071 enrollments removed');
  return next is((select count(*) from public.workout_sessions where user_id = v_g), 0::bigint, 'T-071 sessions removed');
  return next is((select count(*) from public.session_exercises where id = v_se), 0::bigint, 'T-071 session exercises removed');
  return next is((select count(*) from public.set_logs where session_exercise_id = v_se), 0::bigint, 'T-071 set logs removed');
end $$;
