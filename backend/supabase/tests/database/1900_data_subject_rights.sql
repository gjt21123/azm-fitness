-- Covers: T-203 to T-213 (SB3a; RFC-0005 §I.2's T-190..T-200 renumbered +13, because SEC2 used T-190..T-202;
-- docs/architecture/ACCESS_MATRIX.md). PDPL data-subject rights: public.user_consent_changes, the in-force
-- consent semantics, change_consent, delete_training_history and export_my_data. Every user is created inside
-- its own test, so runtests()'s per-test rollback removes it. Uses tests.onboard_user()/start_session() (000),
-- tests.onboard_guest()/as_guest()/create_guest() (1100), tests.listed_free_workout() (1400), tests.fb_error()
-- (1500) and tests.ad_populate()/ad_counts()/ad_owned_tables() (1600).

-- The confirmation tokens fixed by contracts/backend/rpc-account.v1.md 1.1.0.
create or replace function tests.dr_withdraw_token() returns text language sql immutable as $$ select 'WITHDRAW_HEALTH_NOTICE' $$;
create or replace function tests.dr_reset_token() returns text language sql immutable as $$ select 'DELETE_TRAINING_HISTORY' $$;

-- As p_user: withdraw or renew the health notice; returns the RPC's answer.
create or replace function tests.dr_change(p_user uuid, p_change public.consent_change_kind,
  p_client uuid default gen_random_uuid())
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.change_consent(p_client, 'health_notice', p_change,
    case when p_change = 'withdrawn' then tests.dr_withdraw_token() end);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: the export for a new (or the given) request id.
create or replace function tests.dr_export(p_user uuid, p_request uuid default gen_random_uuid()) returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.export_my_data(p_request);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As postgres: ad_populate() plus a consent change pair (withdrawn, renewed: still in force) and one export
-- request, so p_user owns a row in each of the fourteen user-owned tables.
create or replace function tests.dr_populate(p_user uuid) returns void language plpgsql as $$
declare
  v_consent uuid;
begin
  perform tests.ad_populate(p_user);
  select uc.id into v_consent from public.user_consents uc
  join public.legal_document_versions v on v.id = uc.legal_document_version_id
  where uc.user_id = p_user and v.document_kind = 'health_notice' and v.is_current;
  insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change, changed_at) values
    (p_user, v_consent, gen_random_uuid(), 1, 'withdrawn', now() - interval '2 days'),
    (p_user, v_consent, gen_random_uuid(), 2, 'renewed', now() - interval '2 days' + interval '1 hour');
  insert into private.data_export_requests (user_id, client_request_id, requested_at)
  values (p_user, gen_random_uuid(), now() - interval '1 hour');
end $$;

-- As postgres: ad_counts() plus the two SB3a tables.
create or replace function tests.dr_counts(p_user uuid) returns jsonb language sql as $$
  select tests.ad_counts(p_user) || jsonb_build_object(
    'user_consent_changes', (select count(*) from public.user_consent_changes where user_id = p_user),
    'data_export_requests', (select count(*) from private.data_export_requests where user_id = p_user));
$$;

-- As postgres: every identifier p_user's export must carry (row ids and client ids of every exported row).
create or replace function tests.dr_ids(p_user uuid) returns setof uuid language sql as $$
  select p_user
  union select id from public.user_consents where user_id = p_user
  union select id from public.user_consent_changes where user_id = p_user
  union select client_change_id from public.user_consent_changes where user_id = p_user
  union select id from public.body_measurements where user_id = p_user
  union select client_measurement_id from public.body_measurements where user_id = p_user
  union select id from public.user_entitlement_grants where user_id = p_user
  union select id from public.program_enrollments where user_id = p_user
  union select client_enrollment_id from public.program_enrollments where user_id = p_user
  union select id from public.program_enrollment_adjustments where user_id = p_user
  union select client_adjustment_id from public.program_enrollment_adjustments where user_id = p_user
  union select id from public.workout_sessions where user_id = p_user
  union select client_session_id from public.workout_sessions where user_id = p_user
  union select x.id from public.session_exercises x join public.workout_sessions s on s.id = x.session_id where s.user_id = p_user
  union select l.id from public.set_logs l join public.workout_sessions s on s.id = l.session_id where s.user_id = p_user
  union select l.client_set_id from public.set_logs l join public.workout_sessions s on s.id = l.session_id where s.user_id = p_user
  union select client_request_id from private.data_export_requests where user_id = p_user;
$$;

-- T-203: user_consent_changes privileges --------------------------------------------------------------------
create or replace function tests.test_t203_consent_changes_privileges() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_consent uuid;
begin
  return next ok((select c.relrowsecurity from pg_class c where c.oid = 'public.user_consent_changes'::regclass),
    'T-203 RLS is enabled on user_consent_changes');
  return next ok(has_table_privilege('authenticated', 'public.user_consent_changes', 'SELECT'),
    'T-203 authenticated may select user_consent_changes');
  return next ok(not has_table_privilege('authenticated', 'public.user_consent_changes', 'INSERT')
                 and not has_any_column_privilege('authenticated', 'public.user_consent_changes', 'INSERT')
                 and not has_any_column_privilege('authenticated', 'public.user_consent_changes', 'UPDATE')
                 and not has_table_privilege('authenticated', 'public.user_consent_changes', 'DELETE'),
    'T-203 authenticated has no insert, update or delete on user_consent_changes');
  return next ok(not has_table_privilege('anon', 'public.user_consent_changes', 'SELECT')
                 and not has_table_privilege('anon', 'public.user_consent_changes', 'INSERT'),
    'T-203 anon has nothing on user_consent_changes');
  return next is((select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
                  cross join (values ('anon'), ('authenticated')) as r (role)
                  where n.nspname = 'private' and c.relname = 'data_export_requests'
                    and (has_table_privilege(r.role, c.oid, 'SELECT') or has_table_privilege(r.role, c.oid, 'INSERT')
                      or has_table_privilege(r.role, c.oid, 'DELETE'))), 0::bigint,
    'T-203 private.data_export_requests has no grant for a client role');

  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  perform tests.dr_change(v_x, 'withdrawn');
  perform tests.dr_change(v_y, 'withdrawn');
  select consent_id into v_consent from public.user_consent_changes where user_id = v_x;

  perform tests.as_user(v_x);
  return next is((select count(*) from public.user_consent_changes), 1::bigint, 'T-203 X reads exactly its own change row');
  return next is((select count(*) from public.user_consent_changes where user_id = v_y), 0::bigint, 'T-203 X cannot read Y''s change rows');
  return next throws_ok(format($q$insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change)
                                  values (%L, %L, gen_random_uuid(), 2, 'renewed')$q$, v_x, v_consent),
    '42501', null, 'T-203 X cannot insert a change row directly');
  return next throws_ok($q$update public.user_consent_changes set change = 'renewed'$q$, '42501', null, 'T-203 X cannot update a change row');
  return next throws_ok($q$delete from public.user_consent_changes$q$, '42501', null, 'T-203 X cannot delete a change row');
  perform tests.as_anon();
  return next throws_ok($q$select count(*) from public.user_consent_changes$q$, '42501', null, 'T-203 anon is denied');
  perform tests.as_postgres();
end $$;

-- T-204: export completeness, structural ----------------------------------------------------------------------
create or replace function tests.test_t204_export_covers_every_user_owned_table() returns setof text language plpgsql as $$
declare
  v_src text := (select p.prosrc from pg_proc p where p.oid = 'public.export_my_data(uuid, text[], uuid)'::regprocedure);
begin
  return next is((
    with recursive fks as (
      select c.conrelid, c.confrelid from pg_constraint c where c.contype = 'f'
    ), reach as (
      select f.conrelid from fks f where f.confrelid = 'auth.users'::regclass
      union
      select f.conrelid from fks f join reach r on f.confrelid = r.conrelid
    )
    select string_agg(distinct c.relname::text, ',' order by c.relname::text)
    from reach r join pg_class c on c.oid = r.conrelid join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private')) collate "C",
    tests.ad_owned_tables(),
    'T-204 the user-owned tables are the eighteen of T-184 (CW1a; BEP2 body_goals and private.progress_resets)');
  return next is((
    with recursive fks as (
      select c.conrelid, c.confrelid from pg_constraint c where c.contype = 'f'
    ), reach as (
      select f.conrelid from fks f where f.confrelid = 'auth.users'::regclass
      union
      select f.conrelid from fks f join reach r on f.confrelid = r.conrelid
    )
    select string_agg(distinct (n.nspname || '.' || c.relname)::text, ',')
    from reach r join pg_class c on c.oid = r.conrelid join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private')
      and v_src !~ ('\m' || n.nspname || '\.' || c.relname || '\M')), 'private.progress_resets',
    'T-204 export_my_data reads every user-owned table but private.progress_resets (a new one that it does not read fails here; BEP2: the reset cutoffs hold no user content and are not exported, RFC-0010 §F.2, like RFC-0005 §F.3''s rate-limit rows)');
  return next ok(v_src ~ '\mauth\.users\M' and v_src ~ '\mauth\.identities\M',
    'T-204 export_my_data reads the account from auth.users and the provider names from auth.identities');
  return next ok(v_src !~ 'source_reference' and v_src !~ 'encrypted_password' and v_src !~ 'raw_app_meta_data',
    'T-204 export_my_data never names source_reference, encrypted_password or raw_app_meta_data');
end $$;

-- T-205: export, cross-user negative --------------------------------------------------------------------------
create or replace function tests.test_t205_export_contains_only_the_caller() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_text text;
begin
  perform tests.onboard_user(v_x);
  perform tests.dr_populate(v_x);
  perform tests.onboard_user(v_y);
  perform tests.dr_populate(v_y);
  update auth.users set encrypted_password = '$2a$10$t205secretpasswordhashvalue', raw_app_meta_data = raw_app_meta_data || '{"t205_secret":"x"}'
  where id in (v_x, v_y);
  return next ok(tests.ad_all_present(tests.dr_counts(v_x)) and tests.ad_all_present(tests.dr_counts(v_y)),
    'T-205 X and Y each own a row in every user-owned table');

  v_text := tests.dr_export(v_x)::text;
  return next is((select count(*) from tests.dr_ids(v_x) i where position(i::text in v_text) = 0), 0::bigint,
    'T-205 X''s export carries every one of X''s ids');
  return next is((select count(*) from tests.dr_ids(v_y) i where position(i::text in v_text) > 0), 0::bigint,
    'T-205 X''s export carries none of Y''s ids');
  return next ok(position('sb2-test:' in v_text) = 0, 'T-205 no grant source_reference appears (X''s or Y''s)');
  return next ok(position('t205secret' in v_text) = 0 and position('t205_secret' in v_text) = 0,
    'T-205 no password hash or app metadata appears');
end $$;

-- T-206: export, positive ------------------------------------------------------------------------------------------
create or replace function tests.test_t206_export_shape() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
  v_e jsonb;
  v_s jsonb;
  v_sets bigint;
begin
  perform tests.onboard_user(v_x);
  perform tests.dr_populate(v_x);
  v_e := tests.dr_export(v_x);
  return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_e) k) collate "C",
    'account,body_goals,body_measurements,consents,custom_workouts,enrollments,entitlements,equipment,export_requests,format,format_version,generated_at,goals,locale,profile,user_id,workout_sessions',
    'T-206 the top-level keys are the data-export.v1 sections (1.3.0 added custom_workouts, 1.4.0 body_goals)');
  return next is(v_e ->> 'format', 'azm-data-export', 'T-206 format is azm-data-export');
  return next is((v_e -> 'format_version')::int, 1, 'T-206 format_version is 1');
  return next ok(v_e ->> 'generated_at' like '%+00:00', 'T-206 timestamps are UTC');
  return next is(v_e ->> 'user_id', v_x::text, 'T-206 user_id is the caller');
  return next is(v_e #>> '{account,id}', v_x::text, 'T-206 the account section is the caller''s');
  return next is(v_e #> '{account,providers}', '[]'::jsonb, 'T-206 a user with no identity row has no provider');
  return next is(v_e #>> '{profile,timezone}', 'Asia/Riyadh', 'T-206 the profile carries every column');
  return next is(jsonb_array_length(v_e -> 'consents'), 4, 'T-206 the four consents are listed');
  return next is((select jsonb_array_length(c -> 'changes') from jsonb_array_elements(v_e -> 'consents') c
                  where c ->> 'document_kind' = 'health_notice'), 2, 'T-206 the health notice lists its two changes');
  return next ok((select bool_and((c ->> 'in_force')::boolean) from jsonb_array_elements(v_e -> 'consents') c),
    'T-206 every consent is in force');
  return next is(v_e #>> '{goals,0,code}', (select g.code from public.goals g where g.id = '10000000-0000-4000-8000-000000000003'),
    'T-206 goals carry their code');
  return next ok(v_e #>> '{goals,0,name}' is not null and v_e #>> '{equipment,0,name}' is not null,
    'T-206 goals and equipment carry their name in the export locale');
  return next is((v_e #>> '{body_measurements,0,weight_kg}')::numeric, 80::numeric, 'T-206 body measurements are in kg');
  return next ok(not (v_e #> '{entitlements,0}' ? 'source_reference') and v_e #>> '{entitlements,0,entitlement_key}' is not null,
    'T-206 an entitlement grant carries its key and no source_reference');
  return next is(jsonb_array_length(v_e #> '{enrollments,0,adjustments}'), 1, 'T-206 the enrolment nests its adjustment');
  return next ok(v_e #>> '{enrollments,0,program_key}' is not null and v_e #>> '{enrollments,0,program_title}' is not null,
    'T-206 the enrolment names its programme');
  v_s := v_e #> '{workout_sessions,0}';
  return next ok(v_s ->> 'workout_title' is not null and v_s #>> '{exercises,0,exercise_name}' is not null
                 and v_s #> '{exercises,0}' ? 'prescription',
    'T-206 a session names its workout and exercises and keeps the prescription snapshot');
  return next is(v_s #>> '{feedback,feel}', 'just_right', 'T-206 the session nests its feedback');
  v_sets := (select count(*) from public.set_logs l join public.workout_sessions s on s.id = l.session_id where s.user_id = v_x);
  return next is((select count(*) from jsonb_array_elements(v_s -> 'exercises') x cross join jsonb_array_elements(x -> 'set_logs') l), v_sets,
    'T-206 every set log is nested under its exercise');
  return next ok((select bool_and(l ? 'duration_seconds' and l ? 'load_kg' and l ? 'distance_metres')
                  from jsonb_array_elements(v_s -> 'exercises') x cross join jsonb_array_elements(x -> 'set_logs') l),
    'T-206 set logs carry canonical units in their keys');
  return next ok(position('instruction_steps' in v_e::text) = 0 and position('coaching_cues' in v_e::text) = 0,
    'T-206 no exercise instructions or coaching cues (catalog content) appear');
  return next is(jsonb_array_length(v_e -> 'export_requests'), 2, 'T-206 the export lists the window''s requests, this one included');

  perform tests.onboard_guest(v_g);
  v_e := tests.dr_export(v_g);
  return next ok((v_e #>> '{account,is_anonymous}')::boolean and v_e #>> '{account,email}' is null,
    'T-206 a guest exports an anonymous account');
  return next is(v_e -> 'body_measurements', '[]'::jsonb, 'T-206 a guest has no body data');
  return next is(v_e -> 'workout_sessions', '[]'::jsonb, 'T-206 a guest without training exports empty sections');

  perform tests.as_anon();
  return next throws_ok('select public.export_my_data(gen_random_uuid())', '42501', null, 'T-206 anon cannot export');
  perform tests.as_postgres();
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'authenticated', true);
  return next is(tests.fb_error('select public.export_my_data(gen_random_uuid())') - 'detail',
    '{"sqlstate":"PT401","code":"AUTH_REQUIRED"}'::jsonb, 'T-206 no subject is AUTH_REQUIRED');
  perform tests.as_user(v_x);
  return next is(tests.fb_error('select public.export_my_data(null)'),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_client_request_id"}}'::jsonb,
    'T-206 a null request id is INVALID_ARGUMENT');
  perform tests.as_postgres();
end $$;

-- T-207: withdraw the health notice ---------------------------------------------------------------------------
create or replace function tests.test_t207_withdrawal_stops_and_destroys() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_free uuid := tests.listed_free_workout('t207-free');
  v_before jsonb;
  v_y_before jsonb;
  v_res jsonb;
  v_client uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.ad_populate(v_x);
  perform tests.onboard_user(v_y);
  perform tests.ad_populate(v_y);
  v_before := tests.dr_counts(v_x);
  v_y_before := tests.dr_counts(v_y);

  v_res := tests.dr_change(v_x, 'withdrawn', v_client);
  return next is(v_res - 'change_id' - 'consent_id' - 'changed_at',
    jsonb_build_object('client_change_id', v_client, 'document_kind', 'health_notice', 'change', 'withdrawn', 'created', true,
      'deleted', '{"enrollments": 1, "sessions": 1, "body_measurements": 1, "body_goals": 0}'::jsonb),
    'T-207 the withdrawal answers created with the destroyed counts');
  return next is((select count(*) from public.user_consent_changes c where c.user_id = v_x and c.change = 'withdrawn'
                  and c.client_change_id = v_client and c.sequence_number = 1), 1::bigint,
    'T-207 one withdrawn row with sequence 1 is appended');
  return next is((select string_agg(key || '=' || value, ',' order by key) from jsonb_each_text(tests.dr_counts(v_x))
                  where key in ('workout_sessions', 'session_exercises', 'set_logs', 'session_feedback',
                                'program_enrollments', 'program_enrollment_adjustments', 'body_measurements')),
    'body_measurements=0,program_enrollment_adjustments=0,program_enrollments=0,session_exercises=0,session_feedback=0,set_logs=0,workout_sessions=0',
    'T-207 every training and body record is destroyed');
  return next is((select jsonb_object_agg(key, value) from jsonb_each(tests.dr_counts(v_x))
                  where key in ('auth_users', 'profiles', 'user_consents', 'user_goals', 'user_equipment', 'user_entitlement_grants')),
                 (select jsonb_object_agg(key, value) from jsonb_each(v_before)
                  where key in ('auth_users', 'profiles', 'user_consents', 'user_goals', 'user_equipment', 'user_entitlement_grants')),
    'T-207 the account, profile, consents, goals, equipment and grants are kept');
  return next ok(not private.has_required_consents(v_x), 'T-207 the consents are no longer all in force');
  return next isnt((select onboarding_completed_at from public.profiles where user_id = v_x), null::timestamptz,
    'T-207 the profile stays completed');

  perform tests.as_user(v_x);
  return next is(tests.fb_error(format('select public.enroll_in_program(gen_random_uuid(), %L)', tests.program_release())),
    '{"sqlstate":"PT412","code":"ONBOARDING_INCOMPLETE","detail":{"missing":["consents"]}}'::jsonb,
    'T-207 enroll_in_program answers ONBOARDING_INCOMPLETE ["consents"]');
  return next is(tests.fb_error(format('select public.start_workout(gen_random_uuid(), gen_random_uuid(), %L, now())', tests.day_1())),
    '{"sqlstate":"PT412","code":"ONBOARDING_INCOMPLETE","detail":{"missing":["consents"]}}'::jsonb,
    'T-207 start_workout answers ONBOARDING_INCOMPLETE ["consents"]');
  return next is(tests.fb_error(format('select public.start_free_workout(gen_random_uuid(), %L, now())', v_free)),
    '{"sqlstate":"PT412","code":"ONBOARDING_INCOMPLETE","detail":{"missing":["consents"]}}'::jsonb,
    'T-207 start_free_workout answers ONBOARDING_INCOMPLETE ["consents"]');
  return next is((select row(sessions_completed, sessions_abandoned, sets_completed, total_reps)::text from public.metrics_totals),
    '(0,0,0,0)', 'T-207 the totals are empty');
  return next is((select count(*) from public.metrics_program_progress), 0::bigint, 'T-207 there is no programme progress');
  return next lives_ok($q$update public.profiles set display_name = 'Still here' where user_id = auth.uid()$q$,
    'T-207 profile edits keep working after a withdrawal');
  perform tests.as_postgres();
  return next is(tests.dr_counts(v_y), v_y_before, 'T-207 Y''s rows are untouched');
end $$;

-- T-208: change_consent negatives -----------------------------------------------------------------------------
create or replace function tests.test_t208_change_consent_negatives() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_z uuid := gen_random_uuid();
  v_kind public.legal_document_kind;
  v_client uuid := gen_random_uuid();
  v_first jsonb;
  v_err jsonb;
  i integer;
begin
  perform tests.onboard_user(v_x);
  perform tests.as_user(v_x);
  foreach v_kind in array array['terms', 'privacy', 'age_eligibility']::public.legal_document_kind[] loop
    return next is(tests.fb_error(format($q$select public.change_consent(gen_random_uuid(), %L, 'withdrawn', 'WITHDRAW_HEALTH_NOTICE')$q$, v_kind)),
      jsonb_build_object('sqlstate', 'PT422', 'code', 'CONSENT_STATE_INVALID', 'detail', jsonb_build_object('document_kind', v_kind, 'reason', 'not_withdrawable')),
      format('T-208 withdrawing %s is CONSENT_STATE_INVALID not_withdrawable', v_kind));
  end loop;
  return next is(tests.fb_error($q$select public.change_consent(gen_random_uuid(), 'health_notice', 'withdrawn', 'withdraw_health_notice')$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb, 'T-208 a wrong token is INVALID_ARGUMENT p_confirm');
  return next is(tests.fb_error($q$select public.change_consent(gen_random_uuid(), 'health_notice', 'withdrawn')$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb, 'T-208 a missing token is INVALID_ARGUMENT p_confirm');
  return next is(tests.fb_error($q$select public.change_consent(null, 'health_notice', 'withdrawn', 'WITHDRAW_HEALTH_NOTICE')$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_client_change_id"}}'::jsonb, 'T-208 a null client id is INVALID_ARGUMENT');
  return next is(tests.fb_error($q$select public.change_consent(gen_random_uuid(), null, 'withdrawn')$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_document_kind"}}'::jsonb, 'T-208 a null kind is INVALID_ARGUMENT');
  perform tests.as_postgres();
  return next is((select count(*) from public.user_consent_changes where user_id = v_x), 0::bigint, 'T-208 no refused call wrote a row');

  v_first := tests.dr_change(v_x, 'withdrawn', v_client);
  return next is(tests.dr_change(v_x, 'withdrawn', v_client), v_first || '{"created": false, "deleted": null}'::jsonb,
    'T-208 a replay answers the same change with created false');
  perform tests.as_user(v_x);
  return next is(tests.fb_error(format($q$select public.change_consent(%L, 'health_notice', 'renewed')$q$, v_client)),
    jsonb_build_object('sqlstate', 'PT409', 'code', 'IDEMPOTENCY_PAYLOAD_MISMATCH', 'detail', jsonb_build_object('existing_id', v_first ->> 'change_id')),
    'T-208 the same client id with another change is IDEMPOTENCY_PAYLOAD_MISMATCH');
  return next is(tests.fb_error($q$select public.change_consent(gen_random_uuid(), 'health_notice', 'withdrawn', 'WITHDRAW_HEALTH_NOTICE')$q$),
    '{"sqlstate":"PT422","code":"CONSENT_STATE_INVALID","detail":{"document_kind":"health_notice","reason":"not_in_force"}}'::jsonb,
    'T-208 withdrawing twice is CONSENT_STATE_INVALID not_in_force');
  perform tests.as_postgres();
  return next is((select count(*) from public.user_consent_changes where user_id = v_x), 1::bigint, 'T-208 the replay and the refusals wrote nothing');

  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'authenticated', true);
  return next is(tests.fb_error($q$select public.change_consent(gen_random_uuid(), 'health_notice', 'renewed')$q$) - 'detail',
    '{"sqlstate":"PT401","code":"AUTH_REQUIRED"}'::jsonb, 'T-208 no subject is AUTH_REQUIRED');
  perform tests.as_postgres();

  -- The rate limit: 20 change rows in the rolling 24 hours; the 21st is refused.
  perform tests.onboard_user(v_z);
  for i in 1..10 loop
    perform tests.dr_change(v_z, 'withdrawn');
    perform tests.dr_change(v_z, 'renewed');
  end loop;
  return next is((select count(*) from public.user_consent_changes where user_id = v_z), 20::bigint, 'T-208 twenty changes are accepted');
  return next is(tests.dr_change(v_z, 'renewed') ->> 'created', 'false', 'T-208 at the limit, a renewal of an in-force grant is still a no-op answer');
  perform tests.as_user(v_z);
  v_err := tests.fb_error($q$select public.change_consent(gen_random_uuid(), 'health_notice', 'withdrawn', 'WITHDRAW_HEALTH_NOTICE')$q$);
  perform tests.as_postgres();
  return next is(v_err - 'detail', '{"sqlstate":"PT429","code":"RATE_LIMITED"}'::jsonb, 'T-208 the 21st change is RATE_LIMITED');
  return next ok((v_err #>> '{detail,retry_after_seconds}')::int between 1 and 86400, 'T-208 RATE_LIMITED carries retry_after_seconds');
  return next ok(private.has_required_consents(v_z), 'T-208 the refused withdrawal left the consent in force');
end $$;

-- T-209: renewal ------------------------------------------------------------------------------------------------
create or replace function tests.test_t209_renewal() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_free uuid := tests.listed_free_workout('t209-free');
  v_old uuid;
  v_new_ar uuid;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  return next is(tests.dr_change(v_x, 'renewed') - 'client_change_id' - 'consent_id',
    '{"change_id": null, "document_kind": "health_notice", "change": "renewed", "changed_at": null, "created": false, "deleted": null}'::jsonb,
    'T-209 renewing an in-force grant answers created false');
  return next is((select count(*) from public.user_consent_changes where user_id = v_x), 0::bigint, 'T-209 and writes nothing');

  perform tests.dr_change(v_x, 'withdrawn');
  v_res := tests.dr_change(v_x, 'renewed');
  return next ok((v_res ->> 'created')::boolean and v_res ->> 'change_id' is not null, 'T-209 renewing a withdrawn grant answers created');
  return next is((select change::text || ':' || sequence_number from public.user_consent_changes
                  where user_id = v_x order by sequence_number desc limit 1), 'renewed:2', 'T-209 a renewed row with sequence 2 is appended');
  return next ok(private.has_required_consents(v_x), 'T-209 the consents are in force again');
  perform tests.as_user(v_x);
  return next ok((public.start_free_workout(gen_random_uuid(), v_free, now()) ->> 'created')::boolean, 'T-209 work starts again');
  perform tests.as_postgres();

  -- A new current version of the health notice supersedes the grant.
  select uc.id into v_old from public.user_consents uc join public.legal_document_versions v on v.id = uc.legal_document_version_id
  where uc.user_id = v_x and v.document_kind = 'health_notice';
  update public.legal_document_versions set is_current = false where document_kind = 'health_notice';
  insert into public.legal_document_versions (document_kind, locale, version_label, content_sha256, effective_from, is_current)
  values ('health_notice', 'ar', 't209-v2', repeat('a', 64), now(), true), ('health_notice', 'en', 't209-v2', repeat('b', 64), now(), true);
  select id into v_new_ar from public.legal_document_versions where document_kind = 'health_notice' and locale = 'ar' and is_current;
  return next ok(not private.consent_in_force(v_old), 'T-209 a superseded grant with no change row is not in force');
  return next ok(not private.has_required_consents(v_x), 'T-209 a superseded-only grant never counts');
  v_res := tests.dr_change(v_x, 'renewed');
  return next ok((v_res ->> 'created')::boolean and v_res ->> 'change_id' is null and v_res ->> 'consent_id' <> v_old::text,
    'T-209 renewing after a version change accepts the current version as a new grant');
  return next is((select legal_document_version_id from public.user_consents where id = (v_res ->> 'consent_id')::uuid), v_new_ar,
    'T-209 the new grant is the current version in the profile locale');
  return next ok(private.has_required_consents(v_x), 'T-209 the consents are in force with the new version');
end $$;

-- T-210: delete_training_history --------------------------------------------------------------------------------
create or replace function tests.test_t210_delete_training_history() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_active uuid := gen_random_uuid();
  v_before jsonb;
  v_y_before jsonb;
  v_res jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.dr_populate(v_x);
  perform tests.start_session(v_x, v_active, tests.day_2());
  perform tests.onboard_user(v_y);
  perform tests.dr_populate(v_y);
  v_before := tests.dr_counts(v_x);
  v_y_before := tests.dr_counts(v_y);

  perform tests.as_user(v_x);
  return next is(tests.fb_error(format('select public.delete_training_history(%L)', 'delete_training_history')),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb, 'T-210 a wrong token is INVALID_ARGUMENT p_confirm');
  return next is(tests.fb_error('select public.delete_training_history(null)'),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_confirm"}}'::jsonb, 'T-210 a null token is INVALID_ARGUMENT p_confirm');
  perform tests.as_postgres();
  return next is(tests.dr_counts(v_x), v_before, 'T-210 a refused call deletes nothing');

  perform tests.as_user(v_x);
  v_res := public.delete_training_history(tests.dr_reset_token());
  -- BEP2 (RFC-0010 §G.2): the destroyed counts gain body_goals (none here; 2500 covers a held goal).
  return next is(v_res, '{"deleted": {"enrollments": 1, "sessions": 2, "body_measurements": 1, "body_goals": 0}}'::jsonb,
    'T-210 the reset answers its counts (the active session included)');
  return next is(public.delete_training_history(tests.dr_reset_token()),
    '{"deleted": {"enrollments": 0, "sessions": 0, "body_measurements": 0, "body_goals": 0}}'::jsonb, 'T-210 a retry answers zero counts');
  return next is(tests.fb_error(format($q$select public.record_set_logs(%L, '[]'::jsonb)$q$, v_active)) - 'detail',
    '{"sqlstate":"PT404","code":"SESSION_NOT_FOUND"}'::jsonb, 'T-210 a replay against the destroyed active session is SESSION_NOT_FOUND');
  perform tests.as_postgres();
  return next is((select string_agg(key || '=' || value, ',' order by key) from jsonb_each_text(tests.dr_counts(v_x))
                  where key in ('workout_sessions', 'session_exercises', 'set_logs', 'session_feedback',
                                'program_enrollments', 'program_enrollment_adjustments', 'body_measurements')),
    'body_measurements=0,program_enrollment_adjustments=0,program_enrollments=0,session_exercises=0,session_feedback=0,set_logs=0,workout_sessions=0',
    'T-210 exactly the training and body records are destroyed');
  return next is((select jsonb_object_agg(key, value) from jsonb_each(tests.dr_counts(v_x))
                  where key in ('auth_users', 'profiles', 'user_consents', 'user_goals', 'user_equipment', 'user_entitlement_grants',
                                'user_consent_changes', 'data_export_requests')),
                 (select jsonb_object_agg(key, value) from jsonb_each(v_before)
                  where key in ('auth_users', 'profiles', 'user_consents', 'user_goals', 'user_equipment', 'user_entitlement_grants',
                                'user_consent_changes', 'data_export_requests')),
    'T-210 the account, profile, consents and their changes, goals, equipment, grants and export requests are kept');
  return next ok(private.has_required_consents(v_x), 'T-210 the consents stay in force');
  return next is(tests.dr_counts(v_y), v_y_before, 'T-210 Y''s rows are untouched');

  perform tests.as_anon();
  return next throws_ok(format('select public.delete_training_history(%L)', tests.dr_reset_token()), '42501', null, 'T-210 anon cannot call it');
  perform tests.as_postgres();
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'authenticated', true);
  return next is(tests.fb_error(format('select public.delete_training_history(%L)', tests.dr_reset_token())) - 'detail',
    '{"sqlstate":"PT401","code":"AUTH_REQUIRED"}'::jsonb, 'T-210 no subject is AUTH_REQUIRED');
  perform tests.as_postgres();
end $$;

-- T-211: export rate limit and purge ------------------------------------------------------------------------------
create or replace function tests.test_t211_export_rate_limit() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_first uuid := gen_random_uuid();
  v_err jsonb;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  return next ok(tests.dr_export(v_x, v_first) ->> 'format' = 'azm-data-export'
                 and tests.dr_export(v_x) ->> 'format' = 'azm-data-export'
                 and tests.dr_export(v_x) ->> 'format' = 'azm-data-export', 'T-211 three exports succeed');
  perform tests.as_user(v_x);
  v_err := tests.fb_error('select public.export_my_data(gen_random_uuid())');
  perform tests.as_postgres();
  return next is(v_err - 'detail', '{"sqlstate":"PT429","code":"RATE_LIMITED"}'::jsonb, 'T-211 the fourth is RATE_LIMITED');
  return next ok((v_err #>> '{detail,retry_after_seconds}')::int between 1 and 86400, 'T-211 RATE_LIMITED carries retry_after_seconds');
  return next is(tests.dr_export(v_x, v_first) ->> 'user_id', v_x::text, 'T-211 a replayed request id is answered without a slot');
  return next is((select count(*) from private.data_export_requests where user_id = v_x), 3::bigint, 'T-211 the replay wrote no row');
  return next is(tests.dr_export(v_y) ->> 'user_id', v_y::text, 'T-211 the limit is per user');

  -- Rows older than the window are purged by the call itself.
  update private.data_export_requests set requested_at = now() - interval '25 hours' where user_id = v_x;
  return next is(tests.dr_export(v_x) ->> 'user_id', v_x::text, 'T-211 after 24 hours the export is allowed again');
  return next is((select count(*) from private.data_export_requests where user_id = v_x), 1::bigint, 'T-211 the call purged the caller''s expired rows');

  -- And by the daily job's function, for everyone.
  update private.data_export_requests set requested_at = now() - interval '25 hours' where user_id = v_y;
  return next is(private.purge_export_requests(), 1, 'T-211 purge_export_requests deletes the expired rows');
  return next is((select count(*) from private.data_export_requests where user_id in (v_x, v_y)), 1::bigint, 'T-211 and keeps the recent ones');
  return next is((select command from cron.job where jobname = 'azm_purge_export_requests'), 'select private.purge_export_requests()',
    'T-211 the daily job azm_purge_export_requests calls the purge');
end $$;

-- T-212: cascades -------------------------------------------------------------------------------------------------
create or replace function tests.test_t212_cascades() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
  v_consent uuid;
begin
  perform tests.onboard_user(v_x);
  perform tests.dr_populate(v_x);
  return next ok((tests.dr_counts(v_x) ->> 'user_consent_changes')::int = 2 and (tests.dr_counts(v_x) ->> 'data_export_requests')::int = 1,
    'T-212 X holds change rows and an export request');
  select consent_id into v_consent from public.user_consent_changes where user_id = v_x limit 1;
  delete from public.user_consents where id = v_consent;
  return next is((tests.dr_counts(v_x) ->> 'user_consent_changes')::int, 0, 'T-212 deleting the consent row removes its changes');
  perform tests.dr_change(v_x, 'renewed');
  perform tests.dr_change(v_x, 'withdrawn');
  perform tests.as_user(v_x);
  perform public.delete_my_account('DELETE_MY_ACCOUNT');
  perform tests.as_postgres();
  return next ok(tests.ad_all_gone(tests.dr_counts(v_x)), 'T-212 deleting the account removes the changes and export requests');

  perform tests.create_guest(v_g, now() - interval '40 days');
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_g, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar';
  insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change)
  select v_g, uc.id, gen_random_uuid(), 1, 'withdrawn' from public.user_consents uc where uc.user_id = v_g limit 1;
  insert into private.data_export_requests (user_id, client_request_id) values (v_g, gen_random_uuid());
  perform private.delete_idle_guests(now(), interval '30 days', 10000);
  return next ok(tests.ad_all_gone(tests.dr_counts(v_g)), 'T-212 the idle-guest cleanup removes a guest''s changes and export requests');
  return next is((select count(*) from public.user_consent_changes c where not exists (select 1 from auth.users u where u.id = c.user_id)), 0::bigint,
    'T-212 no change row is orphaned');
end $$;

-- T-213: the three RPCs' hardening ------------------------------------------------------------------------------
create or replace function tests.test_t213_rpc_hardening() returns setof text language plpgsql as $$
declare
  v_sig text;
begin
  foreach v_sig in array array['public.change_consent(uuid, public.legal_document_kind, public.consent_change_kind, text)',
                               'public.delete_training_history(text)', 'public.export_my_data(uuid, text[], uuid)'] loop
    return next ok((select p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres' from pg_proc p where p.oid = v_sig::regprocedure),
      format('T-213 %s is security definer owned by postgres', v_sig));
    return next is((select array_to_string(p.proconfig, ',') from pg_proc p where p.oid = v_sig::regprocedure), 'search_path=""',
      format('T-213 %s pins an empty search_path', v_sig));
    return next ok(has_function_privilege('authenticated', v_sig, 'EXECUTE') and not has_function_privilege('anon', v_sig, 'EXECUTE')
                   and not exists (select 1 from pg_proc p cross join lateral aclexplode(p.proacl) a where p.oid = v_sig::regprocedure and a.grantee = 0),
      format('T-213 %s is executable by authenticated only', v_sig));
  end loop;
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.prosecdef),
    17::bigint, 'T-213 P-005: seventeen security definer RPCs in public (CW1a added two, BEP2 two, MED1 one)');
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  cross join (values ('anon'), ('authenticated')) as r (role)
                  where n.nspname = 'private' and p.proname in ('destroy_training_records', 'consent_in_force', 'purge_export_requests', 'data_rights_limits')
                    and has_function_privilege(r.role, p.oid, 'EXECUTE')), 0::bigint,
    'T-213 the new private helpers are not executable by a client role');
end $$;
