-- CNT3b, RFC-0009 M5 (§B.3, §C.3.3; D-056): programme families, the level selector and the programme list order.
--
--   1. `public.program_listings`, one row per programme identity (curation keyed by `programs.id`, never a release):
--      `family_key` (slug ≤ 80) groups the levels of one theme, `level` is the programme's difficulty, `focus` drives
--      the "full body" tab, `map_style` is `week_grid` or `day_list`, `sort_order` (≥ 1, unique, deferrable) orders
--      the list. One programme per `(family_key, level)`. The goal tabs read `program_releases.goal_id`.
--      Indexes `(family_key)` and `(focus)`.
--      RLS: `authenticated` (guests included) selects listed rows (`unlisted_at is null`); `anon` holds nothing (P-001,
--      CNT3a-D14); no client write (S04-D03).
--   2. `private.import_program_listings(manifest, payload, dry_run)`, `security invoker`, the RFC-0003 listing pattern:
--      preconditions raise and write nothing; each entry is `created`, `updated` or `skipped`; a listed row absent from
--      the payload is `unlisted` (never deleted). Preconditions: the shape and enums; unique programmes, positions and
--      `(family_key, level)`; the programme has a published release whose `difficulty` equals `level`.
--
-- Switching level is a client flow over the existing RPCs (§C.3.3); nothing here changes enrolment.
-- Rollback/forward fix: re-import the corrected listings; a broken import gets a corrective migration.

create table public.program_listings (
  program_id uuid primary key references public.programs (id) on delete restrict,
  family_key text not null check (family_key ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(family_key) <= 80),
  level public.fitness_level not null,
  focus public.workout_focus not null,
  map_style text not null check (map_style in ('week_grid', 'day_list')),
  sort_order smallint not null check (sort_order >= 1),
  unlisted_at timestamptz,                                                           -- null = listed
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint program_listings_family_level_key unique (family_key, level) deferrable initially immediate,
  -- Deferrable so the import can swap two positions inside one transaction; immediate otherwise.
  constraint program_listings_sort_key unique (sort_order) deferrable initially immediate
);
create index program_listings_family_idx on public.program_listings (family_key);
create index program_listings_focus_idx on public.program_listings (focus);

create trigger trg_program_listings_updated_at
  before update on public.program_listings
  for each row execute function private.set_updated_at();

alter table public.program_listings enable row level security;
revoke all on table public.program_listings from public, anon, authenticated;
grant select on table public.program_listings to authenticated;

create policy program_listings_select_listed on public.program_listings
  for select to authenticated using (unlisted_at is null);

-- Contract with the payload (backend/scripts/programs.mjs renders seed/050_program_listings.sql from
-- backend/content/program-listings.v1.json):
--   manifest: {content_version, change_note, ...}
--   payload:  {listings: [{program (slug), family_key, level, focus, map_style, sort_order}]}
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
           or (e ->> 'sort_order')::integer < 1) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed programme listing entries: %', v_bad;
  end if;
  select string_agg(d.dup, ', ') into v_bad from (
    select 'program ' || (e ->> 'program') as dup from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1
    union all
    select 'sort_order ' || (e ->> 'sort_order') from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1
    union all
    select 'family/level ' || (e ->> 'family_key') || '/' || (e ->> 'level') from jsonb_array_elements(v_listings) e
    group by 1 having count(*) > 1
  ) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate programme, position or family level in listings: %', v_bad;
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
  detail := format('%s listings in %s families, content %s', jsonb_array_length(v_listings),
                   (select count(distinct e ->> 'family_key') from jsonb_array_elements(v_listings) e),
                   coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  set constraints public.program_listings_sort_key, public.program_listings_family_level_key deferred;

  scope := 'listing';
  for v_entry in select e from jsonb_array_elements(v_listings) e loop
    select p.id into v_program from public.programs p where p.slug = v_entry ->> 'program';
    v_seen := v_seen || v_program;
    v_level := (v_entry ->> 'level')::public.fitness_level;
    v_focus := (v_entry ->> 'focus')::public.workout_focus;
    v_sort := (v_entry ->> 'sort_order')::smallint;
    item := v_entry ->> 'program';
    detail := format('%s/%s %s %s #%s', v_entry ->> 'family_key', v_level, v_focus, v_entry ->> 'map_style', v_sort);

    select * into v_row from public.program_listings l where l.program_id = v_program;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.program_listings (program_id, family_key, level, focus, map_style, sort_order)
        values (v_program, v_entry ->> 'family_key', v_level, v_focus, v_entry ->> 'map_style', v_sort);
      end if;
    elsif v_row.family_key = v_entry ->> 'family_key' and v_row.level = v_level and v_row.focus = v_focus
          and v_row.map_style = v_entry ->> 'map_style' and v_row.sort_order = v_sort and v_row.unlisted_at is null then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.program_listings l
        set family_key = v_entry ->> 'family_key', level = v_level, focus = v_focus, map_style = v_entry ->> 'map_style',
            sort_order = v_sort, unlisted_at = null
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

  set constraints public.program_listings_sort_key, public.program_listings_family_level_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('programme listings created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

revoke all on function private.import_program_listings(jsonb, jsonb, boolean) from public, anon, authenticated;
