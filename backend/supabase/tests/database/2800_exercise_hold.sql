-- Covers: T-344 to T-346 (CNT8, D-058 RFC-0009 amendment, migration 20261030140001). Runs as postgres unless a test
-- switches role. Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Uses 800's `tests.content_manifest()` and
-- 2300's `tests.v2_entry()` and `tests.published_exercise()` (loaded earlier).
-- The stored `exercise_releases.hold`: the column and its backfill, the import and fingerprint, and the read.

-- T-344: the column, the backfill and the release guard ---------------------------------------------------------------
create or replace function tests.test_t344_hold_column_and_backfill() returns setof text language plpgsql as $$
declare
  v_rel uuid := tests.published_exercise('wall-sit');
begin
  return next is((select data_type || '/' || is_nullable || '/' || column_default from information_schema.columns
    where table_schema = 'public' and table_name = 'exercise_releases' and column_name = 'hold'),
    'boolean/NO/false', 'T-344 exercise_releases.hold is boolean not null default false');
  return next is((select count(*) from public.exercise_releases r where r.status = 'published' and r.hold),
    tests.expected_hold_exercises(), 'T-344 the published static holds equal the hold entries of seed 010');
  return next is((select string_agg(x.slug || ':' || r.hold, ',' order by x.slug)
    from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
    where r.status = 'published' and x.slug in ('wall-sit', 'side-plank', 'childs-pose', 'pelvic-floor-contraction', 'bodyweight-squat')),
    'bodyweight-squat:false,childs-pose:true,pelvic-floor-contraction:false,side-plank:true,wall-sit:true',
    'T-344 holds and stretches are true; repetitions (including the 5-second squeeze of ex-1051) are false');
  return next is((private.exercise_release_canonical(v_rel) #> '{tags,hold}'), 'true'::jsonb,
    'T-344 the release fingerprint carries hold');
  return next throws_like(format('update public.exercise_releases set hold = false where id = %L', v_rel),
    '%RELEASE_IMMUTABLE%', 'T-344 a published release''s hold cannot change (the release guard)');
  return next is((select hold from public.exercise_releases where id = v_rel), true, 'T-344 the flag is unchanged');
end $$;

-- T-345: the import writes hold, and hold is part of the fingerprint --------------------------------------------------
create or replace function tests.test_t345_hold_import_and_fingerprint() returns setof text language plpgsql as $$
declare
  v_hold jsonb := tests.v2_entry('t345-hold') || '{"hold": true}'::jsonb;
  v_reps jsonb := tests.v2_entry('t345-reps');
  v_rel uuid;
  v_summary text;
begin
  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(), jsonb_build_array(v_hold, v_reps), false, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=2 updated=0 skipped=0 blocked=0 variant=placeholder', 'T-345 a hold entry and an entry without hold are created');
  v_rel := tests.published_exercise('t345-hold');
  return next is((select hold from public.exercise_releases where id = v_rel), true, 'T-345 hold: true is stored');
  return next is((select hold from public.exercise_releases where id = tests.published_exercise('t345-reps')), false,
    'T-345 an entry that does not state hold is stored as false');

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(),
    jsonb_build_array(v_hold, v_reps || '{"hold": false}'::jsonb), false, false)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=0 updated=0 skipped=2 blocked=0 variant=placeholder',
    'T-345 the replay is skipped, and an absent hold equals hold: false');

  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_hold || '{"hold": false}'::jsonb, v_reps)),
    'CONTENT_IMPORT_BLOCKED%', 'T-345 a changed hold is part of the fingerprint');
  return next throws_like(format($q$select private.import_exercise_catalog(tests.content_manifest(), %L::jsonb)$q$,
      jsonb_build_array(v_hold, v_reps || '{"hold": "yes"}'::jsonb)),
    'CONTENT_IMPORT_INVALID: entries with missing or invalid tags%', 'T-345 a hold that is not a boolean is refused');

  select detail into v_summary from private.import_exercise_catalog(tests.content_manifest(),
    jsonb_build_array(v_hold || '{"hold": false}'::jsonb, v_reps), false, true)
  where scope = 'summary' and item = 'plan';
  return next is(v_summary, 'created=0 updated=1 skipped=1 blocked=0 variant=placeholder', 'T-345 allow_new_release supersedes only the changed entry');
  return next is((select hold::text || '/' || release_number from public.exercise_releases where id = tests.published_exercise('t345-hold')),
    'false/2', 'T-345 release 2 carries the new flag');
  return next is((select hold::text || '/' || status::text from public.exercise_releases where id = v_rel), 'true/retired',
    'T-345 the retired release keeps its flag');
end $$;

-- T-346: the catalog read (data-access 1.11.0) -------------------------------------------------------------------------
create or replace function tests.test_t346_hold_read() returns setof text language plpgsql as $$
declare
  v_user uuid := '00000000-0000-4000-8000-000000346001';
begin
  perform tests.create_user(v_user, 't346@example.test');
  perform tests.as_user(v_user);
  return next is((select count(*) from public.exercise_releases where status = 'published' and hold),
    tests.expected_hold_exercises(), 'T-346 authenticated reads hold on every published release');
  return next is((select hold from public.exercise_releases where id = tests.published_exercise('plank')), true,
    'T-346 authenticated reads plank as a hold');
  return next throws_like($q$update public.exercise_releases set hold = true where status = 'published'$q$,
    '%permission denied%', 'T-346 authenticated cannot write hold');
  perform tests.as_anon();
  return next throws_like($q$select hold from public.exercise_releases limit 1$q$,
    '%permission denied%', 'T-346 anon cannot read exercise_releases');
  perform tests.as_postgres();
end $$;
