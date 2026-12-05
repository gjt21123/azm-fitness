-- DR13 (DR12-F01), RFC-0011 §E.3 rule 3 (D-061): the programme import accepts a short last week for day-list programmes.
--
-- private.import_program_catalog()'s schedule precondition required every week to carry exactly sessions_per_week days.
-- RFC-0011 §E.3 makes a 30-day list span 30 numbered days, so its fifth week holds two days (weeks 6/6/6/6/2 with
-- sessions_per_week 5 for DR12's `dr12b` releases), which that rule refused with CONTENT_IMPORT_INVALID.
--
-- The new rule, chosen per programme by its curation row (`public.program_listings.map_style`, keyed by programme
-- identity, so a re-release of a listed programme keeps its style):
--   * `day_list`: the last week (duration_weeks) carries at least one day, and sessions_per_week equals the number of
--     days divided by duration_weeks, rounded half away from zero (JavaScript's Math.round for these positive values);
--   * anything else (`week_grid`, or a programme with no listing yet): unchanged, every week carries exactly
--     sessions_per_week days, so a grid with a short week is still refused.
-- Days still resolve to a payload workout, sit inside 1..duration_weeks and days 1..7, at distinct positions. Every
-- release already published passes the new rule (equal weeks imply both day-list conditions), so a replay stays
-- `skipped`. backend/scripts/programs.mjs (`loadContent`) mirrors the rule from program-listings.v1.json.
--
-- Only the schedule block of the 20261029180004 body (CNT3a) changes; the signature, `security invoker`,
-- `search_path`, report rows and every other precondition are byte-identical. No table, policy, grant or contract
-- change. Seed/fixture impact: none by itself; DR12's `dr12b` shard can be rendered into seed 020.
--
-- Rollback/forward fix: a corrective migration that restores the 20261029180004 body (the schedule block without the
-- `case`). Releases imported under the new rule stay valid data; they are superseded by a new release if needed.

-- The 20261029180004 (CNT3a) body with the day-list schedule rule.
create or replace function private.import_program_catalog(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false,
  p_allow_new_release boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_workouts jsonb;
  v_programs jsonb;
  v_entry jsonb;
  v_block jsonb;
  v_item jsonb;
  v_day jsonb;
  v_step jsonb;
  v_actor text;
  v_change_note text;
  v_bad text;
  v_slug text;
  v_identity uuid;
  v_release_id uuid;
  v_release_number integer;
  v_current uuid;
  v_current_fp text;
  v_desired_fp text;
  v_block_id uuid;
  v_item_id uuid;
  v_day_id uuid;
  v_ref uuid;
  v_wfp jsonb := '{}'::jsonb;
  v_wplan jsonb := '[]'::jsonb;
  v_pplan jsonb := '[]'::jsonb;
  v_blocked text[] := '{}'::text[];
  v_wcreated integer := 0;
  v_wupdated integer := 0;
  v_wskipped integer := 0;
  v_pcreated integer := 0;
  v_pupdated integer := 0;
  v_pskipped integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object'
     or jsonb_typeof(p_payload -> 'workouts') <> 'array' or jsonb_typeof(p_payload -> 'programs') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with workouts and programs arrays are required';
  end if;
  v_workouts := p_payload -> 'workouts';
  v_programs := p_payload -> 'programs';
  if jsonb_array_length(v_workouts) = 0 then
    raise exception 'CONTENT_IMPORT_INVALID: the workouts payload is empty';
  end if;
  if not has_table_privilege(current_user, 'public.workout_releases', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write content; run the import as postgres (S04-D02)', current_user;
  end if;

  v_actor := coalesce(p_manifest ->> 'published_by', current_user);
  v_change_note := p_manifest ->> 'change_note';

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('content_version=%s, workouts=%s, programs=%s, dry_run=%s, allow_new_release=%s',
                   p_manifest ->> 'content_version', jsonb_array_length(v_workouts), jsonb_array_length(v_programs),
                   p_dry_run, p_allow_new_release);
  return next;

  -- Uniqueness inside the payload.
  select string_agg(d.dup, ', ') into v_bad from (
    select 'workout slug ' || (e ->> 'slug') as dup from jsonb_array_elements(v_workouts) e group by 1 having count(*) > 1
    union all
    select 'workout_id ' || (e ->> 'workout_id') from jsonb_array_elements(v_workouts) e group by 1 having count(*) > 1
    union all
    select 'workout release_id ' || (e ->> 'release_id') from jsonb_array_elements(v_workouts) e group by 1 having count(*) > 1
    union all
    select 'block id ' || (b ->> 'id')
    from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b group by 1 having count(*) > 1
    union all
    select 'item id ' || (i ->> 'id')
    from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
    group by 1 having count(*) > 1
    union all
    select 'program slug ' || (e ->> 'slug') from jsonb_array_elements(v_programs) e group by 1 having count(*) > 1
    union all
    select 'program_id ' || (e ->> 'program_id') from jsonb_array_elements(v_programs) e group by 1 having count(*) > 1
    union all
    select 'program release_id ' || (e ->> 'release_id') from jsonb_array_elements(v_programs) e group by 1 having count(*) > 1
    union all
    select 'day id ' || (d ->> 'id')
    from jsonb_array_elements(v_programs) e, lateral jsonb_array_elements(e -> 'days') d group by 1 having count(*) > 1
  ) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate payload keys: %', v_bad;
  end if;
  item := 'payload_unique'; detail := 'slugs, identity ids, release ids, block ids, item ids and day ids are unique'; return next;

  -- Both approved locales (D-003; also a publish precondition).
  select string_agg(s.e ->> 'slug', ', ') into v_bad
  from (select e from jsonb_array_elements(v_workouts) e union all select e from jsonb_array_elements(v_programs) e) s
  where not (s.e -> 'translations' ? 'ar' and s.e -> 'translations' ? 'en');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: entries without both locales: %', v_bad;
  end if;
  item := 'translations_ar_en'; detail := 'every workout and program carries ar and en'; return next;

  -- Every item names an exercise that has a published release right now.
  select string_agg(distinct i ->> 'exercise', ', ') into v_bad
  from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
  where not exists (
    select 1 from public.exercise_releases er join public.exercises x on x.id = er.exercise_id
    where x.slug = i ->> 'exercise' and er.status = 'published');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: exercises without a published release: %', v_bad;
  end if;
  item := 'exercises_published'; detail := 'every item resolves to a published exercise release'; return next;

  -- Block and item rules, checked up front so the report names the workout rather than a constraint.
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_workouts) e
  where jsonb_typeof(e -> 'blocks') <> 'array' or jsonb_array_length(e -> 'blocks') = 0
     or exists (
       select 1 from jsonb_array_elements(e -> 'blocks') b
       where jsonb_typeof(b -> 'items') <> 'array' or jsonb_array_length(b -> 'items') = 0
          or (b ->> 'sort_order')::integer < 1
          or (b ->> 'rounds')::integer < 1
          or ((b ->> 'rounds')::integer > 1 and b ->> 'block_kind' <> 'circuit')
          or (b ->> 'rest_between_rounds_seconds')::integer < 0
          or exists (
            select 1 from jsonb_array_elements(b -> 'items') i
            where (i ->> 'sort_order')::integer < 1
               or (i ->> 'target_min')::numeric < 0
               or ((i ->> 'target_max') is not null and (i ->> 'target_max')::numeric < (i ->> 'target_min')::numeric)
               or (i ->> 'sets')::integer < 1
               or (i ->> 'rest_seconds')::integer < 0));
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: workouts breaking the block or item rules: %', v_bad;
  end if;
  item := 'block_rules'; detail := 'every block has items, rounds > 1 only for circuits, targets and sets are sane'; return next;

  -- RFC-0001 §D: optional per_side, per_side_override and target_rpe on items. A stated per_side that differs
  -- from the exercise's published per_side needs per_side_override (alternating prescriptions are deliberate).
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
  where coalesce(jsonb_typeof(i -> 'per_side'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(i -> 'per_side_override'), 'null') not in ('null', 'boolean')
     or coalesce(jsonb_typeof(i -> 'target_rpe'), 'null') not in ('null', 'number')
     or case when jsonb_typeof(i -> 'target_rpe') = 'number'
             then (i ->> 'target_rpe')::numeric <> trunc((i ->> 'target_rpe')::numeric)
                  or (i ->> 'target_rpe')::numeric not between 1 and 10
             else false end;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: workouts with an invalid per_side, per_side_override or target_rpe (an integer 1..10 or null): %', v_bad;
  end if;
  select string_agg(distinct (e ->> 'slug') || ' item ' || (b ->> 'sort_order') || '.' || (i ->> 'sort_order') || ' ' || (i ->> 'exercise'), ', ')
  into v_bad
  from jsonb_array_elements(v_workouts) e, lateral jsonb_array_elements(e -> 'blocks') b, lateral jsonb_array_elements(b -> 'items') i
  join public.exercises x on x.slug = i ->> 'exercise'
  join public.exercise_releases er on er.exercise_id = x.id and er.status = 'published'
  where case when jsonb_typeof(i -> 'per_side') = 'boolean' then (i ->> 'per_side')::boolean <> er.per_side else false end
    and not coalesce((i ->> 'per_side_override')::boolean, false);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: items whose per_side differs from their exercise without per_side_override: %', v_bad;
  end if;
  item := 'item_per_side_rpe';
  detail := 'per_side matches the exercise or names per_side_override; target_rpe is null or 1..10'; return next;

  -- Goal codes are not invented by an import (S04-D18).
  select string_agg(distinct e ->> 'goal', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where not exists (select 1 from public.goals g where g.code = e ->> 'goal' and g.is_active);
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: goal codes %', v_bad;
  end if;
  item := 'goal_codes'; detail := 'every program goal exists and is active'; return next;

  -- An entitlement requirement is optional; when present it names an existing, active definition
  -- (ADR-0005: an import never invents an entitlement).
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where coalesce(jsonb_typeof(e -> 'entitlement'), 'null') not in ('null', 'string');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: programs whose entitlement is not null or a key: %', v_bad;
  end if;
  select string_agg(distinct e ->> 'entitlement', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where e ->> 'entitlement' is not null
    and not exists (select 1 from public.entitlement_definitions d where d.key = e ->> 'entitlement' and d.is_active);
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: entitlement keys %', v_bad;
  end if;
  item := 'entitlements';
  detail := format('every program entitlement is absent or an active definition; gated=%s',
                   (select count(*) from jsonb_array_elements(v_programs) e where e ->> 'entitlement' is not null));
  return next;

  -- Schedule: days resolve inside the payload, sit inside the duration, at distinct positions. A grid (any programme
  -- without a `day_list` listing) carries exactly sessions_per_week days every week. DR13 (RFC-0011 §E.3 rule 3): a
  -- programme whose listing says `day_list` instead has a workout day in its last week (duration_weeks is the span's
  -- weeks) and sessions_per_week = days / duration_weeks rounded, so a 30-day list may end on a two-day fifth week.
  select string_agg(distinct e ->> 'slug', ', ') into v_bad
  from jsonb_array_elements(v_programs) e
  where jsonb_typeof(e -> 'days') <> 'array' or jsonb_array_length(e -> 'days') = 0
     or exists (
       select 1 from jsonb_array_elements(e -> 'days') d
       where not exists (select 1 from jsonb_array_elements(v_workouts) w where w ->> 'slug' = d ->> 'workout')
          or (d ->> 'week_number')::integer < 1
          or (d ->> 'week_number')::integer > (e ->> 'duration_weeks')::integer
          or (d ->> 'day_number')::integer not between 1 and 7)
     or exists (
       select 1 from jsonb_array_elements(e -> 'days') d
       group by d ->> 'week_number', d ->> 'day_number' having count(*) > 1)
     or case
          when exists (select 1 from public.program_listings l join public.programs p on p.id = l.program_id
                       where p.slug = e ->> 'slug' and l.map_style = 'day_list')
          then not exists (
                 select 1 from jsonb_array_elements(e -> 'days') d
                 where (d ->> 'week_number')::integer = (e ->> 'duration_weeks')::integer)
               or round((select count(*) from jsonb_array_elements(e -> 'days') d)::numeric
                        / nullif((e ->> 'duration_weeks')::integer, 0)) <> (e ->> 'sessions_per_week')::integer
          else exists (
                 select 1 from generate_series(1, (e ->> 'duration_weeks')::integer) wk
                 where (select count(*) from jsonb_array_elements(e -> 'days') d where (d ->> 'week_number')::integer = wk)
                       <> (e ->> 'sessions_per_week')::integer)
        end;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: programs with an invalid schedule: %', v_bad;
  end if;
  item := 'schedule';
  detail := 'every day resolves to a payload workout, sits inside the duration, and every week carries sessions_per_week days '
            '(a day list: its last week has a day and sessions_per_week is days / weeks, rounded)';
  return next;

  -- Plan workouts: decide per entry, write nothing.
  for v_entry in select value from jsonb_array_elements(v_workouts) loop
    v_slug := v_entry ->> 'slug';
    v_desired_fp := md5(private.workout_payload_canonical(v_entry)::text);
    v_wfp := v_wfp || jsonb_build_object(v_slug, v_desired_fp);

    select w.id into v_identity from public.workouts w where w.slug = v_slug;
    if v_identity is null then
      v_identity := (v_entry ->> 'workout_id')::uuid;
      if exists (select 1 from public.workouts w where w.id = v_identity) then
        v_identity := gen_random_uuid();
      end if;
    end if;

    scope := 'workout'; item := v_slug;
    if exists (select 1 from public.workout_releases r where r.workout_id = v_identity and r.status = 'draft') then
      v_blocked := v_blocked || v_slug;
      action := 'blocked'; detail := 'a draft release already exists; finish or delete it before importing';
      return next;
      continue;
    end if;

    select r.id into v_current from public.workout_releases r where r.workout_id = v_identity and r.status = 'published';
    v_current_fp := case when v_current is null then null else md5(private.workout_release_canonical(v_current)::text) end;

    if v_current is null then
      v_wplan := v_wplan || jsonb_build_object('slug', v_slug, 'identity', v_identity);
      v_wcreated := v_wcreated + 1;
      action := 'created'; detail := format('new release, fingerprint %s', left(v_desired_fp, 12));
    elsif v_current_fp = v_desired_fp then
      v_wskipped := v_wskipped + 1;
      action := 'skipped';
      detail := format('published release %s already matches fingerprint %s', v_current, left(v_desired_fp, 12));
    elsif p_allow_new_release then
      -- A published program that schedules this workout must be in the payload, so it is superseded too.
      select string_agg(distinct p.slug, ', ') into v_bad
      from public.program_days d
      join public.program_releases pr on pr.id = d.program_release_id and pr.status = 'published'
      join public.programs p on p.id = pr.program_id
      where d.workout_release_id = v_current
        and not exists (select 1 from jsonb_array_elements(v_programs) pe where pe ->> 'slug' = p.slug);
      if v_bad is not null then
        v_blocked := v_blocked || v_slug;
        action := 'blocked';
        detail := format('published program(s) %s schedule release %s and are not in the payload; include them so they are superseded too', v_bad, v_current);
      else
        v_wplan := v_wplan || jsonb_build_object('slug', v_slug, 'identity', v_identity, 'supersede', v_current);
        v_wupdated := v_wupdated + 1;
        action := 'updated';
        detail := format('release %s is retired and superseded (%s -> %s)', v_current, left(v_current_fp, 12), left(v_desired_fp, 12));
      end if;
    else
      v_blocked := v_blocked || v_slug;
      action := 'blocked';
      detail := format('published release %s differs (%s -> %s); rerun with p_allow_new_release => true',
                       v_current, left(v_current_fp, 12), left(v_desired_fp, 12));
    end if;
    return next;
  end loop;

  -- Plan programs. The fingerprint carries every scheduled workout's fingerprint, so a changed
  -- workout changes the program as well, and the entitlement key when there is one (SE1b).
  for v_entry in select value from jsonb_array_elements(v_programs) loop
    v_slug := v_entry ->> 'slug';
    v_desired_fp := md5(private.program_payload_canonical(v_entry, v_wfp)::text);

    select p.id into v_identity from public.programs p where p.slug = v_slug;
    if v_identity is null then
      v_identity := (v_entry ->> 'program_id')::uuid;
      if exists (select 1 from public.programs p where p.id = v_identity) then
        v_identity := gen_random_uuid();
      end if;
    end if;

    scope := 'program'; item := v_slug;
    if exists (select 1 from public.program_releases r where r.program_id = v_identity and r.status = 'draft') then
      v_blocked := v_blocked || v_slug;
      action := 'blocked'; detail := 'a draft release already exists; finish or delete it before importing';
      return next;
      continue;
    end if;

    select r.id into v_current from public.program_releases r where r.program_id = v_identity and r.status = 'published';
    v_current_fp := case when v_current is null then null else md5(private.program_release_canonical(v_current)::text) end;

    if v_current is null then
      v_pplan := v_pplan || jsonb_build_object('slug', v_slug, 'identity', v_identity);
      v_pcreated := v_pcreated + 1;
      action := 'created';
      detail := format('new release, fingerprint %s, requires %s', left(v_desired_fp, 12), coalesce(v_entry ->> 'entitlement', 'nothing (free)'));
    elsif v_current_fp = v_desired_fp then
      v_pskipped := v_pskipped + 1;
      action := 'skipped';
      detail := format('published release %s already matches fingerprint %s', v_current, left(v_desired_fp, 12));
    elsif p_allow_new_release then
      v_pplan := v_pplan || jsonb_build_object('slug', v_slug, 'identity', v_identity, 'supersede', v_current);
      v_pupdated := v_pupdated + 1;
      action := 'updated';
      detail := format('release %s is retired and superseded (%s -> %s), new release requires %s; existing enrollments keep it',
                       v_current, left(v_current_fp, 12), left(v_desired_fp, 12), coalesce(v_entry ->> 'entitlement', 'nothing (free)'));
    else
      v_blocked := v_blocked || v_slug;
      action := 'blocked';
      detail := format('published release %s differs (%s -> %s); rerun with p_allow_new_release => true',
                       v_current, left(v_current_fp, 12), left(v_desired_fp, 12));
    end if;
    return next;
  end loop;

  scope := 'summary'; item := 'plan';
  action := case when p_dry_run then 'dry_run' else 'apply' end;
  detail := format('workouts created=%s updated=%s skipped=%s; programs created=%s updated=%s skipped=%s; blocked=%s',
                   v_wcreated, v_wupdated, v_wskipped, v_pcreated, v_pupdated, v_pskipped, cardinality(v_blocked));
  return next;

  if p_dry_run then
    return;
  end if;
  if cardinality(v_blocked) > 0 then
    raise exception 'CONTENT_IMPORT_BLOCKED: nothing was written; blocked entries: %', array_to_string(v_blocked, ', ');
  end if;
  if v_wcreated + v_wupdated + v_pcreated + v_pupdated = 0 then
    return;
  end if;

  -- Apply, phase 1: workouts. One draft release with every child row, then the guarded publish.
  for v_step in select value from jsonb_array_elements(v_wplan) loop
    v_slug := v_step ->> 'slug';
    v_identity := (v_step ->> 'identity')::uuid;
    select value into v_entry from jsonb_array_elements(v_workouts) where value ->> 'slug' = v_slug;

    if not exists (select 1 from public.workouts w where w.id = v_identity) then
      insert into public.workouts (id, slug) values (v_identity, v_slug);
    end if;
    if v_step ? 'supersede' then
      update public.workout_releases set status = 'retired' where id = (v_step ->> 'supersede')::uuid;
    end if;

    select coalesce(max(r.release_number), 0) + 1 into v_release_number
    from public.workout_releases r where r.workout_id = v_identity;
    v_release_id := (v_entry ->> 'release_id')::uuid;
    if exists (select 1 from public.workout_releases r where r.id = v_release_id) then
      v_release_id := gen_random_uuid();
    end if;

    insert into public.workout_releases (id, workout_id, release_number, estimated_duration_seconds, change_note)
    values (v_release_id, v_identity, v_release_number, (v_entry ->> 'estimated_duration_seconds')::integer, v_change_note);

    insert into public.workout_release_translations (
      workout_release_id, locale, title, notes,
      source_kind, source_reference, reviewed_by, reviewed_at, approved_by, approved_at)
    select v_release_id, t.key::public.locale_code, t.value ->> 'title', t.value ->> 'notes',
           (p_manifest ->> 'source_kind')::public.translation_source_kind,
           p_manifest ->> 'source_reference',
           p_manifest ->> 'reviewed_by', now(), p_manifest ->> 'approved_by', now()
    from jsonb_each(v_entry -> 'translations') t;

    for v_block in select value from jsonb_array_elements(v_entry -> 'blocks') loop
      v_block_id := (v_block ->> 'id')::uuid;
      if v_block_id is null or exists (select 1 from public.workout_blocks b where b.id = v_block_id) then
        v_block_id := gen_random_uuid();
      end if;
      insert into public.workout_blocks (id, workout_release_id, sort_order, block_kind, rounds, rest_between_rounds_seconds)
      values (v_block_id, v_release_id, (v_block ->> 'sort_order')::smallint, (v_block ->> 'block_kind')::public.block_kind,
              (v_block ->> 'rounds')::smallint, (v_block ->> 'rest_between_rounds_seconds')::integer);

      for v_item in select value from jsonb_array_elements(v_block -> 'items') loop
        v_item_id := (v_item ->> 'id')::uuid;
        if v_item_id is null or exists (select 1 from public.workout_items i where i.id = v_item_id) then
          v_item_id := gen_random_uuid();
        end if;
        select er.id into v_ref
        from public.exercise_releases er join public.exercises x on x.id = er.exercise_id
        where x.slug = v_item ->> 'exercise' and er.status = 'published';
        insert into public.workout_items (
          id, workout_block_id, sort_order, exercise_release_id, target_kind, target_min, target_max, sets, rest_seconds, tempo,
          per_side, target_rpe)
        values (
          v_item_id, v_block_id, (v_item ->> 'sort_order')::smallint, v_ref,
          (v_item ->> 'target_kind')::public.target_kind,
          (v_item ->> 'target_min')::numeric(8, 2), (v_item ->> 'target_max')::numeric(8, 2),
          (v_item ->> 'sets')::smallint, (v_item ->> 'rest_seconds')::integer, v_item ->> 'tempo',
          private.workout_item_per_side(v_item), (v_item ->> 'target_rpe')::smallint);
      end loop;
    end loop;

    update public.workout_releases
    set status = 'published', published_by = v_actor
    where id = v_release_id;
  end loop;

  -- Apply, phase 2: programs, whose days point at the workout releases published above or before.
  for v_step in select value from jsonb_array_elements(v_pplan) loop
    v_slug := v_step ->> 'slug';
    v_identity := (v_step ->> 'identity')::uuid;
    select value into v_entry from jsonb_array_elements(v_programs) where value ->> 'slug' = v_slug;

    if not exists (select 1 from public.programs p where p.id = v_identity) then
      insert into public.programs (id, slug) values (v_identity, v_slug);
    end if;
    if v_step ? 'supersede' then
      update public.program_releases set status = 'retired' where id = (v_step ->> 'supersede')::uuid;
    end if;

    select coalesce(max(r.release_number), 0) + 1 into v_release_number
    from public.program_releases r where r.program_id = v_identity;
    v_release_id := (v_entry ->> 'release_id')::uuid;
    if exists (select 1 from public.program_releases r where r.id = v_release_id) then
      v_release_id := gen_random_uuid();
    end if;

    insert into public.program_releases (id, program_id, release_number, goal_id, difficulty, duration_weeks, sessions_per_week, change_note)
    select v_release_id, v_identity, v_release_number, g.id, (v_entry ->> 'difficulty')::public.fitness_level,
           (v_entry ->> 'duration_weeks')::smallint, (v_entry ->> 'sessions_per_week')::smallint, v_change_note
    from public.goals g where g.code = v_entry ->> 'goal';

    insert into public.program_translations (
      program_release_id, locale, title, description,
      source_kind, source_reference, reviewed_by, reviewed_at, approved_by, approved_at)
    select v_release_id, t.key::public.locale_code, t.value ->> 'title', t.value ->> 'description',
           (p_manifest ->> 'source_kind')::public.translation_source_kind,
           p_manifest ->> 'source_reference',
           p_manifest ->> 'reviewed_by', now(), p_manifest ->> 'approved_by', now()
    from jsonb_each(v_entry -> 'translations') t;

    for v_day in select value from jsonb_array_elements(v_entry -> 'days') loop
      v_day_id := (v_day ->> 'id')::uuid;
      if v_day_id is null or exists (select 1 from public.program_days d where d.id = v_day_id) then
        v_day_id := gen_random_uuid();
      end if;
      select r.id into v_ref
      from public.workout_releases r join public.workouts w on w.id = r.workout_id
      where w.slug = v_day ->> 'workout' and r.status = 'published';
      insert into public.program_days (id, program_release_id, week_number, day_number, workout_release_id)
      values (v_day_id, v_release_id, (v_day ->> 'week_number')::smallint, (v_day ->> 'day_number')::smallint, v_ref);
    end loop;

    -- The requirement is a child of the draft, written before the publish (ADR-0009 §1); once the
    -- release is published the guard refuses any change to it.
    if v_entry ->> 'entitlement' is not null then
      insert into public.program_release_entitlements (program_release_id, entitlement_id)
      select v_release_id, d.id from public.entitlement_definitions d where d.key = v_entry ->> 'entitlement';
    end if;

    update public.program_releases
    set status = 'published', published_by = v_actor
    where id = v_release_id;
  end loop;

  scope := 'summary'; item := 'applied'; action := 'ok';
  detail := format('%s workout and %s program releases published as %s', v_wcreated + v_wupdated, v_pcreated + v_pupdated, v_actor);
  return next;
end $$;

-- Per-schema default privileges cannot remove the built-in PUBLIC EXECUTE grant (S06-D06).
revoke all on function private.import_program_catalog(jsonb, jsonb, boolean, boolean) from public, anon, authenticated;
