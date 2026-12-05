-- Covers: T-184 to T-189 (SB2; ADR-0010 / D-039; docs/architecture/ACCESS_MATRIX.md). In-app account deletion:
-- public.delete_my_account(p_confirm) deletes the caller's auth.users row and the cascades remove every
-- user-owned row. Every user is created inside its own test, so runtests()'s per-test rollback restores it.
-- Uses tests.onboard_user() (000), tests.onboard_guest()/guest_start_session() (1100), tests.fb_error() and
-- tests.fb_enrollment()/fb_adjust() (1500).

-- The confirmation token fixed by contracts/backend/rpc-account.v1.md.
create or replace function tests.ad_token() returns text language sql immutable as $$ select 'DELETE_MY_ACCOUNT' $$;

-- The eighteen user-owned tables, every one reached from auth.users through `on delete cascade` (T-184;
-- SB3a added user_consent_changes and private.data_export_requests, RFC-0005 §G; CW1a added custom_workouts and
-- custom_workout_items, RFC-0008 §G T-254; BEP2 added body_goals and private.progress_resets, RFC-0010 §I).
-- RFC-0010 §I counted 16 -> 17 with body_goals alone; private.progress_resets (§F.2) also cascades from auth.users.
create or replace function tests.ad_owned_tables() returns text language sql immutable as $$
  select 'body_goals,body_measurements,custom_workout_items,custom_workouts,data_export_requests,profiles,program_enrollment_adjustments,program_enrollments,'
      || 'progress_resets,session_exercises,session_feedback,set_logs,user_consent_changes,user_consents,user_entitlement_grants,'
      || 'user_equipment,user_goals,workout_sessions'
$$;

-- As postgres: p_user's rows per user-owned table, plus its auth.users row.
create or replace function tests.ad_counts(p_user uuid) returns jsonb language sql as $$
  select jsonb_build_object(
    'auth_users', (select count(*) from auth.users where id = p_user),
    'profiles', (select count(*) from public.profiles where user_id = p_user),
    'user_consents', (select count(*) from public.user_consents where user_id = p_user),
    'user_goals', (select count(*) from public.user_goals where user_id = p_user),
    'user_equipment', (select count(*) from public.user_equipment where user_id = p_user),
    'body_measurements', (select count(*) from public.body_measurements where user_id = p_user),
    'user_entitlement_grants', (select count(*) from public.user_entitlement_grants where user_id = p_user),
    'program_enrollments', (select count(*) from public.program_enrollments where user_id = p_user),
    'program_enrollment_adjustments', (select count(*) from public.program_enrollment_adjustments where user_id = p_user),
    'workout_sessions', (select count(*) from public.workout_sessions where user_id = p_user),
    'session_exercises', (select count(*) from public.session_exercises e
                          join public.workout_sessions s on s.id = e.session_id where s.user_id = p_user),
    'set_logs', (select count(*) from public.set_logs l
                 join public.workout_sessions s on s.id = l.session_id where s.user_id = p_user),
    'session_feedback', (select count(*) from public.session_feedback where user_id = p_user));
$$;

-- True when every count in p_counts is at least one (every table holds a row for the user).
create or replace function tests.ad_all_present(p_counts jsonb) returns boolean language sql immutable as $$
  select bool_and(value::bigint >= 1) from jsonb_each_text(p_counts);
$$;

-- True when every count in p_counts is zero.
create or replace function tests.ad_all_gone(p_counts jsonb) returns boolean language sql immutable as $$
  select bool_and(value::bigint = 0) from jsonb_each_text(p_counts);
$$;

-- As postgres: gives p_user (already onboarded) a row in every user-owned table: one equipment item, one
-- measurement, one grant, an enrolment with one adjustment, and a completed session with one set log and
-- its feedback.
create or replace function tests.ad_populate(p_user uuid) returns void language plpgsql as $$
declare
  v_cid uuid;
  v_enr uuid;
begin
  insert into public.user_equipment (user_id, equipment_id) select p_user, e.id from public.equipment e order by e.id limit 1;
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg)
  values (p_user, gen_random_uuid(), now() - interval '1 day', 80);
  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference)
  values (p_user, tests.entitlement_premium(), 'manual_admin', 'sb2-test:' || p_user::text);
  v_cid := tests.guest_start_session(p_user);
  perform tests.as_user(p_user);
  perform public.complete_workout(v_cid, now() - interval '5 minutes', 600);
  insert into public.session_feedback (session_id, feel)
  select s.id, 'just_right' from public.workout_sessions s where s.client_session_id = v_cid;
  perform tests.as_postgres();
  v_enr := tests.fb_enrollment(p_user);
  perform tests.fb_adjust(p_user, v_enr, 1);
end $$;

-- T-184: the cascade graph and the function's hardening -----------------------------------------------------
create or replace function tests.test_t184_account_deletion_cascade_graph() returns setof text language plpgsql as $$
begin
  return next is((
    with recursive fks as (
      select c.conrelid, c.confrelid, c.confdeltype from pg_constraint c where c.contype = 'f'
    ), reach as (
      select f.conrelid from fks f where f.confrelid = 'auth.users'::regclass
      union
      select f.conrelid from fks f join reach r on f.confrelid = r.conrelid
    )
    select string_agg(distinct c.relname::text, ',' order by c.relname::text)
    from reach r join pg_class c on c.oid = r.conrelid join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private')) collate "C",
    tests.ad_owned_tables(),
    'T-184 exactly the eighteen user-owned tables reach auth.users through a foreign key');
  -- CW1a (RFC-0008 §C.4, T-254): workout_sessions_custom_fk is `on delete set null` by design (deleting a definition
  -- keeps the history), and is allowed by name because workout_sessions also cascades from auth.users directly.
  -- BEP2 (RFC-0010 §C.4): the self edge workout_sessions_resumes_session_id_fkey is `on delete set null` too (a reset
  -- or destruction removes both rows together; only a whole-user delete meets it) and is named the same way.
  -- MED1 (RFC-0011 §F.4): the restart self edge program_enrollments_restarted_from_enrollment_id_fkey likewise.
  return next is((
    with recursive fks as (
      select c.conname, c.conrelid, c.confrelid, c.confdeltype from pg_constraint c where c.contype = 'f'
    ), reach as (
      select f.conname, f.conrelid, f.confdeltype from fks f where f.confrelid = 'auth.users'::regclass
      union
      select f.conname, f.conrelid, f.confdeltype from fks f join reach r on f.confrelid = r.conrelid
    )
    select count(*) from reach r join pg_class c on c.oid = r.conrelid join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private') and r.confdeltype <> 'c'
      and r.conname not in ('workout_sessions_custom_fk', 'workout_sessions_resumes_session_id_fkey',
                            'program_enrollments_restarted_from_enrollment_id_fkey')),
    0::bigint, 'T-184 every foreign key on the path from auth.users is on delete cascade, except the named workout_sessions_custom_fk, workout_sessions_resumes_session_id_fkey (BEP2) and program_enrollments_restarted_from_enrollment_id_fkey (MED1)');
  return next is((select c.confdeltype::text from pg_constraint c where c.conname = 'program_enrollments_restarted_from_enrollment_id_fkey'
                  and c.conrelid = 'public.program_enrollments'::regclass and c.confrelid = 'public.program_enrollments'::regclass), 'n',
    'T-184 the MED1 restart self edge is on delete set null');
  return next is((select c.confdeltype::text from pg_constraint c where c.conname = 'workout_sessions_resumes_session_id_fkey'
                  and c.conrelid = 'public.workout_sessions'::regclass and c.confrelid = 'public.workout_sessions'::regclass), 'n',
    'T-184 the BEP2 resume self edge is on delete set null');
  return next is((select c.confdeltype::text from pg_constraint c where c.conname = 'workout_sessions_custom_fk'
                  and c.conrelid = 'public.workout_sessions'::regclass), 'n',
    'T-184 workout_sessions_custom_fk is on delete set null (CW1a)');
  return next is((select c.confdeltype::text from pg_constraint c where c.contype = 'f'
                  and c.conrelid = 'public.workout_sessions'::regclass and c.confrelid = 'auth.users'::regclass), 'c',
    'T-184 workout_sessions itself still cascades from auth.users (CW1a)');
  return next ok((select p.prosecdef from pg_proc p where p.oid = 'public.delete_my_account(text)'::regprocedure),
    'T-184 delete_my_account is security definer');
  return next is((select array_to_string(p.proconfig, ',') from pg_proc p where p.oid = 'public.delete_my_account(text)'::regprocedure),
    'search_path=""', 'T-184 delete_my_account pins an empty search_path');
  return next ok(has_function_privilege('authenticated', 'public.delete_my_account(text)', 'EXECUTE'),
    'T-184 authenticated can execute delete_my_account');
  return next ok(not has_function_privilege('anon', 'public.delete_my_account(text)', 'EXECUTE'),
    'T-184 anon cannot execute delete_my_account');
  return next ok(not exists (select 1 from pg_proc p cross join lateral aclexplode(p.proacl) a
                             where p.oid = 'public.delete_my_account(text)'::regprocedure and a.grantee = 0),
    'T-184 PUBLIC cannot execute delete_my_account');
end $$;

-- T-185: a permanent user deletes their account; another user's rows are untouched --------------------------
create or replace function tests.test_t185_permanent_user_deletes_account() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_y_before jsonb;
  v_a_before jsonb;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.ad_populate(v_x);
  perform tests.onboard_user(v_y);
  perform tests.ad_populate(v_y);
  v_y_before := tests.ad_counts(v_y);
  v_a_before := tests.ad_counts(tests.user_a());
  return next ok(tests.ad_all_present(tests.ad_counts(v_x)), 'T-185 X holds a row in every user-owned table before');
  return next ok(tests.ad_all_present(v_y_before), 'T-185 Y holds a row in every user-owned table before');

  perform tests.as_user(v_x);
  v_res := public.delete_my_account(tests.ad_token());
  perform tests.as_postgres();
  return next is(v_res, '{"deleted": true}'::jsonb, 'T-185 the RPC answers {"deleted": true}');
  return next is(tests.ad_counts(v_x),
    '{"auth_users":0,"profiles":0,"user_consents":0,"user_goals":0,"user_equipment":0,"body_measurements":0,'
    '"user_entitlement_grants":0,"program_enrollments":0,"program_enrollment_adjustments":0,"workout_sessions":0,'
    '"session_exercises":0,"set_logs":0,"session_feedback":0}'::jsonb,
    'T-185 X''s auth.users row and every user-owned row (consents included) are gone');
  return next is(tests.ad_counts(v_y), v_y_before, 'T-185 Y''s rows are untouched');
  return next is(tests.ad_counts(tests.user_a()), v_a_before, 'T-185 the fixture user A is untouched');
end $$;

-- T-186: a guest deletes itself -----------------------------------------------------------------------------
create or replace function tests.test_t186_guest_deletes_account() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_h uuid := gen_random_uuid();
  v_h_before jsonb;
  v_res jsonb;
begin
  perform tests.onboard_guest(v_g);
  perform tests.ad_populate(v_g);
  perform tests.onboard_guest(v_h);
  perform tests.ad_populate(v_h);
  v_h_before := tests.ad_counts(v_h);
  return next ok(tests.ad_all_present(tests.ad_counts(v_g)), 'T-186 guest G holds a row in every user-owned table before');

  perform tests.as_guest(v_g);
  v_res := public.delete_my_account(tests.ad_token());
  perform tests.as_postgres();
  return next is(v_res ->> 'deleted', 'true', 'T-186 a guest can delete itself');
  return next ok(tests.ad_all_gone(tests.ad_counts(v_g)), 'T-186 G''s auth.users row and every user-owned row are gone');
  return next is(tests.ad_counts(v_h), v_h_before, 'T-186 another guest H is untouched');
end $$;

-- T-187: a wrong confirmation token is refused and deletes nothing -----------------------------------------
create or replace function tests.test_t187_wrong_token_refused() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_before jsonb;
  v_token text;
begin
  perform tests.onboard_user(v_x);
  perform tests.ad_populate(v_x);
  v_before := tests.ad_counts(v_x);
  foreach v_token in array array['delete_my_account', '', ' DELETE_MY_ACCOUNT', 'DELETE', 'احذف'] loop
    perform tests.as_user(v_x);
    return next is(tests.fb_error(format('select public.delete_my_account(%L)', v_token)),
      '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb,
      format('T-187 the token %L is refused with INVALID_ARGUMENT/p_confirm', v_token));
  end loop;
  perform tests.as_user(v_x);
  return next is(tests.fb_error('select public.delete_my_account(null)'),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb,
    'T-187 a null token is refused with INVALID_ARGUMENT/p_confirm');
  perform tests.as_postgres();
  return next is(tests.ad_counts(v_x), v_before, 'T-187 nothing was deleted');
end $$;

-- T-188: anon cannot call it; no session and a retry after success are AUTH_REQUIRED -------------------------
create or replace function tests.test_t188_caller_checks() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_users bigint;
begin
  perform tests.onboard_user(v_x);
  v_users := (select count(*) from auth.users);

  perform tests.as_anon();
  return next throws_ok(format('select public.delete_my_account(%L)', tests.ad_token()), '42501', null,
    'T-188 anon cannot execute delete_my_account');
  perform tests.as_postgres();

  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'authenticated', true);
  return next is(tests.fb_error(format('select public.delete_my_account(%L)', tests.ad_token()))
                 - 'detail', '{"sqlstate":"PT401","code":"AUTH_REQUIRED"}'::jsonb,
    'T-188 an authenticated role without a subject gets AUTH_REQUIRED');
  perform tests.as_postgres();
  return next is((select count(*) from auth.users), v_users, 'T-188 nothing was deleted without a subject');

  perform tests.as_user(v_x);
  perform public.delete_my_account(tests.ad_token());
  return next is(tests.fb_error(format('select public.delete_my_account(%L)', tests.ad_token())) - 'detail',
    '{"sqlstate":"PT401","code":"AUTH_REQUIRED"}'::jsonb,
    'T-188 a retry with the deleted user''s still-valid token gets AUTH_REQUIRED (the client treats it as done)');
  perform tests.as_postgres();
  return next is((select count(*) from auth.users), v_users - 1, 'T-188 exactly one auth.users row was deleted');
end $$;

-- T-189: storage holds no user-owned objects (ADR-0010 §3) --------------------------------------------------
create or replace function tests.test_t189_no_user_owned_storage() returns setof text language plpgsql as $$
begin
  return next is((select string_agg(id, ',' order by id) from storage.buckets) collate "C", 'exercise-media',
    'T-189 the only bucket is exercise-media (AZM content)');
  return next is((
    select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects' and cmd <> 'SELECT'),
    0::bigint, 'T-189 storage.objects has no insert/update/delete policy, so no user can own an object');
  return next is((select count(*) from storage.objects where owner is not null or owner_id is not null), 0::bigint,
    'T-189 no stored object carries an owner');
end $$;
