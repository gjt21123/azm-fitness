-- Covers: T-161 to T-172 and T-214 (FW1, and SB3a for T-214; RFC-0003 §7.1 cases T-160..T-171, renumbered +1 because SE1b already used
-- T-158..T-160; docs/architecture/ACCESS_MATRIX.md). A free session has a null enrolment and day and is
-- started by public.start_free_workout() from a listed workout release.

-- Helpers ----------------------------------------------------------------------------------------------
-- A published synthetic workout release, listed for free workouts (core/advanced, after every launch row)
-- with an optional entitlement. Returns the release id. Runs as postgres.
create or replace function tests.listed_free_workout(p_slug text, p_entitlement uuid default null, p_listed boolean default true)
returns uuid language plpgsql as $$
declare
  v_rel uuid := tests.make_workout_release(p_slug, tests.release_squat());
begin
  update public.workout_releases set status = 'published', estimated_duration_seconds = 600 where id = v_rel;
  insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order, entitlement_id, unlisted_at)
  select r.workout_id, 'core', 'advanced',
         (select coalesce(max(l.sort_order), 0) + 1 from public.free_workout_listings l where l.focus = 'core' and l.difficulty = 'advanced'),
         p_entitlement, case when p_listed then null else now() end
  from public.workout_releases r where r.id = v_rel;
  return v_rel;
end $$;

-- As p_user: start a free workout of p_release at noon (Asia/Riyadh) of p_day, or 25 minutes ago when that
-- noon is not yet past, and complete it 20 minutes later.
create or replace function tests.free_session_on(p_user uuid, p_release uuid, p_day date) returns uuid language plpgsql as $$
declare
  v_cid uuid := gen_random_uuid();
  v_at timestamptz := least((p_day::text || ' 12:00:00')::timestamp at time zone 'Asia/Riyadh', now() - interval '25 minutes');
begin
  perform tests.as_user(p_user);
  perform public.start_free_workout(v_cid, p_release, v_at);
  perform tests.log_completed_set(v_cid);  -- BEP2: D-057 refuses a zero-set completion
  perform public.complete_workout(v_cid, v_at + interval '20 minutes', 600);
  perform tests.as_postgres();
  return v_cid;
end $$;

-- T-161 (RFC T-160): the listing table is select-only and hides unlisted rows -------------------------
create or replace function tests.test_t161_free_workout_listings_rls() returns setof text language plpgsql as $$
declare
  v_hidden uuid := tests.listed_free_workout('t161-unlisted', null, false);
  v_hidden_workout uuid := (select workout_id from public.workout_releases where id = v_hidden);
  v_listed bigint := (select count(*) from public.free_workout_listings where unlisted_at is null);
  v_payload jsonb;
begin
  -- CNT6: the v2 listings (free-workouts 2.0.0) add 44 free workouts (D-044), so the launch twenty are checked as a set
  -- and every listing other than the six Premium-only workouts is free.
  return next is(
    (select count(*) from public.free_workout_listings l join public.workouts w on w.id = l.workout_id
     where l.unlisted_at is null and l.entitlement_id is null and w.slug = any (array[
       'abs-advanced', 'abs-beginner', 'abs-intermediate', 'arm-advanced', 'arm-beginner', 'arm-intermediate', 'chest-advanced', 'chest-beginner',
       'chest-intermediate', 'core-foundations', 'full-body-a', 'full-body-b', 'leg-advanced', 'leg-beginner', 'leg-intermediate', 'lower-body-basics',
       'shoulder-back-advanced', 'shoulder-back-beginner', 'shoulder-back-intermediate', 'upper-body-bodyweight'])), 20::bigint,
    'T-161 the launch listings: the five workouts of the free programmes and CNT1''s fifteen area workouts (D-044) are free (ADR-0009 §3, RFC answer 2)');
  return next is((select count(*) from public.free_workout_listings where unlisted_at is null and entitlement_id is null), v_listed - 6,
    'T-161 every listing except the six Premium-only workouts is free (D-044)');
  return next is(
    (select count(*) from public.free_workout_listings l where l.unlisted_at is null and l.entitlement_id = tests.entitlement_premium()),
    6::bigint, 'T-161 the six Premium-only workouts are listed as premium');

  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.free_workout_listings), v_listed, 'T-161 A reads every listed row');
  return next is((select count(*) from public.free_workout_listings where workout_id = v_hidden_workout), 0::bigint,
    'T-161 A cannot read an unlisted row');
  return next throws_ok(
    format($q$insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order) values (%L, 'core', 'beginner', 99)$q$, v_hidden_workout),
    '42501', null, 'T-161 A cannot insert a listing');
  return next throws_ok($q$update public.free_workout_listings set sort_order = 99$q$, '42501', null, 'T-161 A cannot update a listing');
  return next throws_ok($q$delete from public.free_workout_listings$q$, '42501', null, 'T-161 A cannot delete a listing');
  perform tests.as_anon();
  return next throws_ok($q$select count(*) from public.free_workout_listings$q$, '42501', null, 'T-161 anon is denied');
  perform tests.as_user(tests.user_a());
  return next throws_ok($q$select private.import_free_workout_listings('{}'::jsonb, '{"listings": []}'::jsonb)$q$, '42501', null,
    'T-161 authenticated cannot reach the listing import');
  perform tests.as_postgres();

  -- The listing import (the only write path): a replay of the current listings skips every row, a dry run
  -- that omits one reports `unlisted` and writes nothing, and an unknown workout is refused.
  v_payload := (
    select jsonb_build_object('listings', jsonb_agg(jsonb_build_object(
      'workout', w.slug, 'focus', l.focus, 'difficulty', l.difficulty, 'sort_order', l.sort_order, 'entitlement', d.key,
      'area', l.area,
      -- CNT6: the imported listings carry topics (M4); a payload without them would be a topic change.
      'topics', (select coalesce(jsonb_agg(t.topic order by t.topic), '[]'::jsonb)
                 from public.free_workout_listing_topics t where t.workout_id = l.workout_id))
      order by l.focus, l.difficulty, l.sort_order))
    from public.free_workout_listings l join public.workouts w on w.id = l.workout_id
    left join public.entitlement_definitions d on d.id = l.entitlement_id
    where l.unlisted_at is null);
  return next is(
    (select detail from private.import_free_workout_listings('{"content_version": "test"}'::jsonb, v_payload) where scope = 'summary'),
    format('listings created=0 updated=0 skipped=%s unlisted=0', v_listed),
    'T-161 replaying the current listings skips every row');
  return next is(
    (select string_agg(action || ':' || item, ',') from private.import_free_workout_listings('{"content_version": "test"}'::jsonb,
       jsonb_build_object('listings', (v_payload -> 'listings') - 0), true) where scope = 'listing' and action <> 'skipped'),
    'unlisted:' || (v_payload -> 'listings' -> 0 ->> 'workout'),
    'T-161 a dry run without the first row reports it unlisted');
  return next is((select count(*) from public.free_workout_listings where unlisted_at is null), v_listed, 'T-161 and writes nothing');
  return next throws_ok(
    $q$select private.import_free_workout_listings('{}'::jsonb, '{"listings": [{"workout": "no-such-workout", "focus": "core", "difficulty": "beginner", "sort_order": 1, "entitlement": null}]}'::jsonb)$q$,
    'P0001', 'CONTENT_REFERENCE_MISSING: no published release for workout: no-such-workout', 'T-161 an unknown workout is refused before any write');
end $$;

-- T-162 (RFC T-161): a free start and a programme start of the same release snapshot the same rows ------
create or replace function tests.test_t162_free_and_programme_snapshots_match() returns setof text language plpgsql as $$
declare
  v_free uuid := gen_random_uuid();
  v_prog uuid := gen_random_uuid();
  v_free_json jsonb;
  v_enr uuid;
  v_free_id uuid;
  v_prog_id uuid;
begin
  perform tests.as_user(tests.user_a());
  v_free_json := public.start_free_workout(v_free, tests.workout_release_a(), now() - interval '30 minutes');
  perform public.abandon_workout(v_free, now());
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform public.start_workout(v_prog, v_enr, tests.day_1(), now() - interval '10 minutes');
  perform tests.as_postgres();

  select id into v_free_id from public.workout_sessions where client_session_id = v_free;
  select id into v_prog_id from public.workout_sessions where client_session_id = v_prog;
  return next is((v_free_json ->> 'created')::boolean, true, 'T-162 the free start creates a session');
  return next ok(v_free_json ? 'enrollment_id' and v_free_json -> 'enrollment_id' = 'null'::jsonb
                 and v_free_json -> 'program_day_id' = 'null'::jsonb,
    'T-162 the response has the start_workout shape with null enrollment_id and program_day_id');
  return next is((select count(*) from public.workout_sessions where id = v_free_id and enrollment_id is null and program_day_id is null
                  and workout_release_id = tests.workout_release_a()), 1::bigint,
    'T-162 the free row has a null enrolment and day and the previewed release');
  return next ok((select count(*) from public.session_exercises where session_id = v_free_id) > 0, 'T-162 the free session has a snapshot');
  return next is(
    (select count(*) from (
      (select sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription
       from public.session_exercises where session_id = v_free_id
       except
       select sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription
       from public.session_exercises where session_id = v_prog_id)
      union all
      (select sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription
       from public.session_exercises where session_id = v_prog_id
       except
       select sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription
       from public.session_exercises where session_id = v_free_id)) d),
    0::bigint, 'T-162 identical session_exercises order, release ids and prescription snapshots');
end $$;

-- T-163 (RFC T-162): idempotency across both start RPCs ------------------------------------------------
create or replace function tests.test_t163_free_start_idempotency() returns setof text language plpgsql as $$
declare
  v_free uuid := gen_random_uuid();
  v_prog uuid := gen_random_uuid();
  v_first jsonb;
  v_again jsonb;
  v_enr uuid;
begin
  perform tests.as_user(tests.user_a());
  v_first := public.start_free_workout(v_free, tests.workout_release_a(), now() - interval '5 minutes');
  v_again := public.start_free_workout(v_free, tests.workout_release_a(), now() - interval '5 minutes');
  return next is((v_again ->> 'created')::boolean, false, 'T-163 a replayed free start answers created = false');
  return next is(v_again ->> 'session_id', v_first ->> 'session_id', 'T-163 and the same session');
  return next throws_ok(
    format('select public.start_free_workout(%L, %L, now())', v_free, tests.published_workout('full-body-b')),
    'PT409', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-163 the same id with another release is a mismatch');

  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  -- A free id through start_workout: the regression for the `<>` NULL defect (today's body returned
  -- created = false here, handing a free session back as a programme one).
  return next throws_ok(
    format('select public.start_workout(%L, %L, %L, now())', v_free, v_enr, tests.day_1()),
    'PT409', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-163 a free session id replayed through start_workout is a mismatch');
  perform public.abandon_workout(v_free, now());
  perform public.start_workout(v_prog, v_enr, tests.day_1(), now());
  return next throws_ok(
    format('select public.start_free_workout(%L, %L, now())', v_prog, tests.workout_release_a()),
    'PT409', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'T-163 a programme session id through start_free_workout is a mismatch, even for its release');
  perform tests.as_postgres();
end $$;

-- T-164 (RFC T-163): availability, including the offline-replay instants -------------------------------
create or replace function tests.test_t164_free_start_availability() returns setof text language plpgsql as $$
declare
  v_listed uuid := tests.listed_free_workout('t164-listed');
  v_draft uuid := tests.make_workout_release('t164-draft', tests.release_squat());
  v_unlisted_workout uuid := tests.make_workout_release('t164-nolisting', tests.release_squat());
  v_detail jsonb;
begin
  update public.workout_releases set status = 'published' where id = v_unlisted_workout;

  perform tests.as_user(tests.user_a());
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), gen_random_uuid()));
  return next is(v_detail ->> 'reason', 'not_found', 'T-164 an unknown release is RELEASE_NOT_AVAILABLE not_found');
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), v_draft));
  return next is(v_detail ->> 'reason', 'not_published', 'T-164 a draft release is not_published');
  return next is(v_detail ->> 'workout_release_id', v_draft::text, 'T-164 the detail names the release');
  return next throws_ok(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), v_unlisted_workout),
    'PT404', 'RELEASE_NOT_AVAILABLE', 'T-164 a published workout with no listing is refused');
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), v_unlisted_workout));
  return next is(v_detail ->> 'reason', 'not_listed', 'T-164 with reason not_listed');
  perform tests.as_postgres();

  -- Retire the release now: a start from before the retirement lands, a start after it is refused.
  update public.workout_releases set status = 'retired' where id = v_listed;
  perform tests.as_user(tests.user_a());
  return next is((public.start_free_workout(gen_random_uuid(), v_listed, now() - interval '1 hour') ->> 'created')::boolean, true,
    'T-164 an offline start from before the retirement still lands');
  perform tests.as_postgres();
  delete from public.workout_sessions where user_id = tests.user_a();
  perform tests.as_user(tests.user_a());
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now() + interval ''1 minute'')', gen_random_uuid(), v_listed));
  return next is(v_detail ->> 'reason', 'not_published', 'T-164 a start after the retirement is refused');
  perform tests.as_postgres();

  -- Unlist a published workout now: the same two instants.
  v_listed := tests.listed_free_workout('t164-unlist');
  update public.free_workout_listings set unlisted_at = now()
  where workout_id = (select workout_id from public.workout_releases where id = v_listed);
  perform tests.as_user(tests.user_a());
  return next is((public.start_free_workout(gen_random_uuid(), v_listed, now() - interval '1 hour') ->> 'created')::boolean, true,
    'T-164 an offline start from before the unlisting still lands');
  perform tests.as_postgres();
  delete from public.workout_sessions where user_id = tests.user_a();
  perform tests.as_user(tests.user_a());
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now() + interval ''1 minute'')', gen_random_uuid(), v_listed));
  return next is(v_detail ->> 'reason', 'not_listed', 'T-164 a start after the unlisting is refused');
  perform tests.as_postgres();
end $$;

-- T-165 (RFC T-164): the listing's own entitlement gates the free path ---------------------------------
create or replace function tests.test_t165_free_start_entitlement() returns setof text language plpgsql as $$
declare
  v_gated uuid := tests.listed_free_workout('t165-gated', tests.entitlement_premium());
  v_detail jsonb;
begin
  perform tests.as_user(tests.user_a());
  return next throws_ok(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-165 a Premium listing with no grant is refused');
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), v_gated));
  return next is(v_detail ->> 'workout_id', (select workout_id::text from public.workout_releases where id = v_gated),
    'T-165 the detail names the workout');
  return next is(v_detail ->> 'entitlement_key', 'premium', 'T-165 and the entitlement key');
  return next throws_ok(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), tests.published_workout('cardio-circuit')),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-165 a launch workout reachable only through Premium programmes is gated on the free path too');
  perform tests.as_postgres();

  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference)
  values (tests.user_a(), tests.entitlement_premium(), 'manual_admin', 'T-165-a');
  perform tests.as_user(tests.user_a());
  return next is((public.start_free_workout(gen_random_uuid(), v_gated, now()) ->> 'created')::boolean, true,
    'T-165 an effective grant allows the start');
  perform tests.as_postgres();

  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference, valid_from, valid_until)
  values (tests.user_b(), tests.entitlement_premium(), 'promotion', 'T-165-expired', now() - interval '2 days', now() - interval '1 day');
  perform tests.as_user(tests.user_b());
  return next throws_ok(format('select public.start_free_workout(%L, %L, now() - interval ''3 days'')', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-165 an expired grant is refused, even for a start inside its window (judged at now(), answer 9)');
  perform tests.as_postgres();

  insert into private.runtime_config (key, value) values ('free_access_until', (now() + interval '1 day')::text)
    on conflict (key) do update set value = excluded.value;
  perform tests.as_user(tests.user_b());
  return next is((public.start_free_workout(gen_random_uuid(), v_gated, now()) ->> 'created')::boolean, true,
    'T-165 the free-access window opens a Premium listing');
  perform tests.as_postgres();
end $$;

-- T-166 (RFC T-165): one active session across both kinds ---------------------------------------------
create or replace function tests.test_t166_one_active_session_across_kinds() returns setof text language plpgsql as $$
declare
  v_free uuid := gen_random_uuid();
  v_prog uuid := gen_random_uuid();
  v_enr uuid;
  v_detail jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform public.start_free_workout(v_free, tests.workout_release_a(), now());
  v_detail := tests.error_detail(format('select public.start_workout(%L, %L, %L, now())', v_prog, v_enr, tests.day_1()));
  return next is(v_detail ->> 'client_session_id', v_free::text, 'T-166 an active free session blocks a programme start (SESSION_ACTIVE_EXISTS)');
  perform public.abandon_workout(v_free, now());

  perform public.start_workout(v_prog, v_enr, tests.day_1(), now());
  return next throws_ok(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), tests.workout_release_a()),
    'PT409', 'SESSION_ACTIVE_EXISTS', 'T-166 an active programme session blocks a free start');
  perform public.abandon_workout(v_prog, now());

  perform public.start_free_workout(gen_random_uuid(), tests.workout_release_a(), now());
  return next is(public.leave_program(v_enr) ->> 'status', 'abandoned', 'T-166 a programme can be left while a free workout is active');
  return next is((select count(*) from public.workout_sessions where user_id = tests.user_a() and status = 'active' and enrollment_id is null),
    1::bigint, 'T-166 and the free session stays active');
  perform tests.as_postgres();
end $$;

-- T-167 (RFC T-166): the offline window and the substitution rules -------------------------------------
create or replace function tests.test_t167_free_start_window_and_substitutions() returns setof text language plpgsql as $$
declare
  v_item uuid;
  v_alt uuid;
  v_other_item uuid;
  v_subs jsonb;
  v_cid uuid := gen_random_uuid();
  v_detail jsonb;
begin
  -- One item of full-body-a with a published alternative, and another item.
  select i.id, a.alternative_exercise_id into v_item, v_alt
  from public.workout_items i
  join public.workout_blocks b on b.id = i.workout_block_id
  join public.exercise_alternatives a on a.exercise_release_id = i.exercise_release_id
  join public.exercise_releases er on er.exercise_id = a.alternative_exercise_id and er.status = 'published'
  where b.workout_release_id = tests.workout_release_a()
  order by b.sort_order, i.sort_order limit 1;
  select i.id into v_other_item from public.workout_items i join public.workout_blocks b on b.id = i.workout_block_id
  where b.workout_release_id = tests.workout_release_a() and i.id <> v_item order by b.sort_order, i.sort_order limit 1;

  perform tests.as_user(tests.user_a());
  return next throws_ok(format('select public.start_free_workout(%L, %L, now() - interval ''15 days'')', gen_random_uuid(), tests.workout_release_a()),
    'PT422', 'TIMESTAMP_OUT_OF_RANGE', 'T-167 a start 15 days ago is out of range');
  return next throws_ok(format('select public.start_free_workout(%L, %L, now() + interval ''10 minutes'')', gen_random_uuid(), tests.workout_release_a()),
    'PT422', 'TIMESTAMP_OUT_OF_RANGE', 'T-167 a start 10 minutes ahead is out of range');
  select jsonb_agg(jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt)) into v_subs from generate_series(1, 51);
  return next throws_ok(format('select public.start_free_workout(%L, %L, now(), %L)', gen_random_uuid(), tests.workout_release_a(), v_subs),
    'PT413', 'PAYLOAD_TOO_LARGE', 'T-167 51 substitutions are too many');
  v_subs := jsonb_build_array(
    jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt),
    jsonb_build_object('workout_item_id', v_other_item, 'exercise_id', gen_random_uuid()));
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now(), %L)', gen_random_uuid(), tests.workout_release_a(), v_subs));
  return next is(v_detail ->> 'index', '1', 'T-167 a substitution outside the item''s alternatives is SUBSTITUTION_INVALID at its index');
  return next is(v_detail ->> 'reason', 'not_a_published_alternative', 'T-167 with the start_workout reason');

  perform public.start_free_workout(v_cid, tests.workout_release_a(), now(),
    jsonb_build_array(jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt, 'reason', 'user_choice')));
  perform tests.as_postgres();
  return next is(
    (select e.substitution_reason from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
     where s.client_session_id = v_cid and e.workout_item_id = v_item),
    'user_choice', 'T-167 a valid substitution is applied to the free snapshot');
  return next ok(
    (select e.exercise_release_id <> e.prescribed_exercise_release_id from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
     where s.client_session_id = v_cid and e.workout_item_id = v_item),
    'T-167 the substituted exercise release differs from the prescribed one');
end $$;

-- T-168 (RFC T-167): logging, completion and abandonment of a free session ------------------------------
create or replace function tests.test_t168_free_session_completion() returns setof text language plpgsql as $$
declare
  v_cid uuid := gen_random_uuid();
  v_old uuid := gen_random_uuid();
  v_se uuid;
  v_done jsonb;
  v_again jsonb;
  v_enrollments bigint := (select count(*) from public.program_enrollments);
begin
  perform tests.as_user(tests.user_a());
  perform public.start_free_workout(v_cid, tests.workout_release_a(), now() - interval '30 minutes');
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 1;
  perform public.record_set_logs(v_cid, jsonb_build_array(
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 1,
      'completion_state', 'completed', 'reps', 12, 'load_kg', 5, 'performed_at', now() - interval '20 minutes'),
    jsonb_build_object('client_set_id', gen_random_uuid(), 'session_exercise_id', v_se, 'set_number', 2,
      'completion_state', 'skipped', 'performed_at', now() - interval '19 minutes')));
  v_done := public.complete_workout(v_cid, now(), 900);
  v_again := public.complete_workout(v_cid, now(), 900);

  perform public.start_free_workout(v_old, tests.workout_release_a(), now() - interval '26 hours');
  return next throws_ok(format('select public.abandon_workout(%L, now())', v_old),
    'PT422', 'SESSION_DURATION_INVALID', 'T-168 abandoning a free session after 26 h is refused');
  perform tests.as_postgres();

  return next is(v_done -> 'totals', private.session_totals((v_done ->> 'session_id')::uuid), 'T-168 totals use the shared formula');
  return next is((v_done -> 'totals' ->> 'total_volume_kg')::numeric, 60::numeric, 'T-168 12 reps x 5 kg');
  return next is(v_done -> 'enrollment', 'null'::jsonb, 'T-168 a free completion answers "enrollment": null');
  return next is(v_done ->> 'finished_local_date', (now() at time zone 'Asia/Riyadh')::date::text, 'T-168 finished_local_date is stamped');
  return next is((v_again ->> 'already_completed')::boolean, true, 'T-168 a replayed completion answers already_completed');
  return next is(v_again -> 'enrollment', 'null'::jsonb, 'T-168 and still a null enrollment');
  return next is((select count(*) from public.program_enrollments), v_enrollments, 'T-168 no enrolment row was created or touched');
end $$;

-- T-169 (RFC T-168): the four consents are the only prerequisite -----------------------------------------
create or replace function tests.test_t169_free_start_needs_consents_only() returns setof text language plpgsql as $$
declare
  v_new uuid := gen_random_uuid();
  v_guest uuid := gen_random_uuid();
  v_detail jsonb;
begin
  perform tests.create_user(v_new, 't169@example.test');
  perform tests.as_user(v_new);
  v_detail := tests.error_detail(format('select public.start_free_workout(%L, %L, now())', gen_random_uuid(), tests.workout_release_a()));
  return next is(v_detail -> 'missing', '["consents"]'::jsonb, 'T-169 a user with no consents gets ONBOARDING_INCOMPLETE missing ["consents"]');
  perform tests.as_postgres();

  -- A guest (ADR-0008) who accepted the four consents and has no profile, goal or level yet.
  perform tests.create_guest(v_guest);
  perform tests.as_guest(v_guest);
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_guest, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar';
  return next is((public.start_free_workout(gen_random_uuid(), tests.workout_release_a(), now()) ->> 'created')::boolean, true,
    'T-169 a guest with the four consents and no onboarding starts a free workout');
  perform tests.as_postgres();
  return next is((select count(*) from public.profiles where user_id = v_guest), 0::bigint, 'T-169 the guest had no profile');
end $$;

-- T-170 (RFC T-169): metrics, and the M2 streak rule ----------------------------------------------------
create or replace function tests.test_t170_free_sessions_in_metrics() returns setof text language plpgsql as $$
declare
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_wr uuid := tests.workout_release_a();
  v_enr uuid;
  v_span uuid;
  v_row record;
begin
  -- A completed free session today, next to a home-start enrolment whose day 1 (full-body-a) is today.
  perform tests.as_user(tests.user_a());
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  perform tests.free_session_on(tests.user_a(), v_wr, v_today);
  perform tests.as_user(tests.user_a());
  select * into v_row from public.metrics_totals;
  return next is(v_row.sessions_completed, 1::bigint, 'T-170 metrics_totals includes the free session');
  return next is(v_row.active_duration_seconds, 600::bigint, 'T-170 with its active duration');
  return next is((select completed_days_this_week from public.metrics_weekly_goal), 1::bigint, 'T-170 metrics_weekly_goal counts its day');
  return next is((select completed_days from public.metrics_program_progress where enrollment_id = v_enr), 0::bigint,
    'T-170 metrics_program_progress does not count it, even for the same workout (answer 4)');
  select * into v_row from public.metrics_current_streak();
  return next is(v_row.completed_today, true, 'T-170 the streak counts it as a trained day');
  return next is(v_row.streak_days, 1, 'T-170 and earns one streak day');
  perform tests.as_postgres();

  -- BEP2 (RFC-0010 rule M3): schedules no longer enter the streak. A free session yesterday, next to a
  -- programme whose day 1 was three days ago, keeps the run alive; the old "scheduled day trained freely"
  -- vector moved from today-3 to today-1 because one missed day now breaks the run.
  delete from public.workout_sessions where user_id = tests.user_a();
  update public.program_enrollments set started_on = v_today - 3 where id = v_enr;
  perform tests.as_user(tests.user_a());
  return next is((select streak_days from public.metrics_current_streak()), 0, 'T-170 no counted day reads 0 (control)');
  perform tests.as_postgres();
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 1);
  perform tests.as_user(tests.user_a());
  return next is((select streak_days from public.metrics_current_streak()), 1, 'T-170 M3: a free session yesterday keeps the run alive');
  perform tests.as_postgres();

  -- M3 (replaces the M2 vectors): free-only training. One missed day breaks the run, no grace.
  delete from public.workout_sessions where user_id = tests.user_a();
  delete from public.program_enrollments where user_id = tests.user_a();
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 1);
  perform tests.as_user(tests.user_a());
  return next is((select streak_days from public.metrics_current_streak()), 1, 'T-170 M3: yesterday alone is a run of 1');
  perform tests.as_postgres();
  delete from public.workout_sessions where user_id = tests.user_a();
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 2);
  perform tests.as_user(tests.user_a());
  return next is((select streak_days from public.metrics_current_streak()), 0, 'T-170 M3: one missed day (yesterday) reads 0');
  perform tests.as_postgres();
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 8);
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 1);
  perform tests.as_user(tests.user_a());
  return next is((select streak_days from public.metrics_current_streak()), 2,
    'T-170 M3: today-8, today-2 and today-1 trained: today-2 and today-1 are consecutive, two count');
  perform tests.as_postgres();

  -- M3: a live enrolment's rest days break the run like any other day (RFC-0010 Q-4): a programme
  -- scheduling offsets 0 and 5, trained on both, leaves only yesterday's run.
  delete from public.workout_sessions where user_id = tests.user_a();
  v_span := tests.make_program_release('t170-span', v_wr);
  insert into public.program_days (program_release_id, week_number, day_number, workout_release_id) values (v_span, 1, 6, v_wr);
  update public.program_releases set status = 'published' where id = v_span;
  perform tests.as_user(tests.user_a());
  v_enr := (public.enroll_in_program(gen_random_uuid(), v_span) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 6 where id = v_enr;
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 6);
  perform tests.free_session_on(tests.user_a(), v_wr, v_today - 1);
  perform tests.as_user(tests.user_a());
  return next is((select streak_days from public.metrics_current_streak()), 1,
    'T-170 M3: four rest days inside a live schedule span break the run; only yesterday counts');
  perform tests.as_postgres();
end $$;

-- T-171 (RFC T-170): the both-or-neither check and the seven security definer RPCs ----------------------
create or replace function tests.test_t171_plan_check_and_definer_count() returns setof text language plpgsql as $$
declare
  v_enr uuid;
begin
  perform tests.as_user(tests.user_a());
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  return next throws_ok(
    format($q$insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
              values (%L, %L, null, %L, %L, 'active', now())$q$, tests.user_a(), gen_random_uuid(), tests.day_1(), tests.workout_release_a()),
    '23514', null, 'T-171 a day without an enrolment violates workout_sessions_plan_ck');
  return next throws_ok(
    format($q$insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
              values (%L, %L, %L, null, %L, 'active', now())$q$, tests.user_a(), gen_random_uuid(), v_enr, tests.workout_release_a()),
    '23514', null, 'T-171 an enrolment without a day violates workout_sessions_plan_ck');
  return next is((
    select string_agg(p.proname::text, ',' order by p.proname::text) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef) collate "C",
    'abandon_workout,adjust_program_difficulty,change_consent,complete_workout,delete_my_account,delete_training_history,enroll_in_program,export_my_data,leave_program,record_set_logs,reset_progress,restart_program,resume_workout,save_custom_workout,start_custom_workout,start_free_workout,start_workout',
    'T-171 exactly seventeen security definer functions in public (FB1 added adjust_program_difficulty, SB2 delete_my_account, SB3a change_consent, delete_training_history and export_my_data, CW1a save_custom_workout and start_custom_workout after FW1, BEP2 resume_workout and reset_progress, MED1 restart_program)');
  return next is((select array_to_string(p.proconfig, ',') from pg_proc p where p.oid = 'public.start_free_workout(uuid, uuid, timestamptz, jsonb)'::regprocedure),
    'search_path=""', 'T-171 start_free_workout pins an empty search_path');
  return next ok(not has_function_privilege('anon', 'public.start_free_workout(uuid, uuid, timestamptz, jsonb)', 'EXECUTE')
                 and has_function_privilege('authenticated', 'public.start_free_workout(uuid, uuid, timestamptz, jsonb)', 'EXECUTE'),
    'T-171 start_free_workout is executable by authenticated only');
end $$;

-- T-172 (RFC T-171): another user cannot see or reuse a free session ------------------------------------
create or replace function tests.test_t172_free_sessions_are_per_user() returns setof text language plpgsql as $$
declare
  v_cid uuid := gen_random_uuid();
  v_a jsonb;
  v_b jsonb;
begin
  perform tests.as_user(tests.user_a());
  v_a := public.start_free_workout(v_cid, tests.workout_release_a(), now());
  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.workout_sessions where client_session_id = v_cid), 0::bigint,
    'T-172 B reads none of A''s free sessions');
  return next is((select count(*) from public.session_exercises where session_id = (v_a ->> 'session_id')::uuid), 0::bigint,
    'T-172 nor their snapshot');
  v_b := public.start_free_workout(v_cid, tests.workout_release_a(), now());
  return next is((v_b ->> 'created')::boolean, true, 'T-172 B starting with A''s client_session_id gets a new session');
  return next isnt(v_b ->> 'session_id', v_a ->> 'session_id', 'T-172 a different one: the key is per user');
  perform tests.as_postgres();
end $$;

-- T-214 (SB3a, RV1-F09): a listing without `sort_order` (missing or null) is refused during validation, so the
-- dry run fails exactly as the real run does, with CONTENT_IMPORT_INVALID and nothing written.
create or replace function tests.test_t214_listing_import_requires_sort_order() returns setof text language plpgsql as $$
declare
  v_before text := (select string_agg(concat_ws('/', workout_id, focus, difficulty, sort_order, unlisted_at), ',' order by workout_id)
                    from public.free_workout_listings);
begin
  return next throws_like(
    $q$select * from private.import_free_workout_listings('{"content_version": "t214"}'::jsonb,
         '{"listings": [{"workout": "full-body-a", "focus": "core", "difficulty": "beginner"}]}'::jsonb, true)$q$,
    'CONTENT_IMPORT_INVALID: malformed listing entries: full-body-a',
    'T-214 a dry run with no sort_order is refused as malformed');
  return next throws_like(
    $q$select * from private.import_free_workout_listings('{"content_version": "t214"}'::jsonb,
         '{"listings": [{"workout": "full-body-a", "focus": "core", "difficulty": "beginner"}]}'::jsonb, false)$q$,
    'CONTENT_IMPORT_INVALID: malformed listing entries: full-body-a',
    'T-214 the real run is refused the same way (not 23502)');
  return next throws_like(
    $q$select * from private.import_free_workout_listings('{"content_version": "t214"}'::jsonb,
         '{"listings": [{"workout": "full-body-a", "focus": "core", "difficulty": "beginner", "sort_order": null}]}'::jsonb, true)$q$,
    'CONTENT_IMPORT_INVALID: malformed listing entries: full-body-a',
    'T-214 a null sort_order is refused as malformed');
  return next is((select string_agg(concat_ws('/', workout_id, focus, difficulty, sort_order, unlisted_at), ',' order by workout_id)
                  from public.free_workout_listings), v_before, 'T-214 nothing was written');
end $$;
