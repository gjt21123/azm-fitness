-- Covers: T-215 to T-217 (SB3c; docs/architecture/ACCESS_MATRIX.md). The paged export (SB3a-F01, RFC-0005
-- §D.5 `p_sections`, contracts/backend/data-export.v1.md 1.1.0) and the in-force health-notice gate on
-- body_measurements writes (SB3a-F02, RFC-0005 Q-1). Every user is created inside its own test, so
-- runtests()'s per-test rollback removes it. Uses tests.onboard_user()/as_user() (000), tests.fb_error()
-- (1500) and tests.dr_change()/dr_export()/dr_populate()/dr_ids() (1900).

-- The eleven data-export sections in contract order (data-export 1.3.0 added custom_workouts, CW1a).
create or replace function tests.ep_sections() returns text[] language sql immutable as $$
  select array['account', 'profile', 'goals', 'equipment', 'consents', 'body_measurements', 'entitlements',
               'enrollments', 'workout_sessions', 'export_requests', 'custom_workouts', 'body_goals'];  -- BEP2: data-export 1.4.0
$$;

-- As p_user: one paged export call.
create or replace function tests.ep_call(p_user uuid, p_request uuid, p_sections text[], p_after uuid default null)
returns jsonb language plpgsql as $$
declare
  v_res jsonb;
begin
  perform tests.as_user(p_user);
  v_res := public.export_my_data(p_request, p_sections, p_after);
  perform tests.as_postgres();
  return v_res;
end $$;

-- As p_user: a whole paged export assembled as data-export 1.1.0 says (the first call with every section,
-- then workout_sessions pages until next_after_session_id is null, `page` dropped). Returns
-- {"document": …, "calls": n}.
create or replace function tests.ep_assemble(p_user uuid, p_request uuid) returns jsonb language plpgsql as $$
declare
  v_page jsonb;
  v_doc jsonb;
  v_sessions jsonb;
  v_calls integer := 1;
  v_next uuid;
begin
  v_page := tests.ep_call(p_user, p_request, tests.ep_sections());
  v_doc := v_page - 'page';
  v_sessions := v_page -> 'workout_sessions';
  v_next := (v_page #>> '{page,next_after_session_id}')::uuid;
  while v_next is not null and v_calls < 50 loop
    v_page := tests.ep_call(p_user, p_request, array['workout_sessions'], v_next);
    v_calls := v_calls + 1;
    v_sessions := v_sessions || (v_page -> 'workout_sessions');
    v_next := (v_page #>> '{page,next_after_session_id}')::uuid;
  end loop;
  return jsonb_build_object('document', jsonb_set(v_doc, '{workout_sessions}', v_sessions), 'calls', v_calls);
end $$;

-- As postgres: p_n more completed sessions for p_user, cloned from its first session without exercises.
-- Pairs share started_at, so pages also split on the id tie-break.
create or replace function tests.ep_clone_sessions(p_user uuid, p_n integer) returns void language sql as $$
  insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id,
    status, started_at, finished_at, finished_local_date, active_duration_seconds)
  select s.user_id, gen_random_uuid(), s.enrollment_id, s.program_day_id, s.workout_release_id, 'completed',
    s.started_at - make_interval(hours => 1 + g / 2), s.started_at - make_interval(hours => 1 + g / 2) + interval '10 minutes',
    ((s.started_at - make_interval(hours => 1 + g / 2)) at time zone 'Asia/Riyadh')::date, 600
  from (select * from public.workout_sessions where user_id = p_user order by started_at limit 1) s
  cross join generate_series(1, p_n) g;
$$;

-- T-215: the paged export, positive, and its completeness across sections -----------------------------------
create or replace function tests.test_t215_paged_export_assembles_the_whole_file() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_request uuid := gen_random_uuid();
  v_first jsonb;
  v_last jsonb;
  v_paged jsonb;
  v_one jsonb;
  v_text text;
  v_slots bigint;
begin
  perform tests.onboard_user(v_x);
  perform tests.dr_populate(v_x);
  perform tests.ep_clone_sessions(v_x, 204);
  perform tests.onboard_user(v_y);
  perform tests.dr_populate(v_y);
  return next is((select count(*) from public.workout_sessions where user_id = v_x), 205::bigint, 'T-215 X holds 205 sessions');
  v_slots := (select count(*) from private.data_export_requests where user_id = v_x);

  v_first := tests.ep_call(v_x, v_request, tests.ep_sections());
  return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_first) k) collate "C",
    'account,body_goals,body_measurements,consents,custom_workouts,enrollments,entitlements,equipment,export_requests,format,format_version,generated_at,goals,locale,page,profile,user_id,workout_sessions',
    'T-215 a call with every section carries the 1.0.0 keys plus page (and the 1.3.0 custom_workouts, CW1a; the 1.4.0 body_goals, BEP2)');
  return next is(v_first #> '{page,sections}', to_jsonb(tests.ep_sections()), 'T-215 page.sections lists the sections in contract order');
  return next is((v_first #>> '{page,session_page_size}')::int, 100, 'T-215 the session page size is 100');
  return next is(jsonb_array_length(v_first -> 'workout_sessions'), 100, 'T-215 the first page holds 100 sessions');
  return next is(v_first #>> '{page,next_after_session_id}', v_first #>> '{workout_sessions,99,id}',
    'T-215 next_after_session_id is the last session of the page');

  v_last := tests.ep_call(v_x, v_request, array['workout_sessions'],
    (tests.ep_call(v_x, v_request, array['workout_sessions'], (v_first #>> '{page,next_after_session_id}')::uuid)
       #>> '{page,next_after_session_id}')::uuid);
  return next is(jsonb_array_length(v_last -> 'workout_sessions'), 5, 'T-215 the third page holds the last 5 sessions');
  return next ok(v_last #> '{page,next_after_session_id}' = 'null'::jsonb, 'T-215 the last page has no next cursor');
  return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_last) k) collate "C",
    'format,format_version,generated_at,locale,page,user_id,workout_sessions', 'T-215 a sessions-only call carries only that section');

  v_paged := tests.ep_assemble(v_x, v_request);
  return next is((v_paged ->> 'calls')::int, 3, 'T-215 205 sessions take three calls');
  v_one := tests.dr_export(v_x, v_request);
  return next ok(not v_one ? 'page', 'T-215 the one-call export (no p_sections) has no page object');
  return next is((v_paged -> 'document') - 'generated_at', v_one - 'generated_at',
    'T-215 the assembled paged export equals the one-call export, section by section');
  return next is((select count(distinct s ->> 'id') from jsonb_array_elements(v_paged #> '{document,workout_sessions}') s), 205::bigint,
    'T-215 every session appears exactly once across the pages');
  return next is((select count(*) from private.data_export_requests where user_id = v_x), v_slots + 1,
    'T-215 the whole paged export, its replays and the one-call replay use one slot');

  v_text := (v_paged -> 'document')::text;
  return next is((select count(*) from tests.dr_ids(v_x) i where position(i::text in v_text) = 0), 0::bigint,
    'T-215 the assembled export carries every one of X''s ids');
  return next is((select count(*) from tests.dr_ids(v_y) i where position(i::text in v_text) > 0), 0::bigint,
    'T-215 the assembled export carries none of Y''s ids');

  v_first := tests.ep_call(v_x, v_request, array['profile', 'consents']);
  return next is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(v_first) k) collate "C",
    'consents,format,format_version,generated_at,locale,page,profile,user_id', 'T-215 a subset call returns only those sections');
  return next ok(v_first #> '{page,next_after_session_id}' = 'null'::jsonb and v_first #> '{page,sections}' = '["profile","consents"]'::jsonb,
    'T-215 a call without workout_sessions has no cursor');
end $$;

-- T-216: the paged export, negative -------------------------------------------------------------------------
create or replace function tests.test_t216_paged_export_refusals() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_y_session uuid;
  v_err jsonb;
  v_first uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_x);
  perform tests.dr_populate(v_x);
  perform tests.onboard_user(v_y);
  perform tests.dr_populate(v_y);
  select s.id into v_y_session from public.workout_sessions s where s.user_id = v_y limit 1;
  delete from private.data_export_requests where user_id = v_x;

  perform tests.as_user(v_x);
  return next is(tests.fb_error('select public.export_my_data(gen_random_uuid(), array[]::text[])'),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_sections"}}'::jsonb, 'T-216 an empty p_sections is INVALID_ARGUMENT');
  return next is(tests.fb_error($q$select public.export_my_data(gen_random_uuid(), array['sessions'])$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_sections"}}'::jsonb, 'T-216 an unknown section is INVALID_ARGUMENT');
  return next is(tests.fb_error($q$select public.export_my_data(gen_random_uuid(), array['profile', null])$q$),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_sections"}}'::jsonb, 'T-216 a null section is INVALID_ARGUMENT');
  return next is(tests.fb_error(format($q$select public.export_my_data(gen_random_uuid(), array['profile'], %L)$q$,
      (select id from public.workout_sessions where user_id = v_x limit 1))),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_after_session_id"}}'::jsonb,
    'T-216 a cursor without the workout_sessions section is INVALID_ARGUMENT');
  return next is(tests.fb_error(format('select public.export_my_data(gen_random_uuid(), null, %L)',
      (select id from public.workout_sessions where user_id = v_x limit 1))),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_after_session_id"}}'::jsonb,
    'T-216 a cursor on the one-call form is INVALID_ARGUMENT');
  v_err := tests.fb_error(format($q$select public.export_my_data(gen_random_uuid(), array['workout_sessions'], %L)$q$, v_y_session));
  return next is(v_err, '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"p_after_session_id"}}'::jsonb,
    'T-216 another user''s session as the cursor is INVALID_ARGUMENT, as a missing one');
  return next is(tests.fb_error(format($q$select public.export_my_data(gen_random_uuid(), array['workout_sessions'], %L)$q$, gen_random_uuid())),
    v_err, 'T-216 a missing session as the cursor answers the same');
  perform tests.as_postgres();
  return next is((select count(*) from private.data_export_requests where user_id = v_x), 0::bigint, 'T-216 no refused call took a slot');

  -- A page over the size limit is refused and takes no slot (the cap is lowered for this test only).
  create or replace function private.data_rights_limits() returns jsonb language sql immutable set search_path = '' as $f$
    select jsonb_build_object('window_seconds', 86400, 'exports_per_window', 3, 'consent_changes_per_window', 20,
      'export_limit_bytes', 2000, 'export_session_page_size', 100);
  $f$;
  perform tests.as_user(v_x);
  v_err := tests.fb_error(format('select public.export_my_data(%L, %L)', v_first, tests.ep_sections()));
  perform tests.as_postgres();
  return next ok(v_err ->> 'code' = 'PAYLOAD_TOO_LARGE' and v_err ->> 'sqlstate' = 'PT413'
                 and (v_err #>> '{detail,limit_bytes}')::int = 2000 and (v_err #>> '{detail,received_bytes}')::int > 2000,
    'T-216 a page above the size limit is PAYLOAD_TOO_LARGE with limit_bytes and received_bytes');
  return next is((select count(*) from private.data_export_requests where user_id = v_x), 0::bigint, 'T-216 the refused page took no slot');
  return next is(tests.ep_call(v_x, v_first, array['profile']) #>> '{profile,user_id}', v_x::text,
    'T-216 a small section of the same export still fits under the lowered limit');
  create or replace function private.data_rights_limits() returns jsonb language sql immutable set search_path = '' as $f$
    select jsonb_build_object('window_seconds', 86400, 'exports_per_window', 3, 'consent_changes_per_window', 20,
      'export_limit_bytes', 20971520, 'export_session_page_size', 100);
  $f$;

  -- The rate limit counts exports, not calls.
  perform tests.ep_call(v_x, gen_random_uuid(), array['account']);
  perform tests.ep_call(v_x, gen_random_uuid(), array['account']);
  perform tests.as_user(v_x);
  v_err := tests.fb_error($q$select public.export_my_data(gen_random_uuid(), array['account'])$q$);
  perform tests.as_postgres();
  return next is(v_err - 'detail', '{"sqlstate":"PT429","code":"RATE_LIMITED"}'::jsonb, 'T-216 a fourth new paged export is RATE_LIMITED');
  return next is(tests.ep_call(v_x, v_first, array['workout_sessions']) ->> 'user_id', v_x::text,
    'T-216 further calls of an export already in the window are still answered');
  return next is((select count(*) from private.data_export_requests where user_id = v_x), 3::bigint, 'T-216 three exports, three slots');
end $$;

-- T-217: body_measurements writes need an in-force health notice --------------------------------------------
create or replace function tests.test_t217_body_measurements_consent_gate() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_z uuid := gen_random_uuid();
  v_m uuid := gen_random_uuid();
  v_insert text := 'insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (%L, %L, now(), 80)';
begin
  perform tests.onboard_user(v_x);
  perform tests.as_user(v_x);
  return next lives_ok(format(v_insert, v_x, v_m), 'T-217 with the health notice in force X inserts a measurement');
  return next lives_ok(format('update public.body_measurements set weight_kg = 79 where client_measurement_id = %L', v_m),
    'T-217 and updates it');
  perform tests.as_postgres();

  perform tests.dr_change(v_x, 'withdrawn');
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (v_x, v_m, now(), 80);
  perform tests.as_user(v_x);
  return next throws_ok(format(v_insert, v_x, gen_random_uuid()), '42501', null,
    'T-217 after a withdrawal X cannot insert a measurement');
  return next throws_ok(format('update public.body_measurements set weight_kg = 78 where client_measurement_id = %L', v_m), '42501', null,
    'T-217 after a withdrawal X cannot update one');
  return next is((select count(*) from public.body_measurements), 1::bigint, 'T-217 after a withdrawal X still reads its own row');
  return next lives_ok(format('delete from public.body_measurements where client_measurement_id = %L', v_m),
    'T-217 after a withdrawal X may still delete its own row');
  perform tests.as_postgres();
  return next is((select count(*) from public.body_measurements where user_id = v_x), 0::bigint, 'T-217 the delete took effect');

  perform tests.dr_change(v_x, 'renewed');
  perform tests.as_user(v_x);
  return next lives_ok(format(v_insert, v_x, gen_random_uuid()), 'T-217 after a renewal X inserts again');
  perform tests.as_postgres();

  -- A user without any health-notice grant (consents otherwise complete) is refused too.
  perform tests.onboard_user(v_z);
  delete from public.user_consents uc using public.legal_document_versions v
  where v.id = uc.legal_document_version_id and uc.user_id = v_z and v.document_kind = 'health_notice';
  perform tests.as_user(v_z);
  return next throws_ok(format(v_insert, v_z, gen_random_uuid()), '42501', null,
    'T-217 a user who never accepted the health notice cannot insert a measurement');
  perform tests.as_postgres();

  return next is((
    select string_agg(p.policyname::text || ':' || p.permissive || ':' || p.cmd || ':' || array_to_string(p.roles, '|'), ',' order by p.policyname::text)
    from pg_policies p where p.schemaname = 'public' and p.tablename = 'body_measurements'
      and p.policyname like 'body_measurements_require_health_notice%') collate "C",
    'body_measurements_require_health_notice_insert:RESTRICTIVE:INSERT:authenticated,body_measurements_require_health_notice_update:RESTRICTIVE:UPDATE:authenticated',
    'T-217 two restrictive policies gate insert and update for authenticated');
  return next ok((
    select bool_and(lower(p.with_check) like '%select auth.uid()%' and lower(p.with_check) like '%health_notice%')
    from pg_policies p where p.schemaname = 'public' and p.policyname like 'body_measurements_require_health_notice%'),
    'T-217 the gate reads auth.uid() once per statement (advisor lint 0003) and names health_notice');
end $$;
