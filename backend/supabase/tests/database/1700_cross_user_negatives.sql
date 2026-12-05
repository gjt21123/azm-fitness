-- Covers: T-190 to T-201 (SEC2, S19-F07; docs/architecture/ACCESS_MATRIX.md). Cross-user negatives: user B
-- cannot read, change or end user A's session, enrolment, adjustments or owner rows, through the RPCs or
-- direct table writes; every documented SESSION_NOT_FOUND/ENROLLMENT_NOT_FOUND path; AUTH_REQUIRED for the
-- seven RPCs that had no such test; draft-hidden negatives for the workout and programme tables; positive
-- catalog reads as `authenticated` (T-070 runs as postgres, which bypasses RLS); the metrics read models A
-- against B; and the two private `security definer` trigger functions. Uses tests.fb_error() from
-- 1500_session_feedback.sql; every row is created inside its own test and rolled back.

-- Helpers ----------------------------------------------------------------------------------------------
-- The server id and first session exercise of p_user's session p_client_session.
create or replace function tests.cu_session(p_user uuid, p_client_session uuid, out o_id uuid, out o_exercise uuid)
language sql stable as $$
  select s.id, (select e.id from public.session_exercises e where e.session_id = s.id order by e.sort_order limit 1)
  from public.workout_sessions s where s.user_id = p_user and s.client_session_id = p_client_session;
$$;

-- A one-set record_set_logs payload.
create or replace function tests.cu_set(p_session_exercise uuid, p_client_set uuid default gen_random_uuid(), p_reps integer default 10)
returns jsonb language sql volatile as $$
  select jsonb_build_array(jsonb_build_object('client_set_id', p_client_set, 'session_exercise_id', p_session_exercise,
    'set_number', 1, 'completion_state', 'completed', 'reps', p_reps, 'performed_at', now()));
$$;

-- Everything user p_user owns in sessions, sets, enrolments and adjustments, as one digest (run as postgres).
create or replace function tests.cu_digest(p_user uuid) returns text language sql stable as $$
  select md5(concat_ws('|',
    (select string_agg(md5(to_jsonb(s)::text), ',' order by s.id) from public.workout_sessions s where s.user_id = p_user),
    (select string_agg(md5(to_jsonb(l)::text), ',' order by l.id) from public.set_logs l
       join public.workout_sessions s on s.id = l.session_id where s.user_id = p_user),
    (select string_agg(md5(to_jsonb(e)::text), ',' order by e.id) from public.program_enrollments e where e.user_id = p_user),
    (select string_agg(md5(to_jsonb(a)::text), ',' order by a.id) from public.program_enrollment_adjustments a
       join public.program_enrollments e on e.id = a.enrollment_id where e.user_id = p_user)));
$$;

-- The authenticated role with no subject (a token without `sub`), as T-188 does.
create or replace function tests.cu_as_no_subject() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('role', 'authenticated', true);
end $$;

-- T-190: record_set_logs — B cannot log into A's session ------------------------------------------------
create or replace function tests.test_t190_record_set_logs_cross_user() returns setof text language plpgsql as $$
declare
  v_a uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_b uuid := tests.start_session(tests.user_b(), gen_random_uuid());
  v_a_ex uuid := (tests.cu_session(tests.user_a(), v_a)).o_exercise;
  v_b_ex uuid := (tests.cu_session(tests.user_b(), v_b)).o_exercise;
  v_a_set uuid := gen_random_uuid();
  v_unknown uuid := gen_random_uuid();
  v_before text;
begin
  perform tests.as_user(tests.user_a());
  perform public.record_set_logs(v_a, tests.cu_set(v_a_ex, v_a_set));
  perform tests.as_postgres();
  v_before := tests.cu_digest(tests.user_a());

  perform tests.as_user(tests.user_b());
  return next is(tests.fb_error(format('select public.record_set_logs(%L, %L::jsonb)', v_a, tests.cu_set(v_a_ex))),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_a)),
    'T-190 B logging into A''s client_session_id is SESSION_NOT_FOUND');
  return next is(tests.fb_error(format('select public.record_set_logs(%L, %L::jsonb)', v_a, tests.cu_set(v_a_ex, v_a_set, 99))) ->> 'code',
    'SESSION_NOT_FOUND', 'T-190 ... also when B replays A''s client_set_id with new values');
  return next is(tests.fb_error(format('select public.record_set_logs(%L, %L::jsonb)', v_b, tests.cu_set(v_a_ex))),
    '{"sqlstate":"PT422","code":"SET_LOG_INVALID","detail":{"index":0,"field":"session_exercise_id"}}'::jsonb,
    'T-190 B''s own session with A''s session_exercise_id is SET_LOG_INVALID/session_exercise_id');
  return next is(tests.fb_error(format('select public.record_set_logs(%L, %L::jsonb)', v_unknown, tests.cu_set(v_b_ex))),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_unknown)),
    'T-190 an unknown client_session_id is SESSION_NOT_FOUND');
  perform tests.as_postgres();

  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-190 A''s sessions and set logs are unchanged');
  return next is((select count(*) from public.set_logs l where l.session_id = (tests.cu_session(tests.user_b(), v_b)).o_id),
    0::bigint, 'T-190 B''s session holds no set');
end $$;

-- T-191: complete_workout — B cannot complete A's session -----------------------------------------------
create or replace function tests.test_t191_complete_workout_cross_user() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_unknown uuid := gen_random_uuid();
  v_before text;
  v_res jsonb;
begin
  v_before := tests.cu_digest(tests.user_a());

  perform tests.as_user(tests.user_b());
  return next is(tests.fb_error(format('select public.complete_workout(%L, now(), 60)', v_cid)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_cid)),
    'T-191 B completing A''s client_session_id is SESSION_NOT_FOUND');
  return next is(tests.fb_error(format('select public.complete_workout(%L, now(), 60)', v_unknown)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_unknown)),
    'T-191 an unknown client_session_id is SESSION_NOT_FOUND');
  perform tests.as_postgres();
  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-191 A''s session is unchanged (still active)');

  -- The same client id is B's own session too (idempotency keys on the caller): B completes only B's.
  perform tests.start_session(tests.user_b(), v_cid);
  perform tests.as_user(tests.user_b());
  perform tests.log_completed_set(v_cid, tests.user_b());  -- BEP2: D-057 refuses a zero-set completion
  v_res := public.complete_workout(v_cid, now(), 60);
  perform tests.as_postgres();
  return next is(v_res ->> 'session_id', (tests.cu_session(tests.user_b(), v_cid)).o_id::text,
    'T-191 with the same client id, B completes B''s own session');
  return next is((select status::text from public.workout_sessions where user_id = tests.user_a() and client_session_id = v_cid),
    'active', 'T-191 A''s session with that client id stays active');
  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-191 nothing of A changed');
end $$;

-- T-192: abandon_workout — B cannot abandon A's session -------------------------------------------------
create or replace function tests.test_t192_abandon_workout_cross_user() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_unknown uuid := gen_random_uuid();
  v_before text;
  v_res jsonb;
begin
  v_before := tests.cu_digest(tests.user_a());

  perform tests.as_user(tests.user_b());
  return next is(tests.fb_error(format('select public.abandon_workout(%L, now())', v_cid)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_cid)),
    'T-192 B abandoning A''s client_session_id is SESSION_NOT_FOUND');
  return next is(tests.fb_error(format('select public.abandon_workout(%L, now())', v_unknown)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_unknown)),
    'T-192 an unknown client_session_id is SESSION_NOT_FOUND');
  perform tests.as_postgres();
  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-192 A''s session is unchanged (still active)');

  perform tests.start_session(tests.user_b(), v_cid);
  perform tests.as_user(tests.user_b());
  v_res := public.abandon_workout(v_cid, now());
  perform tests.as_postgres();
  return next is(v_res ->> 'session_id', (tests.cu_session(tests.user_b(), v_cid)).o_id::text,
    'T-192 with the same client id, B abandons B''s own session');
  return next is((select status::text from public.workout_sessions where user_id = tests.user_a() and client_session_id = v_cid),
    'active', 'T-192 A''s session with that client id stays active');
  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-192 nothing of A changed');
end $$;

-- T-193: leave_program — B cannot end A's enrolment ----------------------------------------------------
create or replace function tests.test_t193_leave_program_cross_user() returns setof text language plpgsql as $$
declare
  v_enr_a uuid := tests.fb_enrollment(tests.user_a());
  v_enr_b uuid := tests.fb_enrollment(tests.user_b());
  v_unknown uuid := gen_random_uuid();
  v_before text;
begin
  v_before := tests.cu_digest(tests.user_a());

  perform tests.as_user(tests.user_b());
  return next is(tests.fb_error(format('select public.leave_program(%L)', v_enr_a)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'ENROLLMENT_NOT_FOUND', 'detail', jsonb_build_object('enrollment_id', v_enr_a)),
    'T-193 B leaving A''s enrolment is ENROLLMENT_NOT_FOUND');
  return next is(tests.fb_error(format('select public.leave_program(%L)', v_unknown)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'ENROLLMENT_NOT_FOUND', 'detail', jsonb_build_object('enrollment_id', v_unknown)),
    'T-193 an unknown enrolment is ENROLLMENT_NOT_FOUND');
  perform public.leave_program(v_enr_b);
  perform tests.as_postgres();

  return next is((select status::text from public.program_enrollments where id = v_enr_b), 'abandoned', 'T-193 B can leave B''s own enrolment (status abandoned)');
  return next is((select status::text from public.program_enrollments where id = v_enr_a), 'active', 'T-193 A''s enrolment stays active');
  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-193 nothing of A changed');
end $$;

-- T-194: start_workout and adjust_program_difficulty on A's enrolment as B -------------------------------
create or replace function tests.test_t194_enrollment_rpcs_cross_user() returns setof text language plpgsql as $$
declare
  v_enr_a uuid := tests.fb_enrollment(tests.user_a());
  v_unknown uuid := gen_random_uuid();
  v_before text;
begin
  perform tests.fb_adjust(tests.user_a(), v_enr_a, 1);
  v_before := tests.cu_digest(tests.user_a());

  perform tests.as_user(tests.user_b());
  return next is(tests.fb_error(format('select public.start_workout(gen_random_uuid(), %L, %L, now())', v_enr_a, tests.day_1())),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'ENROLLMENT_NOT_FOUND', 'detail', jsonb_build_object('enrollment_id', v_enr_a)),
    'T-194 B starting a workout on A''s enrolment is ENROLLMENT_NOT_FOUND');
  return next is(tests.fb_error(format('select public.start_workout(gen_random_uuid(), %L, %L, now())', v_unknown, tests.day_1())),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'ENROLLMENT_NOT_FOUND', 'detail', jsonb_build_object('enrollment_id', v_unknown)),
    'T-194 start_workout on an unknown enrolment is ENROLLMENT_NOT_FOUND');
  return next is(tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 2::smallint)', v_enr_a)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'ENROLLMENT_NOT_FOUND', 'detail', jsonb_build_object('enrollment_id', v_enr_a)),
    'T-194 B adjusting A''s enrolment is ENROLLMENT_NOT_FOUND');
  return next is(tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, (-1)::smallint)', v_enr_a)) ->> 'code',
    'ENROLLMENT_NOT_FOUND', 'T-194 ... in either direction');
  perform tests.as_postgres();

  return next is(tests.cu_digest(tests.user_a()), v_before, 'T-194 A''s enrolment, level and sessions are unchanged');
  return next is((select count(*) from public.workout_sessions where user_id = tests.user_b()), 0::bigint, 'T-194 B holds no session');
  return next is((select count(*) from public.program_enrollment_adjustments a join public.program_enrollments e on e.id = a.enrollment_id
                  where e.user_id = tests.user_a()), 1::bigint, 'T-194 A still has exactly one adjustment');
end $$;

-- T-195: AUTH_REQUIRED for the seven RPCs without such a test (and the streak read) ----------------------
create or replace function tests.test_t195_auth_required_without_subject() returns setof text language plpgsql as $$
declare
  v_counts text := (select concat_ws('/', (select count(*) from public.program_enrollments), (select count(*) from public.workout_sessions),
                                          (select count(*) from public.set_logs)));
  r record;
begin
  perform tests.cu_as_no_subject();
  for r in select * from (values
      ('enroll_in_program', format('select public.enroll_in_program(gen_random_uuid(), %L)', tests.program_release())),
      ('leave_program', 'select public.leave_program(gen_random_uuid())'),
      ('start_workout', format('select public.start_workout(gen_random_uuid(), gen_random_uuid(), %L, now())', tests.day_1())),
      ('record_set_logs', $q$select public.record_set_logs(gen_random_uuid(), '[]'::jsonb)$q$),
      ('complete_workout', 'select public.complete_workout(gen_random_uuid(), now(), 0)'),
      ('abandon_workout', 'select public.abandon_workout(gen_random_uuid(), now())'),
      ('start_free_workout', format('select public.start_free_workout(gen_random_uuid(), %L, now())', tests.workout_release_a())),
      ('metrics_current_streak', 'select * from public.metrics_current_streak()')) as t(name, stmt) loop
    return next is(tests.fb_error(r.stmt) - 'detail', '{"sqlstate":"PT401","code":"AUTH_REQUIRED"}'::jsonb,
      'T-195 ' || r.name || ' without a subject is AUTH_REQUIRED');
  end loop;
  perform tests.as_postgres();
  return next is(concat_ws('/', (select count(*) from public.program_enrollments), (select count(*) from public.workout_sessions),
                                (select count(*) from public.set_logs)), v_counts, 'T-195 nothing was written');
end $$;

-- T-196: body_measurements — B cannot insert, update or delete A's rows -----------------------------------
create or replace function tests.test_t196_body_measurements_cross_user() returns setof text language plpgsql as $$
declare
  v_client uuid := gen_random_uuid();
  v_count integer;
  v_before text;
begin
  perform tests.as_user(tests.user_a());
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (tests.user_a(), v_client, now(), 80);
  perform tests.as_postgres();
  v_before := (select md5(string_agg(to_jsonb(m)::text, ',' order by m.id)) from public.body_measurements m where m.user_id = tests.user_a());

  perform tests.as_user(tests.user_b());
  return next throws_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), 70)',
      tests.user_a(), gen_random_uuid()),
    '42501', null, 'T-196 B cannot insert a measurement for A');
  update public.body_measurements set weight_kg = 1 where user_id = tests.user_a();
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-196 B''s update of A''s measurement touches no row');
  delete from public.body_measurements where user_id = tests.user_a();
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-196 B''s delete of A''s measurement touches no row');
  -- B's own row cannot be moved to A either (the update policy's with check).
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (tests.user_b(), gen_random_uuid(), now(), 70);
  return next throws_ok(format('update public.body_measurements set user_id = %L where user_id = %L', tests.user_a(), tests.user_b()),
    '42501', null, 'T-196 B cannot reassign B''s measurement to A');
  perform tests.as_postgres();

  return next is((select md5(string_agg(to_jsonb(m)::text, ',' order by m.id)) from public.body_measurements m where m.user_id = tests.user_a()),
    v_before, 'T-196 A''s measurements are unchanged');
end $$;

-- T-197: user_equipment and user_goals — B cannot insert or delete A's rows -------------------------------
create or replace function tests.test_t197_user_choices_cross_user() returns setof text language plpgsql as $$
declare
  v_count integer;
  v_goals bigint;
begin
  perform tests.as_user(tests.user_a());
  insert into public.user_equipment (user_id, equipment_id) values (tests.user_a(), '20000000-0000-4000-8000-000000000001');
  perform tests.as_postgres();
  v_goals := (select count(*) from public.user_goals where user_id = tests.user_a());

  perform tests.as_user(tests.user_b());
  return next throws_ok(format('insert into public.user_equipment (user_id, equipment_id) values (%L, %L)',
      tests.user_a(), '20000000-0000-4000-8000-000000000002'),
    '42501', null, 'T-197 B cannot insert equipment for A');
  return next throws_ok(format('insert into public.user_goals (user_id, goal_id) values (%L, %L)',
      tests.user_a(), '10000000-0000-4000-8000-000000000001'),
    '42501', null, 'T-197 B cannot insert a goal for A');
  delete from public.user_equipment where user_id = tests.user_a();
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-197 B''s delete of A''s equipment touches no row');
  delete from public.user_goals where user_id = tests.user_a();
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-197 B''s delete of A''s goals touches no row');
  return next is((select count(*) from public.user_equipment where user_id = tests.user_a()) +
                 (select count(*) from public.user_goals where user_id = tests.user_a()), 0::bigint,
    'T-197 B reads none of A''s equipment or goals');
  perform tests.as_postgres();

  return next is((select count(*) from public.user_equipment where user_id = tests.user_a()), 1::bigint, 'T-197 A keeps A''s equipment');
  return next is((select count(*) from public.user_goals where user_id = tests.user_a()), v_goals, 'T-197 A keeps A''s goals');
end $$;

-- T-198: draft workouts and programmes are hidden from authenticated users -------------------------------
create or replace function tests.test_t198_draft_workouts_and_programs_hidden() returns setof text language plpgsql as $$
declare
  v_wrel uuid := tests.make_workout_release('t198-draft-workout', tests.release_squat());
  v_prel uuid := tests.make_program_release('t198-draft-program', v_wrel);
  v_workout uuid := (select workout_id from public.workout_releases where id = v_wrel);
  v_program uuid := (select program_id from public.program_releases where id = v_prel);
begin
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.workouts where id = v_workout), 0::bigint, 'T-198 a workout with only a draft release is hidden');
  return next is((select count(*) from public.workout_releases where id = v_wrel), 0::bigint, 'T-198 a draft workout release is hidden');
  return next is((select count(*) from public.workout_release_translations where workout_release_id = v_wrel), 0::bigint,
    'T-198 a draft workout release''s translations are hidden');
  return next is((select count(*) from public.workout_blocks where workout_release_id = v_wrel), 0::bigint, 'T-198 its blocks are hidden');
  return next is((select count(*) from public.programs where id = v_program), 0::bigint, 'T-198 a programme with only a draft release is hidden');
  return next is((select count(*) from public.program_releases where id = v_prel), 0::bigint, 'T-198 a draft programme release is hidden');
  return next is((select count(*) from public.program_translations where program_release_id = v_prel), 0::bigint,
    'T-198 a draft programme release''s translations are hidden');
  return next is((select count(*) from public.program_days where program_release_id = v_prel), 0::bigint, 'T-198 its days are hidden');
  return next is((select count(*) from public.workout_releases where id = tests.workout_release_a()) +
                 (select count(*) from public.program_releases where id = tests.program_release()), 2::bigint,
    'T-198 published releases stay visible');
  perform tests.as_postgres();
end $$;

-- T-199: catalog and reference reads as `authenticated` (T-070 runs as postgres) -------------------------
create or replace function tests.test_t199_catalog_reads_as_authenticated() returns setof text language plpgsql as $$
declare
  v_draft uuid := tests.make_exercise_release('t199-draft-exercise');
  v_expected jsonb;
  v_seen jsonb;
  r record;
begin
  -- As postgres: every reference row, and every catalog child row whose exercise release is not a draft.
  v_expected := jsonb_build_object(
    'goals', (select count(*) from public.goals),
    'goal_translations', (select count(*) from public.goal_translations),
    'equipment', (select count(*) from public.equipment),
    'equipment_translations', (select count(*) from public.equipment_translations),
    'muscle_groups', (select count(*) from public.muscle_groups),
    'muscle_group_translations', (select count(*) from public.muscle_group_translations),
    'exercise_equipment', (select count(*) from public.exercise_equipment x join public.exercise_releases er on er.id = x.exercise_release_id where er.status <> 'draft'),
    'exercise_muscles', (select count(*) from public.exercise_muscles x join public.exercise_releases er on er.id = x.exercise_release_id where er.status <> 'draft'),
    'exercise_alternatives', (select count(*) from public.exercise_alternatives x join public.exercise_releases er on er.id = x.exercise_release_id where er.status <> 'draft'),
    'exercise_media', (select count(*) from public.exercise_media x join public.exercise_releases er on er.id = x.exercise_release_id where er.status <> 'draft'),
    'media_assets', (select count(*) from public.media_assets m where exists (select 1 from public.exercise_media x
                       join public.exercise_releases er on er.id = x.exercise_release_id where x.media_asset_id = m.id and er.status <> 'draft')));

  perform tests.as_user(tests.user_a());
  v_seen := jsonb_build_object(
    'goals', (select count(*) from public.goals),
    'goal_translations', (select count(*) from public.goal_translations),
    'equipment', (select count(*) from public.equipment),
    'equipment_translations', (select count(*) from public.equipment_translations),
    'muscle_groups', (select count(*) from public.muscle_groups),
    'muscle_group_translations', (select count(*) from public.muscle_group_translations),
    'exercise_equipment', (select count(*) from public.exercise_equipment),
    'exercise_muscles', (select count(*) from public.exercise_muscles),
    'exercise_alternatives', (select count(*) from public.exercise_alternatives),
    'exercise_media', (select count(*) from public.exercise_media),
    'media_assets', (select count(*) from public.media_assets));
  for r in select key from jsonb_object_keys(v_expected) as k(key) order by key loop
    return next ok((v_seen ->> r.key)::bigint = (v_expected ->> r.key)::bigint and (v_seen ->> r.key)::bigint > 0,
      format('T-199 authenticated reads every released %s row (%s of %s)', r.key, v_seen ->> r.key, v_expected ->> r.key));
  end loop;
  return next is((select count(*) from public.exercise_muscles where exercise_release_id = v_draft) +
                 (select count(*) from public.exercise_media where exercise_release_id = v_draft) +
                 (select count(*) from public.media_assets where placeholder_key = 'ph_t199_draft_exercise'), 0::bigint,
    'T-199 a draft exercise''s muscles, media and media asset stay hidden');
  perform tests.as_postgres();
end $$;

-- T-200: the metrics read models answer A's numbers to A and B's to B ------------------------------------
create or replace function tests.test_t200_metrics_a_versus_b() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_row record;
begin
  perform tests.as_user(tests.user_a());
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, now(), 600);
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.completed_today, true, 'T-200 A''s streak sees A''s session completed today');
  return next is(v_row.streak_days >= 1, true, 'T-200 A''s streak is at least one day');
  return next is((select completed_days_this_week from public.metrics_weekly_goal), 1::bigint, 'T-200 A''s weekly goal counts A''s day');

  perform tests.as_user(tests.user_b());
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.completed_today, false, 'T-200 B''s streak does not see A''s session');
  return next is(v_row.streak_days, 0, 'T-200 B''s streak is zero');
  return next is((select count(*) from public.metrics_weekly_goal), 1::bigint, 'T-200 B reads exactly one weekly-goal row (B''s own)');
  return next is((select completed_days_this_week from public.metrics_weekly_goal), 0::bigint, 'T-200 B''s weekly goal does not count A''s day');
  perform tests.as_postgres();
end $$;

-- T-201: the two private security definer trigger functions ---------------------------------------------
create or replace function tests.test_t201_private_definer_functions() returns setof text language plpgsql as $$
begin
  return next is((select string_agg(p.oid::regprocedure::text, ',' order by p.oid::regprocedure::text)
                  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'private' and p.prosecdef),
    'private.founders_membership_on_auth_user(),private.validate_profile()',
    'T-201 exactly two private functions are security definer: validate_profile and founders_membership_on_auth_user');
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'private' and p.prosecdef and not (coalesce(p.proconfig, '{}') @> array['search_path=""'])),
    0::bigint, 'T-201 both pin search_path to empty');
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  cross join (values ('anon'), ('authenticated')) as r(role)
                  where n.nspname = 'private' and p.prosecdef and has_function_privilege(r.role, p.oid, 'execute')),
    0::bigint, 'T-201 neither is executable by anon or authenticated');
end $$;
