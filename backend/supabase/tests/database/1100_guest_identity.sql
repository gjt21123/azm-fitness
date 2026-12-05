-- Covers: T-140, T-141, T-142, T-143, T-144, T-145, T-146, T-147, T-148 (SA1b; docs/architecture/ACCESS_MATRIX.md,
-- ADR-0008 §6). Guests `G` and `H` are anonymous users: `auth.users.is_anonymous` is true and their JWT
-- claims carry `is_anonymous: true` while they run as `authenticated`, which is what GoTrue issues.
-- Every guest is created inside its own test, so runtests()'s per-test rollback removes it.

create or replace function tests.create_guest(p_id uuid, p_created_at timestamptz default now()) returns void language plpgsql as $$
begin
  insert into auth.users (id, instance_id, aud, role, is_anonymous, raw_app_meta_data, raw_user_meta_data,
                          created_at, updated_at, last_sign_in_at)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', true,
          '{}'::jsonb, '{}'::jsonb, p_created_at, p_created_at, p_created_at)
  on conflict (id) do nothing;
end $$;

create or replace function tests.as_guest(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'is_anonymous', true)::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('role', 'authenticated', true);
end $$;

-- A guest goes through the onboarding writes in the S07/S09 statement shapes (T-080), as the guest.
create or replace function tests.onboard_guest(p_id uuid) returns void language plpgsql as $$
begin
  perform tests.create_guest(p_id);
  perform tests.as_guest(p_id);
  insert into public.user_consents (user_id, legal_document_version_id)
  select p_id, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar'
  on conflict do nothing;
  insert into public.profiles (user_id, locale, timezone, unit_system, fitness_level, training_days_per_week,
                               preferred_session_duration_seconds)
  values (p_id, 'ar', 'Asia/Riyadh', 'metric', 'beginner', 3, 1200)
  on conflict (user_id) do update set fitness_level = excluded.fitness_level;
  insert into public.user_goals (user_id, goal_id) values (p_id, '10000000-0000-4000-8000-000000000003');
  update public.profiles set onboarding_completed_at = now() where user_id = p_id;
  perform tests.as_postgres();
end $$;

-- As the guest: enrol in the seeded free release, start day 1 30 minutes ago and log one set.
-- Returns the client session id; the session is left active.
create or replace function tests.guest_start_session(p_id uuid) returns uuid language plpgsql as $$
declare
  v_cid uuid := gen_random_uuid();
  v_enr uuid;
  v_se uuid;
begin
  perform tests.as_guest(p_id);
  v_enr := (public.enroll_in_program(gen_random_uuid(), tests.program_release()) ->> 'enrollment_id')::uuid;
  perform public.start_workout(v_cid, v_enr, tests.day_1(), now() - interval '30 minutes');
  select e.id into v_se from public.session_exercises e join public.workout_sessions s on s.id = e.session_id
  where s.client_session_id = v_cid and e.sort_order = 1;
  perform public.record_set_logs(v_cid, jsonb_build_array(jsonb_build_object('client_set_id', gen_random_uuid(),
    'session_exercise_id', v_se, 'set_number', 1, 'completion_state', 'completed', 'duration_seconds', 30,
    'performed_at', now() - interval '20 minutes')));
  perform tests.as_postgres();
  return v_cid;
end $$;

create or replace function tests.test_t140_guest_first_workout() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_cid uuid;
  v_res jsonb;
begin
  return next lives_ok(format('select tests.onboard_guest(%L)', v_g), 'T-140 G completes the T-080 onboarding writes as a guest');
  return next ok(private.has_required_consents(v_g), 'T-140 G holds the four current consents');
  return next isnt((select onboarding_completed_at from public.profiles where user_id = v_g), null::timestamptz,
    'T-140 G has a completed profile');

  perform tests.as_guest(v_g);
  return next cmp_ok((select count(*) from public.exercise_releases where status = 'published'), '>', 0::bigint,
    'T-140 G reads the published exercise catalog');
  return next cmp_ok((select count(*) from public.program_releases where status = 'published'), '>', 0::bigint,
    'T-140 G reads the published programmes');
  perform tests.as_postgres();

  v_cid := tests.guest_start_session(v_g);
  perform tests.as_guest(v_g);
  v_res := public.complete_workout(v_cid, now(), 600);
  return next is((v_res ->> 'already_completed')::boolean, false, 'T-140 G completes a workout through the RPCs');
  return next is((select status::text from public.workout_sessions where client_session_id = v_cid), 'completed',
    'T-140 the session is stored as completed');
  return next is((select sessions_completed from public.metrics_totals), 1::bigint, 'T-140 metrics_totals reads G''s own history');
  return next is((select count(*) from public.workout_sessions), 1::bigint, 'T-140 G reads exactly its own session');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t141_guest_isolation() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_h uuid := gen_random_uuid();
begin
  perform tests.onboard_guest(v_g);
  perform tests.onboard_guest(v_h);
  perform tests.guest_start_session(v_h);

  perform tests.as_guest(v_g);
  return next is((select count(*) from public.profiles where user_id <> v_g), 0::bigint, 'T-141 G sees no other profile (H, A or B)');
  return next is((select count(*) from public.user_consents where user_id <> v_g), 0::bigint, 'T-141 G sees no other consent');
  return next is((select count(*) from public.workout_sessions), 0::bigint, 'T-141 G sees none of H''s sessions');
  return next is((select count(*) from public.set_logs), 0::bigint, 'T-141 G sees none of H''s set logs');
  return next throws_ok(format('insert into public.profiles (user_id) values (%L)', v_h), '42501', null,
    'T-141 G cannot write a profile for H');

  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.profiles where user_id in (v_g, v_h)), 0::bigint, 'T-141 A cannot see a guest profile');
  return next is((select count(*) from public.program_enrollments where user_id = v_h), 0::bigint, 'T-141 A cannot see a guest enrolment');

  perform tests.as_anon();
  return next throws_ok('select count(*) from public.profiles', '42501', null, 'T-141 anon stays denied (D-015 narrowed, not opened)');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t142_guest_denied_body_measurements() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_m uuid := gen_random_uuid();
  v_count integer;
begin
  perform tests.create_guest(v_g);
  -- A row owned by G (as if written before this policy existed) still never reaches G.
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (v_g, v_m, now(), 70);

  perform tests.as_guest(v_g);
  return next is((select count(*) from public.body_measurements), 0::bigint, 'T-142 G selects no measurement, even its own');
  return next throws_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), 80)', v_g, gen_random_uuid()),
    '42501', null, 'T-142 G cannot insert a measurement although the permissive owner policy allows it');
  update public.body_measurements set weight_kg = 71 where client_measurement_id = v_m;
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-142 G updates no measurement');
  delete from public.body_measurements where client_measurement_id = v_m;
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-142 G deletes no measurement');
  perform tests.as_postgres();
  return next is((select weight_kg from public.body_measurements where client_measurement_id = v_m), 70.00::numeric(6, 2),
    'T-142 the row is untouched');

  -- An explicit `is_anonymous: false` claim and a token without the claim are both permanent users.
  perform set_config('request.jwt.claims',
    json_build_object('sub', tests.user_a(), 'role', 'authenticated', 'is_anonymous', false)::text, true);
  perform set_config('request.jwt.claim.sub', tests.user_a()::text, true);
  perform set_config('role', 'authenticated', true);
  return next lives_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), 80)', tests.user_a(), gen_random_uuid()),
    'T-142 a permanent user with is_anonymous=false writes a measurement');
  perform tests.as_postgres();

  return next is((
    select string_agg(p.policyname::text || ':' || p.permissive || ':' || p.cmd, ',' order by p.policyname::text)
    from pg_policies p where p.schemaname = 'public' and p.tablename = 'body_measurements' and p.permissive = 'RESTRICTIVE') collate "C",
    'body_measurements_permanent_users_only:RESTRICTIVE:ALL,body_measurements_require_health_notice_insert:RESTRICTIVE:INSERT,body_measurements_require_health_notice_update:RESTRICTIVE:UPDATE',
    'T-142 one restrictive policy keeps guests out of body_measurements for every command (SB3c adds the T-217 consent gate on insert and update)');
  return next ok((
    select bool_and(lower(p.qual) like '%select auth.jwt()%' and lower(p.with_check) like '%select auth.jwt()%')
    from pg_policies p where p.schemaname = 'public' and p.policyname = 'body_measurements_permanent_users_only'),
    'T-142 the predicate reads auth.jwt() once per statement (advisor lint 0003)');
  return next is((
    select count(*) from pg_policies p where p.schemaname = 'public' and p.permissive = 'RESTRICTIVE'
      and p.tablename not in ('body_measurements', 'body_goals')), 0::bigint,
    'T-142 no other table than body_measurements and the BEP2 body_goals (same body-data gate) carries a restrictive policy (ADR-0008 §2)');
end $$;

create or replace function tests.test_t143_guest_conversion_keeps_rows() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.onboard_guest(v_g);
  v_cid := tests.guest_start_session(v_g);
  perform tests.as_guest(v_g);
  perform public.complete_workout(v_cid, now(), 600);
  perform tests.as_postgres();

  -- Linking an identity flips the flag on the same row; GoTrue's next token drops the claim.
  update auth.users set is_anonymous = false, email = replace(v_g::text, '-', '') || '@example.test' where id = v_g;
  perform tests.as_user(v_g);
  return next is((select count(*) from public.profiles where user_id = v_g), 1::bigint, 'T-143 the profile is still readable under the same uid');
  return next is((select count(*) from public.user_consents where user_id = v_g), 4::bigint, 'T-143 the four consents carry over, none re-recorded');
  return next is((select count(*) from public.workout_sessions where client_session_id = v_cid and status = 'completed'), 1::bigint,
    'T-143 the completed session carries over with no copy');
  return next is((select sessions_completed from public.metrics_totals), 1::bigint, 'T-143 metrics read the same history');
  return next lives_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), 80)', v_g, gen_random_uuid()),
    'T-143 after conversion the same uid writes body_measurements');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t144_guest_cannot_grant_entitlements() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
begin
  perform tests.create_guest(v_g);
  perform tests.as_guest(v_g);
  return next is((select count(*) from public.user_entitlement_grants), 0::bigint, 'T-144 G reads no grant');
  return next throws_ok(
    format($q$insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference)
      values (%L, %L, 'manual_admin', 'T-144')$q$, v_g, tests.entitlement_premium()),
    '42501', null, 'T-144 G cannot insert an entitlement grant (T-020 for a guest)');
  return next throws_ok(
    format('update public.user_entitlement_grants set source_reference = %L where user_id = %L', 'T-144', v_g),
    '42501', null, 'T-144 G cannot update an entitlement grant');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t145_cleanup_deletes_idle_guest() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_cid uuid;
  v_session uuid;
  v_deleted integer;
begin
  perform tests.onboard_guest(v_g);
  v_cid := tests.guest_start_session(v_g);
  perform tests.as_guest(v_g);
  perform public.complete_workout(v_cid, now(), 600);
  perform tests.as_postgres();
  select s.id into v_session from public.workout_sessions s where s.client_session_id = v_cid;
  insert into auth.sessions (id, user_id, created_at, updated_at, refreshed_at)
  values (gen_random_uuid(), v_g, now(), now(), (now() at time zone 'UTC'));

  -- 31 days from now, every activity stamp is older than the window.
  v_deleted := private.delete_idle_guests(now() + interval '31 days');
  return next cmp_ok(v_deleted, '>=', 1, 'T-145 the run deletes at least the guest idle for 31 days');
  return next is((select count(*) from auth.users where id = v_g), 0::bigint, 'T-145 the auth user is gone');
  return next is((select count(*) from auth.sessions where user_id = v_g), 0::bigint, 'T-145 its auth sessions are gone');
  return next is((select count(*) from public.profiles where user_id = v_g), 0::bigint, 'T-145 profile removed (T-071 cascade)');
  return next is((select count(*) from public.user_consents where user_id = v_g), 0::bigint, 'T-145 consents removed');
  return next is((select count(*) from public.user_goals where user_id = v_g), 0::bigint, 'T-145 goals removed');
  return next is((select count(*) from public.program_enrollments where user_id = v_g), 0::bigint, 'T-145 enrolments removed');
  return next is((select count(*) from public.workout_sessions where user_id = v_g), 0::bigint, 'T-145 sessions removed');
  return next is((select count(*) from public.session_exercises where session_id = v_session), 0::bigint, 'T-145 session exercises removed');
  return next is((select count(*) from public.set_logs where session_id = v_session), 0::bigint, 'T-145 set logs removed');
  return next is(private.delete_idle_guests(now() + interval '31 days'), 0, 'T-145 a second run deletes nothing');
end $$;

-- The cleanup clock is moved 60 days ahead, so every fixture created now is 60 days idle unless
-- something keeps it active. Assertions name each user, so other rows in the project cannot move them.
-- SA1c (SA1b-D01): an `active` session exempts a guest only while `started_at + 24 h` is still
-- after the clock, so this test covers both the positive (under 24 h, stays) and negative
-- (over 24 h, cleaned up) cases, against the same clock `v_now` the cleanup call itself uses.
create or replace function tests.test_t146_cleanup_spares_active_and_permanent() returns setof text language plpgsql as $$
declare
  v_now timestamptz := now() + interval '60 days';
  v_permanent uuid := gen_random_uuid();
  v_refreshed uuid := gen_random_uuid();
  v_mid_workout_recent uuid := gen_random_uuid();
  v_mid_workout_stale uuid := gen_random_uuid();
  v_idle uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.create_user(v_permanent, replace(v_permanent::text, '-', '') || '@example.test');
  -- Created 60 days before the clock; its session's refreshed_at column alone moved one day before it.
  perform tests.create_guest(v_refreshed);
  insert into auth.sessions (id, user_id, created_at, updated_at, refreshed_at)
  values (gen_random_uuid(), v_refreshed, now(), now(), (v_now - interval '1 day') at time zone 'UTC');

  -- Idle for 60 days except for an active workout started 1 h before the clock: still inside the
  -- 24 h completion cap, so it still exempts the guest.
  perform tests.onboard_guest(v_mid_workout_recent);
  v_cid := tests.guest_start_session(v_mid_workout_recent);
  update public.workout_sessions set started_at = v_now - interval '1 hour' where client_session_id = v_cid;

  -- Idle for 60 days with an active workout started 35 days before the clock: well past the 24 h
  -- completion cap (and so, necessarily, past the 30-day idle window too, since the session's own
  -- `started_at` also feeds the general activity check), so the session can no longer be finished
  -- and no longer exempts the guest. Before SA1c this stayed forever regardless of staleness.
  perform tests.onboard_guest(v_mid_workout_stale);
  v_cid := tests.guest_start_session(v_mid_workout_stale);
  update public.workout_sessions set started_at = v_now - interval '35 days' where client_session_id = v_cid;

  perform tests.create_guest(v_idle);

  return next cmp_ok(private.delete_idle_guests(v_now), '>=', 2,
    'T-146 the run deletes the idle control guest and the stale (over 24 h) mid-workout guest');
  return next is((select count(*) from auth.users where id = v_idle), 0::bigint, 'T-146 the control guest idle for 60 days is gone');
  return next is((select count(*) from auth.users where id = v_permanent), 1::bigint, 'T-146 a permanent user is never deleted, however idle');
  return next is((select count(*) from auth.users where id = v_refreshed), 1::bigint,
    'T-146 a guest whose session was refreshed within 30 days stays');
  return next is((select count(*) from auth.users where id = v_mid_workout_recent), 1::bigint,
    'T-146 a guest with an active workout started under 24 h before the clock stays');
  return next is((select count(*) from public.workout_sessions where user_id = v_mid_workout_recent and status = 'active'), 1::bigint,
    'T-146 the under-24-h active workout is untouched');
  return next is((select count(*) from auth.users where id = v_mid_workout_stale), 0::bigint,
    'T-146 a guest whose active workout started over 24 h before the clock is cleaned up (SA1b-D01, SA1c)');
end $$;

-- Real clock: a guest whose account is 90 days old but who trained today, and a guest created today.
create or replace function tests.test_t148_cleanup_spares_recent_activity() returns setof text language plpgsql as $$
declare
  v_trained uuid := gen_random_uuid();
  v_fresh uuid := gen_random_uuid();
  v_idle uuid := gen_random_uuid();
  v_cid uuid;
begin
  perform tests.onboard_guest(v_trained);
  v_cid := tests.guest_start_session(v_trained);
  perform tests.as_guest(v_trained);
  perform public.complete_workout(v_cid, now(), 600);
  perform tests.as_postgres();
  -- No auth session row, and sign-in stamps 90 days old: only the workout keeps it active.
  update auth.users set created_at = now() - interval '90 days', last_sign_in_at = now() - interval '90 days' where id = v_trained;
  perform tests.create_guest(v_fresh);
  perform tests.create_guest(v_idle, now() - interval '31 days');

  return next cmp_ok(private.delete_idle_guests(), '>=', 1, 'T-148 the run deletes the guest idle for 31 days');
  return next is((select count(*) from auth.users where id = v_idle), 0::bigint, 'T-148 the 31-day idle guest is gone');
  return next is((select count(*) from auth.users where id = v_trained), 1::bigint, 'T-148 a guest who trained within 30 days stays');
  return next is((select count(*) from public.workout_sessions where user_id = v_trained), 1::bigint, 'T-148 and keeps its history');
  return next is((select count(*) from auth.users where id = v_fresh), 1::bigint, 'T-148 a guest created today stays');
end $$;

create or replace function tests.test_t147_cleanup_is_trusted_and_scheduled() returns setof text language plpgsql as $$
begin
  return next ok(not has_function_privilege('authenticated', 'private.delete_idle_guests(timestamptz, interval, integer)', 'EXECUTE'),
    'T-147 authenticated (guest or permanent) cannot execute the cleanup');
  return next ok(not has_function_privilege('anon', 'private.delete_idle_guests(timestamptz, interval, integer)', 'EXECUTE'),
    'T-147 anon cannot execute the cleanup');
  return next is((select p.prosecdef from pg_proc p where p.oid = 'private.delete_idle_guests(timestamptz, interval, integer)'::regprocedure),
    false, 'T-147 the cleanup is not security definer');
  return next throws_ok('select private.delete_idle_guests(now(), interval ''29 days'')', '22023', 'GUEST_CLEANUP_WINDOW_INVALID',
    'T-147 the window cannot be shortened below the disclosed 30 days');
  return next throws_ok('select private.delete_idle_guests(now(), interval ''30 days'', 0)', '22023', 'GUEST_CLEANUP_LIMIT_INVALID',
    'T-147 the batch limit must be positive');
  return next is((
    select count(*) from cron.job j
    where j.jobname = 'azm_delete_idle_guests' and j.schedule = '17 3 * * *'
      and j.command = 'select private.delete_idle_guests()' and j.username = 'postgres' and j.active), 1::bigint,
    'T-147 pg_cron runs the cleanup daily at 03:17 UTC as postgres');
end $$;
