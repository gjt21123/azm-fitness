-- CNT3b, RFC-0009 M6 (§B.4, §C.3.4; D-056): editorial sections for Home, Discover, the search browse page and topic
-- pages, so moving a workout between sections needs neither a release nor a client release.
--
--   1. Enums (append-only): `public.section_surface` (home, discover, search, topic) and `public.section_layout`
--      (banner, carousel, rows, grid, tiles, tabs, card).
--   2. `public.content_sections (id, key unique slug ≤ 80, surface, layout, sort_order ≥ 1, parent_section_id, ...)`.
--      A child section is one level of tabs under a `tabs` parent of the same surface (checked by the import).
--      `unique nulls not distinct (surface, parent_section_id, sort_order)`, deferrable, so top-level sections are
--      ordered per surface too (CNT3b-D05: plain `unique` would let two top-level sections share a position).
--   3. `public.content_section_translations (section_id, locale, title 1–80, subtitle ≤ 200)`, both locales.
--   4. `public.content_section_items (section_id, sort_order ≥ 1, workout_id | program_id | workout_area)`, exactly
--      one target per row; indexes on `workout_id` and `program_id`.
--   RLS: `authenticated` (guests included) selects listed sections, and the translations and items of listed
--   sections; a client hides an item whose target is not listed and a section with no visible item (§C.3.4).
--   `anon` holds nothing (P-001, CNT3a-D14); no client write (S04-D03).
--   5. `private.import_content_sections(manifest, payload, dry_run)`, `security invoker`: preconditions raise and write
--      nothing; a section is `created`, `updated` or `skipped` by its key; a listed section absent from the payload
--      is `unlisted` (never deleted). Translations and items are curation and are replaced when they change
--      (CNT3b-D04). Item targets must be listed: a workout in `free_workout_listings`, a programme in
--      `program_listings` (so sections import after both, RFC-0009 §D.4 order).
--
-- Rollback/forward fix: re-import the corrected sections; an empty or failed read falls back to the client's
-- built-in sections (§C.3.4). A broken import gets a corrective migration.

create type public.section_surface as enum ('home', 'discover', 'search', 'topic');
create type public.section_layout as enum ('banner', 'carousel', 'rows', 'grid', 'tiles', 'tabs', 'card');

create table public.content_sections (
  id uuid primary key default gen_random_uuid(),
  key text not null unique check (key ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(key) <= 80),
  surface public.section_surface not null,
  layout public.section_layout not null,
  sort_order smallint not null check (sort_order >= 1),
  parent_section_id uuid references public.content_sections (id) on delete restrict,
  unlisted_at timestamptz,                                                           -- null = listed
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint content_sections_not_own_parent_ck check (parent_section_id is distinct from id),
  constraint content_sections_position_key unique nulls not distinct (surface, parent_section_id, sort_order)
    deferrable initially immediate
);
create index content_sections_parent_idx on public.content_sections (parent_section_id);

create table public.content_section_translations (
  section_id uuid not null references public.content_sections (id) on delete restrict,
  locale public.locale_code not null,
  title text not null check (char_length(btrim(title)) between 1 and 80),
  subtitle text check (subtitle is null or char_length(subtitle) between 1 and 200),
  created_at timestamptz not null default now(),
  primary key (section_id, locale)
);

create table public.content_section_items (
  section_id uuid not null references public.content_sections (id) on delete restrict,
  sort_order smallint not null check (sort_order >= 1),
  workout_id uuid references public.workouts (id) on delete restrict,
  program_id uuid references public.programs (id) on delete restrict,
  workout_area public.workout_area,
  created_at timestamptz not null default now(),
  primary key (section_id, sort_order),
  constraint content_section_items_one_target_ck check (num_nonnulls(workout_id, program_id, workout_area) = 1)
);
create index content_section_items_workout_idx on public.content_section_items (workout_id);
create index content_section_items_program_idx on public.content_section_items (program_id);

create trigger trg_content_sections_updated_at
  before update on public.content_sections
  for each row execute function private.set_updated_at();

alter table public.content_sections enable row level security;
alter table public.content_section_translations enable row level security;
alter table public.content_section_items enable row level security;
revoke all on table public.content_sections, public.content_section_translations, public.content_section_items
  from public, anon, authenticated;
grant select on table public.content_sections, public.content_section_translations, public.content_section_items
  to authenticated;

create policy content_sections_select_listed on public.content_sections
  for select to authenticated using (unlisted_at is null);
create policy content_section_translations_select_listed on public.content_section_translations
  for select to authenticated using (exists (
    select 1 from public.content_sections s where s.id = content_section_translations.section_id and s.unlisted_at is null));
create policy content_section_items_select_listed on public.content_section_items
  for select to authenticated using (exists (
    select 1 from public.content_sections s where s.id = content_section_items.section_id and s.unlisted_at is null));

-- Contract with the payload (backend/scripts/programs.mjs renders seed/060_content_sections.sql from
-- backend/content/content-sections.v1.json):
--   manifest: {content_version, change_note, ...}
--   payload:  {sections: [{key, surface, layout, sort_order, parent (key | null),
--                          translations: {ar: {title, subtitle|null}, en: {...}},
--                          items: [{workout: slug} | {program: slug} | {workout_area: value}]}]}
-- Item positions are the array order (1-based).
create or replace function private.import_content_sections(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_sections jsonb;
  v_entry jsonb;
  v_bad text;
  v_id uuid;
  v_parent uuid;
  v_row public.content_sections%rowtype;
  v_current jsonb;
  v_desired jsonb;
  v_seen uuid[] := '{}'::uuid[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unlisted integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object' or jsonb_typeof(p_payload -> 'sections') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with a sections array are required';
  end if;
  v_sections := p_payload -> 'sections';
  if not has_table_privilege(current_user, 'public.content_sections', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write sections; run the import as postgres (S04-D02)', current_user;
  end if;

  -- Shape.
  select string_agg(coalesce(e ->> 'key', '(unnamed)'), ', ') into v_bad
  from (select e from jsonb_array_elements(v_sections) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'key', '') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
           or char_length(e ->> 'key') > 80
           or coalesce(e ->> 'surface', '') not in (select unnest(enum_range(null::public.section_surface))::text)
           or coalesce(e ->> 'layout', '') not in (select unnest(enum_range(null::public.section_layout))::text)
           or coalesce(jsonb_typeof(e -> 'sort_order'), 'null') <> 'number'
           or (e ->> 'sort_order') !~ '^[0-9]{1,4}$'
           or (e ->> 'sort_order')::integer < 1
           or coalesce(jsonb_typeof(e -> 'parent'), 'null') not in ('null', 'string')
           or jsonb_typeof(e -> 'translations') is distinct from 'object'
           or not (e -> 'translations' ? 'ar' and e -> 'translations' ? 'en')
           or exists (select 1 from jsonb_each(private.jsonb_object_or_empty(e -> 'translations')) t
                      where t.key not in ('ar', 'en')
                         or char_length(btrim(coalesce(t.value ->> 'title', ''))) not between 1 and 80
                         or coalesce(jsonb_typeof(t.value -> 'subtitle'), 'null') not in ('null', 'string')
                         or char_length(coalesce(t.value ->> 'subtitle', 'x')) not between 1 and 200)
           or jsonb_typeof(e -> 'items') is distinct from 'array'
           or exists (select 1 from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'items')) i
                      where jsonb_typeof(i) <> 'object'
                         or (select count(*) from jsonb_object_keys(private.jsonb_object_or_empty(i)) k) <> 1
                         or not (i ? 'workout' or i ? 'program' or i ? 'workout_area')
                         or jsonb_typeof(coalesce(i -> 'workout', i -> 'program', i -> 'workout_area')) <> 'string'
                         or (i ? 'workout_area'
                             and (i ->> 'workout_area') not in (select unnest(enum_range(null::public.workout_area))::text)))) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed section entries: %', v_bad;
  end if;
  select string_agg(d.dup, ', ') into v_bad from (
    select 'key ' || (e ->> 'key') as dup from jsonb_array_elements(v_sections) e group by 1 having count(*) > 1
    union all
    select 'position ' || concat_ws('/', e ->> 'surface', coalesce(e ->> 'parent', '-'), e ->> 'sort_order')
    from jsonb_array_elements(v_sections) e group by 1 having count(*) > 1
  ) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate section key or position: %', v_bad;
  end if;
  -- One level of tabs: a child names a top-level `tabs` parent of the same surface in this payload.
  select string_agg(e ->> 'key', ', ') into v_bad
  from jsonb_array_elements(v_sections) e
  where jsonb_typeof(e -> 'parent') = 'string'
    and not exists (select 1 from jsonb_array_elements(v_sections) p
                    where p ->> 'key' = e ->> 'parent' and p ->> 'layout' = 'tabs'
                      and p ->> 'surface' = e ->> 'surface' and jsonb_typeof(p -> 'parent') is distinct from 'string');
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: sections whose parent is not a top-level tabs section of the same surface in the payload: %', v_bad;
  end if;
  -- Targets resolve and are listed.
  select string_agg(distinct (e ->> 'key') || ' -> ' || coalesce(i ->> 'workout', i ->> 'program'), ', ') into v_bad
  from jsonb_array_elements(v_sections) e, lateral jsonb_array_elements(e -> 'items') i
  where (i ? 'workout' and not exists (
           select 1 from public.workouts w join public.free_workout_listings l on l.workout_id = w.id and l.unlisted_at is null
           where w.slug = i ->> 'workout'))
     or (i ? 'program' and not exists (
           select 1 from public.programs p join public.program_listings l on l.program_id = p.id and l.unlisted_at is null
           where p.slug = i ->> 'program'));
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: section items whose workout or programme is not listed: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s sections, %s items, content %s', jsonb_array_length(v_sections),
                   (select count(*) from jsonb_array_elements(v_sections) e, lateral jsonb_array_elements(e -> 'items') i),
                   coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  set constraints public.content_sections_position_key deferred;

  scope := 'section';
  -- Top-level sections first, so a child's parent exists when it is written.
  for v_entry in
    select e from jsonb_array_elements(v_sections) with ordinality as s(e, n)
    order by (jsonb_typeof(e -> 'parent') = 'string'), n
  loop
    item := v_entry ->> 'key';
    v_parent := null;
    if jsonb_typeof(v_entry -> 'parent') = 'string' then
      select s.id into v_parent from public.content_sections s where s.key = v_entry ->> 'parent';
    end if;
    v_desired := jsonb_build_object(
      'surface', v_entry ->> 'surface', 'layout', v_entry ->> 'layout', 'sort_order', (v_entry ->> 'sort_order')::integer,
      'parent', v_entry -> 'parent',
      'translations', (select jsonb_object_agg(t.key, jsonb_build_object('title', t.value ->> 'title', 'subtitle', t.value ->> 'subtitle'))
                       from jsonb_each(v_entry -> 'translations') t),
      'items', (select coalesce(jsonb_agg(i order by n), '[]'::jsonb)
                from jsonb_array_elements(v_entry -> 'items') with ordinality as x(i, n)));
    detail := format('%s/%s #%s parent=%s items=%s', v_entry ->> 'surface', v_entry ->> 'layout', v_entry ->> 'sort_order',
                     coalesce(v_entry ->> 'parent', 'none'), jsonb_array_length(v_entry -> 'items'));

    select * into v_row from public.content_sections s where s.key = v_entry ->> 'key';
    if found then
      v_current := jsonb_build_object(
        'surface', v_row.surface::text, 'layout', v_row.layout::text, 'sort_order', v_row.sort_order::integer,
        'parent', (select to_jsonb(p.key) from public.content_sections p where p.id = v_row.parent_section_id),
        'translations', (select jsonb_object_agg(t.locale::text, jsonb_build_object('title', t.title, 'subtitle', t.subtitle))
                         from public.content_section_translations t where t.section_id = v_row.id),
        'items', (select coalesce(jsonb_agg(case
                     when i.workout_id is not null then jsonb_build_object('workout', (select w.slug from public.workouts w where w.id = i.workout_id))
                     when i.program_id is not null then jsonb_build_object('program', (select p.slug from public.programs p where p.id = i.program_id))
                     else jsonb_build_object('workout_area', i.workout_area::text) end order by i.sort_order), '[]'::jsonb)
                  from public.content_section_items i where i.section_id = v_row.id));
      v_current := jsonb_set(v_current, '{parent}', coalesce(v_current -> 'parent', 'null'::jsonb));
      v_desired := jsonb_set(v_desired, '{parent}', coalesce(v_desired -> 'parent', 'null'::jsonb));
      v_id := v_row.id;
      v_seen := v_seen || v_id;
      if v_current = v_desired and v_row.unlisted_at is null then
        action := 'skipped'; v_skipped := v_skipped + 1;
        return next;
        continue;
      end if;
      action := 'updated'; v_updated := v_updated + 1;
      if not p_dry_run then
        update public.content_sections s
        set surface = (v_entry ->> 'surface')::public.section_surface, layout = (v_entry ->> 'layout')::public.section_layout,
            sort_order = (v_entry ->> 'sort_order')::smallint, parent_section_id = v_parent, unlisted_at = null
        where s.id = v_id;
        delete from public.content_section_translations t where t.section_id = v_id;
        delete from public.content_section_items i where i.section_id = v_id;
      end if;
    else
      action := 'created'; v_created := v_created + 1;
      v_id := gen_random_uuid();
      if not p_dry_run then
        insert into public.content_sections (id, key, surface, layout, sort_order, parent_section_id)
        values (v_id, v_entry ->> 'key', (v_entry ->> 'surface')::public.section_surface,
                (v_entry ->> 'layout')::public.section_layout, (v_entry ->> 'sort_order')::smallint, v_parent);
      end if;
    end if;
    if not p_dry_run then
      insert into public.content_section_translations (section_id, locale, title, subtitle)
      select v_id, t.key::public.locale_code, t.value ->> 'title', t.value ->> 'subtitle'
      from jsonb_each(v_entry -> 'translations') t;
      insert into public.content_section_items (section_id, sort_order, workout_id, program_id, workout_area)
      select v_id, x.n::smallint,
             (select w.id from public.workouts w where w.slug = x.i ->> 'workout'),
             (select p.id from public.programs p where p.slug = x.i ->> 'program'),
             (x.i ->> 'workout_area')::public.workout_area
      from jsonb_array_elements(v_entry -> 'items') with ordinality as x(i, n);
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.content_sections s
    where s.unlisted_at is null and not (s.id = any (v_seen))
      and not exists (select 1 from jsonb_array_elements(v_sections) e where e ->> 'key' = s.key)
    order by s.surface, s.sort_order
  loop
    item := v_row.key;
    action := 'unlisted';
    detail := 'absent from the payload; unlisted_at = now(), the row, its translations and items are kept';
    v_unlisted := v_unlisted + 1;
    if not p_dry_run then
      update public.content_sections s set unlisted_at = now() where s.id = v_row.id;
    end if;
    return next;
  end loop;

  set constraints public.content_sections_position_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('sections created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

revoke all on function private.import_content_sections(jsonb, jsonb, boolean) from public, anon, authenticated;
