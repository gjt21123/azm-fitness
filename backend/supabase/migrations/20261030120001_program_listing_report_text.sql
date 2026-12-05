-- CNT7 (PI1a-F04): the programme-listing import report names the personal-plan markers only on marked rows.
--
-- `private.import_program_listings()` (20261029230001) built each listing row's `detail` with
-- `coalesce(format(' personal %s/%s', v_plevel, v_pfocus), '')`. `format()` prints a null argument as an empty string and
-- never returns null, so every unmarked row ended with " personal /". The function is replaced with that one expression
-- changed to `case when v_plevel is not null then format(...) else '' end`; every check, write, count and message is
-- 20261029230001's, byte for byte. Report text only: no table, constraint, grant, policy or stored row changes, and no
-- RFC is needed (AGENTS.md lists schema, RLS, sync, billing, notification and privacy changes). The applied migration
-- is not edited (AGENTS.md); this file is the corrective one.
--
-- Rollback/forward fix: forward only (ADR-0006). Re-applying 20261029230001's body restores the old text; nothing
-- reads `detail` except the import tools and pgTAP (`T-343`).

create or replace function private.import_program_listings(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_listings jsonb;
  v_entry jsonb;
  v_bad text;
  v_program uuid;
  v_level public.fitness_level;
  v_focus public.workout_focus;
  v_plevel public.fitness_level;
  v_pfocus public.workout_focus;
  v_sort smallint;
  v_row public.program_listings%rowtype;
  v_seen uuid[] := '{}'::uuid[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unlisted integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object' or jsonb_typeof(p_payload -> 'listings') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with a listings array are required';
  end if;
  v_listings := p_payload -> 'listings';
  if not has_table_privilege(current_user, 'public.program_listings', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write programme listings; run the import as postgres (S04-D02)', current_user;
  end if;

  select string_agg(coalesce(e ->> 'program', '(unnamed)'), ', ') into v_bad
  from (select e from jsonb_array_elements(v_listings) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'program', '') = ''
           or coalesce(e ->> 'family_key', '') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
           or char_length(e ->> 'family_key') > 80
           or coalesce(e ->> 'level', '') not in (select unnest(enum_range(null::public.fitness_level))::text)
           or coalesce(e ->> 'focus', '') not in (select unnest(enum_range(null::public.workout_focus))::text)
           or coalesce(e ->> 'map_style', '') not in ('week_grid', 'day_list')
           or coalesce(jsonb_typeof(e -> 'sort_order'), 'null') <> 'number'
           or (e ->> 'sort_order') !~ '^[0-9]{1,4}$'
           or (e ->> 'sort_order')::integer < 1
           -- PI1a: the markers are both present or both absent (JSON null counts as absent), with enum values.
           or ((e ->> 'personal_level') is null) <> ((e ->> 'personal_focus') is null)
           or (e ->> 'personal_level') not in (select unnest(enum_range(null::public.fitness_level))::text)
           or (e ->> 'personal_focus') not in (select unnest(enum_range(null::public.workout_focus))::text)) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed programme listing entries: %', v_bad;
  end if;
  select string_agg(d.dup, ', ') into v_bad from (
    select 'program ' || (e ->> 'program') as dup from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1
    union all
    select 'sort_order ' || (e ->> 'sort_order') from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1
    union all
    select 'family/level ' || (e ->> 'family_key') || '/' || (e ->> 'level') from jsonb_array_elements(v_listings) e
    where (e ->> 'personal_level') is null
    group by 1 having count(*) > 1
    union all
    select 'personal ' || (e ->> 'personal_level') || '/' || (e ->> 'personal_focus') from jsonb_array_elements(v_listings) e
    where (e ->> 'personal_level') is not null
    group by 1 having count(*) > 1
  ) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate programme, position or family level, or personal marker in listings: %', v_bad;
  end if;
  select string_agg(e ->> 'program', ', ') into v_bad
  from jsonb_array_elements(v_listings) e
  where not exists (
    select 1 from public.programs p join public.program_releases r on r.program_id = p.id and r.status = 'published'
    where p.slug = e ->> 'program');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published release for programme: %', v_bad;
  end if;
  select string_agg((e ->> 'program') || ' (' || (e ->> 'level') || ' vs ' || r.difficulty::text || ')', ', ') into v_bad
  from jsonb_array_elements(v_listings) e
  join public.programs p on p.slug = e ->> 'program'
  join public.program_releases r on r.program_id = p.id and r.status = 'published'
  where r.difficulty::text <> e ->> 'level';
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: listing level differs from the published programme difficulty: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s listings in %s families (%s personal), content %s', jsonb_array_length(v_listings),
                   (select count(distinct e ->> 'family_key') from jsonb_array_elements(v_listings) e),
                   (select count(*) from jsonb_array_elements(v_listings) e where (e ->> 'personal_level') is not null),
                   coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  set constraints public.program_listings_sort_key, public.program_listings_family_level_key,
    public.program_listings_personal_key deferred;

  scope := 'listing';
  for v_entry in select e from jsonb_array_elements(v_listings) e loop
    select p.id into v_program from public.programs p where p.slug = v_entry ->> 'program';
    v_seen := v_seen || v_program;
    v_level := (v_entry ->> 'level')::public.fitness_level;
    v_focus := (v_entry ->> 'focus')::public.workout_focus;
    v_plevel := (v_entry ->> 'personal_level')::public.fitness_level;
    v_pfocus := (v_entry ->> 'personal_focus')::public.workout_focus;
    v_sort := (v_entry ->> 'sort_order')::smallint;
    item := v_entry ->> 'program';
    detail := format('%s/%s %s %s #%s', v_entry ->> 'family_key', v_level, v_focus, v_entry ->> 'map_style', v_sort)
      || case when v_plevel is not null then format(' personal %s/%s', v_plevel, v_pfocus) else '' end;

    select * into v_row from public.program_listings l where l.program_id = v_program;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order,
                                             personal_level, personal_focus)
        values (v_program, v_entry ->> 'family_key', v_level, v_focus, v_entry ->> 'map_style', v_sort, v_plevel, v_pfocus);
      end if;
    elsif v_row.family_key = v_entry ->> 'family_key' and v_row.level = v_level and v_row.focus = v_focus
          and v_row.map_style = v_entry ->> 'map_style' and v_row.sort_order = v_sort and v_row.unlisted_at is null
          and v_row.personal_level is not distinct from v_plevel and v_row.personal_focus is not distinct from v_pfocus then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.program_listings l
        set family_key = v_entry ->> 'family_key', level = v_level, focus = v_focus, map_style = v_entry ->> 'map_style',
            sort_order = v_sort, personal_level = v_plevel, personal_focus = v_pfocus, unlisted_at = null
        where l.program_id = v_program;
      end if;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.program_listings l
    where l.unlisted_at is null and not (l.program_id = any (v_seen))
    order by l.sort_order
  loop
    item := (select p.slug from public.programs p where p.id = v_row.program_id);
    action := 'unlisted';
    detail := 'absent from the payload; unlisted_at = now(), the row is kept';
    v_unlisted := v_unlisted + 1;
    if not p_dry_run then
      update public.program_listings l set unlisted_at = now() where l.program_id = v_row.program_id;
    end if;
    return next;
  end loop;

  set constraints public.program_listings_sort_key, public.program_listings_family_level_key,
    public.program_listings_personal_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('programme listings created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

revoke all on function private.import_program_listings(jsonb, jsonb, boolean) from public, anon, authenticated;
