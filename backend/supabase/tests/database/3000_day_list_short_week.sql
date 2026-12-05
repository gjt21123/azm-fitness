-- Covers: T-367 to T-369 (DR13, DR12-F01, RFC-0011 §E.3 rule 3, migration 20261105200001): the programme import's
-- schedule rule. A programme whose `program_listings.map_style` is `day_list` may end on a short week (a 30-day list:
-- weeks 6/6/6/6/2 with sessions_per_week 5); its last week must hold a day and sessions_per_week must be its days /
-- duration_weeks, rounded. A grid, or a programme with no listing, still needs exactly sessions_per_week days every week.
-- Every programme is synthetic (`t367-`..`t369-`). Uses the payload helpers of 900_program_runtime.sql, which loads
-- after this file (name order), so the helpers here are plpgsql, resolved at call time. Runs as postgres.

-- A 7-slot week with p_count days: the first p_count of days 1, 2, 3, 5, 6, 7, 4 (day 4 is the rest day DR12 keeps).
create or replace function tests.sw_days(p_weeks integer[], p_workout text) returns jsonb language plpgsql as $$
declare
  v_days jsonb := '[]'::jsonb;
  v_order integer[] := array[1, 2, 3, 5, 6, 7, 4];
begin
  for wk in 1 .. coalesce(array_length(p_weeks, 1), 0) loop
    for n in 1 .. p_weeks[wk] loop
      v_days := v_days || jsonb_build_object('id', gen_random_uuid(), 'week_number', wk, 'day_number', v_order[n], 'workout', p_workout);
    end loop;
  end loop;
  return v_days;
end $$;

-- One programme entry over p_weeks (days per week) with the given sessions_per_week; duration_weeks = the array length
-- unless p_duration says otherwise.
create or replace function tests.sw_entry(p_slug text, p_workout text, p_weeks integer[], p_spw integer, p_duration integer default null)
returns jsonb language plpgsql as $$
begin
  return tests.program_entry(p_slug, p_workout) || jsonb_build_object(
    'duration_weeks', coalesce(p_duration, array_length(p_weeks, 1)),
    'sessions_per_week', p_spw,
    'days', tests.sw_days(p_weeks, p_workout));
end $$;

create or replace function tests.sw_payload(p_workout jsonb, p_program jsonb) returns jsonb language plpgsql as $$
begin
  return tests.program_payload(jsonb_build_array(p_workout), jsonb_build_array(p_program));
end $$;

-- Lists an imported programme with a map style, as seed 050 would.
create or replace function tests.sw_list(p_slug text, p_style text) returns void language plpgsql as $$
begin
  insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order)
  select p.id, p_slug, 'beginner', 'core', p_style, (select coalesce(max(sort_order), 0) + 1 from public.program_listings)
  from public.programs p where p.slug = p_slug;
end $$;

create or replace function tests.sw_import(p_payload jsonb, p_dry_run boolean default false, p_allow boolean default true)
returns text language plpgsql as $$
begin
  return (select detail from private.import_program_catalog(tests.program_manifest(), p_payload, p_dry_run, p_allow)
          where scope = 'summary' and item = 'plan');
end $$;

-- T-367: a 30-day list with a two-day fifth week imports, is published as written, and replays as skipped ------------
create or replace function tests.test_t367_day_list_short_last_week_imports() returns setof text language plpgsql as $$
declare
  v_workout jsonb := tests.workout_entry('t367-workout');
  v_v1 jsonb := tests.sw_entry('t367-core-30', 't367-workout', array[6, 6, 6, 6, 6], 6);
  v_v2 jsonb;
  v_r1 uuid;
  v_r2 uuid;
  v_schedule record;
begin
  -- Release 1 is the RFC-0009 Q-4 shape (equal weeks), imported before the programme has a listing.
  perform tests.sw_import(tests.sw_payload(v_workout, v_v1), false, false);
  v_r1 := tests.published_program('t367-core-30');
  perform tests.sw_list('t367-core-30', 'day_list');

  v_v2 := jsonb_set(jsonb_set(jsonb_set(v_v1, '{release_id}', to_jsonb(gen_random_uuid())),
            '{sessions_per_week}', '5'::jsonb), '{days}', tests.sw_days(array[6, 6, 6, 6, 2], 't367-workout'));
  select action, detail into v_schedule from private.import_program_catalog(tests.program_manifest(), tests.sw_payload(v_workout, v_v2), true, true)
  where scope = 'precondition' and item = 'schedule';
  return next is(v_schedule.action, 'ok', 'T-367 the schedule precondition accepts weeks 6/6/6/6/2 with sessions_per_week 5 for a day list');
  return next alike(v_schedule.detail, '%a day list: its last week has a day%', 'T-367 the report states the day-list rule');
  return next is(tests.sw_import(tests.sw_payload(v_workout, v_v2), true, true),
    'workouts created=0 updated=0 skipped=1; programs created=0 updated=1 skipped=0; blocked=0',
    'T-367 the dry run plans release 2 of the day list');
  return next is(tests.published_program('t367-core-30'), v_r1, 'T-367 the dry run wrote nothing');

  return next is(tests.sw_import(tests.sw_payload(v_workout, v_v2), false, true),
    'workouts created=0 updated=0 skipped=1; programs created=0 updated=1 skipped=0; blocked=0',
    'T-367 the import publishes release 2');
  v_r2 := tests.published_program('t367-core-30');
  return next isnt(v_r2, v_r1, 'T-367 release 2 is a new release');
  return next is((select row(duration_weeks, sessions_per_week)::text from public.program_releases where id = v_r2), '(5,5)',
    'T-367 release 2 keeps duration_weeks 5 and sessions_per_week 5');
  return next results_eq(
    format($q$select week_number::integer, count(*)::integer from public.program_days where program_release_id = %L group by 1 order by 1$q$, v_r2),
    $q$values (1, 6), (2, 6), (3, 6), (4, 6), (5, 2)$q$, 'T-367 its 26 days sit 6/6/6/6/2 over the five weeks');
  return next is((select max((week_number - 1) * 7 + day_number) from public.program_days where program_release_id = v_r2), 30,
    'T-367 the last day is ordinal 30, the span the title names');
  return next is((select status::text from public.program_releases where id = v_r1), 'retired', 'T-367 release 1 is retired, not rewritten');
  return next is(tests.sw_import(tests.sw_payload(v_workout, v_v2), false, true),
    'workouts created=0 updated=0 skipped=1; programs created=0 updated=0 skipped=1; blocked=0',
    'T-367 the replay skips the day list');

  -- A 14-day list with equal weeks (core-burn-14's shape) passes, and so does 6/6/6/6/3 (27 days / 5 weeks rounds to 5).
  perform tests.sw_import(tests.sw_payload(v_workout, tests.sw_entry('t367-list-14', 't367-workout', array[1], 1)), false, false);
  perform tests.sw_list('t367-list-14', 'day_list');
  return next lives_ok(format($q$select tests.sw_import(%L::jsonb, true, true)$q$,
      tests.sw_payload(v_workout, jsonb_set(tests.sw_entry('t367-list-14', 't367-workout', array[6, 6], 6), '{program_id}',
        to_jsonb((select id from public.programs where slug = 't367-list-14'))))),
    'T-367 a day list with equal weeks still passes');
  return next lives_ok(format($q$select tests.sw_import(%L::jsonb, true, true)$q$,
      tests.sw_payload(v_workout, jsonb_set(jsonb_set(v_v2, '{release_id}', to_jsonb(gen_random_uuid())), '{days}',
        tests.sw_days(array[6, 6, 6, 6, 3], 't367-workout')))),
    'T-367 27 days over five weeks also round to sessions_per_week 5');
end $$;

-- T-368: the refusals: a grid or an unlisted programme with a short week, and a day list breaking rule 3 -------------
create or replace function tests.test_t368_short_week_refusals() returns setof text language plpgsql as $$
declare
  v_workout jsonb := tests.workout_entry('t368-workout');
  v_list jsonb := tests.sw_entry('t368-list', 't368-workout', array[6, 6, 6, 6, 6], 6);
  v_grid jsonb := tests.sw_entry('t368-grid', 't368-workout', array[7, 7, 7, 7], 7);
  v_short jsonb;
  v_w bigint;
  v_p bigint;
  v_d bigint;
  c_err constant text := 'CONTENT_IMPORT_INVALID: programs with an invalid schedule%';
begin
  perform tests.sw_import(tests.program_payload(jsonb_build_array(v_workout), jsonb_build_array(v_list, v_grid)), false, false);
  perform tests.sw_list('t368-list', 'day_list');
  perform tests.sw_list('t368-grid', 'week_grid');
  select count(*) into v_w from public.workout_releases;
  select count(*) into v_p from public.program_releases;
  select count(*) into v_d from public.program_days;

  -- The DR12 shape under a grid listing, or with no listing at all, is still refused (grid rule).
  v_short := jsonb_set(jsonb_set(v_grid, '{release_id}', to_jsonb(gen_random_uuid())), '{days}', tests.sw_days(array[7, 7, 7, 5], 't368-workout'));
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$, tests.sw_payload(v_workout, v_short)), c_err,
    'T-368 a week_grid programme with a short last week (7/7/7/5) is refused');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb, true)$q$, tests.sw_payload(v_workout, v_short)), c_err,
    'T-368 the dry run refuses it too');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$,
      tests.sw_payload(v_workout, tests.sw_entry('t368-grid', 't368-workout', array[6, 6, 6, 6, 2], 5))), c_err,
    'T-368 the 30-day shape (6/6/6/6/2, sessions_per_week 5) under a week_grid listing is refused');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$,
      tests.sw_payload(v_workout, tests.sw_entry('t368-unlisted', 't368-workout', array[6, 6, 6, 6, 2], 5))), c_err,
    'T-368 the same shape for a programme with no listing is refused');

  -- A day list must still satisfy rule 3 and the position rules.
  v_short := jsonb_set(jsonb_set(v_list, '{release_id}', to_jsonb(gen_random_uuid())), '{days}', tests.sw_days(array[6, 6, 6, 6, 2], 't368-workout'));
  return next lives_ok(format($q$select tests.sw_import(%L::jsonb, true)$q$, tests.sw_payload(v_workout, jsonb_set(v_short, '{sessions_per_week}', '5'::jsonb))),
    'T-368 control: the day list with sessions_per_week 5 passes');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$, tests.sw_payload(v_workout, jsonb_set(v_short, '{sessions_per_week}', '6'::jsonb))), c_err,
    'T-368 a day list whose sessions_per_week (6) is not 26 / 5 rounded is refused');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$, tests.sw_payload(v_workout, jsonb_set(v_short, '{sessions_per_week}', '4'::jsonb))), c_err,
    'T-368 a day list with sessions_per_week 4 is refused');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$,
      tests.sw_payload(v_workout, jsonb_set(tests.sw_entry('t368-list', 't368-workout', array[6, 6, 6, 6, 2, 0], 4), '{program_id}', v_list -> 'program_id'))), c_err,
    'T-368 a day list whose last week is empty (duration_weeks 6 for a 30-day span) is refused');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$,
      tests.sw_payload(v_workout, jsonb_set(jsonb_set(v_short, '{sessions_per_week}', '5'::jsonb), '{days,25,week_number}', '6'::jsonb))), c_err,
    'T-368 a day-list day beyond duration_weeks is refused');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb)$q$,
      tests.sw_payload(v_workout, jsonb_set(jsonb_set(v_short, '{sessions_per_week}', '5'::jsonb), '{days,25,day_number}', '1'::jsonb))), c_err,
    'T-368 two day-list days on one position are refused');

  return next is((select count(*) from public.workout_releases), v_w, 'T-368 no refused payload wrote a workout release');
  return next is((select count(*) from public.program_releases), v_p, 'T-368 no refused payload wrote a programme release');
  return next is((select count(*) from public.program_days), v_d, 'T-368 no refused payload wrote a programme day');
end $$;

-- T-369: the style comes from the listing row, unlisted or not, and changing it is loud ----------------------------------
create or replace function tests.test_t369_style_from_listing() returns setof text language plpgsql as $$
declare
  v_workout jsonb := tests.workout_entry('t369-workout');
  v_v1 jsonb := tests.sw_entry('t369-list', 't369-workout', array[6, 6, 6, 6, 6], 6);
  v_v2 jsonb;
begin
  perform tests.sw_import(tests.sw_payload(v_workout, v_v1), false, false);
  perform tests.sw_list('t369-list', 'day_list');
  update public.program_listings set unlisted_at = now()
  where program_id = (select id from public.programs where slug = 't369-list');
  v_v2 := jsonb_set(jsonb_set(jsonb_set(v_v1, '{release_id}', to_jsonb(gen_random_uuid())),
            '{sessions_per_week}', '5'::jsonb), '{days}', tests.sw_days(array[6, 6, 6, 6, 2], 't369-workout'));
  return next is(tests.sw_import(tests.sw_payload(v_workout, v_v2), false, true),
    'workouts created=0 updated=0 skipped=1; programs created=0 updated=1 skipped=0; blocked=0',
    'T-369 an unlisted day_list row still makes the programme a day list (the style is the programme''s shape)');

  -- A later listing import that turns the programme into a grid makes every replay of its release refuse, loudly.
  update public.program_listings set map_style = 'week_grid'
  where program_id = (select id from public.programs where slug = 't369-list');
  return next throws_like(format($q$select tests.sw_import(%L::jsonb, true)$q$, tests.sw_payload(v_workout, v_v2)),
    'CONTENT_IMPORT_INVALID: programs with an invalid schedule: t369-list%',
    'T-369 after the listing becomes week_grid, replaying the short-week release is refused and names it');
  return next is((select count(*) from public.program_releases r join public.programs p on p.id = r.program_id where p.slug = 't369-list'), 2::bigint,
    'T-369 the refusal wrote nothing; the published release stays');
end $$;
