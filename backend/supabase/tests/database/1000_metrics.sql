-- Covers: T-120 to T-138 (docs/architecture/ACCESS_MATRIX.md; contracts/backend/metrics.v1.md).
-- G-07 free-access period (T-120, T-121, T-122) and the S17 read models (T-123 to T-132).
-- T-133 to T-136 are the S17 review pass's regression tests for the corrections in migration
-- 20260906090003; T-128/T-129/T-131's expected streaks moved with the corrected definition
-- (S17-D06), and each of those numbers now fails against the original 20260906090002 function.
-- T-137 is the coordinator gate's regression test for 20260906090004 (S17-D09). T-138 is S18's:
-- it closes the recorded gap that nothing proved `metrics_weekly_goal` reads `profiles.timezone`.
-- FW1 (RFC-0003 M2, 20261021180001): T-128 and T-133 case 1 moved from 2 to 0, and T-134 moved its
-- history closer to today; every other streak expectation was re-derived and is unchanged.

-- T-120/T-121 use the T-022 pattern (400_entitlements.sql): a gated program release requiring an
-- entitlement, exercised without ever granting one, by toggling `private.runtime_config` instead.

create or replace function tests.test_t120_free_access_enroll() returns setof text language plpgsql as $$
declare
  v_gated uuid;
  v_res jsonb;
begin
  v_gated := tests.make_program_release('t120-gated', tests.workout_release_a());
  insert into public.program_release_entitlements (program_release_id, entitlement_id) values (v_gated, tests.entitlement_premium());
  update public.program_releases set status = 'published' where id = v_gated;

  perform tests.as_user(tests.user_a());
  return next throws_ok(
    format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-120 no grant and no free period: still gated');
  perform tests.as_postgres();

  insert into private.runtime_config (key, value) values ('free_access_until', (now() + interval '1 day')::text)
    on conflict (key) do update set value = excluded.value;
  return next is((select free_access_until from public.free_access_state), (now() + interval '1 day')::timestamptz,
    'T-120 the mirror reflects the runtime_config write');

  perform tests.as_user(tests.user_a());
  v_res := public.enroll_in_program(gen_random_uuid(), v_gated);
  return next is((v_res ->> 'created')::boolean, true, 'T-120 an active free period grants access to enroll, no grant needed');
  perform tests.as_postgres();

  update private.runtime_config set value = (now() - interval '1 day')::text where key = 'free_access_until';
  perform tests.as_user(tests.user_b());
  return next throws_ok(
    format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-120 an expired free period does not grant access');
  perform tests.as_postgres();
  delete from private.runtime_config where key = 'free_access_until';
end $$;

create or replace function tests.test_t121_free_access_start_workout() returns setof text language plpgsql as $$
declare
  v_gated uuid;
  v_day uuid;
  v_enr jsonb;
  v_cid uuid := gen_random_uuid();
begin
  v_gated := tests.make_program_release('t121-gated', tests.workout_release_a());
  select id into v_day from public.program_days where program_release_id = v_gated;
  insert into public.program_release_entitlements (program_release_id, entitlement_id) values (v_gated, tests.entitlement_premium());
  update public.program_releases set status = 'published' where id = v_gated;

  -- Enroll while the free period is active (no grant exists), so the enrollment itself pins the
  -- gated release; then let the free period expire before starting, to exercise start_workout's own
  -- inline entitlement re-check (a different code path from enroll_in_program's), not enroll's.
  insert into private.runtime_config (key, value) values ('free_access_until', (now() + interval '1 day')::text)
    on conflict (key) do update set value = excluded.value;
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), v_gated);
  perform tests.as_postgres();

  update private.runtime_config set value = (now() - interval '1 day')::text where key = 'free_access_until';
  perform tests.as_user(tests.user_a());
  return next throws_ok(
    format('select public.start_workout(%L, %L, %L, now())', v_cid, v_enr ->> 'enrollment_id', v_day),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-121 start_workout re-checks the free period on its own, not just via enroll');
  perform tests.as_postgres();

  update private.runtime_config set value = (now() + interval '1 day')::text where key = 'free_access_until';
  perform tests.as_user(tests.user_a());
  return next lives_ok(
    format('select public.start_workout(%L, %L, %L, now())', v_cid, v_enr ->> 'enrollment_id', v_day),
    'T-121 a reactivated free period lets start_workout proceed');
  perform tests.as_postgres();
  delete from private.runtime_config where key = 'free_access_until';
end $$;

create or replace function tests.test_t122_free_access_state_read_path() returns setof text language plpgsql as $$
declare
  v_until timestamptz := now() + interval '10 days';
begin
  insert into private.runtime_config (key, value) values ('free_access_until', v_until::text)
    on conflict (key) do update set value = excluded.value;

  perform tests.as_user(tests.user_a());
  return next is((select free_access_until from public.free_access_state), v_until, 'T-122 A reads the configured window');
  perform tests.as_user(tests.user_b());
  return next is((select free_access_until from public.free_access_state), v_until, 'T-122 B reads the same global window, not a per-user one');
  return next throws_ok('update public.free_access_state set free_access_until = now()', '42501', null, 'T-122 authenticated cannot write it');
  perform tests.as_anon();
  return next throws_ok('select * from public.free_access_state', '42501', null, 'T-122 anon is denied');
  perform tests.as_postgres();

  delete from private.runtime_config where key = 'free_access_until';
  return next is((select free_access_until from public.free_access_state), null, 'T-122 deleting the key clears the mirror');
end $$;

-- T-123 to T-132: the read models, over a synthetic history built through the real RPCs so every
-- number below is exactly what the app itself would have produced.

create or replace function tests.test_t123_metrics_totals_formula() returns setof text language plpgsql as $$
declare
  v_zero record;
  v_enr jsonb;
  v_cid1 uuid := gen_random_uuid();
  v_cid2 uuid := gen_random_uuid();
  v_cid3 uuid := gen_random_uuid();
  v_e0 uuid;
  v_e1 uuid;
  v_e2 uuid;
  v_payload jsonb;
  v_totals record;
begin
  perform tests.as_user(tests.user_a());
  select * into v_zero from public.metrics_totals;
  return next is(v_zero.sessions_completed, 0::bigint, 'T-123 a fresh user reads zero completed sessions, not an absent row');
  return next is(v_zero.total_volume_kg, 0::numeric, 'T-123 a fresh user reads zero volume');
  perform tests.as_postgres();

  -- Session 1: completed, two completed sets (one replayed) and one skipped, active_duration 600s.
  -- Started 30 minutes ago (as tests.start_session does) so `complete_workout`'s own check
  -- (active_duration_seconds <= elapsed + 60) has room for a realistic 600-second duration.
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  perform public.start_workout(v_cid1, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now() - interval '30 minutes');
  select e.id into v_e0 from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.client_session_id = v_cid1 and e.sort_order = 1;
  select e.id into v_e1 from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.client_session_id = v_cid1 and e.sort_order = 2;
  select e.id into v_e2 from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.client_session_id = v_cid1 and e.sort_order = 3;
  perform public.record_set_logs(v_cid1, jsonb_build_array(jsonb_build_object(
    'client_set_id', gen_random_uuid(), 'session_exercise_id', v_e0, 'set_number', 1,
    'completion_state', 'completed', 'reps', 10, 'load_kg', 20, 'performed_at', now())));
  v_payload := jsonb_build_array(jsonb_build_object(
    'client_set_id', gen_random_uuid(), 'session_exercise_id', v_e1, 'set_number', 1,
    'completion_state', 'completed', 'reps', 10, 'load_kg', 20, 'performed_at', now()));
  perform public.record_set_logs(v_cid1, v_payload); -- first write
  perform public.record_set_logs(v_cid1, v_payload); -- identical replay: must not double count
  perform public.record_set_logs(v_cid1, jsonb_build_array(jsonb_build_object(
    'client_set_id', gen_random_uuid(), 'session_exercise_id', v_e2, 'set_number', 1,
    'completion_state', 'skipped', 'performed_at', now())));
  perform public.complete_workout(v_cid1, now(), 600);

  -- Session 2: abandoned, one completed set. abandon_workout never sets active_duration_seconds
  -- (rpcs migration 9; the schema's own status check requires it null for `abandoned`), so it must
  -- not appear in the total.
  perform public.start_workout(v_cid2, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  select e.id into v_e0 from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.client_session_id = v_cid2 and e.sort_order = 1;
  perform public.record_set_logs(v_cid2, jsonb_build_array(jsonb_build_object(
    'client_set_id', gen_random_uuid(), 'session_exercise_id', v_e0, 'set_number', 1,
    'completion_state', 'completed', 'reps', 5, 'load_kg', 10, 'performed_at', now())));
  perform public.abandon_workout(v_cid2, now());

  -- Session 3: left active on purpose, one completed set with no load_kg (bodyweight): its reps
  -- still count, its volume contribution is zero, and its (absent) active_duration is not summed.
  perform public.start_workout(v_cid3, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  select e.id into v_e0 from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.client_session_id = v_cid3 and e.sort_order = 1;
  perform public.record_set_logs(v_cid3, jsonb_build_array(jsonb_build_object(
    'client_set_id', gen_random_uuid(), 'session_exercise_id', v_e0, 'set_number', 1,
    'completion_state', 'completed', 'reps', 3, 'performed_at', now())));

  select * into v_totals from public.metrics_totals;
  return next is(v_totals.sessions_completed, 1::bigint, 'T-123 one completed session');
  -- BEP2 (RFC-0010 §C.6): session 2 holds a completed set, so abandon_workout now ends it `partial` (its legacy
  -- two-argument call stores the elapsed time, 0 s here); it is no longer an abandoned session.
  return next is(v_totals.sessions_abandoned, 0::bigint, 'T-123 no abandoned session: the quit with a completed set is partial (BEP2)');
  return next is(v_totals.sessions_partial, 1::bigint, 'T-123 one partial session (BEP2)');
  return next is(v_totals.active_duration_seconds, 600::bigint, 'T-123 active duration from the completed and the partial (0 s) session');
  return next is(v_totals.total_reps, 28::bigint, 'T-123 total reps across every session status, replay not double counted');
  return next is(v_totals.total_volume_kg, 450::numeric, 'T-123 total volume: a null load contributes nothing');
  return next is(v_totals.sets_completed, 4::bigint, 'T-123 four completed sets');
  return next is(v_totals.sets_skipped, 1::bigint, 'T-123 one skipped set');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t124_metrics_totals_rls() returns setof text language plpgsql as $$
declare
  v_cid uuid := tests.start_session(tests.user_a(), gen_random_uuid());
  v_se uuid;
  v_a record;
  v_b record;
begin
  perform tests.as_user(tests.user_a());
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 1;
  perform public.record_set_logs(v_cid, jsonb_build_array(jsonb_build_object(
    'client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 1,
    'completion_state', 'completed', 'reps', 8, 'load_kg', 15, 'performed_at', now())));
  perform public.complete_workout(v_cid, now(), 300);

  select * into v_a from public.metrics_totals;
  return next is(v_a.sessions_completed, 1::bigint, 'T-124 A reads A''s own completed session');
  return next is(v_a.total_reps, 8::bigint, 'T-124 A reads A''s own reps');

  perform tests.as_user(tests.user_b());
  select * into v_b from public.metrics_totals;
  return next is(v_b.user_id, tests.user_b(), 'T-124 the row is scoped to the caller');
  return next is(v_b.sessions_completed, 0::bigint, 'T-124 B does not see A''s completed session');
  return next is(v_b.total_reps, 0::bigint, 'T-124 B does not see A''s reps');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t125_weekly_goal_counts_distinct_days() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
  v_cid1 uuid := gen_random_uuid();
  v_cid2 uuid := gen_random_uuid();
  v_row record;
  v_expected_start date := (date_trunc('week', (now() at time zone 'Asia/Riyadh')::date))::date;
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  perform public.start_workout(v_cid1, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  perform tests.log_completed_set(v_cid1);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid1, now(), 0);
  perform public.start_workout(v_cid2, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  perform tests.log_completed_set(v_cid2);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid2, now(), 0);

  select * into v_row from public.metrics_weekly_goal;
  return next is(v_row.weekly_goal_target, 3::smallint, 'T-125 the weekly target mirrors the profile');
  return next is(v_row.week_start, v_expected_start, 'T-125 the week starts on Monday, Asia/Riyadh');
  return next is(v_row.week_end, v_expected_start + 6, 'T-125 the week ends six days later');
  return next is(v_row.completed_days_this_week, 1::bigint,
    'T-125 two sessions completed on the same local day count as one day of progress');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t126_weekly_goal_no_profile() returns setof text language plpgsql as $$
declare
  v_bare uuid := gen_random_uuid();
begin
  perform tests.create_user(v_bare, 't126@example.test');
  perform tests.as_user(v_bare);
  return next is((select count(*) from public.metrics_weekly_goal), 0::bigint, 'T-126 no profile row means no weekly-goal row');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t127_program_progress() returns setof text language plpgsql as $$
declare
  v_enr jsonb;
  v_cid1 uuid := gen_random_uuid();
  v_cid2 uuid := gen_random_uuid();
  v_row record;
begin
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  perform public.start_workout(v_cid1, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  perform tests.log_completed_set(v_cid1);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid1, now(), 0);
  -- Repeat day 1 in a second session: completed_days must still count it once, not twice.
  perform public.start_workout(v_cid2, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  perform tests.log_completed_set(v_cid2);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid2, now(), 0);

  select * into v_row from public.metrics_program_progress where enrollment_id = (v_enr ->> 'enrollment_id')::uuid;
  return next is(v_row.program_total_days, 2::bigint, 'T-127 the home-start release has two program days');
  return next is(v_row.completed_days, 1::bigint, 'T-127 repeating day 1 still counts as one completed day');
  return next is(v_row.enrollment_status, 'active', 'T-127 the enrollment is still active (day 2 not done)');

  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.metrics_program_progress), 0::bigint, 'T-127 B has no rows of A''s enrollment');
  perform tests.as_postgres();
end $$;

-- T-128 to T-131 build the schedule directly on the seeded home-start release (week 1, day 1 =
-- offset 0, day 4 = offset 3 from `started_on`, per program_days), then move `started_on` into the
-- past by direct update (enroll_in_program always pins it to today) so the two scheduled dates land
-- on chosen historical days while every session is still started/completed through the real RPCs
-- within their normal windows.

create or replace function tests.test_t128_streak_rest_days_do_not_break_it() returns setof text language plpgsql as $$
declare
  v_today date;
  v_enr jsonb;
  v_enr_id uuid;
  v_day_a_date date;
  v_day_b_date date;
  v_row record;
begin
  perform tests.as_user(tests.user_a());
  v_today := (now() at time zone 'Asia/Riyadh')::date;
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  v_enr_id := (v_enr ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 10 where id = v_enr_id;
  v_day_a_date := v_today - 10; -- day 1, offset 0
  v_day_b_date := v_today - 7;  -- day 4, offset 3

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_1(),
    (v_day_a_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1()),
    (v_day_a_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_2(),
    (v_day_b_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_2()),
    (v_day_b_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);

  return next is(
    (select finished_local_date from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1()),
    v_day_a_date, 'T-128 day 1 stamps the intended local date');

  -- BEP2 (RFC-0010 rule M3): no schedule and no grace. The last counted day is seven days ago, before
  -- yesterday, so the run is 0; the rest days between the two programme days broke it anyway (Q-4).
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0,
    'T-128 M3: rest days and the idle days since break the run; the last counted day is before yesterday');
  return next is(v_row.as_of_date, v_today, 'T-128 as_of_date is the caller''s local today');
  return next is(v_row.completed_today, false, 'T-128 nothing was completed today');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t129_streak_breaks_on_a_missed_training_day() returns setof text language plpgsql as $$
declare
  v_today date;
  v_enr jsonb;
  v_enr_id uuid;
  v_day_a_date date;
  v_day_b_date date;
  v_row record;
begin
  perform tests.as_user(tests.user_a());
  v_today := (now() at time zone 'Asia/Riyadh')::date;
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  v_enr_id := (v_enr ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 10 where id = v_enr_id;
  v_day_a_date := v_today - 10; -- day 1, offset 0: completed
  v_day_b_date := v_today - 7;  -- day 4, offset 3: never done

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_1(),
    (v_day_a_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1()),
    (v_day_a_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  -- day 4 (v_day_b_date) is left with no session at all: a missed scheduled day.

  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0,
    'T-129 a missed day breaks the run outright (M3); day 1''s earlier completion is unreachable');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t130_streak_no_history_and_pending_today() returns setof text language plpgsql as $$
declare
  v_bare uuid := gen_random_uuid();
  v_row record;
  v_today date;
  v_enr jsonb;
  v_enr_id uuid;
begin
  perform tests.create_user(v_bare, 't130@example.test');
  perform tests.as_user(v_bare);
  return next is((select count(*) from public.metrics_current_streak()), 1::bigint, 'T-130 the function always returns one row');
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0, 'T-130 a user with no profile at all has a zero streak');
  perform tests.as_postgres();

  -- A user with a profile and an enrollment whose only scheduled day is today, not yet completed:
  -- today must not count yet, but must not retroactively break anything either (there is nothing
  -- earlier to break).
  perform tests.as_user(tests.user_a());
  v_today := (now() at time zone 'Asia/Riyadh')::date;
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  v_enr_id := (v_enr ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today where id = v_enr_id; -- day 1 = today

  perform tests.as_user(tests.user_a());
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0, 'T-130 a pending scheduled day today does not count yet');
  return next is(v_row.completed_today, false, 'T-130 completed_today is false before the session is completed');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t131_streak_cross_midnight_riyadh() returns setof text language plpgsql as $$
declare
  v_today date;
  v_enr jsonb;
  v_enr_id uuid;
  v_day_a_date date;
  v_day_b_date date;
  v_utc_late timestamptz;
  v_riyadh_date date;
  v_streak integer;
begin
  perform tests.as_user(tests.user_a());
  v_today := (now() at time zone 'Asia/Riyadh')::date;
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  v_enr_id := (v_enr ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  -- Place day 1 six days ago (Riyadh) and finish it at 23:30 UTC the day before: Asia/Riyadh is
  -- UTC+3, so the local date is already the next day. If the server ever stamped the UTC date
  -- instead of the profile's local date, this session would land one day earlier than scheduled.
  -- BEP2 (rule M3): the two days moved from today-6/today-3 to today-2/today-1, consecutive and ending
  -- yesterday, so the Riyadh stamp gives a run of 2 and a UTC stamp (today-3) would give 1.
  update public.program_enrollments set started_on = v_today - 2 where id = v_enr_id;
  v_day_a_date := v_today - 2; -- day 1, offset 0
  v_day_b_date := v_today - 1; -- day 4, completed normally the next day
  v_utc_late := ((v_today - 3)::text || ' 23:30:00+00')::timestamptz; -- 02:30 Riyadh on v_day_a_date

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_1(), v_utc_late - interval '10 minutes');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1()),
    v_utc_late, 0);
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_2(),
    (v_day_b_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_2()),
    (v_day_b_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);

  v_riyadh_date := (select finished_local_date from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1());
  return next is(v_riyadh_date, v_day_a_date, 'T-131 finished_local_date follows Asia/Riyadh, not UTC, across midnight');
  return next isnt(v_riyadh_date, (v_utc_late::date), 'T-131 the UTC calendar date alone would have been wrong');

  select streak_days into v_streak from public.metrics_current_streak();
  return next is(v_streak, 2,
    'T-131 the streak agrees with the Riyadh-dated completion, not the UTC one');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t132_anon_denied_on_every_new_object() returns setof text language plpgsql as $$
begin
  perform tests.as_anon();
  return next throws_ok('select * from public.free_access_state', '42501', null, 'T-132 anon denied on free_access_state');
  return next throws_ok('select * from public.metrics_totals', '42501', null, 'T-132 anon denied on metrics_totals');
  return next throws_ok('select * from public.metrics_weekly_goal', '42501', null, 'T-132 anon denied on metrics_weekly_goal');
  return next throws_ok('select * from public.metrics_program_progress', '42501', null, 'T-132 anon denied on metrics_program_progress');
  return next throws_ok('select * from public.metrics_current_streak()', '42501', null, 'T-132 anon denied on metrics_current_streak');
  perform tests.as_postgres();
end $$;

-- T-133 to T-136 were added by the S17 review pass (migration 20260906090003). Each one fails
-- against the original 20260906090002 definitions, so they are regression tests, not restatements.

create or replace function tests.test_t133_streak_does_not_grow_while_inactive() returns setof text language plpgsql as $$
declare
  v_today date;
  v_enr jsonb;
  v_enr_id uuid;
  v_day_a_date date;
  v_day_b_date date;
  v_row record;
begin
  -- `home-start` scheduled on the two days that fall thirteen and ten days ago, both completed, and
  -- then ten idle days. The schedule is exhausted, so under the original definition every idle day
  -- scored and the streak read 14 and would have kept climbing by one a day forever; a caller who
  -- finished a programme and stopped training must instead keep the two days they actually earned.
  perform tests.as_user(tests.user_a());
  v_today := (now() at time zone 'Asia/Riyadh')::date;
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  v_enr_id := (v_enr ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 13 where id = v_enr_id;
  v_day_a_date := v_today - 13; -- day 1, offset 0
  v_day_b_date := v_today - 10; -- day 4, offset 3

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_1(),
    (v_day_a_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1()),
    (v_day_a_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_2(),
    (v_day_b_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_2()),
    (v_day_b_date::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);

  -- BEP2 (rule M3): the ten idle days end the run (one missed day is enough). The original regression
  -- (14, climbing by one a day) still fails this assertion.
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0,
    'T-133 ten idle days after the schedule ended add nothing and, under M3, end the run');
  return next is(v_row.completed_today, false, 'T-133 an idle today is not a completed today');
  perform tests.as_postgres();

  -- A schedule that has not started yet is not a streak either. Under the original definition the
  -- walk was truncated to today and scored that one unscheduled day, so a caller who had never
  -- completed a single workout read a streak of 1.
  update public.program_enrollments set started_on = v_today + 2 where id = v_enr_id;
  delete from public.workout_sessions where user_id = tests.user_a();
  perform tests.as_user(tests.user_a());
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0,
    'T-133 an enrollment whose first scheduled day is still in the future reads zero, not one');
  return next isnt(v_row.as_of_date, null::date, 'T-133 as_of_date is still a real date');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t134_streak_is_stable_across_a_timezone_change() returns setof text language plpgsql as $$
declare
  v_today date;
  v_enr jsonb;
  v_enr_id uuid;
  v_before integer;
  v_after_east integer;
  v_after_west integer;
begin
  -- TM-27: `finished_local_date` is stamped once at completion (S04-D16) and never recomputed, so
  -- the days already earned must not move when the caller changes `profiles.timezone`. The history
  -- is placed so that no untrained scheduled day sits near today, which keeps the assertion about the
  -- stamped history alone and not about where "today" lands. FW1 (RFC-0003 M2) moved it from
  -- today-13/today-10 to today-5/today-2: after nine idle days outside the schedule the run now reads
  -- 0 in every timezone, which would make the comparison below vacuous. Two idle days stay allowed.
  -- BEP2 (rule M3): the current run now depends on where "today" lands in each timezone by design (one
  -- missed day breaks it), so the earned days are compared through metrics_best_streak()'s best run,
  -- which reads only the stamped days; they moved to today-3/today-2, before every timezone's today.
  perform tests.as_user(tests.user_a());
  v_today := (now() at time zone 'Asia/Riyadh')::date;
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  v_enr_id := (v_enr ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 3 where id = v_enr_id;

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_1(),
    ((v_today - 3)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_1()),
    ((v_today - 3)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  perform public.start_workout(gen_random_uuid(), v_enr_id, tests.day_2(),
    ((v_today - 2)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout((select client_session_id from public.workout_sessions where enrollment_id = v_enr_id and program_day_id = tests.day_2()),
    ((v_today - 2)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  select best_streak_days into v_before from public.metrics_best_streak();
  perform tests.as_postgres();

  update public.profiles set timezone = 'Pacific/Kiritimati' where user_id = tests.user_a(); -- UTC+14
  perform tests.as_user(tests.user_a());
  select best_streak_days into v_after_east from public.metrics_best_streak();
  perform tests.as_postgres();

  update public.profiles set timezone = 'Pacific/Midway' where user_id = tests.user_a(); -- UTC-11
  perform tests.as_user(tests.user_a());
  select best_streak_days into v_after_west from public.metrics_best_streak();
  perform tests.as_postgres();

  return next is(v_before, 2, 'T-134 the best run in the profile''s original timezone (M3)');
  return next is(v_after_east, v_before, 'T-134 moving the profile 11 hours east does not move the earned days (TM-27)');
  return next is(v_after_west, v_before, 'T-134 moving it 25 hours west does not either');
  return next is(
    (select count(distinct finished_local_date) from public.workout_sessions
     where user_id = tests.user_a() and status = 'completed'),
    2::bigint, 'T-134 the stamped finished_local_date values themselves never changed');

  update public.profiles set timezone = 'Asia/Riyadh' where user_id = tests.user_a();
end $$;

create or replace function tests.test_t135_free_access_mirror_cannot_go_stale() returns setof text language plpgsql as $$
declare
  v_until timestamptz := now() + interval '30 days';
begin
  -- A renamed key and a truncate both leave `private.runtime_config` with no free-access window.
  -- If the mirror kept the old value the client would show "everything is free" while
  -- private.free_access_active() answered false and enroll_in_program answered ENTITLEMENT_REQUIRED.
  insert into private.runtime_config (key, value) values ('free_access_until', v_until::text)
    on conflict (key) do update set value = excluded.value;
  return next is((select free_access_until from public.free_access_state), v_until,
    'T-135 the mirror holds the configured window');

  update private.runtime_config set key = 'free_access_until_retired' where key = 'free_access_until';
  return next is((select free_access_until from public.free_access_state), null::timestamptz,
    'T-135 renaming the key away clears the mirror instead of leaving it stale');
  return next is(private.free_access_active(), false, 'T-135 and the server agrees the window is gone');
  delete from private.runtime_config where key = 'free_access_until_retired';

  insert into private.runtime_config (key, value) values ('free_access_until', v_until::text)
    on conflict (key) do update set value = excluded.value;
  truncate private.runtime_config;
  return next is((select free_access_until from public.free_access_state), null::timestamptz,
    'T-135 truncating runtime_config clears the mirror too (a row trigger never sees a truncate)');
  insert into private.runtime_config (key, value) values ('environment', 'development')
    on conflict (key) do update set value = excluded.value;

  -- A value that cannot be parsed must read as "no window", never raise: this helper is on
  -- enroll_in_program's and start_workout's critical path, so raising would fail every enrolment and
  -- every workout start for every user. The sync trigger rejects such a write at the source, so the
  -- only way to stage one is to bypass it.
  alter table private.runtime_config disable trigger trg_runtime_config_sync_free_access;
  insert into private.runtime_config (key, value) values ('free_access_until', 'not-a-timestamp')
    on conflict (key) do update set value = excluded.value;
  alter table private.runtime_config enable trigger trg_runtime_config_sync_free_access;
  return next is(private.free_access_until(), null::timestamptz,
    'T-135 an unparseable stored value reads as no window');
  return next is(private.free_access_active(), false, 'T-135 and therefore as not active, without raising');
  return next throws_ok(
    $q$update private.runtime_config set value = 'still-not-a-timestamp' where key = 'free_access_until'$q$,
    '22007', null, 'T-135 the trigger still refuses to store a malformed window at the source');
  delete from private.runtime_config where key = 'free_access_until';
end $$;

create or replace function tests.test_t136_streak_today_and_as_of_date() returns setof text language plpgsql as $$
declare
  v_bare uuid := gen_random_uuid();
  v_enr jsonb;
  v_cid uuid := gen_random_uuid();
  v_row record;
begin
  -- The pre-onboarding caller: `as_of_date` used to come back null here, which the contract's
  -- documented shape never allowed for and which S16 would decode into a non-nullable DateTime.
  perform tests.create_user(v_bare, 't136@example.test');
  perform tests.as_user(v_bare);
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0, 'T-136 a caller with no profile still reads a zero streak');
  return next isnt(v_row.as_of_date, null::date, 'T-136 and a real as_of_date, never null');
  return next is(v_row.completed_today, false, 'T-136 and completed_today false');
  perform tests.as_postgres();

  -- The positive `completed_today` case, which nothing else in the suite covered.
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), tests.program_release());
  perform public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, tests.day_1(), now());
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, now(), 0);

  select * into v_row from public.metrics_current_streak();
  return next is(v_row.completed_today, true, 'T-136 completing today''s scheduled day sets completed_today');
  return next is(v_row.streak_days, 1, 'T-136 and earns exactly one streak day');
  return next is(v_row.as_of_date, (now() at time zone 'Asia/Riyadh')::date, 'T-136 as_of_date is the caller''s local today');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t137_streak_ignores_a_left_programmes_later_days() returns setof text language plpgsql as $$
declare
  v_today date;
  v_a uuid;
  v_a_enr uuid;
  v_b_enr uuid;
  v_row record;
begin
  -- S17-D09. Programme A schedules three days; the caller trains the first, misses the second while
  -- still enrolled, then leaves. Its third day falls after they left, and the programme they moved
  -- to does not schedule that date. The run must break on the missed day they were enrolled for and
  -- must NOT break on the phantom day after they left.
  --
  --   today-10  A day 1 (offset 0)   enrolled, completed
  --   today-8   A day 3 (offset 2)   enrolled, MISSED      -> the legitimate break
  --   today-7                        A abandoned here
  --   today-6   B day 1 (offset 0)   completed
  --   today-5   A day 6 (offset 5)   phantom, after leaving -> must not break
  --   today-3   B day 4 (offset 3)   completed
  --
  -- Expected 2 (today-6 and today-3). Before this fix the phantom day scored a break and the answer
  -- was 1; without the "while enrolled" bound being *inclusive* of days actually served it would
  -- have been 3, losing the real miss.
  v_today := (now() at time zone 'Asia/Riyadh')::date;

  v_a := tests.make_program_release('t137-left', tests.workout_release_a());
  insert into public.program_days (program_release_id, week_number, day_number, workout_release_id)
  values (v_a, 1, 3, tests.workout_release_a()), (v_a, 1, 6, tests.workout_release_a());
  update public.program_releases set status = 'published' where id = v_a;

  perform tests.as_user(tests.user_a());
  v_a_enr := (public.enroll_in_program(gen_random_uuid(), v_a) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 10 where id = v_a_enr;

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_a_enr,
    (select id from public.program_days where program_release_id = v_a and day_number = 1),
    ((v_today - 10)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(
    (select client_session_id from public.workout_sessions where enrollment_id = v_a_enr),
    ((v_today - 10)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  perform public.leave_program(v_a_enr);
  perform tests.as_postgres();
  update public.program_enrollments
  set abandoned_at = ((v_today - 7)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh'
  where id = v_a_enr;

  perform tests.as_user(tests.user_a());
  v_b_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 6 where id = v_b_enr;

  perform tests.as_user(tests.user_a());
  perform public.start_workout(gen_random_uuid(), v_b_enr, tests.day_1(),
    ((v_today - 6)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(
    (select client_session_id from public.workout_sessions where enrollment_id = v_b_enr and program_day_id = tests.day_1()),
    ((v_today - 6)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);
  perform public.start_workout(gen_random_uuid(), v_b_enr, tests.day_2(),
    ((v_today - 3)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh');
  perform tests.log_active_set();  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(
    (select client_session_id from public.workout_sessions where enrollment_id = v_b_enr and program_day_id = tests.day_2()),
    ((v_today - 3)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', 0);

  -- BEP2 (rule M3): schedules no longer enter the rule, so neither the missed day nor the phantom day
  -- matters; today-3 is the last counted day, before yesterday, so the current run is 0 and the best is 1
  -- (no two counted days are consecutive). S17-D09's enrolment window is gone with M2.
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.streak_days, 0,
    'T-137 M3: the last counted day (today-3) is before yesterday, so the run is 0 whatever the schedules say');
  return next is((select best_streak_days from public.metrics_best_streak()), 1,
    'T-137 M3: no two counted days are consecutive, so the best run is 1');
  return next is(
    (select count(*)::int from public.workout_sessions s
     where s.user_id = tests.user_a() and s.status = 'completed'),
    3, 'T-137 three sessions were completed in total');
  perform tests.as_postgres();
end $$;

-- T-138 (S18): metrics_weekly_goal must read the caller's own profiles.timezone -----------------
--
-- The gap this closes, recorded by S17R and carried by the S17 coordinator gate: T-125 asserts the
-- week boundary against `Asia/Riyadh`, which is also the column default and the timezone of every
-- other test profile, so it cannot tell "the view reads profiles.timezone" from "the view uses a
-- server default" — and nothing else proved the read at all (T-134 covers the streak only).
--
-- No behavioural assertion can close that gap on its own. The whole tz database spans UTC-12..UTC+14
-- (26 hours), so the caller's local date can differ from the Riyadh date by at most one day, and
-- `date_trunc('week', ...)` only moves when that one-day shift crosses a Monday — two days in seven.
-- On the other five, every timezone on earth yields the same ISO week and no output of this view can
-- distinguish the two implementations. So this test pairs the behavioural assertions (which pin the
-- formula, and do discriminate on the days where a week boundary is in reach) with a structural one
-- that discriminates every day: a view that hard-coded a timezone would record no dependency on the
-- `profiles.timezone` column, and Postgres records view dependencies per column.
create or replace function tests.test_t138_weekly_goal_reads_the_profile_timezone() returns setof text language plpgsql as $$
declare
  -- Chosen from the current instant so the caller's local date always differs from the Riyadh one:
  -- Kiritimati (UTC+14) is a day ahead of Riyadh from 13:00 Riyadh, Midway (UTC-11) a day behind
  -- before 14:00. The overlap makes the pair total.
  v_alt text := case when (now() at time zone 'Asia/Riyadh')::time >= time '13:00'
                     then 'Pacific/Kiritimati' else 'Pacific/Midway' end;
  v_riyadh_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_local_today date;
  v_week_start date;
  v_enr uuid;
  v_cid1 uuid := gen_random_uuid();
  v_cid2 uuid := gen_random_uuid();
  v_row record;
  v_depends boolean;
begin
  update public.profiles set timezone = v_alt where user_id = tests.user_a();
  v_local_today := (now() at time zone v_alt)::date;
  v_week_start := (date_trunc('week', v_local_today))::date;

  return next isnt(v_local_today, v_riyadh_today,
    'T-138 fixture: the caller''s local date really differs from the Asia/Riyadh default');

  perform tests.as_user(tests.user_a());
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform public.start_workout(v_cid1, v_enr, tests.day_1(), now());
  perform tests.log_completed_set(v_cid1);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid1, now(), 0);
  perform public.start_workout(v_cid2, v_enr, tests.day_2(), now());
  perform tests.log_completed_set(v_cid2);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid2, now(), 0);
  perform tests.as_postgres();

  -- One completed day inside the profile-timezone week, one the day before it. A view anchored on a
  -- different week would count a different number whenever the two weeks differ.
  update public.workout_sessions set finished_local_date = v_week_start
    where client_session_id = v_cid1;
  update public.workout_sessions set finished_local_date = v_week_start - 1
    where client_session_id = v_cid2;

  perform tests.as_user(tests.user_a());
  select * into v_row from public.metrics_weekly_goal;
  return next is(v_row.week_start, v_week_start,
    'T-138 week_start is the Monday of the caller''s own profile timezone, not the server default');
  return next is(v_row.week_end, v_week_start + 6, 'T-138 week_end follows that same week');
  return next is(v_row.completed_days_this_week, 1::bigint,
    'T-138 only the day inside the profile-timezone week counts');
  perform tests.as_postgres();

  -- Structural, and the assertion that discriminates on every day of the week: the view's rewrite
  -- rule must depend on the `profiles.timezone` column itself.
  select exists (
    select 1
    from pg_catalog.pg_depend d
    join pg_catalog.pg_rewrite r on r.oid = d.objid
    join pg_catalog.pg_class v on v.oid = r.ev_class
    join pg_catalog.pg_namespace vn on vn.oid = v.relnamespace
    join pg_catalog.pg_class t on t.oid = d.refobjid
    join pg_catalog.pg_namespace tn on tn.oid = t.relnamespace
    join pg_catalog.pg_attribute a on a.attrelid = d.refobjid and a.attnum = d.refobjsubid
    where d.classid = 'pg_catalog.pg_rewrite'::regclass
      and vn.nspname = 'public' and v.relname = 'metrics_weekly_goal'
      and tn.nspname = 'public' and t.relname = 'profiles'
      and a.attname = 'timezone')
  into v_depends;
  return next ok(v_depends,
    'T-138 the view depends on public.profiles.timezone, so the timezone cannot be hard-coded');

  update public.profiles set timezone = 'Asia/Riyadh' where user_id = tests.user_a();
end $$;
