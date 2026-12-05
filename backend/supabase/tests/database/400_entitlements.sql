-- Covers: T-020, T-021, T-022 (docs/architecture/ACCESS_MATRIX.md, ADR-0005).

create or replace function tests.test_t020_grants_are_read_only_and_own() returns setof text language plpgsql as $$
begin
  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference)
  values (tests.user_a(), tests.entitlement_premium(), 'manual_admin', 'T-020');
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.user_entitlement_grants), 1::bigint, 'T-020 A sees own grant');
  return next throws_ok(
    format($q$insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference) values (%L, %L, 'manual_admin', 'self')$q$, tests.user_a(), tests.entitlement_premium()),
    '42501', null, 'T-020 A cannot grant');
  return next throws_ok('update public.user_entitlement_grants set revoked_at = null', '42501', null, 'T-020 A cannot update grants');
  return next throws_ok('delete from public.user_entitlement_grants', '42501', null, 'T-020 A cannot delete grants');
  perform tests.as_user(tests.user_b());
  return next is((select count(*) from public.user_entitlement_grants), 0::bigint, 'T-020 B sees no grant of A');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t021_release_entitlements_read_only() returns setof text language plpgsql as $$
begin
  perform tests.as_user(tests.user_a());
  return next lives_ok('select * from public.program_release_entitlements', 'T-021 mapping is readable');
  return next throws_ok(
    format($q$insert into public.program_release_entitlements (program_release_id, entitlement_id) values (%L, %L)$q$, tests.program_release(), tests.entitlement_premium()),
    '42501', null, 'T-021 mapping is not writable');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t022_entitlement_enforcement() returns setof text language plpgsql as $$
declare
  v_gated uuid;
  v_grant uuid;
  v_res jsonb;
begin
  v_gated := tests.make_program_release('gated-program', tests.workout_release_a());
  insert into public.program_release_entitlements (program_release_id, entitlement_id) values (v_gated, tests.entitlement_premium());
  update public.program_releases set status = 'published' where id = v_gated;

  perform tests.as_user(tests.user_a());
  return next throws_ok(
    format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-022 no grant means no access');
  perform tests.as_postgres();

  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference)
  values (tests.user_a(), tests.entitlement_premium(), 'manual_admin', 'T-022-a') returning id into v_grant;
  perform tests.as_user(tests.user_a());
  v_res := public.enroll_in_program(gen_random_uuid(), v_gated);
  return next is((v_res ->> 'created')::boolean, true, 'T-022 an effective grant allows enrollment');
  perform tests.as_postgres();

  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference, valid_from, valid_until)
  values (tests.user_b(), tests.entitlement_premium(), 'promotion', 'T-022-expired', now() - interval '2 days', now() - interval '1 day');
  perform tests.as_user(tests.user_b());
  return next throws_ok(
    format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-022 an expired grant does not count');
  perform tests.as_postgres();

  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference, revoked_at, revoke_reason)
  values (tests.user_b(), tests.entitlement_premium(), 'manual_admin', 'T-022-revoked', now(), 'test');
  perform tests.as_user(tests.user_b());
  return next throws_ok(
    format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-022 a revoked grant does not count');
  perform tests.as_postgres();
end $$;
