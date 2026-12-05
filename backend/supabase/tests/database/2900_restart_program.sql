-- Covers: T-347 to T-360 (MED1, DR7's server half; RFC-0011 §F.6 cases 1-14 in order, migration 20261105120002;
-- D-060 Q6, D-061). RFC-0011 numbered them from T-347, the next free id after CNT8's T-346, so no shift.
-- Helpers `tests.rs_*` are plpgsql (late-bound), so they may call helpers of files that load later.

-- As p_user: restart_program; back to postgres.
create or replace function tests.rs_restart(p_user uuid, p_enrollment uuid, p_client uuid default gen_random_uuid())
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.restart_program(p_enrollment, p_client);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: the {sqlstate, code, detail} restart_program raises, or null.
create or replace function tests.rs_err(p_user uuid, p_enrollment uuid, p_client uuid default gen_random_uuid())
returns jsonb language plpgsql as $$
begin
  return tests.pr_err(p_user, format('select public.restart_program(%L, %L)', p_enrollment, p_client));
end $$;

create or replace function tests.rs_enrollment(p_id uuid) returns public.program_enrollments language sql as $$
  select e.* from public.program_enrollments e where e.id = p_id
$$;

-- A published synthetic programme (one day of workout_release_a), its release id.
create or replace function tests.rs_program(p_slug text) returns uuid language plpgsql as $$
declare
  v_rel uuid := tests.make_program_release(p_slug, tests.workout_release_a());
begin
  update public.program_releases set status = 'published' where id = v_rel;
  return v_rel;
end $$;

-- As p_user: enrol in p_release; the enrolment id.
create or replace function tests.rs_enroll(p_user uuid, p_release uuid) returns uuid language plpgsql as $$
declare
  v_id uuid;
begin
  perform tests.as_user(p_user);
  v_id := (public.enroll_in_program(gen_random_uuid(), p_release) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  return v_id;
end $$;

-- T-347: an active enrolment restarts at day 1 -------------------------------------------------------------------------
create or replace function tests.test_t347_restart_active_enrollment() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
  v_client uuid := gen_random_uuid();
  v_res jsonb;
  v_new public.program_enrollments;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.fb_enrollment(v_x);
  update public.program_enrollments set started_on = started_on - 10 where id = v_old;
  v_res := tests.rs_restart(v_x, v_old, v_client);
  v_new := tests.rs_enrollment((v_res ->> 'enrollment_id')::uuid);
  return next is((tests.rs_enrollment(v_old)).status::text, 'abandoned', 'T-347 the old enrolment is abandoned');
  return next ok((tests.rs_enrollment(v_old)).abandoned_at is not null, 'T-347 with its abandoned_at');
  return next is(v_new.status::text, 'active', 'T-347 the new enrolment is active');
  return next is((select pr.program_id from public.program_releases pr where pr.id = v_new.program_release_id),
    (select pr.program_id from public.program_releases pr where pr.id = tests.program_release()), 'T-347 in the same programme');
  return next is(v_new.started_on, (now() at time zone 'Asia/Riyadh')::date, 'T-347 starting on the caller''s local today');
  return next is(v_new.restarted_from_enrollment_id, v_old, 'T-347 linked to the enrolment it replaced');
  return next is(v_new.client_enrollment_id, v_client, 'T-347 under the caller''s client id');
  return next is(v_res, jsonb_build_object('enrollment_id', v_new.id, 'client_enrollment_id', v_client,
      'program_release_id', tests.program_release(), 'status', 'active', 'started_on', v_new.started_on, 'created', true,
      'restarted_from_enrollment_id', v_old, 'release_changed', false),
    'T-347 the answer is enrollment_json plus the link, the release and release_changed');
end $$;

-- T-348: nothing is deleted; streak and weekly goal unchanged -----------------------------------------------------------
create or replace function tests.test_t348_restart_keeps_history() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
  v_counts text;
  v_streak text;
  v_goal text;
  v_adjusted integer;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_complete_day(v_x, tests.day_1());
  perform tests.as_user(v_x);
  insert into public.session_feedback (session_id, feel)
  select s.id, 'just_right' from public.workout_sessions s where s.user_id = v_x and s.status = 'completed';
  perform tests.as_postgres();
  v_old := tests.fb_enrollment(v_x);
  perform tests.fb_adjust(v_x, v_old, 1);
  v_counts := tests.pr_counts(v_x);
  perform tests.as_user(v_x);
  v_streak := (select to_jsonb(s)::text from public.metrics_current_streak() s);
  v_goal := (select to_jsonb(g)::text from public.metrics_weekly_goal g);
  perform tests.as_postgres();
  v_res := tests.rs_restart(v_x, v_old);
  return next is(replace(tests.pr_counts(v_x), 'enrollments=2', 'enrollments=1'), v_counts,
    'T-348 sessions, snapshot rows, set logs, feedback and adjustments survive; one enrolment is added');
  return next is((select count(*) from public.workout_sessions where user_id = v_x and enrollment_id = v_old), 1::bigint,
    'T-348 the old enrolment keeps its session');
  perform tests.as_user(v_x);
  return next is((select to_jsonb(s)::text from public.metrics_current_streak() s), v_streak, 'T-348 metrics_current_streak is unchanged');
  return next is((select to_jsonb(g)::text from public.metrics_weekly_goal g), v_goal, 'T-348 metrics_weekly_goal is unchanged');
  perform tests.as_postgres();
  v_adjusted := (select count(*) from public.program_enrollment_adjustments where enrollment_id = (v_res ->> 'enrollment_id')::uuid);
  return next is(v_adjusted, 0, 'T-348 the new enrolment starts with no difficulty adjustment (RFC-0004 Q-6)');
end $$;

-- T-349: a replay returns the same row ----------------------------------------------------------------------------------
create or replace function tests.test_t349_restart_replay() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
  v_client uuid := gen_random_uuid();
  v_first jsonb;
  v_again jsonb;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.fb_enrollment(v_x);
  v_first := tests.rs_restart(v_x, v_old, v_client);
  v_again := tests.rs_restart(v_x, v_old, v_client);
  return next is(v_again - 'created', v_first - 'created', 'T-349 a replay answers the same enrolment');
  return next is(v_again -> 'created', 'false'::jsonb, 'T-349 with created: false');
  return next is((select count(*) from public.program_enrollments where user_id = v_x), 2::bigint, 'T-349 and adds no row');
end $$;

-- T-350: the same client id for another enrolment -----------------------------------------------------------------------
create or replace function tests.test_t350_restart_payload_mismatch() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
  v_client uuid := gen_random_uuid();
  v_new uuid;
  v_plain uuid;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.fb_enrollment(v_x);
  v_new := (tests.rs_restart(v_x, v_old, v_client) ->> 'enrollment_id')::uuid;
  return next is(tests.rs_err(v_x, v_new, v_client),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'detail', jsonb_build_object('existing_id', v_new)),
    'T-350 the same client id with another p_enrollment_id is IDEMPOTENCY_PAYLOAD_MISMATCH');
  v_plain := (select client_enrollment_id from public.program_enrollments where id = v_old);
  return next is(tests.rs_err(v_x, v_new, v_plain) ->> 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH',
    'T-350 so is the client id of a plain enrolment');
  return next is((tests.rs_enrollment(v_new)).status::text, 'active', 'T-350 and nothing changed');
end $$;

-- T-351: another user's enrolment (cross-user negative) -----------------------------------------------------------------
create or replace function tests.test_t351_restart_cross_user() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_theirs uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  v_theirs := tests.fb_enrollment(v_y);
  return next is(tests.rs_err(v_x, v_theirs),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'ENROLLMENT_NOT_FOUND', 'detail', jsonb_build_object('enrollment_id', v_theirs)),
    'T-351 X restarting Y''s enrolment is ENROLLMENT_NOT_FOUND');
  return next is((tests.rs_enrollment(v_theirs)).status::text, 'active', 'T-351 Y''s enrolment stays active');
  return next is((select count(*) from public.program_enrollments where user_id in (v_x, v_y)), 1::bigint, 'T-351 and no row is added');
end $$;

-- T-352: an abandoned enrolment --------------------------------------------------------------------------------------------
create or replace function tests.test_t352_restart_abandoned() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.fb_enrollment(v_x);
  perform tests.as_user(v_x);
  perform public.leave_program(v_old);
  perform tests.as_postgres();
  return next is(tests.rs_err(v_x, v_old),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'ENROLLMENT_NOT_ACTIVE', 'detail', jsonb_build_object('enrollment_id', v_old, 'status', 'abandoned')),
    'T-352 an abandoned enrolment is ENROLLMENT_NOT_ACTIVE');
end $$;

-- T-353: a completed enrolment ------------------------------------------------------------------------------------------------
create or replace function tests.test_t353_restart_completed() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
  v_other uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.fb_enrollment(v_x);
  update public.program_enrollments set status = 'completed', completed_at = now() - interval '1 day' where id = v_old;
  v_other := tests.rs_enroll(v_x, tests.rs_program('t353-other'));
  return next is(tests.rs_err(v_x, v_old) ->> 'code', 'ENROLLMENT_ACTIVE_EXISTS',
    'T-353 a completed enrolment with another active one is ENROLLMENT_ACTIVE_EXISTS');
  return next is(tests.rs_err(v_x, v_old) #>> '{detail,active_enrollment_id}', v_other::text, 'T-353 naming the active one');
  update public.program_enrollments set status = 'abandoned', abandoned_at = now() where id = v_other;
  v_res := tests.rs_restart(v_x, v_old);
  return next is(v_res ->> 'status', 'active', 'T-353 with no other active enrolment it restarts');
  return next is((tests.rs_enrollment(v_old)).status::text, 'completed', 'T-353 and the old one stays completed');
end $$;

-- T-354: a workout in progress in it ----------------------------------------------------------------------------------------
create or replace function tests.test_t354_restart_active_session() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
  v_old uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.start_session(v_x, v_cid, tests.day_1());
  v_old := (tests.pr_row(v_x, v_cid)).enrollment_id;
  return next is(tests.rs_err(v_x, v_old),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_ACTIVE_EXISTS',
      'detail', jsonb_build_object('session_id', (tests.pr_row(v_x, v_cid)).id, 'client_session_id', v_cid)),
    'T-354 an active session in the enrolment is SESSION_ACTIVE_EXISTS');
  return next is((tests.rs_enrollment(v_old)).status::text, 'active', 'T-354 the enrolment stays active');
  return next is((tests.pr_row(v_x, v_cid)).status::text, 'active', 'T-354 and the workout is not abandoned (Q-12)');
end $$;

-- T-355: a re-released programme -----------------------------------------------------------------------------------------------
create or replace function tests.test_t355_restart_new_release() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_r1 uuid := tests.rs_program('t355-prog');
  v_r2 uuid;
  v_old uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.rs_enroll(v_x, v_r1);
  insert into public.program_releases (program_id, release_number, goal_id, difficulty, duration_weeks, sessions_per_week)
  select program_id, 2, goal_id, difficulty, duration_weeks, sessions_per_week from public.program_releases where id = v_r1
  returning id into v_r2;
  insert into public.program_translations (program_release_id, locale, title, description, source_kind, approved_by, approved_at)
  select v_r2, locale, title, description, source_kind, approved_by, approved_at from public.program_translations where program_release_id = v_r1;
  insert into public.program_days (program_release_id, week_number, day_number, workout_release_id)
  select v_r2, week_number, day_number, workout_release_id from public.program_days where program_release_id = v_r1;
  update public.program_releases set status = 'retired' where id = v_r1;
  update public.program_releases set status = 'published' where id = v_r2;
  v_res := tests.rs_restart(v_x, v_old);
  return next is(v_res ->> 'program_release_id', v_r2::text, 'T-355 the restart moves to the published release 2');
  return next is(v_res -> 'release_changed', 'true'::jsonb, 'T-355 with release_changed: true');
  return next is((tests.rs_enrollment(v_old)).program_release_id, v_r1, 'T-355 the old enrolment keeps release 1');
end $$;

-- T-356: no published release -----------------------------------------------------------------------------------------------------
create or replace function tests.test_t356_restart_release_gone() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_r1 uuid := tests.rs_program('t356-prog');
  v_old uuid;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.rs_enroll(v_x, v_r1);
  update public.program_releases set status = 'retired' where id = v_r1;
  return next is(tests.rs_err(v_x, v_old),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'RELEASE_NOT_AVAILABLE', 'detail', jsonb_build_object('program_release_id', v_r1)),
    'T-356 a programme with no published release is RELEASE_NOT_AVAILABLE');
  return next is((tests.rs_enrollment(v_old)).status::text, 'active', 'T-356 and the enrolment stays active');
end $$;

-- T-357: a withdrawn consent ----------------------------------------------------------------------------------------------------
create or replace function tests.test_t357_restart_consent() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
begin
  perform tests.onboard_user(v_x);
  v_old := tests.fb_enrollment(v_x);
  delete from public.user_consents uc using public.legal_document_versions v
  where uc.user_id = v_x and v.id = uc.legal_document_version_id and v.document_kind = 'terms';
  return next is(tests.rs_err(v_x, v_old),
    '{"sqlstate":"PT412","code":"ONBOARDING_INCOMPLETE","detail":{"missing":["consents"]}}'::jsonb,
    'T-357 without the consents in force the restart is ONBOARDING_INCOMPLETE');
  return next is((tests.rs_enrollment(v_old)).status::text, 'active', 'T-357 and nothing changed');
end $$;

-- T-358: privileges and arguments (P-005 = 17 is asserted in 100_privileges.sql) ------------------------------------------
create or replace function tests.test_t358_restart_hardening() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
begin
  perform tests.as_anon();
  return next throws_ok(format('select public.restart_program(%L, %L)', gen_random_uuid(), gen_random_uuid()), '42501', null,
    'T-358 anon cannot execute restart_program');
  perform tests.cu_as_no_subject();
  return next throws_ok(format('select public.restart_program(%L, %L)', gen_random_uuid(), gen_random_uuid()), 'PT401', 'AUTH_REQUIRED',
    'T-358 no subject is AUTH_REQUIRED');
  perform tests.as_postgres();
  return next is(tests.pr_err(tests.user_a(), format('select public.restart_program(null, %L)', gen_random_uuid())),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_enrollment_id"}}'::jsonb, 'T-358 a null enrolment is INVALID_ARGUMENT');
  return next is(tests.pr_err(tests.user_a(), format('select public.restart_program(%L, null)', gen_random_uuid())) #>> '{detail,field}',
    'p_client_enrollment_id', 'T-358 a null client id too');
  return next ok((select p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres' and array_to_string(p.proconfig, ',') = 'search_path=""'
                  from pg_proc p where p.oid = 'public.restart_program(uuid, uuid)'::regprocedure),
    'T-358 restart_program is security definer, owned by postgres, with an empty search_path');
  return next ok(has_function_privilege('authenticated', 'public.restart_program(uuid, uuid)', 'EXECUTE')
             and not has_function_privilege('authenticated', 'private.restart_json(public.program_enrollments, boolean)', 'EXECUTE'),
    'T-358 authenticated executes the RPC, not its private helper');
  return next ok(not has_column_privilege('authenticated', 'public.program_enrollments', 'restarted_from_enrollment_id', 'UPDATE')
             and has_column_privilege('authenticated', 'public.program_enrollments', 'restarted_from_enrollment_id', 'SELECT'),
    'T-358 the link is readable and not writable by clients');
  perform tests.onboard_user(v_x);
  return next throws_ok(format('update public.program_enrollments set restarted_from_enrollment_id = id where id = %L', tests.fb_enrollment(v_x)),
    '23514', null, 'T-358 an enrolment never links to itself');
end $$;

-- T-359: reset_progress and delete_training_history with a restart link ---------------------------------------------------------
create or replace function tests.test_t359_restart_link_and_deletes() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_old uuid;
  v_new uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  v_old := tests.fb_enrollment(v_x);
  v_new := (tests.rs_restart(v_x, v_old) ->> 'enrollment_id')::uuid;
  -- The old row alone deleted (as a reset cutoff between the two would): the link goes null, the new row stays.
  delete from public.program_enrollments where id = v_old;
  return next ok((tests.rs_enrollment(v_new)).restarted_from_enrollment_id is null and (tests.rs_enrollment(v_new)).status = 'active',
    'T-359 deleting the replaced enrolment sets the link to null');
  v_res := tests.pr_reset(v_x, gen_random_uuid());
  return next is(v_res #>> '{deleted,enrollments}', '1', 'T-359 reset_progress succeeds after a restart');
  v_old := tests.fb_enrollment(v_y);
  perform tests.rs_restart(v_y, v_old);
  perform tests.as_user(v_y);
  return next lives_ok($q$select public.delete_training_history('DELETE_TRAINING_HISTORY')$q$,
    'T-359 delete_training_history succeeds with a restart link present');
  perform tests.as_postgres();
  return next is((select count(*) from public.program_enrollments where user_id = v_y), 0::bigint, 'T-359 and deletes both enrolments');
end $$;

-- T-360: a fresh frontier -----------------------------------------------------------------------------------------------------------
create or replace function tests.test_t360_restart_fresh_frontier() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_old uuid;
  v_new uuid;
  v_cid uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_complete_day(v_x, tests.day_1());
  v_old := tests.fb_enrollment(v_x);
  v_new := (tests.rs_restart(v_x, v_old) ->> 'enrollment_id')::uuid;
  return next is(tests.pr_err(v_x, format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_new, tests.day_2())),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'PROGRAM_DAY_LOCKED',
      'detail', jsonb_build_object('program_day_id', tests.day_2(), 'next_program_day_id', tests.day_1())),
    'T-360 day 2 of the new enrolment is PROGRAM_DAY_LOCKED although day 1 was done in the old one');
  perform tests.as_user(v_x);
  perform public.start_workout(v_cid, v_new, tests.day_1(), now());
  perform tests.as_postgres();
  return next is((tests.pr_row(v_x, v_cid)).enrollment_id, v_new, 'T-360 day 1 starts in the new enrolment');
end $$;
