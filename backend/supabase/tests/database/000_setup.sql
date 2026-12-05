-- pgTAP harness for the development project (ADR-0006): schema `tests`, identity helpers and fixtures.
-- Applied by tests/run.mjs or the Supabase MCP `execute_sql` tool; never part of a migration.
-- Every test runs inside runtests()'s per-test savepoint, and the runner wraps the whole run in a
-- transaction that is rolled back, so nothing here persists on the development project.

create extension if not exists pgtap with schema extensions;

drop schema if exists tests cascade;
create schema tests;
-- A test that has switched to `authenticated` or `anon` must still be able to call these helpers.
grant usage on schema tests to anon, authenticated;

-- CNT3b (RFC-0009 M7): an exercise's media key is the ex-NNNN suffix of its stable id, so synthetic exercises take
-- ids from a reserved suffix range (9000-9999, above every authoring row's id block) instead of gen_random_uuid().
create sequence tests.fixture_exercise_suffix minvalue 9000 maxvalue 9999 start 9000;
create or replace function tests.fixture_exercise_id() returns uuid language sql volatile as $$
  select ('60000000-0000-4000-8000-00000000' || lpad(nextval('tests.fixture_exercise_suffix')::text, 4, '0'))::uuid
$$;

-- SE1: close the founders' window for the run (the outer transaction rolls this back), so the startup
-- fixtures never receive a founders grant on a project whose window is open. 1200_founders_membership.sql
-- opens its own window inside each test.
update private.runtime_config set value = '' where key in ('founders_window_start', 'founders_window_end');

-- BEP1-D01 (accepted by the coordinator, folded in by CW1a): close D-044's free-access window for the run (the
-- outer transaction rolls this back), so the entitlement tests do not depend on the environment's value.
delete from private.runtime_config where key = 'free_access_until';

-- CNT6 (RFC-0009 §D.4): the v2 import re-released the 1.x content on development (M8), so the S06 ids below now name
-- retired release 1 rows there, while a database reset from Git publishes them under the same ids. Each fixture id
-- therefore resolves to the published release of the same stable entity (and the day or item at the same position
-- in it): the original id on a fresh database, release n on an upgraded one. Security definer, because a test that
-- has switched to `authenticated` cannot read a retired release.
create or replace function tests.current_program_release(p_original uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select r.id from public.program_releases r
  where r.program_id = (select o.program_id from public.program_releases o where o.id = p_original) and r.status = 'published'
$$;
create or replace function tests.current_workout_release(p_original uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select r.id from public.workout_releases r
  where r.workout_id = (select o.workout_id from public.workout_releases o where o.id = p_original) and r.status = 'published'
$$;
create or replace function tests.current_exercise_release(p_original uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select r.id from public.exercise_releases r
  where r.exercise_id = (select o.exercise_id from public.exercise_releases o where o.id = p_original) and r.status = 'published'
$$;
create or replace function tests.current_day(p_original uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select d.id from public.program_days o join public.program_days d
    on d.program_release_id = tests.current_program_release(o.program_release_id)
   and d.week_number = o.week_number and d.day_number = o.day_number
  where o.id = p_original
$$;
create or replace function tests.current_item(p_original uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select i.id
  from public.workout_items oi
  join public.workout_blocks ob on ob.id = oi.workout_block_id
  join public.workout_blocks b on b.workout_release_id = tests.current_workout_release(ob.workout_release_id) and b.sort_order = ob.sort_order
  join public.workout_items i on i.workout_block_id = b.id and i.sort_order = oi.sort_order
  where oi.id = p_original
$$;

-- Fixed synthetic identities ---------------------------------------------------------------
create or replace function tests.user_a() returns uuid language sql immutable as $$ select 'a0000000-0000-4000-8000-00000000000a'::uuid $$;
create or replace function tests.user_b() returns uuid language sql immutable as $$ select 'b0000000-0000-4000-8000-00000000000b'::uuid $$;
create or replace function tests.program_release() returns uuid language sql stable as $$ select tests.current_program_release('81000000-0000-4000-8000-000000000001'::uuid) $$;
create or replace function tests.day_1() returns uuid language sql stable as $$ select tests.current_day('82000000-0000-4000-8000-000000000001'::uuid) $$;
create or replace function tests.day_2() returns uuid language sql stable as $$ select tests.current_day('82000000-0000-4000-8000-000000000002'::uuid) $$;
create or replace function tests.item_squat() returns uuid language sql stable as $$ select tests.current_item('73000000-0000-4000-8000-000000000002'::uuid) $$;
create or replace function tests.exercise_squat() returns uuid language sql immutable as $$ select '60000000-0000-4000-8000-000000000001'::uuid $$;
create or replace function tests.exercise_glute_bridge() returns uuid language sql immutable as $$ select '60000000-0000-4000-8000-000000000003'::uuid $$;
create or replace function tests.exercise_plank() returns uuid language sql immutable as $$ select '60000000-0000-4000-8000-000000000004'::uuid $$;
create or replace function tests.release_squat() returns uuid language sql stable as $$ select tests.current_exercise_release('61000000-0000-4000-8000-000000000001'::uuid) $$;
create or replace function tests.release_glute_bridge() returns uuid language sql stable as $$ select tests.current_exercise_release('61000000-0000-4000-8000-000000000003'::uuid) $$;
create or replace function tests.workout_release_a() returns uuid language sql stable as $$ select tests.current_workout_release('71000000-0000-4000-8000-000000000001'::uuid) $$;
create or replace function tests.entitlement_premium() returns uuid language sql immutable as $$ select '50000000-0000-4000-8000-000000000001'::uuid $$;

-- Role switching ----------------------------------------------------------------------------
create or replace function tests.as_user(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('role', 'authenticated', true);
end $$;

create or replace function tests.as_anon() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.role', 'anon', true);
  perform set_config('role', 'anon', true);
end $$;

create or replace function tests.as_postgres() returns void language plpgsql as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.role', '', true);
end $$;

-- Fixtures (run as postgres) -----------------------------------------------------------------
create or replace function tests.create_user(p_id uuid, p_email text) returns void language plpgsql as $$
begin
  insert into auth.users (id, instance_id, aud, role, email, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', p_email,
          '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now())
  on conflict (id) do nothing;
end $$;

-- Creates the auth user, the four current consents, one goal and a completed profile.
create or replace function tests.onboard_user(p_id uuid) returns void language plpgsql as $$
begin
  perform tests.create_user(p_id, replace(p_id::text, '-', '') || '@example.test');
  insert into public.user_consents (user_id, legal_document_version_id)
  select p_id, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar'
  on conflict do nothing;
  insert into public.user_goals (user_id, goal_id) values (p_id, '10000000-0000-4000-8000-000000000003') on conflict do nothing;
  insert into public.profiles (user_id, display_name, locale, timezone, fitness_level, training_days_per_week, onboarding_completed_at)
  values (p_id, 'Test user', 'ar', 'Asia/Riyadh', 'beginner', 3, now())
  on conflict (user_id) do nothing;
end $$;

-- A draft exercise release with optional children; returns the release id.
create or replace function tests.make_exercise_release(
  p_slug text,
  p_with_translations boolean default true,
  p_with_muscle boolean default true,
  p_with_media boolean default true,
  p_media_provider public.storage_provider default 'bundled_placeholder',
  p_object_path text default null)
returns uuid language plpgsql as $$
declare
  v_ex uuid;
  v_rel uuid;
  v_asset uuid;
begin
  insert into public.exercises (id, slug) values (tests.fixture_exercise_id(), p_slug) returning id into v_ex;
  -- CNT3a: the RFC-0001 §A tags have no default, so every synthetic release states them.
  insert into public.exercise_releases (exercise_id, release_number, difficulty, impact, noise, space, per_side)
  values (v_ex, 1, 'beginner', 'none', 'quiet', 'mat', false) returning id into v_rel;
  if p_with_translations then
    insert into public.exercise_translations (exercise_release_id, locale, name, instruction_steps, source_kind, approved_by, approved_at) values
      (v_rel, 'ar', p_slug || ' ar', array['خطوة'], 'authored', 'tests', now()),
      (v_rel, 'en', p_slug || ' en', array['step'], 'authored', 'tests', now());
  end if;
  if p_with_muscle then
    insert into public.exercise_muscles (exercise_release_id, muscle_group_id, role)
    values (v_rel, '30000000-0000-4000-8000-000000000006', 'primary');
  end if;
  if p_with_media then
    if p_media_provider = 'bundled_placeholder' then
      insert into public.media_assets (storage_provider, placeholder_key, media_kind, mime_type, license_kind)
      values ('bundled_placeholder', 'ph_' || replace(p_slug, '-', '_'), 'image', 'image/png', 'development_placeholder')
      returning id into v_asset;
    else
      -- S11: an `azm_proprietary` asset must carry its AZM rights record (media_assets_proprietary_rights_ck).
      insert into public.media_assets (storage_provider, bucket_id, object_path, media_kind, mime_type, license_kind, rights_reference)
      values ('supabase_storage', 'exercise-media', p_object_path, 'image', 'image/png', 'azm_proprietary', 'AZM-MEDIA-RIGHTS-TEST')
      returning id into v_asset;
    end if;
    insert into public.exercise_media (exercise_release_id, media_asset_id, media_role) values (v_rel, v_asset, 'primary_image');
  end if;
  return v_rel;
end $$;

-- A draft workout release with approved translations, one straight block and one item; returns the release id.
create or replace function tests.make_workout_release(p_slug text, p_exercise_release uuid) returns uuid language plpgsql as $$
declare
  v_w uuid;
  v_rel uuid;
  v_block uuid;
begin
  insert into public.workouts (slug) values (p_slug) returning id into v_w;
  insert into public.workout_releases (workout_id, release_number) values (v_w, 1) returning id into v_rel;
  insert into public.workout_release_translations (workout_release_id, locale, title, source_kind, approved_by, approved_at) values
    (v_rel, 'ar', p_slug || ' ar', 'authored', 'tests', now()),
    (v_rel, 'en', p_slug || ' en', 'authored', 'tests', now());
  insert into public.workout_blocks (workout_release_id, sort_order, block_kind) values (v_rel, 1, 'straight') returning id into v_block;
  insert into public.workout_items (workout_block_id, sort_order, exercise_release_id, target_kind, target_min, sets)
  values (v_block, 1, p_exercise_release, 'reps', 10, 2);
  return v_rel;
end $$;

-- A draft program release with approved translations and one day; returns the release id.
create or replace function tests.make_program_release(p_slug text, p_workout_release uuid) returns uuid language plpgsql as $$
declare
  v_p uuid;
  v_rel uuid;
begin
  insert into public.programs (slug) values (p_slug) returning id into v_p;
  insert into public.program_releases (program_id, release_number, goal_id, difficulty, duration_weeks, sessions_per_week)
  values (v_p, 1, '10000000-0000-4000-8000-000000000003', 'beginner', 1, 1) returning id into v_rel;
  insert into public.program_translations (program_release_id, locale, title, description, source_kind, approved_by, approved_at) values
    (v_rel, 'ar', p_slug || ' ar', 'وصف', 'authored', 'tests', now()),
    (v_rel, 'en', p_slug || ' en', 'description', 'authored', 'tests', now());
  insert into public.program_days (program_release_id, week_number, day_number, workout_release_id) values (v_rel, 1, 1, p_workout_release);
  return v_rel;
end $$;

-- Session fixture: reuses or creates the user's active enrollment and starts a workout (as that user);
-- the session starts 30 minutes ago so completion timings are realistic. Returns the client session id.
create or replace function tests.start_session(
  p_user uuid,
  p_client_session uuid,
  p_day uuid default tests.day_1(),
  p_started_at timestamptz default now() - interval '30 minutes')
returns uuid language plpgsql as $$
declare
  v_enr uuid;
  v_res jsonb;
begin
  select e.id into v_enr from public.program_enrollments e where e.user_id = p_user and e.status = 'active';
  perform tests.as_user(p_user);
  if v_enr is null then
    v_res := public.enroll_in_program(gen_random_uuid(), tests.program_release());
    v_enr := (v_res ->> 'enrollment_id')::uuid;
  end if;
  perform public.start_workout(p_client_session, v_enr, p_day, p_started_at);
  perform tests.as_postgres();
  return p_client_session;
end $$;

-- BEP2 (D-057, DOC8-F02): complete_workout refuses a session with no completed set (SESSION_EMPTY), so a fixture that
-- completes a session without logging sets first logs one here: a completed set with 0 reps and no load, in the last
-- slot (round 50, set 99) of the session's first exercise, so reps, volume and every logged slot stay as they were.
-- Only an active session is touched (a replayed completion adds nothing). Security definer: callers run as the user.
create or replace function tests.log_completed_set(p_client_session uuid, p_user uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.set_logs (session_id, session_exercise_id, client_set_id, round_number, set_number, completion_state,
                               reps, performed_at)
  select s.id, e.id, gen_random_uuid(), 50, 99, 'completed', 0, s.started_at
  from public.workout_sessions s
  join lateral (select x.id from public.session_exercises x where x.session_id = s.id order by x.sort_order limit 1) e on true
  where s.client_session_id = p_client_session and s.status = 'active' and (p_user is null or s.user_id = p_user)
  on conflict do nothing;
end $$;

-- The same for the caller's (auth.uid()'s) active session, for call sites that name it by a subquery.
create or replace function tests.log_active_set() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform tests.log_completed_set(s.client_session_id, s.user_id)
  from public.workout_sessions s where s.user_id = auth.uid() and s.status = 'active';
end $$;

create or replace function tests.startup_fixtures() returns setof text language plpgsql as $$
begin
  perform tests.onboard_user(tests.user_a());
  perform tests.onboard_user(tests.user_b());
  return;
end $$;
