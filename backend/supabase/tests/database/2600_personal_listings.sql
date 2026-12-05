-- Covers: T-338 to T-342 (PI1a, RFC-0010 §G.1 on RFC-0009 §C.3.3, migration 20261029230001; D-056, D-057).
-- Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Runs as postgres unless a test switches role.
-- The personal-plan listing markers: the columns and their checks, the M5 family key that ignores marked rows
-- (CNT5d-F04), the import of marked entries, its refusals, and the reads (catalog and search exclude marked rows; the
-- "Customised for you" lookup finds exactly one). Helpers are plpgsql and use 2400's `tests.cp_*` (loaded earlier).

-- Helpers ------------------------------------------------------------------------------------------------------------
-- One listing entry; markers only when p_personal is true (the template's own level and focus, as authored).
create or replace function tests.pl_entry(p_program text, p_family text, p_level text, p_focus text, p_sort integer,
  p_personal boolean default true) returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('program', p_program, 'family_key', p_family, 'level', p_level, 'focus', p_focus,
    'map_style', 'week_grid', 'sort_order', p_sort)
    || case when p_personal then jsonb_build_object('personal_level', p_level, 'personal_focus', p_focus) else '{}'::jsonb end;
end $$;

-- The four beginner templates (one family, one level: what M5's key refused) and one ordinary challenge.
create or replace function tests.pl_payload() returns jsonb language plpgsql as $$
begin
  return jsonb_build_object('listings', jsonb_build_array(
    tests.pl_entry('full-body-challenge', 'full-body-challenge', 'beginner', 'full_body', 1, false),
    tests.pl_entry('personal-plan-beginner-full-body', 'personal-plan', 'beginner', 'full_body', 27),
    tests.pl_entry('personal-plan-beginner-core', 'personal-plan', 'beginner', 'core', 28),
    tests.pl_entry('personal-plan-beginner-upper-body', 'personal-plan', 'beginner', 'upper_body', 29),
    tests.pl_entry('personal-plan-beginner-lower-body', 'personal-plan', 'beginner', 'lower_body', 30)));
end $$;

create or replace function tests.pl_program(p_slug text) returns uuid language sql stable as $$
  select id from public.programs where slug = p_slug
$$;

create or replace function tests.pl_insert_sql(p_slug text, p_family text, p_level text, p_focus text, p_sort integer,
  p_plevel text, p_pfocus text) returns text language plpgsql as $$
begin
  return format('insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order, '
    'personal_level, personal_focus) values (%L, %L, %L, %L, ''week_grid'', %s, %L, %L)',
    tests.pl_program(p_slug), p_family, p_level, p_focus, p_sort, p_plevel, p_pfocus);
end $$;

-- T-338: the columns, the both-or-neither check and the keys ------------------------------------------------------------
create or replace function tests.test_t338_personal_marker_schema() returns setof text language plpgsql as $$
begin
  return next col_type_is('public', 'program_listings', 'personal_level', 'fitness_level', 'T-338 personal_level is a fitness_level');
  return next col_type_is('public', 'program_listings', 'personal_focus', 'workout_focus', 'T-338 personal_focus is a workout_focus');
  return next col_is_null('public', 'program_listings', 'personal_level', 'T-338 personal_level is nullable');
  return next col_is_null('public', 'program_listings', 'personal_focus', 'T-338 personal_focus is nullable');
  return next is((select pg_get_constraintdef(oid) from pg_constraint
                  where conrelid = 'public.program_listings'::regclass and conname = 'program_listings_personal_key'),
    'UNIQUE (personal_level, personal_focus) DEFERRABLE', 'T-338 unique (personal_level, personal_focus), deferrable');
  return next is((select contype::text || ' ' || pg_get_constraintdef(oid) from pg_constraint
                  where conrelid = 'public.program_listings'::regclass and conname = 'program_listings_family_level_key'),
    'x EXCLUDE USING btree (family_key WITH =, level WITH =) WHERE ((personal_level IS NULL)) DEFERRABLE',
    'T-338 the M5 family key ignores marked rows and stays deferrable (CNT5d-F04)');
end $$;

-- T-339: table constraints (positive and negative) -------------------------------------------------------------------
create or replace function tests.test_t339_personal_marker_constraints() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  return next throws_ok(tests.pl_insert_sql('personal-plan-beginner-core', 'personal-plan', 'beginner', 'core', 28, 'beginner', null),
    '23514', null, 'T-339 a level without a focus is refused');
  return next throws_ok(tests.pl_insert_sql('personal-plan-beginner-core', 'personal-plan', 'beginner', 'core', 28, null, 'core'),
    '23514', null, 'T-339 a focus without a level is refused');
  return next lives_ok(tests.pl_insert_sql('personal-plan-beginner-core', 'personal-plan', 'beginner', 'core', 28, 'beginner', 'core'),
    'T-339 a marked template is accepted');
  return next lives_ok(tests.pl_insert_sql('personal-plan-beginner-upper-body', 'personal-plan', 'beginner', 'upper_body', 29, 'beginner', 'upper_body'),
    'T-339 a second marked template shares the family level');
  return next throws_ok(tests.pl_insert_sql('personal-plan-beginner-lower-body', 'personal-plan', 'beginner', 'lower_body', 30, 'beginner', 'core'),
    '23505', null, 'T-339 two templates cannot share a (personal_level, personal_focus) pair');
  return next lives_ok(tests.pl_insert_sql('full-body-challenge', 'personal-plan', 'beginner', 'full_body', 1, null, null),
    'T-339 one unmarked row may share a family level with marked rows');
  return next throws_ok(tests.pl_insert_sql('lower-body-challenge', 'personal-plan', 'beginner', 'lower_body', 2, null, null),
    '23P01', null, 'T-339 two unmarked rows still cannot share a family level');
end $$;

-- T-340: the import of marked entries -----------------------------------------------------------------------------------
create or replace function tests.test_t340_personal_marker_import() returns setof text language plpgsql as $$
declare
  v_payload jsonb := tests.pl_payload();
begin
  perform tests.cp_clear_curation();
  return next is(tests.cp_import_program_listings(v_payload, true), 'programme listings created=5 updated=0 skipped=0 unlisted=0',
    'T-340 the dry run plans five creates, four templates in one family level');
  return next is((select count(*) from public.program_listings), 0::bigint, 'T-340 the dry run wrote nothing');
  return next is(tests.cp_import_program_listings(v_payload), 'programme listings created=5 updated=0 skipped=0 unlisted=0',
    'T-340 the real run creates five rows');
  return next is((select string_agg(personal_level || '/' || personal_focus, ',' order by sort_order)
                  from public.program_listings where personal_level is not null),
    'beginner/full_body,beginner/core,beginner/upper_body,beginner/lower_body', 'T-340 the markers are stored');
  return next is((select personal_level is null and personal_focus is null from public.program_listings
                  where program_id = tests.pl_program('full-body-challenge')), true, 'T-340 an entry without markers stores none');
  return next is(tests.cp_import_program_listings(v_payload), 'programme listings created=0 updated=0 skipped=5 unlisted=0',
    'T-340 the replay is skipped');
  -- Swap two pairs (deferred key) and drop the markers of a third: three updates.
  v_payload := jsonb_set(jsonb_set(v_payload, '{listings,1,personal_focus}', '"core"'), '{listings,2,personal_focus}', '"full_body"');
  v_payload := jsonb_set(v_payload, '{listings,4}', (v_payload #> '{listings,4}') - 'personal_level' - 'personal_focus');
  return next is(tests.cp_import_program_listings(v_payload), 'programme listings created=0 updated=3 skipped=2 unlisted=0',
    'T-340 a marker swap and a marker removal are updates');
  return next is((select personal_focus::text from public.program_listings where program_id = tests.pl_program('personal-plan-beginner-full-body')),
    'core', 'T-340 the swapped marker is stored');
end $$;

-- T-341: import refusals ------------------------------------------------------------------------------------------------
create or replace function tests.test_t341_personal_marker_refusals() returns setof text language plpgsql as $$
declare
  v_one jsonb := tests.pl_entry('personal-plan-beginner-core', 'personal-plan', 'beginner', 'core', 28);
  v_two jsonb := tests.pl_entry('personal-plan-beginner-upper-body', 'personal-plan', 'beginner', 'upper_body', 29);
begin
  perform tests.cp_clear_curation();
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(v_one - 'personal_focus'))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-341 a level marker without a focus marker is refused');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{personal_level}', 'null')))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-341 a null level marker beside a focus marker is refused');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{personal_focus}', '"arms"')))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-341 an unknown focus marker is refused');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(jsonb_set(v_one, '{personal_level}', '"expert"')))),
    '%CONTENT_IMPORT_INVALID: malformed programme listing entries%', 'T-341 an unknown level marker is refused');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(v_one, jsonb_set(v_two, '{personal_focus}', '"core"')))),
    '%duplicate programme, position or family level, or personal marker%: personal beginner/core', 'T-341 two templates cannot share a pair');
  return next throws_like(format('select tests.cp_import_program_listings(%L, true)',
      jsonb_build_object('listings', jsonb_build_array(v_one - 'personal_level' - 'personal_focus', v_two - 'personal_level' - 'personal_focus'))),
    '%duplicate programme, position or family level%: family/level personal-plan/beginner', 'T-341 unmarked entries still cannot share a family level');
  return next is((select count(*) from public.program_listings), 0::bigint, 'T-341 nothing was written');
end $$;

-- T-342: reads: the catalog and search exclude marked rows; the lookup finds one; no client write ---------------------
create or replace function tests.test_t342_personal_marker_reads() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  perform tests.cp_import_program_listings(tests.pl_payload());
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.program_listings), 5::bigint, 'T-342 authenticated reads every listed row');
  return next is((select string_agg(family_key, ',' order by sort_order) from public.program_listings where personal_level is null),
    'full-body-challenge', 'T-342 the challenge catalog read (personal_level=is.null) excludes the templates');
  return next is((select count(*) from public.program_releases r join public.program_listings l on l.program_id = r.program_id
                  where r.status = 'published' and l.personal_level is null),
    1::bigint, 'T-342 the programme search read (listed, unmarked) excludes the templates');
  return next is((select string_agg(p.slug, ',') from public.program_listings l join public.programs p on p.id = l.program_id
                  where l.personal_level = 'beginner' and l.personal_focus = 'core'),
    'personal-plan-beginner-core', 'T-342 the "Customised for you" lookup finds exactly one template');
  return next is((select count(*) from public.program_listings where personal_level = 'advanced' and personal_focus = 'core'),
    0::bigint, 'T-342 a pair with no listed template finds none (PLN1 falls back)');
  return next throws_ok('update public.program_listings set personal_level = null, personal_focus = null', '42501', null,
    'T-342 authenticated cannot clear the markers');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.program_listings where personal_level is not null', '42501', null,
    'T-342 anon is denied');
  perform tests.as_postgres();
  update public.program_listings set unlisted_at = now() where program_id = tests.pl_program('personal-plan-beginner-core');
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.program_listings where personal_level = 'beginner' and personal_focus = 'core'),
    0::bigint, 'T-342 an unlisted template is not found');
  perform tests.as_postgres();
end $$;
