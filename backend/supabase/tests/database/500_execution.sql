-- Covers: T-030 to T-044 (docs/architecture/ACCESS_MATRIX.md; contracts/backend/rpc-*.v1.md).

create or replace function tests.test_t030_enroll_idempotent() returns setof text language plpgsql as $$
declare
  v_cid uuid := gen_random_uuid();
  v1 jsonb;
  v2 jsonb;
begin
  perform tests.as_user(tests.user_a());
  v1 := public.enroll_in_program(v_cid, tests.program_release());
  v2 := public.enroll_in_program(v_cid, tests.program_release());
  return next is((v1 ->> 'created')::boolean, true, 'T-030 first call creates the enrollment');
  return next is((v2 ->> 'created')::boolean, false, 'T-030 replay reports created=false');
  return next is(v2 ->> 'enrollment_id', v1 ->> 'enrollment_id', 'T-030 replay returns the same enrollment');
  return next is((select count(*) from public.program_enrollments where user_id = tests.user_a()), 1::bigint, 'T-030 exactly one row exists');
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', v_cid, gen_random_uuid()),
    'PT409', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-030 same key with another release is a mismatch');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t031_single_active_enrollment() returns setof text language plpgsql as $$
begin
  perform tests.as_user(tests.user_a());
  perform public.enroll_in_program(gen_random_uuid(), tests.program_release());
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release()),
    'PT409', 'ENROLLMENT_ACTIVE_EXISTS', 'T-031 a second active enrollment is refused');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t032_enroll_requires_onboarding() returns setof text language plpgsql as $$
declare
  v_f uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
begin
  perform tests.create_user(v_f, 'f@example.test');
  insert into public.profiles (user_id) values (v_f);
  perform tests.create_user(v_g, 'g@example.test');
  perform tests.as_user(v_f);
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release()),
    'PT412', 'ONBOARDING_INCOMPLETE', 'T-032 an incomplete profile cannot enroll');
  perform tests.as_user(v_g);
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.program_release()),
    'PT412', 'ONBOARDING_INCOMPLETE', 'T-032 a missing profile cannot enroll');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t033_foreign_enrollment_and_draft_day() returns setof text language plpgsql as $$
declare
  v_enr_b jsonb;
  v_enr_a jsonb;
  v_draft_program uuid;
  v_draft_day uuid;
begin
  v_draft_program := tests.make_program_release('t033-draft', tests.workout_release_a());
  select id into v_draft_day from public.program_days where program_release_id = v_draft_program;
  perform tests.as_user(tests.user_b());
  v_enr_b := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  perform tests.as_user(tests.user_a());
  v_enr_a := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr_b ->> 'enrollment_id', tests.day_1()),
    'PT404', 'ENROLLMENT_NOT_FOUND', 'T-033 another user''s enrollment reads as not found');
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr_a ->> 'enrollment_id', v_draft_day),
    'PT404', 'PROGRAM_DAY_NOT_FOUND', 'T-033 a day outside the pinned release is not found');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t034_start_idempotent() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
  v_cid uuid := gen_random_uuid();
  s1 jsonb;
  s2 jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  s1 := public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  s2 := public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  return next is((s1 ->> 'created')::boolean, true, 'T-034 first start creates');
  return next is((s2 ->> 'created')::boolean, false, 'T-034 replay reports created=false');
  return next is(s2 ->> 'session_id', s1 ->> 'session_id', 'T-034 replay returns the same session');
  return next is(jsonb_array_length(s1 -> 'exercises'), 8, 'T-034 the snapshot holds the eight prescribed items');
  return next is((s1 -> 'exercises' -> 0 -> 'prescription' ->> 'snapshot_version')::int, 3, 'T-034 snapshot version 3 (CNT3a, RFC-0001 §D: version 2 of FB1 plus per_side and target_rpe)');
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now())', v_cid, v_enr ->> 'enrollment_id', tests.day_2()),
    'PT409', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-034 same key with another day is a mismatch');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t035_single_active_session() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  perform public.start_workout(gen_random_uuid(), (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  -- BEP2: day 2 is now locked until day 1 is completed (RFC-0010 §E.2, checked before the active session), so the
  -- second start targets day 1 again.
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr ->> 'enrollment_id', tests.day_1()),
    'PT409', 'SESSION_ACTIVE_EXISTS', 'T-035 a second active session is refused');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t036_substitutions() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
  v_res jsonb;
  v_item jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now(), %L::jsonb)', gen_random_uuid(), v_enr ->> 'enrollment_id', tests.day_1(),
      jsonb_build_array(jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_plank()))::text),
    'PT422', 'SUBSTITUTION_INVALID', 'T-036 a non-listed alternative is rejected');
  v_res := public.start_workout(gen_random_uuid(), (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now(),
    jsonb_build_array(jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge(), 'reason', 'user_choice')));
  select e into v_item from jsonb_array_elements(v_res -> 'exercises') e where e ->> 'workout_item_id' = tests.item_squat()::text;
  return next is(v_item ->> 'exercise_release_id', tests.release_glute_bridge()::text, 'T-036 the effective exercise is the alternative');
  return next is(v_item ->> 'prescribed_exercise_release_id', tests.release_squat()::text, 'T-036 the prescribed exercise is kept');
  return next is(v_item ->> 'substitution_reason', 'user_choice', 'T-036 the reason is stored (SEC2: the closed set is user_choice, S19-F21)');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t037_set_log_idempotency() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_se uuid;
  v_set uuid := gen_random_uuid();
  v_payload jsonb;
  v_payload2 jsonb;
  r jsonb;
begin
  perform tests.as_user(tests.user_a());
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 2;
  v_payload := jsonb_build_array(jsonb_build_object('client_set_id', v_set, 'session_exercise_id', v_se, 'set_number', 1,
    'completion_state', 'completed', 'reps', 10, 'load_kg', 20, 'performed_at', now()));
  r := public.record_set_logs(v_cid, v_payload);
  return next is(r -> 'results' -> 0 ->> 'outcome', 'created', 'T-037 first write creates');
  r := public.record_set_logs(v_cid, v_payload);
  return next is(r -> 'results' -> 0 ->> 'outcome', 'unchanged', 'T-037 identical replay is unchanged');
  v_payload2 := jsonb_build_array(jsonb_build_object('client_set_id', v_set, 'session_exercise_id', v_se, 'set_number', 1,
    'completion_state', 'completed', 'reps', 12, 'load_kg', 20, 'performed_at', now()));
  r := public.record_set_logs(v_cid, v_payload2);
  return next is(r -> 'results' -> 0 ->> 'outcome', 'updated', 'T-037 a changed payload updates');
  perform public.complete_workout(v_cid, now(), 600);
  r := public.record_set_logs(v_cid, v_payload2);
  return next is(r -> 'results' -> 0 ->> 'outcome', 'unchanged', 'T-037 identical replay after completion is unchanged');
  return next throws_ok(format('select public.record_set_logs(%L, %L::jsonb)', v_cid, v_payload::text),
    'PT409', 'SESSION_NOT_ACTIVE', 'T-037 a changed payload after completion is refused');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t038_set_log_validation() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_se uuid;
  v_set uuid := gen_random_uuid();
  v_big jsonb;
begin
  perform tests.as_user(tests.user_a());
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 2;
  perform public.record_set_logs(v_cid, jsonb_build_array(jsonb_build_object('client_set_id', v_set, 'session_exercise_id', v_se,
    'set_number', 1, 'completion_state', 'completed', 'reps', 10, 'performed_at', now())));
  return next throws_ok(format('select public.record_set_logs(%L, %L::jsonb)', v_cid,
      jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 1,
        'completion_state', 'completed', 'reps', 9, 'performed_at', now()))::text),
    'PT409', 'SET_SLOT_CONFLICT', 'T-038 a second client id for the same slot conflicts');
  return next throws_ok(format('select public.record_set_logs(%L, %L::jsonb)', v_cid,
      jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 2,
        'completion_state', 'completed', 'reps', 9, 'rpe', 7.3, 'performed_at', now()))::text),
    'PT422', 'SET_LOG_INVALID', 'T-038 an RPE off the 0.5 scale is invalid');
  return next throws_ok(format('select public.record_set_logs(%L, %L::jsonb)', v_cid,
      jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 2,
        'completion_state', 'completed', 'reps', -1, 'performed_at', now()))::text),
    'PT422', 'SET_LOG_INVALID', 'T-038 negative reps are invalid');
  select jsonb_agg(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 3,
    'completion_state', 'skipped', 'performed_at', now())) into v_big from generate_series(1, 201);
  return next throws_ok(format('select public.record_set_logs(%L, %L::jsonb)', v_cid, v_big::text),
    'PT413', 'PAYLOAD_TOO_LARGE', 'T-038 more than 200 items is too large');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t039_complete_once_with_totals() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_se uuid;
  c1 jsonb;
  c2 jsonb;
begin
  perform tests.as_user(tests.user_a());
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 2;
  perform public.record_set_logs(v_cid, jsonb_build_array(
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 1, 'completion_state', 'completed', 'reps', 10, 'load_kg', 20, 'performed_at', now()),
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 2, 'completion_state', 'completed', 'reps', 10, 'load_kg', 20, 'performed_at', now()),
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 3, 'completion_state', 'skipped', 'performed_at', now())));
  c1 := public.complete_workout(v_cid, now(), 900);
  c2 := public.complete_workout(v_cid, now(), 900);
  return next is((c1 ->> 'already_completed')::boolean, false, 'T-039 first completion is new');
  return next is((c2 ->> 'already_completed')::boolean, true, 'T-039 second completion reports already_completed');
  return next is(c2 ->> 'session_id', c1 ->> 'session_id', 'T-039 same session id');
  return next is((c1 -> 'totals' ->> 'completed_sets')::int, 2, 'T-039 two completed sets');
  return next is((c1 -> 'totals' ->> 'skipped_sets')::int, 1, 'T-039 one skipped set');
  return next is((c1 -> 'totals' ->> 'total_reps')::int, 20, 'T-039 total reps');
  return next is((c1 -> 'totals' ->> 'total_volume_kg')::numeric, 400::numeric, 'T-039 total volume');
  return next is(c1 ->> 'finished_local_date', (now() at time zone 'Asia/Riyadh')::date::text, 'T-039 finished_local_date follows the profile timezone');
  return next is((select count(*) from public.workout_sessions where user_id = tests.user_a() and status = 'completed'), 1::bigint, 'T-039 one completed row');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t040_terminal_states() returns setof text language plpgsql as $$
declare
  v_cid1 uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_cid2 uuid;
  a jsonb;
begin
  perform tests.as_user(tests.user_a());
  perform tests.log_completed_set(v_cid1);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid1, now(), 0);
  return next throws_ok(format('select public.abandon_workout(%L, now())', v_cid1), 'PT409', 'SESSION_NOT_ACTIVE', 'T-040 completed cannot be abandoned');
  perform tests.as_postgres();
  v_cid2 := tests.start_session(tests.user_a(), gen_random_uuid(), tests.day_2());
  perform tests.as_user(tests.user_a());
  a := public.abandon_workout(v_cid2, now());
  return next is((a ->> 'already_abandoned')::boolean, false, 'T-040 abandon succeeds once');
  return next throws_ok(format('select public.complete_workout(%L, now(), 0)', v_cid2), 'PT409', 'SESSION_NOT_ACTIVE', 'T-040 abandoned cannot be completed');
  a := public.abandon_workout(v_cid2, now());
  return next is((a ->> 'already_abandoned')::boolean, true, 'T-040 abandon replay reports already_abandoned');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t041_execution_rows_private_and_rpc_only() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_se uuid;
begin
  perform tests.as_user(tests.user_a());
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 2;
  perform public.record_set_logs(v_cid, jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se,
    'set_number', 1, 'completion_state', 'completed', 'reps', 10, 'performed_at', now())));
  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.program_enrollments where user_id = tests.user_a()), 0::bigint, 'T-041 B cannot see A enrollments');
  return next is((select count(*) from public.workout_sessions where user_id = tests.user_a()), 0::bigint, 'T-041 B cannot see A sessions');
  return next is((select count(*) from public.session_exercises where id = v_se), 0::bigint, 'T-041 B cannot see A session exercises');
  return next is((select count(*) from public.set_logs where session_exercise_id = v_se), 0::bigint, 'T-041 B cannot see A set logs');
  perform tests.as_user(tests.user_a());
  return next throws_ok(format($q$insert into public.program_enrollments (user_id, client_enrollment_id, program_release_id, started_on) values (%L, %L, %L, current_date)$q$, tests.user_a(), gen_random_uuid(), tests.program_release()),
    '42501', null, 'T-041 direct enrollment insert is denied');
  return next throws_ok($q$update public.workout_sessions set status = 'completed'$q$, '42501', null, 'T-041 direct session update is denied');
  return next throws_ok('delete from public.set_logs', '42501', null, 'T-041 direct set log delete is denied');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t042_enrollment_auto_completes() returns setof text language plpgsql as $$
declare
  v_cid1 uuid := tests.start_session(tests.user_a(), gen_random_uuid(), tests.day_1());
  v_cid2 uuid;
  c jsonb;
begin
  perform tests.as_user(tests.user_a());
  perform tests.log_completed_set(v_cid1);  -- BEP2: D-057 refuses a zero-set completion
  c := public.complete_workout(v_cid1, now(), 0);
  return next is(c -> 'enrollment' ->> 'status', 'active', 'T-042 enrollment stays active after day 1');
  perform tests.as_postgres();
  v_cid2 := tests.start_session(tests.user_a(), gen_random_uuid(), tests.day_2());
  perform tests.as_user(tests.user_a());
  perform tests.log_completed_set(v_cid2);  -- BEP2: D-057 refuses a zero-set completion
  c := public.complete_workout(v_cid2, now(), 0);
  return next is(c -> 'enrollment' ->> 'status', 'completed', 'T-042 enrollment completes after the last day');
  return next ok((c -> 'enrollment' ->> 'completed_at') is not null, 'T-042 completed_at is stamped');
  return next is((select status::text from public.program_enrollments where user_id = tests.user_a()), 'completed', 'T-042 the row is completed');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t043_timestamp_windows() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
  v_cid uuid := gen_random_uuid();
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now() - interval ''15 days'')', gen_random_uuid(), v_enr ->> 'enrollment_id', tests.day_1()),
    'PT422', 'TIMESTAMP_OUT_OF_RANGE', 'T-043 a start 15 days ago is out of range');
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now() + interval ''10 minutes'')', gen_random_uuid(), v_enr ->> 'enrollment_id', tests.day_1()),
    'PT422', 'TIMESTAMP_OUT_OF_RANGE', 'T-043 a start 10 minutes ahead is out of range');
  perform public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now() - interval '26 hours');
  return next throws_ok(format('select public.complete_workout(%L, now() - interval ''27 hours'', 0)', v_cid),
    'PT422', 'TIMESTAMP_OUT_OF_RANGE', 'T-043 finishing before the start is out of range');
  return next throws_ok(format('select public.complete_workout(%L, now() - interval ''1 hour'', 0)', v_cid),
    'PT422', 'SESSION_DURATION_INVALID', 'T-043 a 25-hour session is invalid');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t044_leave_program() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_enr uuid;
  l jsonb;
begin
  perform tests.as_user(tests.user_a());
  select id into v_enr from public.program_enrollments where user_id = tests.user_a() and status = 'active';
  return next throws_ok(format('select public.leave_program(%L)', v_enr), 'PT409', 'SESSION_ACTIVE_EXISTS', 'T-044 leaving with an active session is refused');
  perform public.abandon_workout(v_cid, now());
  l := public.leave_program(v_enr);
  return next is(l ->> 'status', 'abandoned', 'T-044 leave abandons the enrollment');
  return next is((l ->> 'already_abandoned')::boolean, false, 'T-044 first leave is new');
  l := public.leave_program(v_enr);
  return next is((l ->> 'already_abandoned')::boolean, true, 'T-044 leave replay reports already_abandoned');
  perform tests.as_postgres();
end $$;
