-- Covers: T-287 to T-337 (BEP2, RFC-0010 §K; docs/architecture/ACCESS_MATRIX.md).
--
-- RFC-0010 §K numbered these cases T-278..T-327, but CNT3a took T-278..T-286 (DOC8-F07), so BEP2 shifts every case
-- by +9: RFC T-n is T-(n+9) here. T-337 is new (D-057: complete_workout refuses a zero-set session, DOC8-F02). The
-- file is 2500 because CNT3a's 2300_content_schema_v2.sql holds the RFC's planned 2300 name.
--   partial sessions T-287..T-294 (RFC T-278..T-285); resume T-295..T-304 (T-286..T-295); streak M3 and the weekly
--   goal T-305..T-314 (T-296..T-305); sequential unlock T-315..T-320 (T-306..T-311); reset T-321..T-328
--   (T-312..T-319); body goals T-329..T-336 (T-320..T-327); zero-set completion T-337.
-- Helpers `tests.pr_*` are plpgsql (late-bound), so they may call helpers of files that load later.

-- As p_user: start a free workout of workout_release_a at p_at (the seeded multi-exercise release); back to postgres.
create or replace function tests.pr_free(p_user uuid, p_at timestamptz default now() - interval '30 minutes',
  p_cid uuid default gen_random_uuid()) returns uuid language plpgsql as $$
begin
  perform tests.as_user(p_user);
  perform public.start_free_workout(p_cid, tests.workout_release_a(), p_at);
  perform tests.as_postgres();
  return p_cid;
end $$;

-- As p_user: one set (set 1, round 1) at snapshot position p_pos, performed a minute after the start.
create or replace function tests.pr_log(p_user uuid, p_cid uuid, p_pos integer, p_state text default 'completed',
  p_set integer default 1) returns void language plpgsql as $$
declare
  v_se uuid;
  v_at timestamptz;
begin
  select e.id, s.started_at + interval '1 minute' into v_se, v_at
  from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.user_id = p_user and s.client_session_id = p_cid
  order by e.sort_order offset p_pos - 1 limit 1;
  perform tests.as_user(p_user);
  perform public.record_set_logs(p_cid, jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(),
    'session_exercise_id', v_se, 'set_number', p_set, 'completion_state', p_state,
    'reps', case when p_state = 'completed' then 8 end, 'performed_at', v_at)));
  perform tests.as_postgres();
end $$;

-- As p_user: abandon_workout (three-argument form when p_active is given, else the legacy two-argument call).
create or replace function tests.pr_quit(p_user uuid, p_cid uuid, p_active integer default null,
  p_at timestamptz default now()) returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  if p_active is null then
    v_res := public.abandon_workout(p_cid, p_at);
  else
    v_res := public.abandon_workout(p_cid, p_at, p_active);
  end if;
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: resume_workout; back to postgres.
create or replace function tests.pr_resume(p_user uuid, p_cid uuid, p_source uuid, p_at timestamptz default now())
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.resume_workout(p_cid, p_source, p_at);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: the error p_sql raises ({sqlstate, code, detail}) or null; back to postgres.
create or replace function tests.pr_err(p_user uuid, p_sql text) returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := tests.fb_error(p_sql);
  perform tests.as_postgres();
  return v_res;
end $$;

-- The caller's session row by client id (as postgres).
create or replace function tests.pr_row(p_user uuid, p_cid uuid) returns public.workout_sessions language sql as $$
  select s.* from public.workout_sessions s where s.user_id = p_user and s.client_session_id = p_cid
$$;

-- A free session on p_day (noon Asia/Riyadh, or 25 minutes ago when that noon is not yet past) with one completed
-- set, quit 20 minutes later with 600 active seconds: a partial session counted on p_day.
create or replace function tests.pr_partial_on(p_user uuid, p_day date) returns uuid language plpgsql as $$
declare
  v_at timestamptz := least((p_day::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', now() - interval '25 minutes');
  v_cid uuid := tests.pr_free(p_user, v_at);
begin
  perform tests.pr_log(p_user, v_cid, 1);
  perform tests.pr_quit(p_user, v_cid, 600, v_at + interval '20 minutes');
  return v_cid;
end $$;

-- As p_user: a completed programme session on p_day of the user's active home-start enrolment.
create or replace function tests.pr_complete_day(p_user uuid, p_day uuid, p_cid uuid default gen_random_uuid())
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.start_session(p_user, p_cid, p_day);
  perform tests.pr_log(p_user, p_cid, 1);
  perform tests.as_user(p_user);
  v_res := public.complete_workout(p_cid, now(), 600);
  perform tests.as_postgres();
  return v_res;
end $$;

-- ===================================================================================================================
-- Partial sessions (RFC-0010 §C.1-§C.3)
-- ===================================================================================================================

-- T-287: one completed set -> partial, with the local day, the active seconds and the progress -----------------------
create or replace function tests.test_t287_quit_with_a_completed_set_is_partial() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
  v_res jsonb;
  v_row public.workout_sessions;
  v_total integer;
begin
  perform tests.onboard_user(v_x);
  -- 23:30 UTC is 02:30 the next day in Asia/Riyadh: the local day must be the profile's.
  v_cid := tests.pr_free(v_x, (((now() at time zone 'UTC')::date - 1)::timestamp + interval '23 hours 20 minutes') at time zone 'UTC');
  perform tests.pr_log(v_x, v_cid, 1);
  perform tests.pr_log(v_x, v_cid, 2, 'skipped');
  v_res := tests.pr_quit(v_x, v_cid, 300, (((now() at time zone 'UTC')::date - 1)::timestamp + interval '23 hours 30 minutes') at time zone 'UTC');
  v_row := tests.pr_row(v_x, v_cid);
  v_total := (select count(*) from public.session_exercises where session_id = v_row.id);
  return next is(v_row.status::text, 'partial', 'T-287 a quit after one completed set stores partial');
  return next is(v_row.finished_local_date, (now() at time zone 'UTC')::date, 'T-287 with the Asia/Riyadh local day of the quit');
  return next is(v_row.active_duration_seconds, 300, 'T-287 and the measured active seconds');
  return next is(v_res - 'progress' - 'session_id' - 'finished_at',
    jsonb_build_object('status', 'partial', 'finished_local_date', (now() at time zone 'UTC')::date,
      'active_duration_seconds', 300, 'already_abandoned', false),
    'T-287 the answer carries the verdict, the day and the active seconds');
  return next is(v_res -> 'progress', jsonb_build_object('done', 2, 'total', v_total,
      'percent', round(100.0 * 2 / v_total)::int),
    'T-287 progress counts the two leading logged exercises (completed or skipped)');
  return next is((select count(*) from public.program_enrollments where user_id = v_x), 0::bigint,
    'T-287 a free partial creates no enrolment');
end $$;

-- T-288: only skipped sets -> abandoned ---------------------------------------------------------------------------
create or replace function tests.test_t288_quit_with_only_skipped_sets_is_abandoned() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_cid, 1, 'skipped');
  perform tests.pr_log(v_x, v_cid, 2, 'skipped');
  v_res := tests.pr_quit(v_x, v_cid, 300);
  return next is(v_res ->> 'status', 'abandoned', 'T-288 skipped sets only: abandoned (RFC-0010 Q-2: a completed set is needed)');
  return next is(((tests.pr_row(v_x, v_cid)).finished_local_date, (tests.pr_row(v_x, v_cid)).active_duration_seconds)::text,
    '(,)', 'T-288 an abandoned session keeps no local day and no active time');
  return next is(v_res -> 'progress' -> 'done', '2'::jsonb, 'T-288 the progress is still reported');
end $$;

-- T-289: no set at all -> abandoned ---------------------------------------------------------------------------------
create or replace function tests.test_t289_quit_with_no_set_is_abandoned() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x);
  v_res := tests.pr_quit(v_x, v_cid);
  return next is(v_res ->> 'status', 'abandoned', 'T-289 no set: abandoned (D-033 on the server)');
  return next is(v_res -> 'progress', jsonb_build_object('done', 0, 'total', (v_res -> 'progress' -> 'total'), 'percent', 0),
    'T-289 progress 0');
  return next is(v_res -> 'active_duration_seconds', 'null'::jsonb, 'T-289 no active time');
end $$;

-- T-290: replays answer the stored verdict ------------------------------------------------------------------------
create or replace function tests.test_t290_quit_replay_keeps_the_verdict() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_p uuid;
  v_a uuid;
  v_first jsonb;
  v_again jsonb;
begin
  perform tests.onboard_user(v_x);
  v_p := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_p, 1);
  v_first := tests.pr_quit(v_x, v_p, 120);
  v_again := tests.pr_quit(v_x, v_p, 999, now());
  return next is(v_again - 'already_abandoned', v_first - 'already_abandoned', 'T-290 a partial replay returns the stored row, not the retry''s values');
  return next is(v_again -> 'already_abandoned', 'true'::jsonb, 'T-290 with already_abandoned true');
  v_a := tests.pr_free(v_x);
  v_first := tests.pr_quit(v_x, v_a);
  v_again := tests.pr_quit(v_x, v_a, 60);
  return next is((v_again ->> 'status', v_again ->> 'already_abandoned')::text, '(abandoned,true)',
    'T-290 an abandoned replay stays abandoned with already_abandoned true');
end $$;

-- T-291: a partial session is ended -------------------------------------------------------------------------------
create or replace function tests.test_t291_partial_is_not_active() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
  v_row public.workout_sessions;
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_cid, 1);
  perform tests.pr_quit(v_x, v_cid, 300);
  v_row := tests.pr_row(v_x, v_cid);
  return next is(tests.pr_err(v_x, format('select public.complete_workout(%L, now(), 300)', v_cid)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_NOT_ACTIVE', 'detail', jsonb_build_object('session_id', v_row.id, 'status', 'partial')),
    'T-291 complete_workout on a partial session is SESSION_NOT_ACTIVE');
  return next is(tests.pr_err(v_x, format('select tests.pr_log(%L, %L, 2)', v_x, v_cid)) ->> 'code', 'SESSION_NOT_ACTIVE',
    'T-291 record_set_logs refuses a set on it too');
  return next throws_ok(format($q$update public.workout_sessions set status = 'partial', finished_local_date = null where id = %L$q$, v_row.id),
    '23514', null, 'T-291 the shape check requires a partial session''s local day');
end $$;

-- T-292: the legacy two-argument call stores the elapsed time -------------------------------------------------------
create or replace function tests.test_t292_legacy_quit_stores_elapsed_time() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
  v_start timestamptz := now() - interval '30 minutes 10.6 seconds';
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x, v_start);
  perform tests.pr_log(v_x, v_cid, 1);
  perform tests.pr_quit(v_x, v_cid, null, now());
  return next is((tests.pr_row(v_x, v_cid)).active_duration_seconds, 1810,
    'T-292 a null active time stores floor(elapsed) (deprecated legacy form)');
  return next is((select count(*) from pg_proc where proname = 'abandon_workout'), 1::bigint,
    'T-292 one abandon_workout overload only (the two-argument form was dropped)');
  return next is((select pg_get_function_identity_arguments(oid) from pg_proc where proname = 'abandon_workout'),
    'p_client_session_id uuid, p_finished_at timestamp with time zone, p_active_duration_seconds integer',
    'T-292 the three-argument signature');
end $$;

-- T-293: active seconds are bounded like complete_workout -----------------------------------------------------------
create or replace function tests.test_t293_partial_active_seconds_bounds() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x, now() - interval '10 minutes');
  perform tests.pr_log(v_x, v_cid, 1);
  return next is(tests.pr_err(v_x, format('select public.abandon_workout(%L, now(), 661)', v_cid)),
    '{"sqlstate":"PT422","code":"SESSION_DURATION_INVALID","detail":{"field":"active_duration_seconds"}}'::jsonb,
    'T-293 active seconds over elapsed + 60 are SESSION_DURATION_INVALID');
  return next is(tests.pr_err(v_x, format('select public.abandon_workout(%L, now(), -1)', v_cid)) ->> 'code', 'SESSION_DURATION_INVALID',
    'T-293 negative active seconds too');
  return next is((tests.pr_row(v_x, v_cid)).status::text, 'active', 'T-293 a refused quit leaves the session active');
  return next is(tests.pr_quit(v_x, v_cid, 660) ->> 'status', 'partial', 'T-293 elapsed + 60 is accepted');
end $$;

-- T-294: another user's client id ----------------------------------------------------------------------------------
create or replace function tests.test_t294_quit_cross_user() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  v_cid := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_cid, 1);
  return next is(tests.pr_err(v_y, format('select public.abandon_workout(%L, now(), 60)', v_cid)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_cid)),
    'T-294 B quitting A''s session is SESSION_NOT_FOUND');
  return next is((tests.pr_row(v_x, v_cid)).status::text, 'active', 'T-294 A''s session is untouched');
  perform tests.cu_as_no_subject();
  return next throws_ok(format('select public.abandon_workout(%L, now(), 60)', v_cid), 'PT401', 'AUTH_REQUIRED', 'T-294 no subject is AUTH_REQUIRED');
  perform tests.as_anon();
  return next throws_ok(format('select public.abandon_workout(%L, now(), 60)', v_cid), '42501', null, 'T-294 anon cannot execute it');
  perform tests.as_postgres();
end $$;

-- ===================================================================================================================
-- Resume (RFC-0010 §C.4)
-- ===================================================================================================================

-- T-295: a resumption copies the snapshot and no set log ------------------------------------------------------------
create or replace function tests.test_t295_resume_copies_the_snapshot() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_src uuid;
  v_new uuid := gen_random_uuid();
  v_res jsonb;
  v_s public.workout_sessions;
  v_n public.workout_sessions;
begin
  perform tests.onboard_user(v_x);
  v_src := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_log(v_x, v_src, 2, 'skipped');
  perform tests.pr_quit(v_x, v_src, 300);
  v_res := tests.pr_resume(v_x, v_new, v_src);
  v_s := tests.pr_row(v_x, v_src);
  v_n := tests.pr_row(v_x, v_new);
  return next is((v_n.status::text, v_n.resumes_session_id, v_n.workout_release_id, v_n.enrollment_id)::text,
    ('active', v_s.id, v_s.workout_release_id, null::uuid)::text, 'T-295 the resumption is an active session linked to its source');
  return next is((select string_agg(format('%s|%s|%s|%s|%s|%s', sort_order, workout_item_id, prescribed_exercise_release_id,
                    exercise_release_id, substitution_reason, prescription), ';' order by sort_order)
                  from public.session_exercises where session_id = v_n.id),
                 (select string_agg(format('%s|%s|%s|%s|%s|%s', sort_order, workout_item_id, prescribed_exercise_release_id,
                    exercise_release_id, substitution_reason, prescription), ';' order by sort_order)
                  from public.session_exercises where session_id = v_s.id),
    'T-295 every snapshot row is copied with the same order, items, releases, reason and prescription');
  return next is((select count(*) from public.set_logs where session_id = v_n.id), 0::bigint, 'T-295 no set log is copied');
  return next is(v_res -> 'resume', jsonb_build_object('source_session_id', v_s.id, 'next_sort_order', 3, 'done', 2,
      'total', v_res #> '{resume,total}', 'percent', v_res #> '{resume,percent}'),
    'T-295 the answer carries the resume block');
  return next is((v_res ->> 'created')::boolean, true, 'T-295 created true');
  return next is(jsonb_array_length(v_res -> 'exercises'), (v_res #>> '{resume,total}')::int, 'T-295 and the start JSON''s exercises');
end $$;

-- T-296: resume_from_sort_order = done + 1 (leading logs only; capped at the last position, BEP2-D04) ----------------
create or replace function tests.test_t296_resume_offset_vectors() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_src uuid;
  v_total integer;
  v_res jsonb;
  v_i integer;
begin
  perform tests.onboard_user(v_x);
  -- Positions 1 and 3 logged, 2 not: only the leading run counts, so done 1.
  v_src := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_log(v_x, v_src, 3);
  perform tests.pr_quit(v_x, v_src, 60);
  v_res := tests.pr_resume(v_x, gen_random_uuid(), v_src);
  return next is(((v_res #>> '{resume,done}')::int, (v_res #>> '{resume,next_sort_order}')::int)::text, '(1,2)',
    'T-296 a gap stops the count: done 1, the resumption starts at position 2');
  v_total := (v_res #>> '{resume,total}')::int;
  return next is((select resume_from_sort_order from public.workout_sessions where resumes_session_id = (tests.pr_row(v_x, v_src)).id), 2::smallint,
    'T-296 resume_from_sort_order is stored');
  perform tests.pr_quit(v_x, (select client_session_id from public.workout_sessions where user_id = v_x and status = 'active'));
  -- Every position logged: done = total, and the resumption starts at the last position (BEP2-D04).
  v_src := tests.pr_free(v_x);
  for v_i in 1 .. v_total loop
    perform tests.pr_log(v_x, v_src, v_i);
  end loop;
  perform tests.pr_quit(v_x, v_src, 60);
  v_res := tests.pr_resume(v_x, gen_random_uuid(), v_src);
  return next is(((v_res #>> '{resume,done}')::int, (v_res #>> '{resume,percent}')::int, (v_res #>> '{resume,next_sort_order}')::int)::text,
    format('(%s,100,%s)', v_total, v_total), 'T-296 all logged: 100 %, resumed at the last position (BEP2-D04)');
  return next is(private.session_progress(gen_random_uuid()), '{"done": 0, "total": 0, "percent": 0}'::jsonb,
    'T-296 an unknown session has total 0 and percent 0');
end $$;

-- T-297: replay and payload mismatch ---------------------------------------------------------------------------------
create or replace function tests.test_t297_resume_replay() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_src uuid;
  v_other uuid;
  v_new uuid := gen_random_uuid();
  v_first jsonb;
  v_again jsonb;
begin
  perform tests.onboard_user(v_x);
  v_other := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_other, 1);
  perform tests.pr_quit(v_x, v_other, 60);
  v_src := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_quit(v_x, v_src, 60);
  v_first := tests.pr_resume(v_x, v_new, v_src);
  v_again := tests.pr_resume(v_x, v_new, v_src);
  return next is(v_again - 'created', v_first - 'created', 'T-297 the same pair returns the same resumption');
  return next is(v_again -> 'created', 'false'::jsonb, 'T-297 with created false');
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', v_new, v_other)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'detail', jsonb_build_object('existing_id', v_first ->> 'session_id')),
    'T-297 the same client id with another source is IDEMPOTENCY_PAYLOAD_MISMATCH');
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', v_other, v_src)) ->> 'code',
    'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-297 an ordinary session''s client id is refused too');
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, null, now())', gen_random_uuid())),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"required_parameters"}}'::jsonb, 'T-297 a null argument is INVALID_ARGUMENT');
end $$;

-- T-298: one resumption per partial session ------------------------------------------------------------------------
create or replace function tests.test_t298_second_resumption_refused() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_src uuid;
  v_r1 uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  v_src := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_quit(v_x, v_src, 60);
  perform tests.pr_resume(v_x, v_r1, v_src);
  perform tests.pr_quit(v_x, v_r1);
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_src)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_NOT_RESUMABLE',
      'detail', jsonb_build_object('session_id', (tests.pr_row(v_x, v_src)).id, 'reason', 'already_resumed')),
    'T-298 a second resumption of one partial session is already_resumed');
  return next throws_ok(format($q$insert into public.workout_sessions (user_id, client_session_id, workout_release_id, status, started_at,
      resumes_session_id, resume_from_sort_order) values (%L, %L, %L, 'active', now(), %L, 1)$q$,
      v_x, gen_random_uuid(), tests.workout_release_a(), (tests.pr_row(v_x, v_src)).id),
    '23505', null, 'T-298 the unique index holds one resumption per source');
  return next throws_ok(format($q$update public.workout_sessions set resume_from_sort_order = null where client_session_id = %L$q$, v_r1),
    '23514', null, 'T-298 a link always carries its offset (workout_sessions_resume_pair_ck)');
end $$;

-- T-299: not partial, missing and another user's source ------------------------------------------------------------
create or replace function tests.test_t299_resume_requires_a_partial_source() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_done uuid := gen_random_uuid();
  v_ab uuid;
  v_p uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  perform tests.pr_complete_day(v_x, tests.day_1(), v_done);
  v_ab := tests.pr_free(v_x);
  perform tests.pr_quit(v_x, v_ab);
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_done)) #>> '{detail,reason}',
    'not_partial', 'T-299 a completed source is not_partial');
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_ab)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_NOT_RESUMABLE',
      'detail', jsonb_build_object('session_id', (tests.pr_row(v_x, v_ab)).id, 'reason', 'not_partial')),
    'T-299 an abandoned source is not_partial');
  v_p := tests.pr_free(v_x);
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_p)) #>> '{detail,reason}',
    'not_partial', 'T-299 an active source is not_partial');
  perform tests.pr_log(v_x, v_p, 1);
  perform tests.pr_quit(v_x, v_p, 60);
  return next is(tests.pr_err(v_y, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_p)),
    jsonb_build_object('sqlstate', 'PT404', 'code', 'SESSION_NOT_FOUND', 'detail', jsonb_build_object('client_session_id', v_p)),
    'T-299 another user''s partial source is SESSION_NOT_FOUND');
  return next is((select count(*) from public.workout_sessions where user_id = v_y), 0::bigint, 'T-299 and B got nothing');
  perform tests.as_anon();
  return next throws_ok(format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_p), '42501', null, 'T-299 anon cannot execute it');
  perform tests.cu_as_no_subject();
  return next throws_ok(format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_p), 'PT401', 'AUTH_REQUIRED', 'T-299 no subject is AUTH_REQUIRED');
  perform tests.as_postgres();
end $$;

-- T-300: the enrolment must still be active ----------------------------------------------------------------------------
create or replace function tests.test_t300_resume_enrollment_not_active() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
  v_enr uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.start_session(v_x, v_cid, tests.day_1());
  perform tests.pr_log(v_x, v_cid, 1);
  perform tests.pr_quit(v_x, v_cid, 60);
  v_enr := (tests.pr_row(v_x, v_cid)).enrollment_id;
  perform tests.as_user(v_x);
  perform public.leave_program(v_enr);
  perform tests.as_postgres();
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_cid)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_NOT_RESUMABLE',
      'detail', jsonb_build_object('session_id', (tests.pr_row(v_x, v_cid)).id, 'reason', 'enrollment_not_active')),
    'T-300 a programme partial whose enrolment was left is enrollment_not_active');
end $$;

-- T-301: one active session and the window ----------------------------------------------------------------------------
create or replace function tests.test_t301_resume_active_session_and_window() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_src uuid;
  v_busy uuid;
begin
  perform tests.onboard_user(v_x);
  v_src := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_quit(v_x, v_src, 60);
  v_busy := tests.pr_free(v_x);
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_src)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_ACTIVE_EXISTS',
      'detail', jsonb_build_object('session_id', (tests.pr_row(v_x, v_busy)).id, 'client_session_id', v_busy)),
    'T-301 an active session of any kind is SESSION_ACTIVE_EXISTS');
  perform tests.pr_quit(v_x, v_busy);
  return next is(tests.pr_err(v_x, format($q$select public.resume_workout(%L, %L, now() - interval '15 days')$q$, gen_random_uuid(), v_src)),
    '{"sqlstate":"PT422","code":"TIMESTAMP_OUT_OF_RANGE","detail":{"field":"started_at"}}'::jsonb, 'T-301 the 14-day window applies');
  return next is(tests.pr_err(v_x, format($q$select public.resume_workout(%L, %L, now() + interval '6 minutes')$q$, gen_random_uuid(), v_src)) ->> 'code',
    'TIMESTAMP_OUT_OF_RANGE', 'T-301 the 5-minute future bound applies');
end $$;

-- T-302: a withdrawn health notice stops resumptions like every start ---------------------------------------------------
create or replace function tests.test_t302_resume_consent_gate() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_src uuid;
begin
  perform tests.onboard_user(v_x);
  v_src := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_quit(v_x, v_src, 60);
  -- Withdraw without the destruction, so the source still exists and only the gate can answer.
  insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change)
  select uc.user_id, uc.id, gen_random_uuid(), 1, 'withdrawn'
  from public.user_consents uc join public.legal_document_versions v on v.id = uc.legal_document_version_id
  where uc.user_id = v_x and v.document_kind = 'health_notice';
  return next is(tests.pr_err(v_x, format('select public.resume_workout(%L, %L, now())', gen_random_uuid(), v_src)),
    '{"sqlstate":"PT412","code":"ONBOARDING_INCOMPLETE","detail":{"missing":["consents"]}}'::jsonb,
    'T-302 a withdrawn health notice is ONBOARDING_INCOMPLETE');
end $$;

-- T-303: a completed resumption satisfies the day, unlocks the next and completes the enrolment ---------------------------
create or replace function tests.test_t303_completed_resumption_counts_for_the_programme() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_d1 uuid := gen_random_uuid();
  v_r1 uuid := gen_random_uuid();
  v_d2 uuid := gen_random_uuid();
  v_r2 uuid := gen_random_uuid();
  v_enr uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.start_session(v_x, v_d1, tests.day_1());
  perform tests.pr_log(v_x, v_d1, 1);
  perform tests.pr_quit(v_x, v_d1, 60);
  v_enr := (tests.pr_row(v_x, v_d1)).enrollment_id;
  return next is(tests.pr_err(v_x, format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr, tests.day_2())) ->> 'code',
    'PROGRAM_DAY_LOCKED', 'T-303 a partial day 1 does not unlock day 2');
  v_res := tests.pr_resume(v_x, v_r1, v_d1);
  return next is((v_res ->> 'program_day_id')::uuid, tests.day_1(), 'T-303 the resumption keeps the programme day');
  perform tests.pr_log(v_x, v_r1, 2);
  perform tests.as_user(v_x);
  perform public.complete_workout(v_r1, now(), 60);
  return next is((select completed_days from public.metrics_program_progress where enrollment_id = v_enr), 1::bigint,
    'T-303 the completed resumption counts day 1 done');
  perform public.start_workout(v_d2, v_enr, tests.day_2(), now() - interval '20 minutes');
  perform tests.as_postgres();
  return next is((tests.pr_row(v_x, v_d2)).status::text, 'active', 'T-303 and day 2 is unlocked');
  perform tests.pr_log(v_x, v_d2, 1);
  perform tests.pr_quit(v_x, v_d2, 60);
  perform tests.pr_resume(v_x, v_r2, v_d2);
  perform tests.pr_log(v_x, v_r2, 2);
  perform tests.as_user(v_x);
  v_res := public.complete_workout(v_r2, now(), 60);
  perform tests.as_postgres();
  return next is(v_res #>> '{enrollment,status}', 'completed', 'T-303 completing the last day through a resumption completes the enrolment');
end $$;

-- T-304: a custom resumption after the definition was deleted; chain progress ------------------------------------------
create or replace function tests.test_t304_custom_resumption_and_chain() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_def uuid := gen_random_uuid();
  v_src uuid := gen_random_uuid();
  v_r1 uuid := gen_random_uuid();
  v_r2 uuid := gen_random_uuid();
  v_res jsonb;
  v_q jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.cw_save(v_x, v_def, null, 'Mine', 20, tests.cw_items3());
  perform tests.cw_start(v_x, v_src, v_def, 'Mine', 20, tests.cw_ritems3());
  perform tests.pr_log(v_x, v_src, 1);
  perform tests.pr_quit(v_x, v_src, 60);
  perform tests.as_user(v_x);
  delete from public.custom_workouts where id = v_def;
  perform tests.as_postgres();
  v_res := tests.pr_resume(v_x, v_r1, v_src);
  return next is(((tests.pr_row(v_x, v_r1)).custom_title, (tests.pr_row(v_x, v_r1)).custom_workout_id, (v_res #>> '{resume,next_sort_order}')::int)::text,
    '(Mine,,2)', 'T-304 a deleted definition still resumes from the copied snapshot (title kept, link null)');
  return next is((select count(*) from public.session_exercises where session_id = (tests.pr_row(v_x, v_r1)).id), 3::bigint,
    'T-304 with the three copied exercises');
  -- The chain: the resumption logs position 2 and quits; its progress counts the source's position 1.
  perform tests.pr_log(v_x, v_r1, 2);
  v_q := tests.pr_quit(v_x, v_r1, 60);
  return next is(v_q -> 'progress', '{"done": 2, "total": 3, "percent": 67}'::jsonb,
    'T-304 a resumption''s progress counts the source''s exercises through its offset');
  v_res := tests.pr_resume(v_x, v_r2, v_r1);
  return next is(((v_res #>> '{resume,next_sort_order}')::int, (tests.pr_row(v_x, v_r2)).resumes_session_id = (tests.pr_row(v_x, v_r1)).id)::text,
    '(3,t)', 'T-304 a partial resumption can itself be resumed (one child per link)');
end $$;

-- ===================================================================================================================
-- Streak rule M3 and the weekly goal (RFC-0010 §D, §H)
-- ===================================================================================================================

-- T-305: no history ----------------------------------------------------------------------------------------------------
create or replace function tests.test_t305_m3_empty() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  return next is(tests.bs_read(v_x), 'best=0 ended=null current=0 streak=0 as_of=true', 'T-305 M3: no counted day is 0 everywhere');
  perform tests.as_user(v_x);
  return next is((select completed_today from public.metrics_current_streak()), false, 'T-305 completed_today false');
  perform tests.as_postgres();
end $$;

-- T-306: today only -----------------------------------------------------------------------------------------------------
create or replace function tests.test_t306_m3_today_only() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_x);
  perform tests.bs_trained(v_x, array[0]);
  return next is(tests.bs_read(v_x), format('best=1 ended=%s current=1 streak=1 as_of=true', v_today), 'T-306 M3: today only is 1');
  perform tests.as_user(v_x);
  return next is((select completed_today from public.metrics_current_streak()), true, 'T-306 completed_today means today is a counted day');
  perform tests.as_postgres();
end $$;

-- T-307: yesterday only (today not yet trained never breaks the run) ---------------------------------------------------
create or replace function tests.test_t307_m3_yesterday_only() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_x);
  perform tests.bs_trained(v_x, array[2, 1]);
  return next is(tests.bs_read(v_x), format('best=2 ended=%s current=2 streak=2 as_of=true', v_today - 1),
    'T-307 M3: a run ending yesterday is kept while today is untrained');
end $$;

-- T-308: a gap of one day breaks ---------------------------------------------------------------------------------------
create or replace function tests.test_t308_m3_one_missed_day_breaks() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_x);
  perform tests.bs_trained(v_x, array[4, 3, 1, 0]);
  return next is(tests.bs_read(v_x), format('best=2 ended=%s current=2 streak=2 as_of=true', v_today),
    'T-308 M3: the missed day 2 splits 4-3 from 1-0; the latest of the tie is best');
  perform tests.onboard_user(v_y);
  perform tests.bs_trained(v_y, array[3, 2]);
  return next is(tests.bs_read(v_y), format('best=2 ended=%s current=0 streak=0 as_of=true', v_today - 2),
    'T-308 M3: a last counted day before yesterday reads 0 (no grace)');
end $$;

-- T-309: a programme rest day breaks (Q-4) -----------------------------------------------------------------------------
create or replace function tests.test_t309_m3_programme_rest_day_breaks() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_enr uuid;
begin
  perform tests.onboard_user(v_x);
  -- home-start schedules offsets 0 and 3; started three days ago, both trained: offsets 1 and 2 are rest days.
  perform tests.as_user(v_x);
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 3 where id = v_enr;
  perform tests.bs_trained(v_x, array[3, 0]);
  return next is(tests.bs_read(v_x), format('best=1 ended=%s current=1 streak=1 as_of=true', v_today),
    'T-309 M3: the two scheduled rest days break the run; only today counts');
end $$;

-- T-310: two sessions on one day count once ----------------------------------------------------------------------------
create or replace function tests.test_t310_m3_one_count_per_day() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_x);
  perform tests.bs_trained(v_x, array[1, 1, 0]);
  perform tests.pr_partial_on(v_x, v_today);
  return next is(tests.bs_read(v_x), format('best=2 ended=%s current=2 streak=2 as_of=true', v_today),
    'T-310 M3: two completed sessions yesterday and a completed and a partial today are two counted days');
end $$;

-- T-311: partial counts --------------------------------------------------------------------------------------------------
create or replace function tests.test_t311_m3_partial_counts() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_partial_on(v_x, v_today - 2);
  perform tests.bs_trained(v_x, array[1]);
  perform tests.pr_partial_on(v_x, v_today);
  return next is(tests.bs_read(v_x), format('best=3 ended=%s current=3 streak=3 as_of=true', v_today),
    'T-311 M3: partial days count like completed ones (D-055 C17)');
  perform tests.as_user(v_x);
  return next is((select completed_today from public.metrics_current_streak()), true, 'T-311 a partial today makes today a counted day');
  perform tests.as_postgres();
end $$;

-- T-312: abandoned does not count ----------------------------------------------------------------------------------------
create or replace function tests.test_t312_m3_abandoned_does_not_count() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_cid uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.bs_trained(v_x, array[2]);
  v_cid := tests.pr_free(v_x, (((v_today - 1)::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh'));
  perform tests.pr_log(v_x, v_cid, 1, 'skipped');
  perform tests.pr_quit(v_x, v_cid, null, (((v_today - 1)::text || ' 12:10:00')::timestamp at time zone 'Asia/Riyadh'));
  perform tests.bs_trained(v_x, array[0]);
  return next is(tests.bs_read(v_x), format('best=1 ended=%s current=1 streak=1 as_of=true', v_today),
    'T-312 M3: an abandoned session yesterday is not a counted day, so the run is broken');
end $$;

-- T-313: best and current agree on the current run; best >= current ----------------------------------------------------
create or replace function tests.test_t313_m3_best_and_current() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_b record;
  v_c record;
begin
  perform tests.onboard_user(v_x);
  perform tests.bs_trained(v_x, array[9, 8, 7, 6, 3, 2, 1]);
  return next is(tests.bs_read(v_x), format('best=4 ended=%s current=3 streak=3 as_of=true', v_today - 6),
    'T-313 M3: the best run (9..6) outlasts the current one (3..1)');
  perform tests.bs_trained(v_x, array[5, 4]);
  return next is(tests.bs_read(v_x), format('best=9 ended=%s current=9 streak=9 as_of=true', v_today - 1),
    'T-313 M3: filling the gap makes one run, and best equals current on it');
  perform tests.as_user(v_x);
  select * into v_b from public.metrics_best_streak();
  select * into v_c from public.metrics_current_streak();
  perform tests.as_postgres();
  return next ok(v_b.best_streak_days >= v_b.current_streak_days and v_b.current_streak_days = v_c.streak_days,
    'T-313 best >= current, and current_streak_days equals metrics_current_streak().streak_days');
  return next ok((select p.prosecdef = false and p.prosrc !~ 'private\.' and p.prosrc !~ 'generate_series'
                  from pg_proc p where p.oid = 'public.metrics_current_streak()'::regprocedure)
             and (select p.prosecdef = false and p.prosrc !~ 'private\.' and p.prosrc !~ 'generate_series'
                  from pg_proc p where p.oid = 'public.metrics_best_streak()'::regprocedure),
    'T-313 both streak reads are security invoker, reference nothing private and walk no calendar series');
end $$;

-- T-314: the weekly goal and the totals ---------------------------------------------------------------------------------
create or replace function tests.test_t314_weekly_goal_and_totals() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_n uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_row record;
  v_ab uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_partial_on(v_x, v_today);
  v_ab := tests.pr_free(v_x);
  perform tests.pr_quit(v_x, v_ab);
  perform tests.as_user(v_x);
  select * into v_row from public.metrics_weekly_goal;
  return next is((v_row.weekly_goal_target, v_row.completed_days_this_week)::text, '(3,1)',
    'T-314 a partial day counts in the weekly goal; a stored target is kept');
  select * into v_row from public.metrics_totals;
  return next is((v_row.sessions_completed, v_row.sessions_partial, v_row.sessions_abandoned, v_row.active_duration_seconds)::text,
    '(0,1,1,600)', 'T-314 metrics_totals: sessions_partial appended; active time includes the partial session');
  perform tests.as_postgres();
  return next is((select string_agg(attname::text, ',' order by attnum) from pg_attribute
                  where attrelid = 'public.metrics_totals'::regclass and attnum > 0 and not attisdropped),
    'user_id,sessions_completed,sessions_abandoned,active_duration_seconds,total_reps,total_volume_kg,sets_completed,sets_skipped,sessions_partial',
    'T-314 metrics_totals keeps its eight columns in order and appends sessions_partial');
  -- A profile with no answer yet reads the fallback 4 (RFC-0010 §H); the column itself keeps no default.
  perform tests.create_user(v_n, replace(v_n::text, '-', '') || '@example.test');
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_n, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar';
  insert into public.profiles (user_id, display_name, locale, timezone, fitness_level)
  values (v_n, 'No goal yet', 'ar', 'Asia/Riyadh', 'beginner');
  perform tests.as_user(v_n);
  return next is((select weekly_goal_target from public.metrics_weekly_goal), 4::smallint, 'T-314 a null training_days_per_week reads 4');
  perform tests.as_postgres();
  return next is((select column_default from information_schema.columns
                  where table_schema = 'public' and table_name = 'profiles' and column_name = 'training_days_per_week')::text, null::text,
    'T-314 training_days_per_week keeps no column default');
end $$;

-- ===================================================================================================================
-- Sequential unlock (RFC-0010 §E)
-- ===================================================================================================================

-- T-315: day 1 is startable ---------------------------------------------------------------------------------------------
create or replace function tests.test_t315_day_one_is_startable() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.start_session(v_x, v_cid, tests.day_1());
  return next is((tests.pr_row(v_x, v_cid)).status::text, 'active', 'T-315 the first day of a fresh enrolment starts');
end $$;

-- T-316: day 2 locked until day 1 is completed ------------------------------------------------------------------------
create or replace function tests.test_t316_next_day_locked_until_completed() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_enr uuid;
  v_cid uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  v_enr := tests.fb_enrollment(v_x);
  return next is(tests.pr_err(v_x, format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr, tests.day_2())),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'PROGRAM_DAY_LOCKED',
      'detail', jsonb_build_object('program_day_id', tests.day_2(), 'next_program_day_id', tests.day_1())),
    'T-316 day 2 before day 1 is PROGRAM_DAY_LOCKED naming the frontier');
  perform tests.pr_complete_day(v_x, tests.day_1());
  perform tests.start_session(v_x, v_cid, tests.day_2());
  return next is((tests.pr_row(v_x, v_cid)).status::text, 'active', 'T-316 after day 1 is completed, day 2 starts');
  return next ok((select count(*) = 0 from public.workout_sessions s where s.user_id = v_x and s.status = 'active' and s.program_day_id <> tests.day_2()),
    'T-316 and nothing else is active');
end $$;

-- T-317: a partial day 1 keeps day 2 locked ------------------------------------------------------------------------------
create or replace function tests.test_t317_partial_does_not_unlock() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.start_session(v_x, v_cid, tests.day_1());
  perform tests.pr_log(v_x, v_cid, 1);
  perform tests.pr_quit(v_x, v_cid, 60);
  return next is(tests.pr_err(v_x, format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(),
      (tests.pr_row(v_x, v_cid)).enrollment_id, tests.day_2())) #>> '{detail,next_program_day_id}',
    tests.day_1()::text, 'T-317 a partial day 1 leaves day 1 as the frontier (B.5: partial does not unlock)');
end $$;

-- T-318: a done day stays repeatable --------------------------------------------------------------------------------------
create or replace function tests.test_t318_done_day_repeatable() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_again uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_complete_day(v_x, tests.day_1());
  perform tests.start_session(v_x, v_again, tests.day_1());
  return next is((tests.pr_row(v_x, v_again)).status::text, 'active', 'T-318 a completed day can be started again');
end $$;

-- T-319: two days on one calendar day, and the enrolment completes ------------------------------------------------------
create or replace function tests.test_t319_two_days_one_calendar_day() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_complete_day(v_x, tests.day_1());
  v_res := tests.pr_complete_day(v_x, tests.day_2());
  return next is(v_res #>> '{enrollment,status}', 'completed', 'T-319 day 1 and day 2 done on the same calendar day complete the enrolment');
  return next is((select count(distinct finished_local_date) from public.workout_sessions where user_id = v_x), 1::bigint,
    'T-319 on one local date (calendar dates gate nothing)');
end $$;

-- T-320: a replay of a held session ignores the lock ---------------------------------------------------------------------
create or replace function tests.test_t320_replay_ignores_the_lock() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_enr uuid;
  v_cid uuid := gen_random_uuid();
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  v_enr := tests.fb_enrollment(v_x);
  -- A day-2 session the server accepted before the lock existed (calendar unlock), held as active.
  insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
  select v_x, v_cid, v_enr, d.id, d.workout_release_id, 'active', now() - interval '10 minutes'
  from public.program_days d where d.id = tests.day_2();
  perform tests.as_user(v_x);
  v_res := public.start_workout(v_cid, v_enr, tests.day_2(), now() - interval '10 minutes');
  perform tests.as_postgres();
  return next is((v_res ->> 'created', v_res ->> 'program_day_id')::text, format('(false,%s)', tests.day_2()),
    'T-320 the replay step answers before the lock step (idempotency)');
end $$;

-- ===================================================================================================================
-- Reset progress (RFC-0010 §F)
-- ===================================================================================================================

-- As p_user: reset_progress; back to postgres.
create or replace function tests.pr_reset(p_user uuid, p_request uuid, p_confirm text default 'RESET_PROGRESS')
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.reset_progress(p_request, p_confirm);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As postgres: every kind of training record plus the kept data for p_user.
create or replace function tests.pr_populate(p_user uuid) returns void language plpgsql as $$
declare
  v_p uuid;
  v_enr uuid;
begin
  -- A completed programme session with feedback and an adjustment, a partial free session, a completed custom one.
  perform tests.pr_complete_day(p_user, tests.day_1());
  perform tests.as_user(p_user);
  insert into public.session_feedback (session_id, feel)
  select s.id, 'just_right' from public.workout_sessions s where s.user_id = p_user and s.status = 'completed';
  perform tests.as_postgres();
  v_enr := tests.fb_enrollment(p_user);
  perform tests.fb_adjust(p_user, v_enr, 1);
  v_p := tests.pr_free(p_user);
  perform tests.pr_log(p_user, v_p, 1);
  perform tests.pr_quit(p_user, v_p, 60);
  perform tests.cw_save(p_user, gen_random_uuid(), null, 'Kept', 20, tests.cw_items3());
  perform tests.cw_session_on(p_user, (now() at time zone 'Asia/Riyadh')::date);
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg)
  values (p_user, gen_random_uuid(), now() - interval '1 hour', 70);
  insert into public.body_goals (user_id, target_weight_kg) values (p_user, 65);
end $$;

-- As postgres: p_user's counts per kept and deleted table.
create or replace function tests.pr_counts(p_user uuid) returns text language sql as $$
  select format('sessions=%s exercises=%s sets=%s feedback=%s enrollments=%s adjustments=%s body=%s goals=%s custom=%s consents=%s profile=%s',
    (select count(*) from public.workout_sessions where user_id = p_user),
    (select count(*) from public.session_exercises e join public.workout_sessions s on s.id = e.session_id where s.user_id = p_user),
    (select count(*) from public.set_logs l join public.workout_sessions s on s.id = l.session_id where s.user_id = p_user),
    (select count(*) from public.session_feedback where user_id = p_user),
    (select count(*) from public.program_enrollments where user_id = p_user),
    (select count(*) from public.program_enrollment_adjustments where user_id = p_user),
    (select count(*) from public.body_measurements where user_id = p_user),
    (select count(*) from public.body_goals where user_id = p_user),
    (select count(*) from public.custom_workouts where user_id = p_user),
    (select count(*) from public.user_consents where user_id = p_user),
    (select count(*) from public.profiles where user_id = p_user))
$$;

-- T-321: every origin's sessions and the enrolments with their children are deleted ---------------------------------------
create or replace function tests.test_t321_reset_deletes_training_records() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_populate(v_x);
  v_res := tests.pr_reset(v_x, gen_random_uuid());
  return next is(v_res -> 'deleted', '{"enrollments": 1, "sessions": 3}'::jsonb,
    'T-321 the reset deletes the programme, free and custom sessions and the enrolment');
  return next is((v_res ->> 'reset_at')::timestamptz, now(), 'T-321 and answers its recorded cutoff');
  return next alike(tests.pr_counts(v_x), 'sessions=0 exercises=0 sets=0 feedback=0 enrollments=0 adjustments=0 %',
    'T-321 snapshot rows, set logs, feedback and adjustments go with them (the cascades)');
end $$;

-- T-322: body data, goals, custom definitions, consents and the profile are kept -------------------------------------------
create or replace function tests.test_t322_reset_keeps_body_and_settings() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_profile text;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_populate(v_x);
  v_profile := (select to_jsonb(p) - 'updated_at' from public.profiles p where p.user_id = v_x)::text;
  perform tests.pr_reset(v_x, gen_random_uuid());
  return next alike(tests.pr_counts(v_x), '% body=1 goals=1 custom=1 consents=4 profile=1',
    'T-322 body measurements, body goals, custom workouts, consents and the profile are kept (§F.1)');
  return next is((select to_jsonb(p) - 'updated_at' from public.profiles p where p.user_id = v_x)::text, v_profile,
    'T-322 the profile (goal, week start, timezone) is unchanged');
  return next ok(private.has_required_consents(v_x), 'T-322 the consents stay in force');
end $$;

-- T-323: the token and the request id ------------------------------------------------------------------------------------
create or replace function tests.test_t323_reset_refusals() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_before text;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_populate(v_x);
  v_before := tests.pr_counts(v_x);
  return next is(tests.pr_err(v_x, format('select public.reset_progress(%L, %L)', gen_random_uuid(), 'DELETE_TRAINING_HISTORY')),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb, 'T-323 a wrong token is INVALID_ARGUMENT p_confirm');
  return next is(tests.pr_err(v_x, format('select public.reset_progress(%L, null)', gen_random_uuid())) #>> '{detail,field}', 'p_confirm',
    'T-323 a null token too');
  return next is(tests.pr_err(v_x, $q$select public.reset_progress(null, 'RESET_PROGRESS')$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_client_request_id"}}'::jsonb, 'T-323 a null request id is INVALID_ARGUMENT');
  return next is(tests.pr_counts(v_x), v_before, 'T-323 a refused call deletes nothing');
  return next is((select count(*) from private.progress_resets where user_id = v_x), 0::bigint, 'T-323 and records no cutoff');
end $$;

-- T-324: a retry deletes nothing created after the first call ------------------------------------------------------------
create or replace function tests.test_t324_reset_retry_uses_the_first_cutoff() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_req uuid := gen_random_uuid();
  v_first jsonb;
  v_again jsonb;
  v_later uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.pr_populate(v_x);
  v_first := tests.pr_reset(v_x, v_req);
  -- The first call happened a minute ago (one transaction shares now(), so the stored cutoff is moved back).
  update private.progress_resets set reset_at = now() - interval '1 minute' where user_id = v_x and client_request_id = v_req;
  v_later := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_later, 1);
  perform tests.pr_quit(v_x, v_later, 60);
  v_again := tests.pr_reset(v_x, v_req);
  return next is(v_again -> 'deleted', '{"enrollments": 0, "sessions": 0}'::jsonb, 'T-324 a retry of the same request answers zero counts');
  return next is((v_again ->> 'reset_at')::timestamptz, now() - interval '1 minute', 'T-324 with the first call''s cutoff');
  return next is((tests.pr_row(v_x, v_later)).status::text, 'partial', 'T-324 and never deletes a workout started after the reset (TM-45)');
  return next is((tests.pr_reset(v_x, gen_random_uuid()) -> 'deleted'), '{"enrollments": 0, "sessions": 1}'::jsonb,
    'T-324 a new request id is a new reset');
end $$;

-- T-325: another user's rows are untouched ---------------------------------------------------------------------------------
create or replace function tests.test_t325_reset_is_per_user() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_before text;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  perform tests.pr_populate(v_x);
  perform tests.pr_populate(v_y);
  v_before := tests.pr_counts(v_y);
  perform tests.pr_reset(v_x, gen_random_uuid());
  return next is(tests.pr_counts(v_y), v_before, 'T-325 X''s reset leaves every row of Y');
  return next is(tests.pr_reset(v_y, gen_random_uuid()) -> 'deleted', '{"enrollments": 1, "sessions": 3}'::jsonb,
    'T-325 Y''s own reset still finds them');
end $$;

-- T-326: anon, no subject and a missing user --------------------------------------------------------------------------------
create or replace function tests.test_t326_reset_auth() returns setof text language plpgsql as $$
begin
  perform tests.as_anon();
  return next throws_ok($q$select public.reset_progress(gen_random_uuid(), 'RESET_PROGRESS')$q$, '42501', null, 'T-326 anon cannot execute it');
  perform tests.cu_as_no_subject();
  return next throws_ok($q$select public.reset_progress(gen_random_uuid(), 'RESET_PROGRESS')$q$, 'PT401', 'AUTH_REQUIRED', 'T-326 no subject is AUTH_REQUIRED');
  perform tests.as_user(gen_random_uuid());
  return next throws_ok($q$select public.reset_progress(gen_random_uuid(), 'RESET_PROGRESS')$q$, 'PT401', 'AUTH_REQUIRED',
    'T-326 a subject with no auth.users row is AUTH_REQUIRED');
  perform tests.as_postgres();
end $$;

-- T-327: old request rows are purged --------------------------------------------------------------------------------------
create or replace function tests.test_t327_reset_purges_old_requests() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_old uuid := gen_random_uuid();
  v_recent uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  insert into private.progress_resets (user_id, client_request_id, reset_at) values
    (v_x, v_old, now() - interval '31 days'), (v_x, v_recent, now() - interval '29 days'), (v_y, gen_random_uuid(), now() - interval '40 days');
  perform tests.pr_reset(v_x, gen_random_uuid());
  return next is((select string_agg(case when client_request_id = v_old then 'old' when client_request_id = v_recent then 'recent' else 'new' end, ',' order by reset_at)
                  from private.progress_resets where user_id = v_x), 'recent,new', 'T-327 the caller''s rows older than 30 days are purged');
  return next is((select count(*) from private.progress_resets where user_id = v_y), 1::bigint, 'T-327 another user''s old row is not the caller''s to purge');
end $$;

-- T-328: the active session, the replay after a reset and the RPC's hardening ---------------------------------------------
create or replace function tests.test_t328_reset_active_session_and_hardening() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x);
  perform tests.pr_reset(v_x, gen_random_uuid());
  return next is(tests.pr_err(v_x, format($q$select public.record_set_logs(%L, '[]'::jsonb)$q$, v_cid)) ->> 'code', 'SESSION_NOT_FOUND',
    'T-328 an active session created before the cutoff is deleted; a replay of it is SESSION_NOT_FOUND');
  return next ok((select p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres' and array_to_string(p.proconfig, ',') = 'search_path=""'
                  from pg_proc p where p.oid = 'public.reset_progress(uuid, text)'::regprocedure)
             and (select p.prosecdef and array_to_string(p.proconfig, ',') = 'search_path=""'
                  from pg_proc p where p.oid = 'public.resume_workout(uuid, uuid, timestamptz)'::regprocedure),
    'T-328 reset_progress and resume_workout are security definer, owned by postgres, with an empty search_path');
  return next ok(not has_table_privilege('authenticated', 'private.progress_resets', 'SELECT')
             and (select c.relrowsecurity from pg_class c where c.oid = 'private.progress_resets'::regclass),
    'T-328 private.progress_resets has RLS on and no client grant');
  return next ok(not has_function_privilege('authenticated', 'private.session_progress(uuid)', 'EXECUTE'),
    'T-328 private.session_progress is not executable by a client role');
end $$;

-- ===================================================================================================================
-- Body goals (RFC-0010 §G.2)
-- ===================================================================================================================

-- The PostgREST upsert shape (`on_conflict=user_id`, merge-duplicates) for p_user's target.
create or replace function tests.pr_goal_upsert(p_user uuid, p_kg numeric) returns text language sql immutable as $$
  select format('insert into public.body_goals (user_id, target_weight_kg) values (%L, %s) '
    || 'on conflict (user_id) do update set user_id = excluded.user_id, target_weight_kg = excluded.target_weight_kg', p_user, p_kg)
$$;

-- T-329: the owner's upsert with the notice ----------------------------------------------------------------------------------
create or replace function tests.test_t329_body_goal_owner_upsert() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  return next is(tests.pr_err(v_x, tests.pr_goal_upsert(v_x, 72.5)), null::jsonb, 'T-329 the owner inserts a target with the health notice in force');
  update public.body_goals set updated_at = now() - interval '1 day', created_at = now() - interval '1 day' where user_id = v_x;
  return next is(tests.pr_err(v_x, tests.pr_goal_upsert(v_x, 70)), null::jsonb, 'T-329 the same upsert updates it (idempotent on the key)');
  return next is((select (target_weight_kg, updated_at = now(), created_at < now())::text from public.body_goals where user_id = v_x),
    '(70.00,t,t)', 'T-329 one row with the new target; updated_at stamped by the trigger, created_at kept');
  return next is(tests.pr_err(v_x, format($q$insert into public.body_goals (user_id, target_weight_kg, updated_at) values (%L, 60, now())$q$, v_x)) ->> 'sqlstate',
    '42501', 'T-329 updated_at is not client-writable');
  perform tests.as_user(v_x);
  return next is((select count(*) from public.body_goals), 1::bigint, 'T-329 the owner reads the row');
  delete from public.body_goals where user_id = v_x;
  perform tests.as_postgres();
  return next is((select count(*) from public.body_goals where user_id = v_x), 0::bigint, 'T-329 clearing is a delete');
end $$;

-- T-330: guests are refused on every command -----------------------------------------------------------------------------
create or replace function tests.test_t330_body_goal_guest_refused() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_n bigint;
begin
  perform tests.onboard_guest(v_g);
  perform tests.as_guest(v_g);
  return next throws_ok(tests.pr_goal_upsert(v_g, 70), '42501', null, 'T-330 a guest cannot insert a target (ADR-0008 §2)');
  perform tests.as_postgres();
  insert into public.body_goals (user_id, target_weight_kg) values (v_g, 70);
  perform tests.as_guest(v_g);
  return next is((select count(*) from public.body_goals), 0::bigint, 'T-330 a guest reads no row, even its own');
  update public.body_goals set target_weight_kg = 71 where user_id = v_g;
  get diagnostics v_n = row_count;
  return next is(v_n, 0::bigint, 'T-330 a guest updates nothing');
  delete from public.body_goals where user_id = v_g;
  get diagnostics v_n = row_count;
  return next is(v_n, 0::bigint, 'T-330 a guest deletes nothing');
  perform tests.as_postgres();
  return next is((select target_weight_kg from public.body_goals where user_id = v_g), 70.00, 'T-330 the row is untouched');
  return next is((select string_agg(policyname::text, ',' order by policyname) from pg_policies
                  where schemaname = 'public' and tablename = 'body_goals' and permissive = 'RESTRICTIVE'),
    'body_goals_permanent_users_only,body_goals_require_health_notice_insert,body_goals_require_health_notice_update',
    'T-330 the three restrictive policies mirror body_measurements');
end $$;

-- T-331: no notice in force: insert and update refused, delete allowed ------------------------------------------------------
create or replace function tests.test_t331_body_goal_needs_the_notice() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  -- The notice withdrawn without the destruction, so a goal (inserted as postgres) exists while it is not in force.
  insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change)
  select uc.user_id, uc.id, gen_random_uuid(), 1, 'withdrawn'
  from public.user_consents uc join public.legal_document_versions v on v.id = uc.legal_document_version_id
  where uc.user_id = v_x and v.document_kind = 'health_notice';
  return next is(tests.pr_err(v_x, format('insert into public.body_goals (user_id, target_weight_kg) values (%L, 70)', v_x)) ->> 'sqlstate',
    '42501', 'T-331 without the notice an insert is refused');
  insert into public.body_goals (user_id, target_weight_kg) values (v_x, 70);
  return next is(tests.pr_err(v_x, format('update public.body_goals set target_weight_kg = 68 where user_id = %L', v_x)) ->> 'sqlstate',
    '42501', 'T-331 and an update is refused');
  return next is(tests.bm_rows(v_x, format('delete from public.body_goals where user_id = %L', v_x)), 1::bigint,
    'T-331 but the owner can still delete it');
end $$;

-- T-332: another user's goal is invisible -------------------------------------------------------------------------------
create or replace function tests.test_t332_body_goal_cross_user() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  insert into public.body_goals (user_id, target_weight_kg) values (v_x, 70);
  perform tests.as_user(v_y);
  return next is((select count(*) from public.body_goals), 0::bigint, 'T-332 B reads none of A''s goal');
  perform tests.as_postgres();
  return next is(tests.bm_rows(v_y, format('update public.body_goals set target_weight_kg = 50 where user_id = %L', v_x)), 0::bigint, 'T-332 B updates nothing of A');
  return next is(tests.bm_rows(v_y, format('delete from public.body_goals where user_id = %L', v_x)), 0::bigint, 'T-332 B deletes nothing of A');
  return next is(tests.pr_err(v_y, format('insert into public.body_goals (user_id, target_weight_kg) values (%L, 50)', v_x)) ->> 'sqlstate',
    '42501', 'T-332 B cannot write a goal for A');
  return next is((select target_weight_kg from public.body_goals where user_id = v_x), 70.00, 'T-332 A''s goal is unchanged');
  perform tests.as_anon();
  return next throws_ok('select * from public.body_goals', '42501', null, 'T-332 anon has no access');
  perform tests.as_postgres();
end $$;

-- T-333: the range check -----------------------------------------------------------------------------------------------------
create or replace function tests.test_t333_body_goal_range() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  return next is(tests.pr_err(v_x, tests.pr_goal_upsert(v_x, 19.99)) ->> 'sqlstate', '23514', 'T-333 below 20 kg is refused');
  return next is(tests.pr_err(v_x, tests.pr_goal_upsert(v_x, 300.01)) ->> 'sqlstate', '23514', 'T-333 above 300 kg is refused');
  return next is(tests.pr_err(v_x, tests.pr_goal_upsert(v_x, 20)), null::jsonb, 'T-333 20 kg is accepted');
  return next is(tests.pr_err(v_x, tests.pr_goal_upsert(v_x, 300)), null::jsonb, 'T-333 300 kg is accepted');
end $$;

-- T-334: withdrawal and delete_training_history destroy it -------------------------------------------------------------------
create or replace function tests.test_t334_body_goal_destroyed() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  insert into public.body_goals (user_id, target_weight_kg) values (v_x, 70);
  v_res := tests.dr_change(v_x, 'withdrawn');
  return next is(v_res #> '{deleted,body_goals}', '1'::jsonb, 'T-334 a health-notice withdrawal destroys the goal and counts it');
  return next is((select count(*) from public.body_goals where user_id = v_x), 0::bigint, 'T-334 the row is gone');
  perform tests.onboard_user(v_y);
  insert into public.body_goals (user_id, target_weight_kg) values (v_y, 70);
  perform tests.as_user(v_y);
  v_res := public.delete_training_history(tests.dr_reset_token());
  perform tests.as_postgres();
  return next is(v_res #> '{deleted,body_goals}', '1'::jsonb, 'T-334 delete_training_history destroys it too (RFC-0005 meaning kept)');
end $$;

-- T-335: reset keeps it; account deletion cascades ---------------------------------------------------------------------------
create or replace function tests.test_t335_body_goal_reset_and_account() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  insert into public.body_goals (user_id, target_weight_kg) values (v_x, 70);
  perform tests.pr_reset(v_x, gen_random_uuid());
  return next is((select target_weight_kg from public.body_goals where user_id = v_x), 70.00, 'T-335 reset_progress keeps the goal');
  perform tests.as_user(v_x);
  perform public.delete_my_account(tests.ad_token());
  perform tests.as_postgres();
  return next is((select count(*) from public.body_goals where user_id = v_x), 0::bigint, 'T-335 account deletion cascades it');
end $$;

-- T-336: the export section ------------------------------------------------------------------------------------------------
create or replace function tests.test_t336_body_goal_export() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_e jsonb;
  v_p uuid;
  v_req uuid := gen_random_uuid();  -- one request id: replays are free under the export rate limit
begin
  perform tests.onboard_user(v_x);
  return next is(tests.dr_export(v_x, v_req) -> 'body_goals', 'null'::jsonb, 'T-336 no goal exports body_goals null');
  insert into public.body_goals (user_id, target_weight_kg) values (v_x, 70);
  v_e := tests.dr_export(v_x, v_req);
  return next is((v_e -> 'body_goals') - 'created_at' - 'updated_at', '{"target_weight_kg": 70.00}'::jsonb, 'T-336 the section carries the target');
  perform tests.as_user(v_x);
  v_e := public.export_my_data(v_req, array['body_goals']);
  perform tests.as_postgres();
  return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_e) k) collate "C",
    'body_goals,format,format_version,generated_at,locale,page,user_id', 'T-336 body_goals is accepted in p_sections');
  -- Partial sessions and their resume columns are exported (§C.6).
  v_p := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_p, 1);
  perform tests.pr_quit(v_x, v_p, 60);
  perform tests.pr_resume(v_x, gen_random_uuid(), v_p);
  v_e := tests.dr_export(v_x, v_req);
  return next is((select string_agg(format('%s:%s', s ->> 'status', s ? 'resume_from_sort_order'), ',' order by s ->> 'status')
                  from jsonb_array_elements(v_e -> 'workout_sessions') s), 'active:t,partial:t',
    'T-336 a partial session and its resumption are exported with the resume columns');
end $$;

-- ===================================================================================================================
-- T-337: complete_workout refuses a zero-set session (D-057, DOC8-F02)
-- ===================================================================================================================
create or replace function tests.test_t337_complete_refuses_zero_sets() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.onboard_user(v_x);
  v_cid := tests.pr_free(v_x);
  return next is(tests.pr_err(v_x, format('select public.complete_workout(%L, now(), 600)', v_cid)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'SESSION_EMPTY', 'detail', jsonb_build_object('session_id', (tests.pr_row(v_x, v_cid)).id)),
    'T-337 a session with no set cannot be completed (SESSION_EMPTY)');
  perform tests.pr_log(v_x, v_cid, 1, 'skipped');
  return next is(tests.pr_err(v_x, format('select public.complete_workout(%L, now(), 600)', v_cid)) ->> 'code', 'SESSION_EMPTY',
    'T-337 skipped sets only are refused too');
  return next is((tests.pr_row(v_x, v_cid)).status::text, 'active', 'T-337 the refused session stays active');
  return next is(tests.pr_quit(v_x, v_cid) ->> 'status', 'abandoned', 'T-337 it is ended with abandon_workout');
  v_cid := tests.pr_free(v_x);
  perform tests.pr_log(v_x, v_cid, 1);
  perform tests.as_user(v_x);
  return next is(public.complete_workout(v_cid, now(), 600) ->> 'status', 'completed', 'T-337 one completed set is enough to complete');
  perform tests.as_postgres();
end $$;
