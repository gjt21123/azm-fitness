-- Covers: T-150 to T-157 (SE1; docs/architecture/ACCESS_MATRIX.md, ADR-0009 §1–§2 test plan).
-- The founders' grant, its auth.users triggers and reconciliation, the gated-release access rules it feeds
-- (enrol, start, grandfathering, expiry), the published-requirement guard and the client read path.
-- 000_setup.sql empties the window keys before the startup fixtures run, so every test below opens its
-- own window and runtests()'s per-test rollback closes it again. The open window used here is
-- [now() - 10 days, now() - 1 hour) and test accounts are created 2 hours ago, so the startup fixtures
-- (users A and B, created at now()) always stay outside it and never change a reconciliation count.

create or replace function tests.set_founders_window(p_start timestamptz, p_end timestamptz, p_months text default '3')
returns void language plpgsql as $$
begin
  insert into private.runtime_config (key, value) values
    ('founders_window_start', coalesce(p_start::text, '')),
    ('founders_window_end', coalesce(p_end::text, '')),
    ('founders_grant_months', p_months)
  on conflict (key) do update set value = excluded.value;
end $$;

-- A permanent account (email provider, is_anonymous false) with a chosen creation time. The insert fires
-- the founders' insert trigger exactly as a GoTrue sign-up does.
create or replace function tests.create_permanent_user(p_id uuid, p_created_at timestamptz default now() - interval '2 hours') returns void language plpgsql as $$
begin
  insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_app_meta_data, raw_user_meta_data,
                          created_at, updated_at, last_sign_in_at)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          replace(p_id::text, '-', '') || '@example.test', false,
          '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, p_created_at, p_created_at, p_created_at);
end $$;

create or replace function tests.open_founders_window(p_months text default '3') returns void language sql as $$
  select tests.set_founders_window(now() - interval '10 days', now() - interval '1 hour', p_months);
$$;

create or replace function tests.founders_grants(p_user uuid) returns bigint language sql as $$
  select count(*) from public.user_entitlement_grants g
  where g.user_id = p_user and g.source_type = 'promotion' and g.source_reference = 'founders-v1:' || p_user::text;
$$;

-- A published gated release of a new one-day program built on the seeded workout; returns (release, day).
create or replace function tests.published_gated_release(p_slug text, out o_release uuid, out o_day uuid) language plpgsql as $$
begin
  o_release := tests.make_program_release(p_slug, tests.workout_release_a());
  select d.id into o_day from public.program_days d where d.program_release_id = o_release;
  insert into public.program_release_entitlements (program_release_id, entitlement_id) values (o_release, tests.entitlement_premium());
  update public.program_releases set status = 'published' where id = o_release;
end $$;

-- T-150: one grant per permanent founder, whatever the number of replays ------------------------------
create or replace function tests.test_t150_founders_grant_once_under_replay() returns setof text language plpgsql as $$
declare
  v_f uuid := gen_random_uuid();
  v_late uuid := gen_random_uuid();
  v_grant public.user_entitlement_grants%rowtype;
begin
  perform tests.open_founders_window();
  perform tests.create_permanent_user(v_f);
  return next is(tests.founders_grants(v_f), 1::bigint, 'T-150 a permanent sign-up inside the window is granted by the insert trigger');
  select * into v_grant from public.user_entitlement_grants g where g.user_id = v_f;
  return next is(v_grant.entitlement_id, tests.entitlement_premium(), 'T-150 the grant is premium');
  return next is(v_grant.source_type::text, 'promotion', 'T-150 the source is promotion');
  return next is(v_grant.valid_until, v_grant.valid_from + interval '3 months', 'T-150 the grant lasts 3 calendar months');
  return next ok(v_grant.revoked_at is null and v_grant.valid_from <= now(), 'T-150 the grant is effective now');

  return next is(private.grant_founders_membership(v_f), false, 'T-150 replaying the grant inserts nothing');
  return next is(private.reconcile_founders_grants(), 0, 'T-150 the reconciliation finds nothing to do');
  return next is(tests.founders_grants(v_f), 1::bigint, 'T-150 still exactly one grant after the replays');

  -- Backfill: an account created before the keys were set (the trigger saw no window) is granted by the job.
  perform tests.set_founders_window(null, null);
  perform tests.create_permanent_user(v_late);
  return next is(tests.founders_grants(v_late), 0::bigint, 'T-150 no window configured: nobody is granted');
  perform tests.open_founders_window();
  return next is(private.reconcile_founders_grants(), 1, 'T-150 the reconciliation backfills the missed account');
  return next is(private.reconcile_founders_grants(), 0, 'T-150 a second reconciliation is a no-op');
  return next is(tests.founders_grants(v_late), 1::bigint, 'T-150 the backfilled account holds exactly one grant');
end $$;

-- T-151: guests are never granted; a guest that links an identity is ----------------------------------
create or replace function tests.test_t151_no_grant_for_guests() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
begin
  perform tests.open_founders_window();
  perform tests.create_guest(v_g, now() - interval '2 hours');
  return next is(tests.founders_grants(v_g), 0::bigint, 'T-151 a guest created inside the window gets no grant');
  return next is(private.grant_founders_membership(v_g), false, 'T-151 the grant function refuses a guest');
  return next is(private.reconcile_founders_grants(), 0, 'T-151 the reconciliation skips guests');
  return next is(tests.founders_grants(v_g), 0::bigint, 'T-151 still no grant for the guest');

  update auth.users set is_anonymous = false, email = replace(v_g::text, '-', '') || '@example.test' where id = v_g;
  return next is(tests.founders_grants(v_g), 1::bigint, 'T-151 linking an identity grants the membership at once (link trigger)');
end $$;

-- T-152: accounts created outside the window are never granted ----------------------------------------
create or replace function tests.test_t152_no_grant_outside_window() returns setof text language plpgsql as $$
declare
  v_before uuid := gen_random_uuid();
  v_after uuid := gen_random_uuid();
  v_edge uuid := gen_random_uuid();
begin
  -- Each case asserts the reconciliation under its own window, because a later window may contain an
  -- earlier case's account.
  perform tests.open_founders_window();
  perform tests.create_permanent_user(v_before, now() - interval '100 days');
  return next is(tests.founders_grants(v_before), 0::bigint, 'T-152 an account created before the window gets no grant');
  return next is(private.reconcile_founders_grants(), 0, 'T-152 the reconciliation does not grant it either');

  perform tests.set_founders_window(now() - interval '61 days', now() - interval '1 day');
  perform tests.create_permanent_user(v_after);
  return next is(tests.founders_grants(v_after), 0::bigint, 'T-152 an account created after the window gets no grant');
  return next is(private.reconcile_founders_grants(), 0, 'T-152 nor does the reconciliation after the window');

  -- The window is half-open: created exactly at founders_window_end is outside.
  perform tests.set_founders_window(now() - interval '2 days', now() - interval '1 hour');
  perform tests.create_permanent_user(v_edge, now() - interval '1 hour');
  return next is(tests.founders_grants(v_edge), 0::bigint, 'T-152 created exactly at the window end is outside');
  return next is(tests.founders_grants(v_after), 0::bigint, 'T-152 an earlier account is not granted by the insert of another');
end $$;

-- T-153: the trigger never blocks auth, and every new function stays trusted ---------------------------
create or replace function tests.test_t153_trigger_safety_and_privileges() returns setof text language plpgsql as $$
declare
  v_u uuid := gen_random_uuid();
begin
  perform tests.open_founders_window('not-a-number');
  return next lives_ok(format('select tests.create_permanent_user(%L)', v_u),
    'T-153 a malformed configuration never fails the sign-up');
  return next is(tests.founders_grants(v_u), 0::bigint, 'T-153 the failed grant is deferred, not half-written');
  return next throws_ok('select private.reconcile_founders_grants()', '22P02', null,
    'T-153 the scheduled job reports the malformed configuration');
  perform tests.open_founders_window();
  return next is(private.reconcile_founders_grants(), 1, 'T-153 once the value is fixed the reconciliation repairs the missed grant');
  perform tests.set_founders_window(now() + interval '1 day', now() - interval '1 day');
  return next throws_ok(format('select private.grant_founders_membership(%L)', v_u), '22023', 'FOUNDERS_WINDOW_INVALID',
    'T-153 an inverted window is refused');

  return next is((select count(*) from pg_trigger t
    where t.tgrelid = 'auth.users'::regclass and t.tgfoid = 'private.founders_membership_on_auth_user()'::regprocedure
      and t.tgname in ('azm_founders_membership_on_insert', 'azm_founders_membership_on_link') and t.tgenabled = 'O'), 2::bigint,
    'T-153 both auth.users triggers are installed and enabled');
  return next ok((select p.prosecdef from pg_proc p where p.oid = 'private.founders_membership_on_auth_user()'::regprocedure),
    'T-153 the trigger function is security definer, so it runs as its owner when GoTrue writes auth.users');
  return next is((select r.rolname::text from pg_proc p join pg_roles r on r.oid = p.proowner
    where p.oid = 'private.founders_membership_on_auth_user()'::regprocedure), 'postgres', 'T-153 the trigger function is owned by postgres');
  return next ok(not has_function_privilege('authenticated', 'private.grant_founders_membership(uuid, timestamptz)', 'EXECUTE')
    and not has_function_privilege('anon', 'private.grant_founders_membership(uuid, timestamptz)', 'EXECUTE'),
    'T-153 no client role can call the grant function');
  return next ok(not has_function_privilege('authenticated', 'private.reconcile_founders_grants(timestamptz, integer)', 'EXECUTE')
    and not has_function_privilege('anon', 'private.reconcile_founders_grants(timestamptz, integer)', 'EXECUTE'),
    'T-153 no client role can call the reconciliation');
  return next ok(not has_function_privilege('authenticated', 'private.founders_membership_on_auth_user()', 'EXECUTE')
    and not has_function_privilege('anon', 'private.founders_membership_on_auth_user()', 'EXECUTE'),
    'T-153 no client role can call the trigger function');
  return next is((
    select count(*) from cron.job j
    where j.jobname = 'azm_reconcile_founders_grants' and j.schedule = '*/15 * * * *'
      and j.command = 'select private.reconcile_founders_grants()' and j.username = 'postgres' and j.active), 1::bigint,
    'T-153 pg_cron reconciles every 15 minutes as postgres');
end $$;

-- T-154: the grant opens a gated release; an expired grant is refused on enrol and on start ------------
create or replace function tests.test_t154_founders_access_and_expiry() returns setof text language plpgsql as $$
declare
  v_gated record := tests.published_gated_release('t154-gated');
  v_f uuid := gen_random_uuid();
  v_e uuid := gen_random_uuid();
  v_enr jsonb;
  v_cid uuid := gen_random_uuid();
begin
  perform tests.open_founders_window();
  perform tests.create_permanent_user(v_f);
  perform tests.onboard_user(v_f);
  return next is(tests.founders_grants(v_f), 1::bigint, 'T-154 the founder holds the grant');
  perform tests.as_user(v_f);
  v_enr := public.enroll_in_program(gen_random_uuid(), v_gated.o_release);
  return next is((v_enr ->> 'created')::boolean, true, 'T-154 the founders grant makes the gated release enrollable');
  return next is((public.start_workout(v_cid, (v_enr ->> 'enrollment_id')::uuid, v_gated.o_day, now()) ->> 'created')::boolean, true,
    'T-154 and startable');
  perform tests.as_postgres();

  -- Three months later: the same grant has expired by itself (no revoke, no job).
  update public.user_entitlement_grants
  set valid_from = now() - interval '3 months' - interval '1 day', valid_until = now() - interval '1 day'
  where user_id = v_f;
  perform tests.as_user(v_f);
  return next throws_ok(format('select public.start_workout(%L, %L, %L, now())', gen_random_uuid(), v_enr ->> 'enrollment_id', v_gated.o_day),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-154 an expired founders grant is refused by start_workout');
  perform tests.as_postgres();

  -- A founder whose grant was issued more than three months ago cannot enrol.
  perform tests.set_founders_window(null, null);
  perform tests.create_permanent_user(v_e);
  perform tests.onboard_user(v_e);
  perform tests.open_founders_window();
  return next is(private.grant_founders_membership(v_e, now() - interval '4 months'), true, 'T-154 a grant issued four months ago');
  perform tests.as_user(v_e);
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated.o_release),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-154 an expired founders grant is refused on new enrolment');
  perform tests.as_postgres();
end $$;

-- T-155: grandfathering — gating publishes release n+1; the enrolled user keeps the retired free release --
create or replace function tests.test_t155_grandfathered_start_succeeds() returns setof text language plpgsql as $$
declare
  v_free uuid := tests.make_program_release('t155-premium', tests.workout_release_a());
  v_free_day uuid;
  v_gated uuid;
  v_enr jsonb;
  s jsonb;
begin
  select d.id into v_free_day from public.program_days d where d.program_release_id = v_free;
  update public.program_releases set status = 'published' where id = v_free;
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), v_free);
  perform tests.as_postgres();

  -- What the reviewed import does with p_allow_new_release: a new release n+1 carrying the requirement,
  -- the old one retired, the new one published.
  insert into public.program_releases (program_id, release_number, goal_id, difficulty, duration_weeks, sessions_per_week)
  select r.program_id, 2, r.goal_id, r.difficulty, r.duration_weeks, r.sessions_per_week from public.program_releases r where r.id = v_free
  returning id into v_gated;
  insert into public.program_translations (program_release_id, locale, title, description, source_kind, approved_by, approved_at) values
    (v_gated, 'ar', 't155 ar', 'وصف', 'authored', 'tests', now()),
    (v_gated, 'en', 't155 en', 'description', 'authored', 'tests', now());
  insert into public.program_days (program_release_id, week_number, day_number, workout_release_id) values (v_gated, 1, 1, tests.workout_release_a());
  insert into public.program_release_entitlements (program_release_id, entitlement_id) values (v_gated, tests.entitlement_premium());
  update public.program_releases set status = 'retired' where id = v_free;
  update public.program_releases set status = 'published' where id = v_gated;

  perform tests.as_user(tests.user_a());
  s := public.start_workout(gen_random_uuid(), (v_enr ->> 'enrollment_id')::uuid, v_free_day, now());
  return next is((s ->> 'created')::boolean, true, 'T-155 a user enrolled in the retired free release still starts workouts, with no grant');
  perform tests.as_user(tests.user_b());
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-155 a new enrolment gets the gated release');
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_free),
    'PT404', 'RELEASE_NOT_AVAILABLE', 'T-155 the retired free release takes no new enrolment');
  perform tests.as_postgres();
end $$;

-- T-156: a published (or retired) release's requirement cannot be added, changed or removed ------------
create or replace function tests.test_t156_published_requirement_immutable() returns setof text language plpgsql as $$
declare
  v_gated record := tests.published_gated_release('t156-gated');
  v_free uuid := tests.make_program_release('t156-free', tests.workout_release_a());
begin
  update public.program_releases set status = 'published' where id = v_free;
  return next throws_ok(format('insert into public.program_release_entitlements (program_release_id, entitlement_id) values (%L, %L)',
      v_free, tests.entitlement_premium()),
    'P0001', 'RELEASE_IMMUTABLE', 'T-156 gating a published free release in place is refused');
  return next throws_ok(format('delete from public.program_release_entitlements where program_release_id = %L', v_gated.o_release),
    'P0001', 'RELEASE_IMMUTABLE', 'T-156 un-gating a published release in place is refused');
  return next throws_ok(format('update public.program_release_entitlements set created_at = now() where program_release_id = %L', v_gated.o_release),
    'P0001', 'RELEASE_IMMUTABLE', 'T-156 a published requirement cannot be updated');
  update public.program_releases set status = 'retired' where id = v_free;
  return next throws_ok(format('insert into public.program_release_entitlements (program_release_id, entitlement_id) values (%L, %L)',
      v_free, tests.entitlement_premium()),
    'P0001', 'RELEASE_IMMUTABLE', 'T-156 a retired release cannot be gated either');
end $$;

-- T-157: the client read path for its own premium state (RLS positive and negative) --------------------
create or replace function tests.test_t157_own_premium_state_read_path() returns setof text language plpgsql as $$
declare
  v_f uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
begin
  perform tests.open_founders_window();
  perform tests.create_permanent_user(v_f);
  perform tests.create_guest(v_g);

  perform tests.as_user(v_f);
  return next is((
    select count(*) from public.user_entitlement_grants g
    join public.entitlement_definitions d on d.id = g.entitlement_id
    where d.key = 'premium' and g.revoked_at is null and g.valid_from <= now() and (g.valid_until is null or g.valid_until > now())),
    1::bigint, 'T-157 the founder reads one effective premium grant of their own');
  return next is((select source_reference from public.user_entitlement_grants), 'founders-v1:' || v_f::text,
    'T-157 the founder sees the founders source reference, which identifies the membership');
  return next ok((select valid_until from public.user_entitlement_grants) > now() + interval '89 days',
    'T-157 the founder reads the end date the status card shows');
  return next throws_ok(format('update public.user_entitlement_grants set valid_until = valid_until + interval %L', '1 year'),
    '42501', null, 'T-157 the founder cannot extend the grant');
  return next throws_ok('delete from public.user_entitlement_grants', '42501', null, 'T-157 the founder cannot delete the grant');

  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.user_entitlement_grants), 0::bigint, 'T-157 another user cannot read the founder''s grant');
  perform tests.as_guest(v_g);
  return next is((select count(*) from public.user_entitlement_grants), 0::bigint, 'T-157 a guest reads no grant, own or other');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.user_entitlement_grants', '42501', null, 'T-157 anon cannot read grants');
  perform tests.as_postgres();
end $$;
