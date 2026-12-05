-- Covers: T-158 to T-160 (SE1b gated Premium releases, ADR-0009 §1/§3): the reviewed program import
-- writes a programme's entitlement requirement itself (not a fixture), a replay is `skipped`, its
-- preconditions refuse an invented or malformed entitlement, and the launch content on the development
-- project gates exactly the four Premium programmes while enrolled users keep their free release.
-- Uses the payload helpers of 900_program_runtime.sql and the fixtures of 000_setup.sql. Runs as
-- postgres unless a test switches role. This file loads before 900_program_runtime.sql (name order),
-- so a helper that calls one of its functions is plpgsql, whose body is resolved at call time.

create or replace function tests.gated_program_entry(p_slug text, p_workout text, p_entitlement text default 'premium')
returns jsonb language plpgsql as $$
begin
  return tests.program_entry(p_slug, p_workout) || jsonb_build_object('entitlement', p_entitlement);
end $$;

create or replace function tests.program_requirement(p_release uuid) returns text language sql stable as $$
  select e.key from public.program_release_entitlements pre
  join public.entitlement_definitions e on e.id = pre.entitlement_id
  where pre.program_release_id = p_release
$$;

-- T-158: the import gates release n+1 of a free programme, and replaying it is a no-op ---------------
create or replace function tests.test_t158_import_gates_release_and_replay_skips() returns setof text language plpgsql as $$
declare
  v_workout jsonb := tests.workout_entry('t158-workout');
  v_free_payload jsonb;
  v_gated_payload jsonb;
  v_free uuid;
  v_free_day uuid;
  v_gated uuid;
  v_enr jsonb;
  v_summary text;
  v_detail text;
  v_requirements bigint;
  s jsonb;
begin
  v_free_payload := tests.program_payload(jsonb_build_array(v_workout),
    jsonb_build_array(tests.program_entry('t158-premium', 't158-workout'), tests.program_entry('t158-free', 't158-workout')));
  -- The same payload with only the requirement added, as programs.mjs renders an `entitlement` field.
  v_gated_payload := jsonb_set(v_free_payload, '{programs,0,entitlement}', '"premium"'::jsonb);

  perform private.import_program_catalog(tests.program_manifest(), v_free_payload, false, false);
  v_free := tests.published_program('t158-premium');
  select d.id into v_free_day from public.program_days d where d.program_release_id = v_free;
  perform tests.as_user(tests.user_a());
  v_enr := public.enroll_in_program(gen_random_uuid(), v_free);
  perform tests.as_postgres();

  select count(*) into v_requirements from public.program_release_entitlements;
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_gated_payload, true, true) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=0 skipped=1; programs created=0 updated=1 skipped=1; blocked=0',
    'T-158 the dry run plans one gated release n+1 and leaves the workout and the free programme alone');
  select detail into v_detail from private.import_program_catalog(tests.program_manifest(), v_gated_payload, true, true) where scope = 'program' and item = 't158-premium';
  return next alike(v_detail, '%new release requires premium%', 'T-158 the dry run report names the requirement');
  return next is((select count(*) from public.program_release_entitlements), v_requirements, 'T-158 the dry run wrote no requirement');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb, false, false)$q$, v_gated_payload),
    'CONTENT_IMPORT_BLOCKED%t158-premium%', 'T-158 adding a requirement to a published programme is blocked without p_allow_new_release');

  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_gated_payload, false, true) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=0 skipped=1; programs created=0 updated=1 skipped=1; blocked=0',
    'T-158 with p_allow_new_release the import publishes the gated release');
  v_gated := tests.published_program('t158-premium');
  return next is((select release_number from public.program_releases where id = v_gated), 2, 'T-158 the gated release is release n+1');
  return next is(tests.program_requirement(v_gated), 'premium', 'T-158 the import itself wrote the premium requirement on the new release');
  return next results_eq(
    format($q$select coalesce(from_status::text, 'none') || '>' || to_status::text from private.release_events where release_id = %L order by id$q$, v_gated),
    array['none>draft', 'draft>published'], 'T-158 the requirement was written on the draft, then the release was published through the guard');
  return next is((select status::text from public.program_releases where id = v_free), 'retired', 'T-158 the free release is retired, not rewritten');
  return next is(tests.program_requirement(v_free), null, 'T-158 the retired release keeps no requirement');
  return next is(tests.program_requirement(tests.published_program('t158-free')), null, 'T-158 the programme left free stays free');
  return next is((select release_number from public.program_releases where id = tests.published_program('t158-free')), 1, 'T-158 the free programme keeps release 1');

  -- Replay: nothing changes, and there is never a second n+1.
  select detail into v_summary from private.import_program_catalog(tests.program_manifest(), v_gated_payload, false, true) where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'workouts created=0 updated=0 skipped=1; programs created=0 updated=0 skipped=2; blocked=0',
    'T-158 replaying the gated payload, even with p_allow_new_release, skips everything');
  return next is((select action from private.import_program_catalog(tests.program_manifest(), v_gated_payload, true, false) where scope = 'program' and item = 't158-premium'), 'skipped',
    'T-158 the gated programme reads as skipped: its fingerprint includes the stored requirement');
  return next is((select count(*) from public.program_releases r join public.programs p on p.id = r.program_id where p.slug = 't158-premium'), 2::bigint,
    'T-158 the replay wrote no third release');
  return next is((select count(*) from public.program_release_entitlements), v_requirements + 1, 'T-158 the replay wrote no second requirement');

  -- Access: the enrolled user is grandfathered, a new enrolment needs the grant.
  perform tests.as_user(tests.user_a());
  s := public.start_workout(gen_random_uuid(), (v_enr ->> 'enrollment_id')::uuid, v_free_day, now());
  return next is((s ->> 'created')::boolean, true, 'T-158 the user enrolled before gating still starts on the retired free release');
  perform tests.as_user(tests.user_b());
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), v_gated),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-158 a new enrolment in the release the import gated needs premium');
  perform tests.as_postgres();

  -- A new programme authored as gated is created with the requirement on release 1.
  perform private.import_program_catalog(tests.program_manifest(),
    tests.program_payload(jsonb_build_array(v_workout), jsonb_build_array(tests.gated_program_entry('t158-born-gated', 't158-workout'))), false, false);
  return next is(tests.program_requirement(tests.published_program('t158-born-gated')), 'premium', 'T-158 a programme created gated carries the requirement on release 1');
end $$;

-- T-159: the entitlement preconditions refuse a malformed, unknown or inactive key and write nothing ---
create or replace function tests.test_t159_import_entitlement_preconditions() returns setof text language plpgsql as $$
declare
  v_ok jsonb := tests.program_payload(jsonb_build_array(tests.workout_entry('t159-workout')), jsonb_build_array(tests.program_entry('t159-program', 't159-workout')));
  v_w bigint;
  v_p bigint;
  v_e bigint;
begin
  insert into public.entitlement_definitions (key, description, is_active) values ('t159_inactive', 'pgTAP inactive definition', false);
  select count(*) into v_w from public.workout_releases;
  select count(*) into v_p from public.program_releases;
  select count(*) into v_e from public.program_release_entitlements;
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,entitlement}', '"gold"'::jsonb)),
    'CONTENT_REFERENCE_MISSING: entitlement keys gold%', 'T-159 an invented entitlement key is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,entitlement}', '"t159_inactive"'::jsonb)),
    'CONTENT_REFERENCE_MISSING: entitlement keys t159_inactive%', 'T-159 an inactive entitlement definition is refused');
  return next throws_like(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb)$q$, jsonb_set(v_ok, '{programs,0,entitlement}', '1'::jsonb)),
    'CONTENT_IMPORT_INVALID: programs whose entitlement is not null or a key%', 'T-159 a non-string entitlement is refused');
  return next lives_ok(format($q$select private.import_program_catalog(tests.program_manifest(), %L::jsonb, true, false)$q$, jsonb_set(v_ok, '{programs,0,entitlement}', 'null'::jsonb)),
    'T-159 an explicit null entitlement means free and is accepted');
  return next is((select count(*) from public.workout_releases), v_w, 'T-159 no refused payload wrote a workout release');
  return next is((select count(*) from public.program_releases), v_p, 'T-159 no refused payload wrote a program release');
  return next is((select count(*) from public.program_release_entitlements), v_e, 'T-159 no refused payload wrote a requirement');
end $$;

-- T-160: the launch content gates exactly the four Premium programmes (ADR-0009 §3) -----------------
create or replace function tests.test_t160_launch_premium_mapping() returns setof text language plpgsql as $$
declare
  v_retired uuid;
  v_day uuid;
  v_enr uuid;
  s jsonb;
begin
  return next results_eq(
    $q$select p.slug from public.program_releases r join public.programs p on p.id = r.program_id
       join public.program_release_entitlements pre on pre.program_release_id = r.id
       join public.entitlement_definitions e on e.id = pre.entitlement_id
       where r.status = 'published' and e.key = 'premium' order by p.slug$q$,
    array['advanced-conditioning', 'dumbbell-strength', 'endurance-builder', 'fat-loss-circuits']::text[],
    'T-160 exactly the four Premium programmes publish a premium requirement');
  return next is((select count(*) from public.program_releases r join public.programs p on p.id = r.program_id
    where r.status = 'published' and p.slug in ('home-start', 'bodyweight-foundations')
      and not exists (select 1 from public.program_release_entitlements pre where pre.program_release_id = r.id)), 2::bigint,
    'T-160 home-start and bodyweight-foundations stay free');
  return next is((select count(*) from public.programs p
    where (select count(*) from public.program_releases r where r.program_id = p.id and r.status = 'published') <> 1), 0::bigint,
    'T-160 every launch programme has exactly one published release');
  -- CNT6: the v2 import re-released every programme (M8, RFC-0009 §D.4), carrying a gated release's requirement to its
  -- next release; only those content re-releases may add a second gated release or retire a gated one.
  return next is((select count(*) from public.programs p
    where (select count(*) from public.program_releases r join public.program_release_entitlements pre on pre.program_release_id = r.id
           where r.program_id = p.id and r.published_by not like 'program-import 2.%') > 1), 0::bigint,
    'T-160 no programme has two gated releases (never two n+1) apart from content re-releases');
  return next is((select count(*) from public.program_releases r
    where r.status = 'retired' and exists (select 1 from public.program_release_entitlements pre where pre.program_release_id = r.id)
      and not exists (select 1 from public.program_releases n join public.program_release_entitlements npre on npre.program_release_id = n.id
                      where n.program_id = r.program_id and n.release_number > r.release_number and n.status = 'published')), 0::bigint,
    'T-160 no gated release has been retired except by a content re-release that stays gated');

  -- Grandfathering on the real content: an enrolment made before gating pins the free release 1.
  select r.id into v_retired from public.program_releases r join public.programs p on p.id = r.program_id
  where p.slug = 'fat-loss-circuits' and r.status = 'retired' and r.release_number = 1
    and not exists (select 1 from public.program_release_entitlements pre where pre.program_release_id = r.id);
  if v_retired is null then
    -- A database seeded after 1.2.0 never held the free release; there is nothing to grandfather.
    return next skip('T-160 no retired free release of fat-loss-circuits exists on this database', 3);
    return;
  end if;
  select d.id into v_day from public.program_days d where d.program_release_id = v_retired order by d.week_number, d.day_number limit 1;
  insert into public.program_enrollments (user_id, client_enrollment_id, program_release_id, started_on)
  values (tests.user_a(), gen_random_uuid(), v_retired, current_date) returning id into v_enr;
  return next is(tests.program_requirement(v_retired), null, 'T-160 the retired release 1 of fat-loss-circuits carries no requirement');
  perform tests.as_user(tests.user_a());
  s := public.start_workout(gen_random_uuid(), v_enr, v_day, now());
  return next is((s ->> 'created')::boolean, true, 'T-160 a user enrolled in the retired free release of a real programme still starts, with no grant');
  perform tests.as_user(tests.user_b());
  return next throws_ok(format('select public.enroll_in_program(%L, %L)', gen_random_uuid(), tests.published_program('fat-loss-circuits')),
    'PT403', 'ENTITLEMENT_REQUIRED', 'T-160 a new enrolment in the published fat-loss-circuits needs premium');
  perform tests.as_postgres();
end $$;
