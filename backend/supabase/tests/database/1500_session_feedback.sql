-- Covers: T-173 to T-183 (FB1; RFC-0004 §I.2 cases T-170..T-180, renumbered +3 because FW1 already used
-- T-161..T-172; docs/architecture/ACCESS_MATRIX.md). Session feedback (public.session_feedback), the
-- per-enrolment difficulty level (public.program_enrollment_adjustments, public.adjust_program_difficulty)
-- and how start_workout snapshots it. T-180 consumes contracts/backend/prescription-adjustment-vectors.v1.json,
-- embedded verbatim below between the $fixture$ markers; tests/check-vectors.mjs proves the copy equal.

-- Helpers ----------------------------------------------------------------------------------------------
-- Runs p_sql as the current role and returns {sqlstate, code, detail} of the error it raises, or null.
create or replace function tests.fb_error(p_sql text) returns jsonb language plpgsql as $$
declare
  v_state text;
  v_message text;
  v_detail text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
  return jsonb_build_object('sqlstate', v_state, 'code', v_message,
    'detail', case when v_detail ~ '^\s*\{' then v_detail::jsonb else to_jsonb(v_detail) end);
end $$;

-- As p_user: the user's active enrolment in the seeded free programme, enrolling when there is none.
create or replace function tests.fb_enrollment(p_user uuid) returns uuid language plpgsql as $$
declare
  v_enr uuid;
begin
  select e.id into v_enr from public.program_enrollments e where e.user_id = p_user and e.status = 'active';
  if v_enr is null then
    perform tests.as_user(p_user);
    v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
    perform tests.as_postgres();
  end if;
  return v_enr;
end $$;

-- As p_user: adjust the enrolment to p_level and return the RPC's answer.
create or replace function tests.fb_adjust(p_user uuid, p_enrollment uuid, p_level integer,
  p_source public.adjustment_source default 'user_choice', p_client_id uuid default gen_random_uuid())
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.adjust_program_difficulty(p_client_id, p_enrollment, p_level::smallint, p_source);
  perform tests.as_postgres();
  return v_res;
end $$;

-- A day-1 session of p_user started at p_started_at and left `active`, `completed` (20 minutes later, or now) or
-- `abandoned`. Returns the server session id.
create or replace function tests.fb_session(p_user uuid, p_status text default 'completed',
  p_started_at timestamptz default now() - interval '30 minutes')
returns uuid language plpgsql as $$
declare
  v_cid uuid := tests.start_session(p_user, gen_random_uuid(), tests.day_1(), p_started_at);
begin
  perform tests.as_user(p_user);
  if p_status = 'completed' then
    perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
    perform public.complete_workout(v_cid, least(p_started_at + interval '20 minutes', now()), 60);
  elsif p_status = 'abandoned' then
    perform public.abandon_workout(v_cid, p_started_at + interval '5 minutes');
  end if;
  perform tests.as_postgres();
  return (select s.id from public.workout_sessions s where s.user_id = p_user and s.client_session_id = v_cid);
end $$;

-- The prescription snapshot of one workout item in a session.
create or replace function tests.fb_prescription(p_session uuid, p_item uuid) returns jsonb language sql as $$
  select e.prescription from public.session_exercises e where e.session_id = p_session and e.workout_item_id = p_item;
$$;

-- Every content fingerprint and release event, for ADR-0003 comparisons.
create or replace function tests.fb_content_digest() returns text language sql as $$
  select md5(concat_ws('|',
    (select string_agg(r.id::text || ':' || r.status || ':' || md5(private.workout_release_canonical(r.id)::text), ',' order by r.id) from public.workout_releases r),
    (select string_agg(r.id::text || ':' || r.status || ':' || md5(private.program_release_canonical(r.id)::text), ',' order by r.id) from public.program_releases r),
    (select string_agg(md5(to_jsonb(i)::text), ',' order by i.id) from public.workout_items i),
    (select count(*)::text || ':' || coalesce(max(e.created_at)::text, '') from private.release_events e)));
$$;

-- T-173 (RFC T-170): session_feedback RLS -----------------------------------------------------------------
create or replace function tests.test_t173_session_feedback_rls() returns setof text language plpgsql as $$
declare
  v_a uuid := tests.fb_session(tests.user_a());
  v_b uuid := tests.fb_session(tests.user_b());
begin
  perform tests.as_user(tests.user_a());
  return next lives_ok(format($q$insert into public.session_feedback (session_id, feel) values (%L, 'too_hard')$q$, v_a),
    'T-173 A inserts feedback on their own completed session');
  return next is((select count(*) from public.session_feedback where session_id = v_a), 1::bigint, 'T-173 A reads their row');
  return next is((select user_id from public.session_feedback where session_id = v_a), tests.user_a(), 'T-173 user_id defaults to auth.uid()');
  return next lives_ok(format($q$update public.session_feedback set feel = 'just_right' where session_id = %L$q$, v_a),
    'T-173 A updates their answer');
  return next is((select feel::text from public.session_feedback where session_id = v_a), 'just_right', 'T-173 the update is stored');
  return next throws_ok(format($q$delete from public.session_feedback where session_id = %L$q$, v_a), '42501', null,
    'T-173 A cannot delete feedback (no grant)');
  return next throws_ok(format($q$insert into public.session_feedback (session_id, user_id, feel) values (%L, %L, 'too_easy')$q$, v_b, tests.user_a()),
    '42501', null, 'T-173 user_id is not client-writable');

  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.session_feedback where session_id = v_a), 0::bigint, 'T-173 B cannot read A''s row');
  return next throws_ok(format($q$insert into public.session_feedback (session_id, feel) values (%L, 'too_easy')$q$, v_a),
    'PT422', 'FEEDBACK_INVALID', 'T-173 B cannot answer for A''s session');
  execute format($q$update public.session_feedback set feel = 'too_easy' where session_id = %L$q$, v_a);
  perform tests.as_postgres();
  return next is((select feel::text from public.session_feedback where session_id = v_a), 'just_right', 'T-173 B''s update touches no row of A');

  perform tests.as_anon();
  return next throws_ok($q$select count(*) from public.session_feedback$q$, '42501', null, 'T-173 anon cannot read');
  return next throws_ok(format($q$insert into public.session_feedback (session_id, feel) values (%L, 'too_easy')$q$, v_b),
    '42501', null, 'T-173 anon cannot write');
  perform tests.as_postgres();
end $$;

-- T-174 (RFC T-171): feedback validation ------------------------------------------------------------------
create or replace function tests.test_t174_session_feedback_validation() returns setof text language plpgsql as $$
declare
  v_abandoned uuid := tests.fb_session(tests.user_a(), 'abandoned');
  v_completed uuid := tests.fb_session(tests.user_a(), 'completed');
  v_empty uuid := tests.fb_session(tests.user_a(), 'completed');
  v_active uuid := tests.fb_session(tests.user_a(), 'active');
  v_b uuid := tests.fb_session(tests.user_b());
  v_err jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_err := tests.fb_error(format($q$insert into public.session_feedback (session_id, feel) values (%L, 'too_hard')$q$, v_abandoned));
  return next is(v_err, '{"sqlstate": "PT422", "code": "FEEDBACK_INVALID", "detail": {"field": "feel"}}'::jsonb,
    'T-174 feel on an abandoned session is FEEDBACK_INVALID (field feel)');
  return next lives_ok(format($q$insert into public.session_feedback (session_id, quit_reason) values (%L, 'too_hard')$q$, v_abandoned),
    'T-174 a quit reason on an abandoned session is accepted');
  return next lives_ok(format($q$insert into public.session_feedback (session_id, feel, quit_reason) values (%L, 'too_hard', 'no_time')$q$, v_completed),
    'T-174 feel and a quit reason on a completed session (an early end) are accepted');
  v_err := tests.fb_error(format($q$insert into public.session_feedback (session_id, quit_reason) values (%L, 'just_looking')$q$, v_active));
  return next is(v_err ->> 'code', 'FEEDBACK_INVALID', 'T-174 any answer on an active session is refused');
  return next is(v_err -> 'detail' ->> 'field', 'session_id', 'T-174 ... with field session_id');
  v_err := tests.fb_error(format($q$insert into public.session_feedback (session_id, feel) values (%L, 'too_easy')$q$, v_b));
  return next is(v_err ->> 'code', 'FEEDBACK_INVALID', 'T-174 another user''s session is refused');
  v_err := tests.fb_error(format($q$insert into public.session_feedback (session_id, feel) values (%L, 'too_easy')$q$, gen_random_uuid()));
  return next is(v_err ->> 'code', 'FEEDBACK_INVALID', 'T-174 an unknown session is refused');
  v_err := tests.fb_error(format($q$insert into public.session_feedback (session_id) values (%L)$q$, v_empty));
  return next is(v_err ->> 'sqlstate', '23514', 'T-174 the both-null check holds');
  v_err := tests.fb_error(format($q$update public.session_feedback set session_id = %L where session_id = %L$q$, v_completed, v_abandoned));
  return next is(v_err, '{"sqlstate": "PT422", "code": "FEEDBACK_INVALID", "detail": {"field": "session_id"}}'::jsonb,
    'T-174 the key cannot be moved to another session');
  perform tests.as_postgres();

  v_err := tests.fb_error(format($q$insert into public.session_feedback (session_id, user_id, feel) values (%L, %L, 'too_easy')$q$, v_b, tests.user_a()));
  return next is(v_err, '{"sqlstate": "PT422", "code": "FEEDBACK_INVALID", "detail": {"field": "user_id"}}'::jsonb,
    'T-174 a user_id that differs from the session''s is refused, even for postgres');
  v_err := tests.fb_error(format($q$update public.session_feedback set user_id = %L where session_id = %L$q$, tests.user_b(), v_completed));
  return next is(v_err -> 'detail' ->> 'field', 'user_id', 'T-174 user_id cannot change on update');
end $$;

-- T-175 (RFC T-172): idempotent upsert ------------------------------------------------------------------------
create or replace function tests.test_t175_session_feedback_upsert() returns setof text language plpgsql as $$
declare
  v_s uuid := tests.fb_session(tests.user_a());
  v_upsert text := $q$insert into public.session_feedback (session_id, feel) values (%L, %L)
    on conflict (session_id) do update set session_id = excluded.session_id, feel = excluded.feel$q$;
  v_created timestamptz;
begin
  perform tests.as_user(tests.user_a());
  execute format(v_upsert, v_s, 'too_easy');
  v_created := (select created_at from public.session_feedback where session_id = v_s);
  return next lives_ok(format(v_upsert, v_s, 'too_easy'), 'T-175 an identical replay succeeds');
  return next is((select count(*) from public.session_feedback where session_id = v_s), 1::bigint, 'T-175 ... and keeps one row');
  return next is((select feel::text || '/' || (created_at = v_created)::text from public.session_feedback where session_id = v_s),
    'too_easy/true', 'T-175 ... with the same values');
  execute format(v_upsert, v_s, 'too_hard');
  return next is((select feel::text from public.session_feedback where session_id = v_s), 'too_hard', 'T-175 a changed answer overwrites (last write wins)');
  return next is((select count(*) from public.session_feedback where session_id = v_s), 1::bigint, 'T-175 still one row per session');
  return next is((select count(*) from pg_trigger t where t.tgname = 'trg_session_feedback_updated_at'
                    and pg_get_triggerdef(t.oid) ilike '%when%old.feel is distinct from new.feel%old.quit_reason is distinct from new.quit_reason%'),
    1::bigint, 'T-175 updated_at moves only on a changed answer');
  perform tests.as_postgres();
end $$;

-- T-176 (RFC T-173): cascades ----------------------------------------------------------------------------------
create or replace function tests.test_t176_feedback_and_adjustment_cascades() returns setof text language plpgsql as $$
declare
  v_s uuid := tests.fb_session(tests.user_a());
  v_c uuid := gen_random_uuid();
  v_c_session uuid;
  v_g uuid := gen_random_uuid();
  v_g_cid uuid;
  v_g_session uuid;
  v_g_enr uuid;
begin
  insert into public.session_feedback (session_id, user_id, feel) values (v_s, tests.user_a(), 'just_right');
  delete from public.workout_sessions where id = v_s;
  return next is((select count(*) from public.session_feedback where session_id = v_s), 0::bigint, 'T-176 deleting the session removes its feedback');

  -- Account deletion (T-071 extended).
  perform tests.onboard_user(v_c);
  v_c_session := tests.fb_session(v_c);
  insert into public.session_feedback (session_id, user_id, feel) values (v_c_session, v_c, 'too_hard');
  perform tests.fb_adjust(v_c, tests.fb_enrollment(v_c), -1);
  return next is((select count(*) from public.program_enrollment_adjustments where user_id = v_c), 1::bigint, 'T-176 fixture adjustment exists');
  delete from auth.users where id = v_c;
  return next is((select count(*) from public.session_feedback where user_id = v_c), 0::bigint, 'T-176 account deletion removes feedback');
  return next is((select count(*) from public.program_enrollment_adjustments where user_id = v_c), 0::bigint, 'T-176 account deletion removes adjustments');

  -- Guest cleanup (ADR-0008).
  perform tests.onboard_guest(v_g);
  v_g_cid := tests.guest_start_session(v_g);
  select s.id, s.enrollment_id into v_g_session, v_g_enr from public.workout_sessions s where s.client_session_id = v_g_cid;
  perform tests.as_guest(v_g);
  perform tests.log_completed_set(v_g_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_g_cid, now(), 600);
  insert into public.session_feedback (session_id, feel) values (v_g_session, 'too_easy');
  perform public.adjust_program_difficulty(gen_random_uuid(), v_g_enr, 1::smallint, 'suggestion');
  perform tests.as_postgres();
  return next is((select count(*) from public.session_feedback where user_id = v_g), 1::bigint, 'T-176 a guest may answer (§B.3)');
  insert into auth.sessions (id, user_id, created_at, updated_at, refreshed_at)
  values (gen_random_uuid(), v_g, now(), now(), (now() at time zone 'UTC'));
  perform private.delete_idle_guests(now() + interval '31 days');
  return next is((select count(*) from auth.users where id = v_g), 0::bigint, 'T-176 the idle guest is cleaned up');
  return next is((select count(*) from public.session_feedback where user_id = v_g), 0::bigint, 'T-176 guest cleanup removes feedback');
  return next is((select count(*) from public.program_enrollment_adjustments where user_id = v_g), 0::bigint, 'T-176 guest cleanup removes adjustments');
end $$;

-- T-177 (RFC T-174): the adjustment history is read-only and own-rows-only -------------------------------------
create or replace function tests.test_t177_adjustments_read_only() returns setof text language plpgsql as $$
declare
  v_enr_a uuid := tests.fb_enrollment(tests.user_a());
  v_enr_b uuid := tests.fb_enrollment(tests.user_b());
begin
  perform tests.fb_adjust(tests.user_a(), v_enr_a, 1);
  perform tests.fb_adjust(tests.user_b(), v_enr_b, -1);
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.program_enrollment_adjustments), 1::bigint, 'T-177 A reads only their own row');
  return next is((select level from public.program_enrollment_adjustments), 1::smallint, 'T-177 ... which is A''s');
  return next throws_ok(format($q$insert into public.program_enrollment_adjustments
      (user_id, enrollment_id, client_adjustment_id, sequence_number, level, previous_level, source, rule_version)
      values (%L, %L, gen_random_uuid(), 2, 2, 1, 'user_choice', 1)$q$, tests.user_a(), v_enr_a),
    '42501', null, 'T-177 A cannot insert directly');
  return next throws_ok($q$update public.program_enrollment_adjustments set level = 2$q$, '42501', null, 'T-177 A cannot update');
  return next throws_ok($q$delete from public.program_enrollment_adjustments$q$, '42501', null, 'T-177 A cannot delete');
  perform tests.as_anon();
  return next throws_ok($q$select count(*) from public.program_enrollment_adjustments$q$, '42501', null, 'T-177 anon cannot read');
  return next throws_ok($q$select public.adjust_program_difficulty(gen_random_uuid(), gen_random_uuid(), 1::smallint)$q$,
    '42501', null, 'T-177 anon cannot call adjust_program_difficulty');
  perform tests.as_postgres();
end $$;

-- T-178 (RFC T-175): adjust_program_difficulty -----------------------------------------------------------------
create or replace function tests.test_t178_adjust_program_difficulty() returns setof text language plpgsql as $$
declare
  v_enr uuid := tests.fb_enrollment(tests.user_a());
  v_enr_b uuid := tests.fb_enrollment(tests.user_b());
  v_cid uuid := gen_random_uuid();
  r1 jsonb;
  r2 jsonb;
  v_err jsonb;
  v_level integer := 2;
begin
  return next ok((select bool_and(approved_by is null or private.environment() = 'development')
                  from private.prescription_adjustment_rules where rule_version = 1),
    'T-178 rule version 1 is approved only on development (FB1 ships it unapproved)');

  r1 := tests.fb_adjust(tests.user_a(), v_enr, 1, 'user_choice', v_cid);
  return next is(r1 - 'adjustment_id' - 'created_at',
    jsonb_build_object('client_adjustment_id', v_cid, 'enrollment_id', v_enr, 'sequence_number', 1, 'level', 1,
      'previous_level', 0, 'source', 'user_choice', 'rule_version', 1, 'created', true),
    'T-178 happy path: sequence 1, previous level 0, rule version 1, created');
  r2 := tests.fb_adjust(tests.user_a(), v_enr, 1, 'user_choice', v_cid);
  return next is(r2, r1 || '{"created": false}'::jsonb, 'T-178 an idempotent replay returns the stored row with created = false');

  perform tests.as_user(tests.user_a());
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(%L, %L, 2::smallint)', v_cid, v_enr));
  return next is(v_err ->> 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-178 the same client id with another level is a mismatch');
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(%L, %L, 1::smallint)', v_cid, v_enr_b));
  return next is(v_err ->> 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-178 ... and with another enrolment');
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 2::smallint)', v_enr_b));
  return next is(v_err ->> 'code', 'ENROLLMENT_NOT_FOUND', 'T-178 another user''s enrolment is not found');
  v_err := tests.fb_error('select public.adjust_program_difficulty(gen_random_uuid(), gen_random_uuid(), 2::smallint)');
  return next is(v_err ->> 'code', 'ENROLLMENT_NOT_FOUND', 'T-178 an unknown enrolment is not found');
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 3::smallint)', v_enr));
  return next is(v_err, '{"sqlstate": "PT422", "code": "ADJUSTMENT_INVALID", "detail": {"rule": "out_of_range"}}'::jsonb,
    'T-178 level 3 is out_of_range');
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, (-3)::smallint)', v_enr));
  return next is(v_err -> 'detail' ->> 'rule', 'out_of_range', 'T-178 level -3 is out_of_range');
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 1::smallint)', v_enr));
  return next is(v_err, '{"sqlstate": "PT422", "code": "ADJUSTMENT_INVALID", "detail": {"rule": "no_change"}}'::jsonb,
    'T-178 the current level again is no_change');
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, null::smallint)', v_enr));
  return next is(v_err ->> 'code', 'INVALID_ARGUMENT', 'T-178 a null level is INVALID_ARGUMENT');
  perform tests.as_postgres();
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 2::smallint)', v_enr));
  return next is(v_err ->> 'code', 'AUTH_REQUIRED', 'T-178 no caller is AUTH_REQUIRED');

  r2 := tests.fb_adjust(tests.user_a(), v_enr, 2);
  return next is((r2 ->> 'sequence_number')::int || '/' || (r2 ->> 'previous_level') || '/' || (r2 ->> 'level'), '2/1/2',
    'T-178 the second change gets sequence 2 and previous level 1');

  -- Rate limit: ten rows in 24 hours, then the eleventh is refused; rows older than 24 hours do not count.
  for i in 3 .. 10 loop
    v_level := case when v_level = 2 then 1 else 2 end;
    perform tests.fb_adjust(tests.user_a(), v_enr, v_level);
  end loop;
  return next is((select count(*) from public.program_enrollment_adjustments where enrollment_id = v_enr), 10::bigint, 'T-178 ten rows exist');
  perform tests.as_user(tests.user_a());
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, (-1)::smallint)', v_enr));
  perform tests.as_postgres();
  return next is(v_err, '{"sqlstate": "PT422", "code": "ADJUSTMENT_INVALID", "detail": {"rule": "rate_limit"}}'::jsonb,
    'T-178 the eleventh change in 24 hours is rate_limit');
  update public.program_enrollment_adjustments set created_at = created_at - interval '25 hours' where enrollment_id = v_enr;
  return next is((tests.fb_adjust(tests.user_a(), v_enr, -1) ->> 'sequence_number')::int, 11, 'T-178 rows older than 24 hours do not count');

  -- Outside development an unapproved rule fails closed; an approved one works.
  update private.runtime_config set value = 'production' where key = 'environment';
  update private.prescription_adjustment_rules set approved_by = null, approved_at = null;
  perform tests.as_user(tests.user_b());
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 1::smallint)', v_enr_b));
  perform tests.as_postgres();
  return next is(v_err, '{"sqlstate": "PT412", "code": "ADJUSTMENT_UNAVAILABLE", "detail": {"precondition": "rule_approved"}}'::jsonb,
    'T-178 an unapproved rule outside development is ADJUSTMENT_UNAVAILABLE');
  update private.prescription_adjustment_rules set approved_by = 'coach (test)', approved_at = now() where rule_version = 1;
  return next is((tests.fb_adjust(tests.user_b(), v_enr_b, 1) ->> 'rule_version')::int, 1, 'T-178 an approved rule works outside development');

  -- A left enrolment is not active.
  perform tests.as_user(tests.user_a());
  perform public.leave_program(v_enr);
  v_err := tests.fb_error(format('select public.adjust_program_difficulty(gen_random_uuid(), %L, 2::smallint)', v_enr));
  perform tests.as_postgres();
  return next is(v_err ->> 'code', 'ENROLLMENT_NOT_ACTIVE', 'T-178 a left enrolment is ENROLLMENT_NOT_ACTIVE');
end $$;

-- T-179 (RFC T-176): start_workout snapshots the level effective at p_started_at ----------------------------------
create or replace function tests.test_t179_start_workout_applies_level() returns setof text language plpgsql as $$
declare
  v_enr uuid := tests.fb_enrollment(tests.user_a());
  r1 jsonb := tests.fb_adjust(tests.user_a(), v_enr, 1);
  r2 jsonb;
  v_cid uuid := gen_random_uuid();
  v_s uuid;
  v_p jsonb;
  v_b uuid;
  v_free uuid;
  v_before text;
  v_replay jsonb;
begin
  update public.program_enrollment_adjustments set created_at = now() - interval '2 hours' where id = (r1 ->> 'adjustment_id')::uuid;
  r2 := tests.fb_adjust(tests.user_a(), v_enr, 2);
  update public.program_enrollment_adjustments set created_at = now() - interval '10 minutes' where id = (r2 ->> 'adjustment_id')::uuid;

  -- Started 30 minutes ago (an offline start replayed now): level 1 was effective, level 2 came later.
  perform tests.start_session(tests.user_a(), v_cid, tests.day_1(), now() - interval '30 minutes');
  v_s := (select id from public.workout_sessions where client_session_id = v_cid);
  v_p := tests.fb_prescription(v_s, tests.item_squat());
  return next is(v_p, jsonb_build_object(
      'snapshot_version', 3,
      'block', jsonb_build_object('sort_order', 2, 'kind', 'straight', 'rounds', 1, 'rest_between_rounds_seconds', 0),
      'item', jsonb_build_object('sort_order', 1, 'target_kind', 'reps', 'target_min', 12.00, 'target_max', 14.00, 'sets', 3, 'rest_seconds', 45, 'tempo', null,
                                 'per_side', false, 'target_rpe', null),
      'adjustment', jsonb_build_object('level', 1, 'rule_version', 1, 'adjustment_id', r1 ->> 'adjustment_id', 'applied', true,
        'base_target_min', 10.00, 'base_target_max', 12.00)),
    'T-179 the squat is scaled at the level effective at p_started_at (+1: 10-12 -> 12-14), base values recorded');
  return next is(tests.fb_prescription(v_s, tests.current_item('73000000-0000-4000-8000-000000000065'::uuid)) -> 'item' ->> 'target_min', '22.00',
    'T-179 a work duration is scaled (+1: 20 s -> 22 s)');
  return next is(tests.fb_prescription(v_s, tests.current_item('73000000-0000-4000-8000-000000000001'::uuid)),
    jsonb_build_object('snapshot_version', 3,
      'block', jsonb_build_object('sort_order', 1, 'kind', 'warmup', 'rounds', 1, 'rest_between_rounds_seconds', 0),
      'item', jsonb_build_object('sort_order', 1, 'target_kind', 'duration', 'target_min', 30.00, 'target_max', null, 'sets', 1, 'rest_seconds', 0, 'tempo', null,
                                 'per_side', false, 'target_rpe', null),
      'adjustment', jsonb_build_object('level', 1, 'rule_version', 1, 'adjustment_id', r1 ->> 'adjustment_id', 'applied', false, 'exempt', 'warmup')),
    'T-179 a warm-up item is exempt: unchanged, applied false');
  return next is((select count(*) from public.session_exercises e where e.session_id = v_s and not e.prescription ? 'adjustment'), 0::bigint,
    'T-179 at a non-zero level every row carries adjustment');
  return next is((select count(*) from public.session_exercises e
                  join public.workout_items i on i.id = e.workout_item_id
                  join public.workout_blocks b on b.id = i.workout_block_id
                  where e.session_id = v_s and (
                    (e.prescription -> 'item' ->> 'sets')::int <> i.sets or (e.prescription -> 'item' ->> 'rest_seconds')::int <> i.rest_seconds
                    or (e.prescription -> 'item' ->> 'tempo') is distinct from i.tempo or (e.prescription -> 'block' ->> 'rounds')::int <> b.rounds
                    or (e.prescription -> 'block' ->> 'rest_between_rounds_seconds')::int <> b.rest_between_rounds_seconds
                    or e.exercise_release_id <> i.exercise_release_id)), 0::bigint,
    'T-179 sets, rest, tempo, rounds and the exercise are unchanged');

  -- An idempotent replay returns the stored snapshot and never re-scales.
  v_before := (select string_agg(md5(e.prescription::text), ',' order by e.sort_order) from public.session_exercises e where e.session_id = v_s);
  perform tests.as_user(tests.user_a());
  v_replay := public.start_workout(v_cid, v_enr, tests.day_1(), now() - interval '30 minutes');
  perform tests.as_postgres();
  return next is((v_replay ->> 'created')::boolean, false, 'T-179 the replay is not a new session');
  return next is((select string_agg(md5(e.prescription::text), ',' order by e.sort_order) from public.session_exercises e where e.session_id = v_s),
    v_before, 'T-179 the replay leaves the snapshot byte-identical (level 2 is not applied)');
  perform tests.as_user(tests.user_a());
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, now(), 600);
  perform tests.as_postgres();

  -- A start now picks up level 2.
  v_s := tests.fb_session(tests.user_a(), 'completed', now() - interval '5 minutes');
  return next is(tests.fb_prescription(v_s, tests.item_squat()) -> 'item' ->> 'target_min', '14.00', 'T-179 a later start uses level 2 (10 -> 14)');

  -- Level 0: no adjustment key; the snapshot equals version 1 apart from the version number.
  v_b := tests.fb_session(tests.user_b());
  return next is((select count(*) from public.session_exercises e where e.session_id = v_b and e.prescription ? 'adjustment'), 0::bigint,
    'T-179 a level-0 snapshot has no adjustment key');
  return next is((select count(*) from public.session_exercises e
                  join public.workout_items i on i.id = e.workout_item_id
                  join public.workout_blocks b on b.id = i.workout_block_id
                  where e.session_id = v_b and e.prescription <> jsonb_build_object('snapshot_version', 3,
                    'block', jsonb_build_object('sort_order', b.sort_order, 'kind', b.block_kind, 'rounds', b.rounds,
                      'rest_between_rounds_seconds', b.rest_between_rounds_seconds),
                    'item', jsonb_build_object('sort_order', i.sort_order, 'target_kind', i.target_kind, 'target_min', i.target_min,
                      'target_max', i.target_max, 'sets', i.sets, 'rest_seconds', i.rest_seconds, 'tempo', i.tempo,
                      'per_side', i.per_side, 'target_rpe', i.target_rpe))), 0::bigint,
    'T-179 a level-0 snapshot is the published prescription with snapshot_version 3 (CNT3a: per_side and target_rpe added)');

  -- A free workout has no enrolment and is not scaled (FB1-D02).
  v_free := tests.listed_free_workout('t179-free');
  perform tests.as_user(tests.user_a());
  v_replay := public.start_free_workout(gen_random_uuid(), v_free, now() - interval '1 minute');
  perform tests.as_postgres();
  return next is((select count(*) from public.session_exercises e where e.session_id = (v_replay ->> 'session_id')::uuid and e.prescription ? 'adjustment'),
    0::bigint, 'T-179 a free workout of a user at level 2 is not scaled');
  return next is((select (e.prescription -> 'item' ->> 'target_min') from public.session_exercises e where e.session_id = (v_replay ->> 'session_id')::uuid),
    '10.00', 'T-179 ... its targets are the published ones');
  perform tests.as_user(tests.user_a());
  perform public.abandon_workout((v_replay ->> 'client_session_id')::uuid, now());
  perform tests.as_postgres();

  -- A rule version that stops being usable (approval withdrawn outside development) is not applied (FB1-D05).
  update private.runtime_config set value = 'production' where key = 'environment';
  update private.prescription_adjustment_rules set approved_by = null, approved_at = null;
  v_s := tests.fb_session(tests.user_a(), 'completed', now() - interval '2 minutes');
  return next is((select count(*) from public.session_exercises e where e.session_id = v_s and e.prescription ? 'adjustment'), 0::bigint,
    'T-179 an unusable rule version snapshots level 0');
end $$;

-- T-180 (RFC T-177): the scaling bounds, checked against every contract vector ---------------------------------
create or replace function tests.test_t180_adjusted_target_vectors() returns setof text language plpgsql as $$
declare
  v_fixture jsonb := $fixture$
{
  "fixture": "prescription-adjustment-vectors",
  "version": "1.0.0",
  "owner": "backend (FB1); reviewed by frontend (FB2)",
  "source": "docs/architecture/rfc/RFC-0004-session-feedback-and-adaptation.md §C.5; private.adjusted_target() in backend/supabase/migrations/20261021210001_session_feedback_adaptation.sql",
  "rule_version": 1,
  "approved": "not approved outside development (coach sign-off pending, RFC-0004 Q-2)",
  "factors_permille": {
    "-2": { "reps": 600, "duration": 600 },
    "-1": { "reps": 800, "duration": 800 },
    "0": { "reps": 1000, "duration": 1000 },
    "1": { "reps": 1200, "duration": 1100 },
    "2": { "reps": 1400, "duration": 1200 }
  },
  "rule": [
    "warmup and cooldown blocks: unchanged at every level",
    "distance targets: unchanged at every level",
    "scaled = round_half_up(base * factor_permille / 1000), whole units; for whole-number bases this is (base * factor_permille + 500) ~/ 1000",
    "reps: clamp(scaled, min(base, 3), max(base, 50))",
    "duration seconds: clamp(scaled, min(base, 10), max(base, min(base + 15, 60)))",
    "applied to target_min and target_max separately; null stays null; then target_max = max(target_max, target_min)",
    "sets, rounds, rest_seconds, rest_between_rounds_seconds, tempo and the exercise are never changed"
  ],
  "cases": [
    { "id": "V01", "block_kind": "straight", "target_kind": "reps", "level": 1, "base": 10, "expected": 12 },
    { "id": "V02", "block_kind": "straight", "target_kind": "reps", "level": 1, "base": 12, "expected": 14 },
    { "id": "V03", "block_kind": "straight", "target_kind": "reps", "level": 1, "base": 8, "expected": 10 },
    { "id": "V04", "block_kind": "straight", "target_kind": "reps", "level": 1, "base": 15, "expected": 18 },
    { "id": "V05", "block_kind": "straight", "target_kind": "reps", "level": 2, "base": 12, "expected": 17 },
    { "id": "V06", "block_kind": "straight", "target_kind": "reps", "level": 2, "base": 10, "expected": 14 },
    { "id": "V07", "block_kind": "straight", "target_kind": "reps", "level": -1, "base": 10, "expected": 8 },
    { "id": "V08", "block_kind": "straight", "target_kind": "reps", "level": -2, "base": 12, "expected": 7 },
    { "id": "V09", "block_kind": "straight", "target_kind": "reps", "level": -2, "base": 5, "expected": 3 },
    { "id": "V10", "block_kind": "straight", "target_kind": "reps", "level": -2, "base": 4, "expected": 3 },
    { "id": "V11", "block_kind": "straight", "target_kind": "reps", "level": -2, "base": 2, "expected": 2 },
    { "id": "V12", "block_kind": "straight", "target_kind": "reps", "level": 2, "base": 40, "expected": 50 },
    { "id": "V13", "block_kind": "straight", "target_kind": "reps", "level": 1, "base": 50, "expected": 50 },
    { "id": "V14", "block_kind": "straight", "target_kind": "reps", "level": 2, "base": 60, "expected": 60 },
    { "id": "V15", "block_kind": "straight", "target_kind": "reps", "level": -1, "base": 60, "expected": 48 },
    { "id": "V16", "block_kind": "straight", "target_kind": "reps", "level": 0, "base": 10, "expected": 10 },
    { "id": "V17", "block_kind": "straight", "target_kind": "reps", "level": 2, "base": 0, "expected": 0 },
    { "id": "V18", "block_kind": "straight", "target_kind": "reps", "level": -1, "base": 8, "expected": 6 },
    { "id": "V19", "block_kind": "straight", "target_kind": "duration", "level": 1, "base": 20, "expected": 22 },
    { "id": "V20", "block_kind": "straight", "target_kind": "duration", "level": 1, "base": 30, "expected": 33 },
    { "id": "V21", "block_kind": "straight", "target_kind": "duration", "level": 1, "base": 15, "expected": 17 },
    { "id": "V22", "block_kind": "straight", "target_kind": "duration", "level": 1, "base": 25, "expected": 28 },
    { "id": "V23", "block_kind": "straight", "target_kind": "duration", "level": 1, "base": 45, "expected": 50 },
    { "id": "V24", "block_kind": "straight", "target_kind": "duration", "level": 2, "base": 50, "expected": 60 },
    { "id": "V25", "block_kind": "straight", "target_kind": "duration", "level": 2, "base": 55, "expected": 60 },
    { "id": "V26", "block_kind": "straight", "target_kind": "duration", "level": 2, "base": 60, "expected": 60 },
    { "id": "V27", "block_kind": "straight", "target_kind": "duration", "level": 2, "base": 90, "expected": 90 },
    { "id": "V28", "block_kind": "straight", "target_kind": "duration", "level": 2, "base": 30, "expected": 36 },
    { "id": "V29", "block_kind": "straight", "target_kind": "duration", "level": 2, "base": 40, "expected": 48 },
    { "id": "V30", "block_kind": "straight", "target_kind": "duration", "level": -1, "base": 20, "expected": 16 },
    { "id": "V31", "block_kind": "straight", "target_kind": "duration", "level": -2, "base": 12, "expected": 10 },
    { "id": "V32", "block_kind": "straight", "target_kind": "duration", "level": -2, "base": 8, "expected": 8 },
    { "id": "V33", "block_kind": "straight", "target_kind": "duration", "level": -2, "base": 60, "expected": 36 },
    { "id": "V34", "block_kind": "straight", "target_kind": "duration", "level": -2, "base": 30, "expected": 18 },
    { "id": "V35", "block_kind": "straight", "target_kind": "duration", "level": 0, "base": 45, "expected": 45 },
    { "id": "V36", "block_kind": "warmup", "target_kind": "reps", "level": 2, "base": 6, "expected": 6 },
    { "id": "V37", "block_kind": "warmup", "target_kind": "duration", "level": -2, "base": 30, "expected": 30 },
    { "id": "V38", "block_kind": "cooldown", "target_kind": "reps", "level": 1, "base": 6, "expected": 6 },
    { "id": "V39", "block_kind": "cooldown", "target_kind": "duration", "level": -1, "base": 30, "expected": 30 },
    { "id": "V40", "block_kind": "straight", "target_kind": "distance", "level": 2, "base": 400, "expected": 400 },
    { "id": "V41", "block_kind": "circuit", "target_kind": "distance", "level": -2, "base": 1000, "expected": 1000 },
    { "id": "V42", "block_kind": "circuit", "target_kind": "reps", "level": 1, "base": 12, "expected": 14 },
    { "id": "V43", "block_kind": "circuit", "target_kind": "duration", "level": 1, "base": 30, "expected": 33 },
    { "id": "V44", "block_kind": "circuit", "target_kind": "reps", "level": -1, "base": 8, "expected": 6 },
    { "id": "V45", "block_kind": "circuit", "target_kind": "duration", "level": -2, "base": 45, "expected": 27 }
  ]
}
$fixture$::jsonb;
  c jsonb;
begin
  return next is(jsonb_array_length(v_fixture -> 'cases'), 45, 'T-180 the embedded fixture holds the 45 contract vectors');
  return next is(
    (select jsonb_object_agg(r.level::text, jsonb_build_object('reps', r.reps_factor_permille, 'duration', r.duration_factor_permille))
     from private.prescription_adjustment_rules r where r.rule_version = 1),
    v_fixture -> 'factors_permille', 'T-180 rule version 1 factors equal the fixture');
  for c in select x from jsonb_array_elements(v_fixture -> 'cases') x loop
    return next is(
      private.adjusted_target(1::smallint, (c ->> 'level')::smallint, (c ->> 'block_kind')::public.block_kind,
        (c ->> 'target_kind')::public.target_kind, (c ->> 'base')::numeric),
      (c ->> 'expected')::numeric,
      format('T-180 %s: %s %s %s at %s -> %s', c ->> 'id', c ->> 'block_kind', c ->> 'target_kind', c ->> 'base', c ->> 'level', c ->> 'expected'));
  end loop;
  return next is(private.adjusted_target(1::smallint, 2::smallint, 'straight', 'reps', null), null::numeric, 'T-180 a null target stays null');
  -- Every published work item at every level stays inside its bounds, with target_max >= target_min.
  return next is((
    select count(*)
    from public.workout_items i
    join public.workout_blocks b on b.id = i.workout_block_id
    cross join generate_series(-2, 2) l(level)
    cross join lateral (select
      private.adjusted_target(1::smallint, l.level::smallint, b.block_kind, i.target_kind, i.target_min) as mn,
      private.adjusted_target(1::smallint, l.level::smallint, b.block_kind, i.target_kind, i.target_max) as mx) a
    where (i.target_max is not null and a.mx < a.mn)
       or (i.target_kind = 'reps' and (a.mn < least(i.target_min, 3) or a.mn > greatest(i.target_min, 50)))
       or (i.target_kind = 'duration' and (a.mn < least(i.target_min, 10) or a.mn > greatest(i.target_min, least(i.target_min + 15, 60))))
       or (b.block_kind in ('warmup', 'cooldown') and a.mn <> i.target_min)
       or (i.target_kind = 'distance' and a.mn <> i.target_min)), 0::bigint,
    'T-180 every content item at every level respects the floors, caps, exemptions and target_max >= target_min');
end $$;

-- T-181 (RFC T-178): ADR-0003, published content is untouched ---------------------------------------------------
create or replace function tests.test_t181_content_unchanged_by_adjustment() returns setof text language plpgsql as $$
declare
  v_before text := tests.fb_content_digest();
  v_enr uuid := tests.fb_enrollment(tests.user_a());
  r jsonb;
begin
  r := tests.fb_adjust(tests.user_a(), v_enr, -2);
  update public.program_enrollment_adjustments set created_at = now() - interval '1 hour' where id = (r ->> 'adjustment_id')::uuid;
  perform tests.fb_session(tests.user_a());
  perform tests.fb_adjust(tests.user_a(), v_enr, 2);
  return next is((select count(*) from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
                  where s.user_id = tests.user_a() and (e.prescription -> 'adjustment' ->> 'level')::int = -2), 8::bigint,
    'T-181 fixture: an adjusted start exists');
  return next is(tests.fb_content_digest(), v_before,
    'T-181 every workout/programme release fingerprint, every item and the release events are unchanged');
end $$;

-- T-182 (RFC T-179): undo restores the previous level; earlier snapshots are byte-identical -----------------------
create or replace function tests.test_t182_undo_restores_previous_level() returns setof text language plpgsql as $$
declare
  v_enr uuid := tests.fb_enrollment(tests.user_a());
  r1 jsonb := tests.fb_adjust(tests.user_a(), v_enr, -1);
  r2 jsonb;
  v_s1 uuid;
  v_s2 uuid;
  v_before text;
begin
  update public.program_enrollment_adjustments set created_at = now() - interval '3 hours' where id = (r1 ->> 'adjustment_id')::uuid;
  v_s1 := tests.fb_session(tests.user_a(), 'completed', now() - interval '150 minutes');
  return next is(tests.fb_prescription(v_s1, tests.item_squat()) -> 'item' ->> 'target_min', '8.00', 'T-182 fixture: -1 scaled the squat (10 -> 8)');
  v_before := (select string_agg(md5(e.prescription::text), ',' order by e.sort_order) from public.session_exercises e where e.session_id = v_s1);

  r2 := tests.fb_adjust(tests.user_a(), v_enr, (r1 ->> 'previous_level')::int, 'undo');
  return next is(r2 ->> 'source' || '/' || (r2 ->> 'level') || '/' || (r2 ->> 'previous_level') || '/' || (r2 ->> 'sequence_number'), 'undo/0/-1/2',
    'T-182 the undo is a new row: source undo, level 0, previous -1, sequence 2');
  update public.program_enrollment_adjustments set created_at = now() - interval '1 hour' where id = (r2 ->> 'adjustment_id')::uuid;
  v_s2 := tests.fb_session(tests.user_a(), 'completed', now() - interval '30 minutes');
  return next is((select count(*) from public.session_exercises e where e.session_id = v_s2 and e.prescription ? 'adjustment'), 0::bigint,
    'T-182 the next start is at the original level (no adjustment key)');
  return next is(tests.fb_prescription(v_s2, tests.item_squat()) -> 'item' ->> 'target_min', '10.00', 'T-182 ... with the published targets');
  return next is((select string_agg(md5(e.prescription::text), ',' order by e.sort_order) from public.session_exercises e where e.session_id = v_s1),
    v_before, 'T-182 the earlier session''s snapshot is byte-identical');
  return next is((select count(*) from public.program_enrollment_adjustments where enrollment_id = v_enr), 2::bigint, 'T-182 nothing is deleted');
end $$;

-- T-183 (RFC T-180): feedback never changes a metric ----------------------------------------------------------
create or replace function tests.test_t183_metrics_unchanged_by_feedback() returns setof text language plpgsql as $$
declare
  v_s1 uuid := tests.fb_session(tests.user_a(), 'completed', now() - interval '3 hours');
  v_s2 uuid := tests.fb_session(tests.user_a(), 'abandoned', now() - interval '2 hours');
  v_before jsonb;
  v_after jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_before := jsonb_build_object(
    'totals', (select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text) from public.metrics_totals t),
    'weekly', (select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text) from public.metrics_weekly_goal t),
    'progress', (select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text) from public.metrics_program_progress t),
    'streak', (select jsonb_agg(to_jsonb(t)) from public.metrics_current_streak() t),
    'sessions', (select jsonb_agg(jsonb_build_object('id', s.id, 'status', s.status) order by s.id) from public.workout_sessions s));
  insert into public.session_feedback (session_id, feel, quit_reason) values (v_s1, 'too_hard', 'other');
  insert into public.session_feedback (session_id, quit_reason) values (v_s2, 'too_hard');
  v_after := jsonb_build_object(
    'totals', (select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text) from public.metrics_totals t),
    'weekly', (select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text) from public.metrics_weekly_goal t),
    'progress', (select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text) from public.metrics_program_progress t),
    'streak', (select jsonb_agg(to_jsonb(t)) from public.metrics_current_streak() t),
    'sessions', (select jsonb_agg(jsonb_build_object('id', s.id, 'status', s.status) order by s.id) from public.workout_sessions s));
  perform tests.as_postgres();
  return next ok(v_before -> 'totals' is not null and v_before -> 'sessions' is not null, 'T-183 fixture: metrics have rows');
  return next is(v_after, v_before, 'T-183 totals, weekly goal, programme progress, streak and session statuses are unchanged by feedback');
end $$;
