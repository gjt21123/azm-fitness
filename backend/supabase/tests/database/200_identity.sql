-- Covers: T-001, T-002, T-003, T-004, T-005, T-006, T-007, T-008 (docs/architecture/ACCESS_MATRIX.md).
-- Row counts of writes are read with GET DIAGNOSTICS because data-modifying CTEs cannot sit inside expressions.

create or replace function tests.test_t001_profile_visibility() returns setof text language plpgsql as $$
begin
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.profiles), 1::bigint, 'T-001 A sees exactly one profile row');
  return next is((select count(*) from public.profiles where user_id = tests.user_b()), 0::bigint, 'T-001 A cannot see B');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.profiles', '42501', null, 'T-001 anon is denied on profiles');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t002_cannot_forge_profile_for_other_user() returns setof text language plpgsql as $$
declare
  v_c uuid := gen_random_uuid();
begin
  perform tests.create_user(v_c, 'c@example.test');
  perform tests.as_user(tests.user_a());
  return next throws_ok(
    format('insert into public.profiles (user_id) values (%L)', v_c), '42501', null,
    'T-002 A cannot insert a profile for another user');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t003_update_scope() returns setof text language plpgsql as $$
declare
  v_count integer;
begin
  perform tests.as_user(tests.user_a());
  update public.profiles set locale = 'en' where user_id = tests.user_a();
  get diagnostics v_count = row_count;
  return next is(v_count, 1, 'T-003 A updates own locale');
  update public.profiles set locale = 'en' where user_id = tests.user_b();
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-003 A cannot touch B');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t004_onboarding_gate() returns setof text language plpgsql as $$
declare
  v_d uuid := gen_random_uuid();
  v_stamp timestamptz;
begin
  perform tests.create_user(v_d, 'd@example.test');
  perform tests.as_user(v_d);
  return next throws_ok(
    format('insert into public.profiles (user_id, onboarding_completed_at) values (%L, now())', v_d),
    'PT412', 'CONSENTS_MISSING', 'T-004 completion without consents is rejected');
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_d, v.id from public.legal_document_versions v where v.is_current and v.locale = 'en';
  return next throws_ok(
    format('insert into public.profiles (user_id, onboarding_completed_at) values (%L, now())', v_d),
    'PT412', 'ONBOARDING_INCOMPLETE', 'T-004 completion without goal/level/days is rejected');
  insert into public.user_goals (user_id, goal_id) values (v_d, '10000000-0000-4000-8000-000000000001');
  insert into public.profiles (user_id, fitness_level, training_days_per_week, onboarding_completed_at)
  values (v_d, 'beginner', 3, '2000-01-01T00:00:00Z');
  select onboarding_completed_at into v_stamp from public.profiles where user_id = v_d;
  return next ok(v_stamp > now() - interval '1 minute', 'T-004 the server stamps onboarding_completed_at');
  return next throws_ok(
    format('update public.profiles set onboarding_completed_at = null where user_id = %L', v_d),
    'PT422', 'PROFILE_INVALID', 'T-004 completion cannot be cleared');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t005_consent_evidence() returns setof text language plpgsql as $$
declare
  v_e uuid := gen_random_uuid();
  v_current uuid;
  v_old uuid;
begin
  perform tests.create_user(v_e, 'e@example.test');
  select id into v_current from public.legal_document_versions where document_kind = 'terms' and locale = 'ar' and is_current;
  insert into public.legal_document_versions (document_kind, locale, version_label, content_sha256, effective_from, is_current)
  values ('terms', 'ar', 'superseded', repeat('0', 64), now() - interval '1 year', false)
  returning id into v_old;
  perform tests.as_user(v_e);
  return next lives_ok(
    format('insert into public.user_consents (user_id, legal_document_version_id) values (%L, %L)', v_e, v_current),
    'T-005 E accepts the current terms');
  return next throws_ok(
    format('insert into public.user_consents (user_id, legal_document_version_id) values (%L, %L)', v_e, v_current),
    '23505', null, 'T-005 a duplicate consent is a unique violation');
  return next throws_ok(
    format('insert into public.user_consents (user_id, legal_document_version_id) values (%L, %L)', v_e, v_old),
    'PT422', 'CONSENT_VERSION_NOT_CURRENT', 'T-005 a superseded version is rejected');
  return next throws_ok(
    format('update public.user_consents set accepted_at = now() where user_id = %L', v_e),
    '42501', null, 'T-005 consents cannot be updated');
  return next throws_ok(
    format('delete from public.user_consents where user_id = %L', v_e),
    '42501', null, 'T-005 consents cannot be deleted');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t006_goals_and_equipment_scope() returns setof text language plpgsql as $$
declare
  v_count integer;
begin
  perform tests.as_user(tests.user_a());
  return next lives_ok(
    format('insert into public.user_goals (user_id, goal_id) values (%L, %L)', tests.user_a(), '10000000-0000-4000-8000-000000000001'),
    'T-006 A adds a goal');
  return next lives_ok(
    format('insert into public.user_equipment (user_id, equipment_id) values (%L, %L)', tests.user_a(), '20000000-0000-4000-8000-000000000001'),
    'T-006 A adds equipment');
  return next throws_ok(
    format('insert into public.user_goals (user_id, goal_id) values (%L, %L)', tests.user_b(), '10000000-0000-4000-8000-000000000001'),
    '42501', null, 'T-006 A cannot add a goal for B');
  delete from public.user_equipment where user_id = tests.user_a();
  get diagnostics v_count = row_count;
  return next is(v_count, 1, 'T-006 A deletes own equipment');
  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.user_goals where user_id = tests.user_a()), 0::bigint, 'T-006 B cannot see A goals');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t007_body_measurements_scope() returns setof text language plpgsql as $$
declare
  v_client uuid := gen_random_uuid();
  v_count integer;
begin
  perform tests.as_user(tests.user_a());
  return next lives_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), 80)', tests.user_a(), v_client),
    'T-007 A inserts a measurement');
  update public.body_measurements set weight_kg = 79.5 where client_measurement_id = v_client;
  get diagnostics v_count = row_count;
  return next is(v_count, 1, 'T-007 A updates own measurement');
  return next throws_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), -1)', tests.user_a(), gen_random_uuid()),
    '23514', null, 'T-007 a negative weight fails the check');
  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.body_measurements), 0::bigint, 'T-007 B sees no measurement of A');
  perform tests.as_user(tests.user_a());
  delete from public.body_measurements where client_measurement_id = v_client;
  get diagnostics v_count = row_count;
  return next is(v_count, 1, 'T-007 A deletes own measurement');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t008_anon_denied_everywhere() returns setof text language plpgsql as $$
declare
  r record;
begin
  perform tests.as_anon();
  for r in select tablename from pg_tables where schemaname = 'public' order by tablename loop
    return next throws_ok(format('select 1 from public.%I limit 1', r.tablename), '42501', null, 'T-008 anon denied on ' || r.tablename);
  end loop;
  return next throws_ok('select public.enroll_in_program(gen_random_uuid(), gen_random_uuid())', '42501', null, 'T-008 anon cannot call enroll_in_program');
  return next throws_ok('select public.leave_program(gen_random_uuid())', '42501', null, 'T-008 anon cannot call leave_program');
  return next throws_ok('select public.start_workout(gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), now())', '42501', null, 'T-008 anon cannot call start_workout');
  return next throws_ok($q$select public.record_set_logs(gen_random_uuid(), '[]'::jsonb)$q$, '42501', null, 'T-008 anon cannot call record_set_logs');
  return next throws_ok('select public.complete_workout(gen_random_uuid(), now(), 0)', '42501', null, 'T-008 anon cannot call complete_workout');
  return next throws_ok('select public.abandon_workout(gen_random_uuid(), now())', '42501', null, 'T-008 anon cannot call abandon_workout');
  -- SEC2 (S19-F07): the three RPCs added after S06 (FW1, FB1, SB2).
  return next throws_ok('select public.start_free_workout(gen_random_uuid(), gen_random_uuid(), now())', '42501', null, 'T-008 anon cannot call start_free_workout');
  return next throws_ok('select public.adjust_program_difficulty(gen_random_uuid(), gen_random_uuid(), 1::smallint)', '42501', null, 'T-008 anon cannot call adjust_program_difficulty');
  return next throws_ok($q$select public.delete_my_account('DELETE_MY_ACCOUNT')$q$, '42501', null, 'T-008 anon cannot call delete_my_account');
  -- SB3a (RFC-0005): the three data-rights RPCs.
  return next throws_ok($q$select public.change_consent(gen_random_uuid(), 'health_notice', 'withdrawn', 'WITHDRAW_HEALTH_NOTICE')$q$, '42501', null, 'T-008 anon cannot call change_consent');
  return next throws_ok($q$select public.delete_training_history('DELETE_TRAINING_HISTORY')$q$, '42501', null, 'T-008 anon cannot call delete_training_history');
  return next throws_ok('select public.export_my_data(gen_random_uuid())', '42501', null, 'T-008 anon cannot call export_my_data');
  perform tests.as_postgres();
end $$;
