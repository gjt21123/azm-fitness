-- Covers: T-218 to T-237 (BEP1, RFC-0007 §G, accepted as D-049; docs/architecture/ACCESS_MATRIX.md).
-- Body measurements one row per local day (P-01, M1), the best streak (P-02, M3), the weekly goal's first
-- day (P-13, M2) and the free-workout area (P-04, M4). Every user is created inside its own test, so the
-- per-test rollback removes it.

-- The PostgREST upsert of data-access 1.5.0 (`on_conflict=user_id,local_date`, `Prefer:
-- resolution=merge-duplicates`) as SQL: PostgREST updates exactly the named columns on conflict.
create or replace function tests.bm_upsert(p_user uuid, p_client uuid, p_at timestamptz, p_column text, p_value numeric)
returns text language sql immutable as $$
  select format(
    'insert into public.body_measurements (user_id, client_measurement_id, measured_at, %1$I) values (%2$L, %3$L, %4$L, %5$s) '
    || 'on conflict (user_id, local_date) do update set user_id = excluded.user_id, '
    || 'client_measurement_id = excluded.client_measurement_id, measured_at = excluded.measured_at, %1$I = excluded.%1$I',
    p_column, p_user, p_client, p_at, p_value)
$$;

-- As p_user: run p_sql and return the number of rows it touched (for zero-row RLS checks).
create or replace function tests.bm_rows(p_user uuid, p_sql text) returns bigint language plpgsql as $$
declare
  v_n bigint;
begin
  perform tests.as_user(p_user);
  execute p_sql;
  get diagnostics v_n = row_count;
  perform tests.as_postgres();
  return v_n;
end $$;

-- As p_user: both streak reads in one row (best, ended_on, current from metrics_best_streak, and
-- streak_days from metrics_current_streak), as text for a single comparison.
create or replace function tests.bs_read(p_user uuid) returns text language plpgsql as $$
declare
  v_best record;
  v_cur record;
begin
  perform tests.as_user(p_user);
  select * into v_best from public.metrics_best_streak();
  select * into v_cur from public.metrics_current_streak();
  perform tests.as_postgres();
  return format('best=%s ended=%s current=%s streak=%s as_of=%s', v_best.best_streak_days,
    coalesce(v_best.best_ended_on::text, 'null'), v_best.current_streak_days, v_cur.streak_days,
    case when v_best.as_of_date = v_cur.as_of_date then 'true' else 'false' end);
end $$;

-- As postgres: free sessions on the given days back from today (Asia/Riyadh), each completed.
create or replace function tests.bs_trained(p_user uuid, p_days_back integer[]) returns void language plpgsql as $$
declare
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_n integer;
begin
  foreach v_n in array p_days_back loop
    perform tests.free_session_on(p_user, tests.workout_release_a(), v_today - v_n);
  end loop;
end $$;

-- T-218: today's weight, one row, local_date in the owner's profile timezone ---------------------------------
create or replace function tests.test_t218_body_weight_upsert_today() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_m uuid := gen_random_uuid();
  v_row public.body_measurements%rowtype;
begin
  perform tests.onboard_user(v_a);
  perform tests.as_user(v_a);
  return next lives_ok(tests.bm_upsert(v_a, v_m, now(), 'weight_kg', 72.5), 'T-218 A upserts today''s weight');
  perform tests.as_postgres();
  return next is((select count(*) from public.body_measurements where user_id = v_a), 1::bigint, 'T-218 one row');
  select * into v_row from public.body_measurements where user_id = v_a;
  return next is(v_row.local_date, (now() at time zone 'Asia/Riyadh')::date, 'T-218 local_date is today in A''s profile timezone');
  return next is(v_row.weight_kg, 72.50::numeric, 'T-218 with the weight');
  return next is(v_row.height_m, null::numeric, 'T-218 and no height');
end $$;

-- T-219: a height the same day merges into the same row ---------------------------------------------------
create or replace function tests.test_t219_body_height_merges_same_day() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_id uuid;
  v_row public.body_measurements%rowtype;
begin
  perform tests.onboard_user(v_a);
  perform tests.as_user(v_a);
  execute tests.bm_upsert(v_a, gen_random_uuid(), now() - interval '1 minute', 'weight_kg', 72.5);
  perform tests.as_postgres();
  v_id := (select id from public.body_measurements where user_id = v_a);
  perform tests.as_user(v_a);
  return next lives_ok(tests.bm_upsert(v_a, gen_random_uuid(), now(), 'height_m', 1.78),
    'T-219 A logs a height the same day naming only height_m');
  perform tests.as_postgres();
  return next is((select count(*) from public.body_measurements where user_id = v_a), 1::bigint, 'T-219 still one row');
  select * into v_row from public.body_measurements where user_id = v_a;
  return next is(v_row.id, v_id, 'T-219 the same row');
  return next is(v_row.weight_kg, 72.50::numeric, 'T-219 the weight is kept');
  return next is(v_row.height_m, 1.780::numeric, 'T-219 the height is set');
end $$;

-- T-220: an identical replay is idempotent ----------------------------------------------------------------
create or replace function tests.test_t220_body_upsert_replay_idempotent() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_m uuid := gen_random_uuid();
  v_at timestamptz := now() - interval '2 minutes';
  v_before public.body_measurements%rowtype;
  v_after public.body_measurements%rowtype;
begin
  perform tests.onboard_user(v_a);
  perform tests.as_user(v_a);
  execute tests.bm_upsert(v_a, v_m, v_at, 'weight_kg', 72.5);
  perform tests.as_postgres();
  select * into v_before from public.body_measurements where user_id = v_a;
  perform tests.as_user(v_a);
  return next lives_ok(tests.bm_upsert(v_a, v_m, v_at, 'weight_kg', 72.5), 'T-220 the identical replay succeeds');
  perform tests.as_postgres();
  select * into v_after from public.body_measurements where user_id = v_a;
  return next is((select count(*) from public.body_measurements where user_id = v_a), 1::bigint, 'T-220 one row');
  return next is(v_after.id, v_before.id, 'T-220 the same id');
  return next is(
    (v_after.client_measurement_id, v_after.measured_at, v_after.local_date, v_after.weight_kg, v_after.height_m)::text,
    (v_before.client_measurement_id, v_before.measured_at, v_before.local_date, v_before.weight_kg, v_before.height_m)::text,
    'T-220 the same values');
end $$;

-- T-221: the day comes from the owner's profile timezone -------------------------------------------------------
create or replace function tests.test_t221_body_local_date_timezone() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_l uuid := gen_random_uuid();
  v_day date := (now() at time zone 'UTC')::date - 3;
  v_at timestamptz := (v_day::text || ' 22:30:00+00')::timestamptz;
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_l);
  update public.profiles set timezone = 'Europe/London' where user_id = v_l;
  perform tests.as_user(v_a);
  execute tests.bm_upsert(v_a, gen_random_uuid(), v_at, 'weight_kg', 70);
  perform tests.as_user(v_l);
  execute tests.bm_upsert(v_l, gen_random_uuid(), v_at, 'weight_kg', 70);
  perform tests.as_postgres();
  return next is((select local_date from public.body_measurements where user_id = v_a), v_day + 1,
    'T-221 22:30 UTC with Asia/Riyadh lands on the next local date');
  return next is((select local_date from public.body_measurements where user_id = v_l), v_day,
    'T-221 22:30 UTC with Europe/London stays on the same date');
  perform tests.as_user(v_a);
  update public.body_measurements set measured_at = v_at - interval '4 hours' where user_id = v_a;
  perform tests.as_postgres();
  return next is((select local_date from public.body_measurements where user_id = v_a), v_day,
    'T-221 moving measured_at recomputes the day');
end $$;

-- T-222: a client cannot send local_date -----------------------------------------------------------------------
create or replace function tests.test_t222_body_local_date_not_writable() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_a);
  perform tests.as_user(v_a);
  return next throws_ok(
    format('insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg, local_date) values (%L, %L, now(), 70, current_date)',
      v_a, gen_random_uuid()),
    '42501', null, 'T-222 an insert naming local_date is 42501');
  execute tests.bm_upsert(v_a, gen_random_uuid(), now(), 'weight_kg', 70);
  return next throws_ok('update public.body_measurements set local_date = local_date - 1', '42501', null,
    'T-222 an update of local_date is 42501');
  perform tests.as_postgres();
  return next ok(not has_column_privilege('authenticated', 'public.body_measurements', 'local_date', 'INSERT')
    and not has_column_privilege('authenticated', 'public.body_measurements', 'local_date', 'UPDATE')
    and has_column_privilege('authenticated', 'public.body_measurements', 'local_date', 'SELECT'),
    'T-222 local_date is readable and in neither write grant');
end $$;

-- T-223: guests stay out ------------------------------------------------------------------------------------------
create or replace function tests.test_t223_body_guest_refused() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_n bigint;
begin
  perform tests.onboard_guest(v_g);
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (v_g, gen_random_uuid(), now(), 70);
  perform tests.as_guest(v_g);
  return next throws_ok(tests.bm_upsert(v_g, gen_random_uuid(), now() - interval '1 day', 'weight_kg', 70), '42501', null,
    'T-223 a guest insert is 42501');
  return next is((select count(*) from public.body_measurements), 0::bigint, 'T-223 a guest selects zero rows, even its own');
  update public.body_measurements set weight_kg = 71;
  get diagnostics v_n = row_count;
  perform tests.as_postgres();
  return next is(v_n, 0::bigint, 'T-223 a guest update touches zero rows');
  return next is((select weight_kg from public.body_measurements where user_id = v_g), 70.00::numeric, 'T-223 the row is unchanged');
end $$;

-- T-224: the health notice gates both the insert and the conflict update ------------------------------------------
create or replace function tests.test_t224_body_health_notice_gate() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_res jsonb;
begin
  perform tests.onboard_user(v_a);
  perform tests.as_user(v_a);
  execute tests.bm_upsert(v_a, gen_random_uuid(), now(), 'weight_kg', 72);
  perform tests.as_postgres();
  v_res := tests.dr_change(v_a, 'withdrawn');
  return next is((v_res -> 'deleted' ->> 'body_measurements')::int, 1, 'T-224 the withdrawal reports the destroyed row');
  return next is((select count(*) from public.body_measurements where user_id = v_a), 0::bigint, 'T-224 and the row is gone');
  -- A row written by a trusted role after the withdrawal, so the conflict update has something to hit.
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (v_a, gen_random_uuid(), now(), 72);
  perform tests.as_user(v_a);
  return next throws_ok(tests.bm_upsert(v_a, gen_random_uuid(), now() - interval '1 day', 'weight_kg', 70), '42501', null,
    'T-224 without the notice an insert is 42501');
  return next throws_ok(tests.bm_upsert(v_a, gen_random_uuid(), now(), 'weight_kg', 70), '42501', null,
    'T-224 without the notice the conflict update is 42501');
  perform tests.as_postgres();
  perform tests.dr_change(v_a, 'renewed');
  perform tests.as_user(v_a);
  return next lives_ok(tests.bm_upsert(v_a, gen_random_uuid(), now(), 'weight_kg', 70), 'T-224 after a renewal the upsert succeeds');
  perform tests.as_postgres();
  return next is((select weight_kg from public.body_measurements where user_id = v_a), 70.00::numeric, 'T-224 and merged into the day');
end $$;

-- T-225: user B against A's rows ----------------------------------------------------------------------------------
create or replace function tests.test_t225_body_cross_user() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.as_user(v_a);
  execute tests.bm_upsert(v_a, gen_random_uuid(), now(), 'weight_kg', 72);
  perform tests.as_user(v_b);
  return next is((select count(*) from public.body_measurements), 0::bigint, 'T-225 B reads none of A''s rows');
  perform tests.as_postgres();
  return next is(tests.bm_rows(v_b, 'update public.body_measurements set weight_kg = 50'), 0::bigint, 'T-225 B updates zero rows');
  return next is(tests.bm_rows(v_b, 'delete from public.body_measurements'), 0::bigint, 'T-225 B deletes zero rows');
  perform tests.as_user(v_b);
  return next throws_ok(tests.bm_upsert(v_a, gen_random_uuid(), now() - interval '1 day', 'weight_kg', 50), '42501', null,
    'T-225 B inserting with user_id = A is 42501');
  perform tests.as_postgres();
  return next is((select weight_kg::text || '/' || count(*) over () from public.body_measurements where user_id = v_a), '72.00/1',
    'T-225 A''s row is unchanged');
end $$;

-- T-226: measured_at bounds, an empty row, delete without the notice -------------------------------------------------
create or replace function tests.test_t226_body_bounds_and_delete() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_id uuid;
begin
  perform tests.onboard_user(v_a);
  perform tests.as_user(v_a);
  return next is(tests.fb_error(tests.bm_upsert(v_a, gen_random_uuid(), now() + interval '11 minutes', 'weight_kg', 70)),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"measured_at"}}'::jsonb,
    'T-226 measured_at 11 minutes in the future is INVALID_ARGUMENT measured_at');
  return next is(tests.fb_error(tests.bm_upsert(v_a, gen_random_uuid(), '1999-12-31T12:00:00Z', 'weight_kg', 70)),
    '{"sqlstate":"PT422","code":"INVALID_ARGUMENT","detail":{"field":"measured_at"}}'::jsonb,
    'T-226 measured_at before 2000 is INVALID_ARGUMENT measured_at');
  return next lives_ok(tests.bm_upsert(v_a, gen_random_uuid(), now() + interval '9 minutes', 'weight_kg', 70),
    'T-226 9 minutes ahead (clock skew) is accepted');
  execute tests.bm_upsert(v_a, gen_random_uuid(), now(), 'height_m', 1.70);
  perform tests.as_postgres();
  v_id := (select id from public.body_measurements where user_id = v_a);
  perform tests.as_user(v_a);
  return next throws_ok(format('update public.body_measurements set weight_kg = null, height_m = null where id = %L', v_id),
    '23514', null, 'T-226 patching both measurements to null is 23514');
  perform tests.as_postgres();
  perform tests.dr_change(v_a, 'withdrawn');
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values (v_a, gen_random_uuid(), now(), 70);
  return next is(tests.bm_rows(v_a, 'delete from public.body_measurements'), 1::bigint,
    'T-226 without the health notice A still deletes its own row');
end $$;

-- T-227: export and training-history deletion --------------------------------------------------------------------
create or replace function tests.test_t227_body_export_and_reset() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
  v_export jsonb;
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.as_user(v_a);
  execute tests.bm_upsert(v_a, gen_random_uuid(), now(), 'weight_kg', 72);
  execute tests.bm_upsert(v_a, gen_random_uuid(), now() - interval '2 days', 'weight_kg', 73);
  perform tests.as_user(v_b);
  execute tests.bm_upsert(v_b, gen_random_uuid(), now(), 'weight_kg', 90);
  perform tests.as_postgres();
  v_export := tests.dr_export(v_a);
  return next is(jsonb_array_length(v_export -> 'body_measurements'), 2, 'T-227 the export holds A''s two measurements');
  return next ok((select bool_and(e ? 'local_date' and (e ->> 'user_id')::uuid = v_a) from jsonb_array_elements(v_export -> 'body_measurements') e),
    'T-227 each carries local_date and none is B''s');
  return next is((select string_agg(e ->> 'local_date', ',' order by e ->> 'local_date') from jsonb_array_elements(v_export -> 'body_measurements') e),
    (select string_agg(local_date::text, ',' order by local_date) from public.body_measurements where user_id = v_a),
    'T-227 with the stored days');
  perform tests.as_user(v_a);
  return next is(public.delete_training_history(tests.dr_reset_token()) -> 'deleted' -> 'body_measurements', '2'::jsonb,
    'T-227 delete_training_history reports the two rows');
  perform tests.as_postgres();
  return next is((select count(*) from public.body_measurements where user_id = v_a), 0::bigint, 'T-227 A''s rows are gone');
  return next is((select count(*) from public.body_measurements where user_id = v_b), 1::bigint, 'T-227 B''s row stays');
end $$;

-- T-228: the M1 duplicate guard refuses rather than deletes ----------------------------------------------------------
create or replace function tests.test_t228_body_duplicate_guard() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_a);
  return next lives_ok('select private.assert_one_body_measurement_per_day()', 'T-228 the guard passes on unique days');
  -- Rebuild the pre-M1 state inside this test's savepoint: no day key, two rows on one local day.
  drop index public.body_measurements_user_local_date_uidx;
  insert into public.body_measurements (user_id, client_measurement_id, measured_at, weight_kg) values
    (v_a, gen_random_uuid(), now() - interval '1 minute', 70),
    (v_a, gen_random_uuid(), now(), 71);
  return next throws_ok('select private.assert_one_body_measurement_per_day()', 'P0001',
    'BEP1: duplicate body_measurements per local day; merge before applying', 'T-228 two same-day rows make the guard raise');
  return next is((select count(*) from public.body_measurements where user_id = v_a), 2::bigint, 'T-228 and nothing is deleted');
end $$;

-- T-229: no history ------------------------------------------------------------------------------------------------
create or replace function tests.test_t229_best_streak_no_history() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_row record;
begin
  perform tests.onboard_user(v_x);
  perform tests.as_user(v_x);
  return next is((select count(*) from public.metrics_best_streak()), 1::bigint, 'T-229 one row');
  select * into v_row from public.metrics_best_streak();
  perform tests.as_postgres();
  return next is((v_row.best_streak_days, v_row.best_ended_on, v_row.current_streak_days, v_row.as_of_date)::text,
    (0, null::date, 0, (now() at time zone 'Asia/Riyadh')::date)::text, 'T-229 no history is 0, null, 0, today');
end $$;

-- T-230: an enrolment run, a scheduled miss, then a shorter run reaching today --------------------------------------
create or replace function tests.test_t230_best_streak_enrolment_runs() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_wr uuid := tests.workout_release_a();
  v_rel uuid;
  v_enr uuid;
begin
  perform tests.onboard_user(v_x);
  -- A programme scheduling offsets 0,1,3,4,5,6,8,9,10 (rest days at 2 and 7), started ten days ago.
  v_rel := tests.make_program_release('t230-span', v_wr);
  insert into public.program_days (program_release_id, week_number, day_number, workout_release_id) values
    (v_rel, 1, 2, v_wr), (v_rel, 1, 4, v_wr), (v_rel, 1, 5, v_wr), (v_rel, 1, 6, v_wr), (v_rel, 1, 7, v_wr),
    (v_rel, 2, 2, v_wr), (v_rel, 2, 3, v_wr), (v_rel, 2, 4, v_wr);
  update public.program_releases set duration_weeks = 2 where id = v_rel;
  update public.program_releases set status = 'published' where id = v_rel;
  perform tests.as_user(v_x);
  v_enr := (public.enroll_in_program(gen_random_uuid(), v_rel) ->> 'enrollment_id')::uuid;
  perform tests.as_postgres();
  update public.program_enrollments set started_on = v_today - 10 where id = v_enr;

  -- Trained offsets 0,1,3,4,5 (five days; the rest day 2 neither counts nor breaks), offset 6 missed,
  -- trained 8,9,10 (10 = today).
  perform tests.bs_trained(v_x, array[10, 9, 7, 6, 5, 2, 1, 0]);
  -- BEP2 (RFC-0010 rule M3, Q-4): the programme's rest days (offsets 2 and 7, days back 8 and 3) break the run
  -- like the missed day, so the runs are 10-9 (2), 7-5 (3) and 2-0 (3); the latest of the two longest is best.
  return next is(tests.bs_read(v_x),
    format('best=3 ended=%s current=3 streak=3 as_of=true', v_today),
    'T-230 M3: rest days and the miss break the run; best 3 (the latest tie), current 3, equal to metrics_current_streak');

  -- Train the missed day too: 7-4 becomes a run of four; the rest days still break.
  perform tests.bs_trained(v_x, array[4]);
  return next is(tests.bs_read(v_x), format('best=4 ended=%s current=3 streak=3 as_of=true', v_today - 4),
    'T-230 M3: with the miss trained, the best run is four (7..4); rest day 3 still breaks before the current run');
end $$;

-- T-231: free-only training; BEP2 replaced the M2 gap vectors with rule M3's (one missed day breaks) -----------------
create or replace function tests.test_t231_best_streak_free_only_vectors() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  perform tests.onboard_user(v_x);
  -- V1: 13..9 trained (5), idle 8..6, 5 and 4 trained, idle 3 and 2, 1 trained: every idle day breaks (M3).
  perform tests.bs_trained(v_x, array[13, 12, 11, 10, 9, 5, 4, 1]);
  return next is(tests.bs_read(v_x), format('best=5 ended=%s current=1 streak=1 as_of=true', v_today - 9),
    'T-231 V1: every idle day breaks (M3); best 5, current 1 (yesterday)');

  -- V2: a tie of two runs of two: the later run is reported (days moved from 3,1 to 2,1 for M3).
  delete from public.workout_sessions where user_id = v_x;
  perform tests.bs_trained(v_x, array[12, 11, 2, 1]);
  return next is(tests.bs_read(v_x), format('best=2 ended=%s current=2 streak=2 as_of=true', v_today - 1),
    'T-231 V2: on a tie the latest run is best');

  -- V3: six idle days before today: the current run is 0, the best is still 2.
  delete from public.workout_sessions where user_id = v_x;
  perform tests.bs_trained(v_x, array[8, 7]);
  return next is(tests.bs_read(v_x), format('best=2 ended=%s current=0 streak=0 as_of=true', v_today - 7),
    'T-231 V3: a broken current run reads 0 while the best stays');

  -- V4: only today trained.
  delete from public.workout_sessions where user_id = v_x;
  perform tests.bs_trained(v_x, array[0]);
  return next is(tests.bs_read(v_x), format('best=1 ended=%s current=1 streak=1 as_of=true', v_today),
    'T-231 V4: a first workout today is best 1 and current 1');
end $$;

-- T-232: no subject, anon, and another user's history ----------------------------------------------------------------
create or replace function tests.test_t232_best_streak_auth_and_isolation() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_y uuid := gen_random_uuid();
  v_before text;
begin
  perform tests.onboard_user(v_x);
  perform tests.onboard_user(v_y);
  perform tests.cu_as_no_subject();
  return next throws_ok('select * from public.metrics_best_streak()', 'PT401', 'AUTH_REQUIRED', 'T-232 a call without a subject is AUTH_REQUIRED');
  perform tests.as_anon();
  return next throws_ok('select * from public.metrics_best_streak()', '42501', null, 'T-232 anon cannot execute it');
  perform tests.as_postgres();
  perform tests.bs_trained(v_x, array[3, 2]);
  v_before := tests.bs_read(v_x);
  perform tests.bs_trained(v_y, array[6, 5, 4, 3, 2, 1, 0]);
  return next is(tests.bs_read(v_x), v_before, 'T-232 B''s seven-day run does not change A''s result');
  return next is(tests.bs_read(v_y), format('best=7 ended=%s current=7 streak=7 as_of=true', (now() at time zone 'Asia/Riyadh')::date),
    'T-232 and B reads its own');
end $$;

-- T-233: the weekly goal's first day ---------------------------------------------------------------------------------
create or replace function tests.test_t233_weekly_goal_week_start() returns setof text language plpgsql as $$
declare
  v_x uuid := gen_random_uuid();
  v_today date := (now() at time zone 'Asia/Riyadh')::date;
  v_sat date;
  v_w integer;
  v_row record;
  v_ok boolean := true;
begin
  perform tests.onboard_user(v_x);
  return next is((select week_starts_on from public.profiles where user_id = v_x), 1::smallint, 'T-233 the default first day is Monday (1)');
  perform tests.as_user(v_x);
  return next is((select (week_start, week_end)::text from public.metrics_weekly_goal),
    (date_trunc('week', v_today)::date, date_trunc('week', v_today)::date + 6)::text,
    'T-233 the default reproduces the S17 Monday..Sunday week');
  -- Every first day: the week starts on that ISO weekday, today inside it.
  for v_w in 1..7 loop
    update public.profiles set week_starts_on = v_w where user_id = v_x;
    select * into v_row from public.metrics_weekly_goal;
    v_ok := v_ok and extract(isodow from v_row.week_start)::int = v_w and v_today - v_row.week_start between 0 and 6
      and v_row.week_end = v_row.week_start + 6;
  end loop;
  return next ok(v_ok, 'T-233 for each first day 1..7 the week starts on that weekday and holds today');

  -- Saturday-first: a session on this week's Saturday counts, the Friday before it does not.
  update public.profiles set week_starts_on = 6 where user_id = v_x;
  perform tests.as_postgres();
  v_sat := v_today - ((extract(isodow from v_today)::int - 6 + 7) % 7);
  perform tests.free_session_on(v_x, tests.workout_release_a(), v_sat);
  perform tests.free_session_on(v_x, tests.workout_release_a(), v_sat - 1);
  perform tests.as_user(v_x);
  select * into v_row from public.metrics_weekly_goal;
  return next is((v_row.week_start, v_row.week_end, v_row.completed_days_this_week)::text, (v_sat, v_sat + 6, 1)::text,
    'T-233 week_starts_on 6: Saturday..Friday; Saturday counts, the Friday before is last week');
  perform tests.as_postgres();
  return next is((select string_agg(attname::text, ',' order by attnum) from pg_attribute
                  where attrelid = 'public.metrics_weekly_goal'::regclass and attnum > 0 and not attisdropped),
    'user_id,weekly_goal_target,week_start,week_end,completed_days_this_week', 'T-233 the view keeps its columns and order');
end $$;

-- T-234: week_starts_on bounds and ownership ---------------------------------------------------------------------------
create or replace function tests.test_t234_week_start_check_and_owner() returns setof text language plpgsql as $$
declare
  v_a uuid := gen_random_uuid();
  v_b uuid := gen_random_uuid();
begin
  perform tests.onboard_user(v_a);
  perform tests.onboard_user(v_b);
  perform tests.as_user(v_a);
  return next throws_ok('update public.profiles set week_starts_on = 0', '23514', null, 'T-234 week_starts_on 0 is 23514');
  return next throws_ok('update public.profiles set week_starts_on = 8', '23514', null, 'T-234 week_starts_on 8 is 23514');
  return next lives_ok('update public.profiles set week_starts_on = 6', 'T-234 the owner writes 6');
  perform tests.as_postgres();
  return next is(tests.bm_rows(v_b, format('update public.profiles set week_starts_on = 7 where user_id = %L', v_a)), 0::bigint,
    'T-234 B updates zero rows of A''s profile');
  return next is((select week_starts_on from public.profiles where user_id = v_a), 6::smallint, 'T-234 A''s value is unchanged');
end $$;

-- T-235: area is readable, not writable ---------------------------------------------------------------------------------
create or replace function tests.test_t235_listing_area_access() returns setof text language plpgsql as $$
declare
  v_release uuid := tests.listed_free_workout('t235-area');
  v_workout uuid := (select workout_id from public.workout_releases where id = v_release);
begin
  update public.free_workout_listings set area = 'chest' where workout_id = v_workout;
  perform tests.as_user(tests.user_a());
  return next is((select area::text from public.free_workout_listings where workout_id = v_workout), 'chest',
    'T-235 authenticated reads area on a listed row');
  return next is((select count(*) from public.free_workout_listings where area = 'chest' and workout_id = v_workout), 1::bigint,
    'T-235 and filters on it');
  return next throws_ok(format('update public.free_workout_listings set area = %L where workout_id = %L', 'leg', v_workout),
    '42501', null, 'T-235 authenticated cannot update area');
  return next throws_ok(
    format($q$insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order, area) values (%L, 'core', 'beginner', 98, 'abs')$q$, v_workout),
    '42501', null, 'T-235 authenticated cannot insert a listing with an area');
  perform tests.as_anon();
  return next throws_ok('select area from public.free_workout_listings', '42501', null, 'T-235 anon is denied');
  perform tests.as_postgres();
  return next is((select string_agg(e::text, ',' order by e) from unnest(enum_range(null::public.workout_area)) e),
    'abs,arm,chest,leg,shoulder_back,forearm,glute', 'T-235 the area enum holds the five CNT1 values and the CNT3b M2 forearm and glute');
end $$;

-- T-236: the listing import and area ----------------------------------------------------------------------------------
create or replace function tests.test_t236_listing_import_area() returns setof text language plpgsql as $$
declare
  v_payload jsonb;
  v_first text;
  v_area text;
  v_listed bigint := (select count(*) from public.free_workout_listings where unlisted_at is null);
  v_snapshot text;
begin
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
  v_first := v_payload -> 'listings' -> 0 ->> 'workout';
  v_area := coalesce(v_payload -> 'listings' -> 0 ->> 'area', '');
  v_snapshot := (select string_agg(workout_id::text || coalesce(area::text, '-'), ',' order by workout_id) from public.free_workout_listings);

  -- Each of the five areas and null (explicit and absent) is accepted in a dry run.
  return next is((
    select count(*) from unnest(array['abs', 'arm', 'chest', 'leg', 'shoulder_back']) a
    where (select action from private.import_free_workout_listings('{"content_version": "t236"}'::jsonb,
             jsonb_set(v_payload, '{listings,0,area}', to_jsonb(a)), true) where scope = 'summary') = 'ok'), 5::bigint,
    'T-236 the import accepts each of the five areas');
  return next is((select detail from private.import_free_workout_listings('{"content_version": "t236"}'::jsonb,
      jsonb_set(v_payload, '{listings,0,area}', 'null'::jsonb), true) where scope = 'summary') like 'listings created=0 %', true,
    'T-236 an explicit null area is accepted');
  return next is((select detail from private.import_free_workout_listings('{"content_version": "t236"}'::jsonb,
      jsonb_set(v_payload, '{listings,0}', (v_payload -> 'listings' -> 0) - 'area'), true) where scope = 'summary') like 'listings created=0 %', true,
    'T-236 an absent area is accepted');

  -- Refusals.
  return next throws_ok(format('select * from private.import_free_workout_listings(%L::jsonb, %L::jsonb, true)', '{"content_version": "t236"}',
      jsonb_set(v_payload, '{listings,0,area}', '"glutes"')),
    'P0001', 'CONTENT_IMPORT_INVALID: malformed listing entries: ' || v_first, 'T-236 "glutes" is CONTENT_IMPORT_INVALID');
  return next throws_ok(format('select * from private.import_free_workout_listings(%L::jsonb, %L::jsonb)', '{"content_version": "t236"}',
      jsonb_set(v_payload, '{listings,0,area}', '3')),
    'P0001', 'CONTENT_IMPORT_INVALID: malformed listing entries: ' || v_first, 'T-236 a non-string area is refused in the real run too');

  -- An area change alone is `updated`; the dry run writes nothing, the real run writes it.
  v_payload := jsonb_set(v_payload, '{listings,0,area}', to_jsonb(case when v_area = 'leg' then 'arm' else 'leg' end));
  return next is((select string_agg(action || ':' || item, ',') from private.import_free_workout_listings('{"content_version": "t236"}'::jsonb,
      v_payload, true) where scope = 'listing' and action <> 'skipped'), 'updated:' || v_first,
    'T-236 the dry run reports only the area change as updated');
  return next is((select string_agg(workout_id::text || coalesce(area::text, '-'), ',' order by workout_id) from public.free_workout_listings),
    v_snapshot, 'T-236 and writes nothing');
  return next is((select detail from private.import_free_workout_listings('{"content_version": "t236"}'::jsonb, v_payload) where scope = 'summary'),
    format('listings created=0 updated=1 skipped=%s unlisted=0', v_listed - 1), 'T-236 the real run updates one row');
  return next is((select l.area::text from public.free_workout_listings l join public.workouts w on w.id = l.workout_id where w.slug = v_first),
    v_payload -> 'listings' -> 0 ->> 'area', 'T-236 with the new area');
  return next is((select detail from private.import_free_workout_listings('{"content_version": "t236"}'::jsonb, v_payload) where scope = 'summary'),
    format('listings created=0 updated=0 skipped=%s unlisted=0', v_listed), 'T-236 a replay skips every row');
end $$;

-- T-237: the access-matrix invariants ----------------------------------------------------------------------------------
create or replace function tests.test_t237_matrix_invariants() returns setof text language plpgsql as $$
begin
  return next ok(has_function_privilege('authenticated', 'public.metrics_best_streak()', 'EXECUTE')
    and not has_function_privilege('anon', 'public.metrics_best_streak()', 'EXECUTE'),
    'T-237 P-002: authenticated, not anon, executes metrics_best_streak');
  return next is((select prosecdef::text || '/' || array_to_string(proconfig, ';') from pg_proc where oid = 'public.metrics_best_streak()'::regprocedure),
    'false/search_path=""', 'T-237 metrics_best_streak is security invoker with an empty search_path');
  return next is((select prosecdef::text || '/' || array_to_string(proconfig, ';') from pg_proc
                  where oid = 'private.set_body_measurement_local_date()'::regprocedure),
    'false/search_path=""', 'T-237 the local-day trigger is security invoker with an empty search_path');
  return next ok(not has_function_privilege('authenticated', 'private.set_body_measurement_local_date()', 'EXECUTE')
    and not has_function_privilege('authenticated', 'private.assert_one_body_measurement_per_day()', 'EXECUTE'),
    'T-237 the new private functions are revoked from authenticated (S06-D06)');
  return next is((select count(*) from pg_tables where schemaname = 'public'), 55::bigint, 'T-237 P-004 55 public tables (CW1a added three after BEP1, CNT3a two more, CNT3b six more, BEP2 body_goals, MED1 content_media_slots, CT24 tab memberships)');
  return next is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.prosecdef),
    17::bigint, 'T-237 P-005 seventeen security definer functions (CW1a added two after BEP1, BEP2 two, MED1 one)');
  return next is(array_length(string_to_array(tests.ad_owned_tables(), ','), 1), 18,
    'T-237 T-184 the user-owned table list is eighteen (CW1a added two after BEP1, BEP2 body_goals and private.progress_resets)');
end $$;
