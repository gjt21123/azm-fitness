-- SE1b: the reviewed program import carries an optional programme entitlement requirement
-- (ADR-0009 §1/§3, SE1-D03).
--
-- Gating is content data, not schema (ADR-0009 §1): a Premium programme is one whose release carries a
-- `public.program_release_entitlements` row. Until now the import had no way to write that row, so a
-- requirement could only be added by hand to a draft. This migration redefines, with the same
-- signatures, revokes and settings as 20260905180001_program_import.sql:
--
--   * private.program_release_canonical() / private.program_payload_canonical(): the programme
--     fingerprint includes `entitlement` (the definition key) when the release carries one. The key is
--     added only when present, so every free programme keeps exactly the fingerprint it had and a
--     replay of unchanged free content stays `skipped`. Adding, changing or removing a programme's
--     entitlement therefore changes its fingerprint, and the existing rule applies: `blocked` unless
--     `p_allow_new_release`, which retires the published release and publishes release n+1. A
--     published release is never gated or un-gated in place (`private.guard_release_child()`,
--     `RELEASE_IMMUTABLE`, T-156); users enrolled in the retired free release keep it (S14-D06,
--     grandfathering, T-155/T-158/T-160).
--   * private.import_program_catalog(): a new precondition refuses a non-string `entitlement` and a key
--     that is not an active `public.entitlement_definitions` row (no invented entitlement, ADR-0005),
--     and phase 2 inserts the requirement on the draft release after its days and before the guarded
--     publish, so the publish validations and the release events stay exactly as before.
--
-- Payload contract addition: programs[].entitlement — null/absent (free) or an entitlement key
-- (`premium`, the only one ADR-0009 §1 allows). Everything else is unchanged.
--
-- Reference data: the `premium` definition was only inserted by seed.sql (S06), so a production
-- database built from migrations alone would refuse the gated content with CONTENT_REFERENCE_MISSING.
-- The migration inserts the same row (same id and key, `on conflict do nothing`), as SE1-D04 did for the
-- founders' window keys; development already has it and is unchanged.
--
-- Rollback / forward fix: content already published stays published (immutable). Re-applying
-- 20260905180001's definitions in a new migration restores the old behaviour: fingerprints are then
-- computed without the requirement on both sides, so existing content still reads as `skipped`, but the
-- import silently ignores `entitlement` again and cannot gate or un-gate a programme. Never remove a
-- published requirement by hand (the guard refuses it); un-gating is a new release n+1 without the key.

insert into public.entitlement_definitions (id, key, description)
values ('50000000-0000-4000-8000-000000000001', 'premium', 'Premium: gates the programmes ADR-0009 §3 lists, through program_release_entitlements')
on conflict do nothing;

create or replace function private.program_release_canonical(p_release uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'goal', g.code,
    'difficulty', r.difficulty::text,
    'duration_weeks', r.duration_weeks,
    'sessions_per_week', r.sessions_per_week,
    'translations', (select jsonb_object_agg(t.locale::text, jsonb_build_object('title', t.title, 'description', t.description))
                     from public.program_translations t where t.program_release_id = r.id),
    'days', (select coalesce(jsonb_agg(jsonb_build_object(
               'week_number', d.week_number,
               'day_number', d.day_number,
               'workout', w.slug,
               'workout_fingerprint', md5(private.workout_release_canonical(d.workout_release_id)::text))
               order by d.week_number, d.day_number), '[]'::jsonb)
             from public.program_days d
             join public.workout_releases wr on wr.id = d.workout_release_id
             join public.workouts w on w.id = wr.workout_id
             where d.program_release_id = r.id))
    || coalesce((select jsonb_build_object('entitlement', e.key)
                 from public.program_release_entitlements pre
                 join public.entitlement_definitions e on e.id = pre.entitlement_id
                 where pre.program_release_id = r.id), '{}'::jsonb)
  from public.program_releases r
  join public.goals g on g.id = r.goal_id
  where r.id = p_release;
$$;

-- p_workout_fingerprints maps a workout slug to the fingerprint the payload gives it.
create or replace function private.program_payload_canonical(p_entry jsonb, p_workout_fingerprints jsonb)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'goal', p_entry ->> 'goal',
    'difficulty', p_entry ->> 'difficulty',
    'duration_weeks', (p_entry ->> 'duration_weeks')::smallint,
    'sessions_per_week', (p_entry ->> 'sessions_per_week')::smallint,
    'translations', jsonb_build_object(
      'ar', jsonb_build_object('title', p_entry #>> '{translations,ar,title}', 'description', p_entry #>> '{translations,ar,description}'),
      'en', jsonb_build_object('title', p_entry #>> '{translations,en,title}', 'description', p_entry #>> '{translations,en,description}')),
    'days', (select coalesce(jsonb_agg(jsonb_build_object(
               'week_number', (d ->> 'week_number')::smallint,
               'day_number', (d ->> 'day_number')::smallint,
               'workout', d ->> 'workout',
               'workout_fingerprint', p_workout_fingerprints ->> (d ->> 'workout'))
               order by (d ->> 'week_number')::smallint, (d ->> 'day_number')::smallint), '[]'::jsonb)
             from jsonb_array_elements(p_entry -> 'days') d))
    || case when p_entry ->> 'entitlement' is null then '{}'::jsonb
            else jsonb_build_object('entitlement', p_entry ->> 'entitlement') end;
$$;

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

  -- Schedule: days resolve inside the payload, sit inside the duration, and every week has exactly
  -- sessions_per_week days at distinct positions.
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
     or exists (
       select 1 from generate_series(1, (e ->> 'duration_weeks')::integer) wk
       where (select count(*) from jsonb_array_elements(e -> 'days') d where (d ->> 'week_number')::integer = wk)
             <> (e ->> 'sessions_per_week')::integer);
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: programs with an invalid schedule: %', v_bad;
  end if;
  item := 'schedule';
  detail := 'every day resolves to a payload workout, sits inside the duration, and every week carries sessions_per_week days';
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
          id, workout_block_id, sort_order, exercise_release_id, target_kind, target_min, target_max, sets, rest_seconds, tempo)
        values (
          v_item_id, v_block_id, (v_item ->> 'sort_order')::smallint, v_ref,
          (v_item ->> 'target_kind')::public.target_kind,
          (v_item ->> 'target_min')::numeric(8, 2), (v_item ->> 'target_max')::numeric(8, 2),
          (v_item ->> 'sets')::smallint, (v_item ->> 'rest_seconds')::integer, v_item ->> 'tempo');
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
do $$
declare
  r record;
begin
  for r in
    select p.oid::regprocedure::text as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
  loop
    execute format('revoke all on function %s from public, anon, authenticated', r.signature);
  end loop;
end $$;
