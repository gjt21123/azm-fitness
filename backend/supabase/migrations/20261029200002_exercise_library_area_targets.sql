-- CNT3b, RFC-0009 M3 (§B.5, §C.2, §C.3.1; D-056): the library's stored area and both default targets.
--
--   1. `public.exercise_area` (new, append-only): the library's seven tiles (abs, chest, back, arm, shoulder, leg,
--      glute) plus `full_body`, which a client shows under "all" only. It is a different set from `workout_area`
--      (finding 2 of RFC-0009 §A).
--   2. `custom_library_entries` gains `library_area`, `default_reps` and `default_duration_seconds`.
--      * `library_area` is backfilled from the data-access 1.6.0 derivation table (the release's first primary
--        muscle, lowest `muscle_groups.sort_order`), kept as `private.exercise_library_area_v1()`, then made
--        `not null`. The same function normalises a v1 library payload (seed 040), so its replay stays `skipped`
--        (the CNT3a-D03 pattern).
--      * `default_reps` (1–100) and `default_duration_seconds` (5–600) are both nullable, at least one is set, and
--        the existing `default_target_kind`/`default_target` pair must name a set one with the same value. The pair
--        stays because `start_custom_workout` and data-access 1.6.0 readers use it (CNT3b-D03). The backfill copies
--        `default_target` into the column its kind names; the other stays null until a v2 library import.
--   3. Partial index `(library_area, library_kind) where unlisted_at is null` for the tile and type filters.
--   4. `private.import_custom_library()` replaced: entries may carry `library_area`, `default_reps` and
--      `default_duration_seconds` (v2, rendered from the shards by catalog.mjs); a v1 entry (no `library_area`) is
--      normalised as above. Every new field is validated and is part of the change comparison.
--
-- Grants and RLS are unchanged: `authenticated` (guests included) selects listed rows; `anon` holds nothing, as for
-- every catalog table (P-001, CNT3a-D14 accepted); no client write (S04-D03).
--
-- Rollback/forward fix: no applied migration is edited. A wrong area or default is corrected by re-importing the
-- library (curation, no release). A broken import gets a corrective migration restoring 20261029120001's body,
-- which ignores the new columns (they keep their values).

-- 1. Area enum ------------------------------------------------------------------------------------------------------
create type public.exercise_area as enum ('abs', 'chest', 'back', 'arm', 'shoulder', 'leg', 'glute', 'full_body');

-- 2. The data-access 1.6.0 derivation table, kept as the v1 fallback ---------------------------------------------
-- `forearms` and `neck` (RFC-0009 §C.1 amendment 3) follow RFC-0009 §B.1: forearm and wrist under arm, neck under
-- shoulder.
create or replace function private.exercise_library_area_v1(p_exercise uuid)
returns public.exercise_area
language sql
stable
set search_path = ''
as $$
  select coalesce((
    select case
             when g.code in ('core', 'obliques') then 'abs'
             when g.code = 'chest' then 'chest'
             when g.code in ('biceps', 'triceps', 'forearms') then 'arm'
             when g.code in ('back', 'lats', 'upper_back', 'lower_back') then 'back'
             when g.code in ('shoulders', 'neck') then 'shoulder'
             when g.code in ('quadriceps', 'hamstrings', 'calves', 'adductors', 'hip_flexors') then 'leg'
             when g.code in ('glutes', 'glute_medius') then 'glute'
             else 'full_body'
           end::public.exercise_area
    from public.exercise_releases r
    join public.exercise_muscles m on m.exercise_release_id = r.id and m.role = 'primary'
    join public.muscle_groups g on g.id = m.muscle_group_id
    where r.exercise_id = p_exercise and r.status = 'published'
    order by g.sort_order, g.code
    limit 1), 'full_body'::public.exercise_area)
$$;

alter table public.custom_library_entries
  add column library_area public.exercise_area,
  add column default_reps smallint,
  add column default_duration_seconds smallint;

update public.custom_library_entries c
set library_area = private.exercise_library_area_v1(c.exercise_id),
    default_reps = case when c.default_target_kind = 'reps' then c.default_target end,
    default_duration_seconds = case when c.default_target_kind = 'duration' then c.default_target end;

alter table public.custom_library_entries
  alter column library_area set not null,
  add constraint custom_library_entries_default_reps_ck
    check (default_reps is null or default_reps between 1 and 100),
  add constraint custom_library_entries_default_duration_ck
    check (default_duration_seconds is null or default_duration_seconds between 5 and 600),
  add constraint custom_library_entries_defaults_present_ck
    check (default_reps is not null or default_duration_seconds is not null),
  add constraint custom_library_entries_default_named_ck
    check ((default_target_kind = 'reps' and default_reps is not distinct from default_target)
        or (default_target_kind = 'duration' and default_duration_seconds is not distinct from default_target));

-- 3. Filter index -----------------------------------------------------------------------------------------------------
create index custom_library_entries_area_kind_idx
  on public.custom_library_entries (library_area, library_kind) where unlisted_at is null;

-- 4. Library import ------------------------------------------------------------------------------------------------------
-- Contract with the payload (backend/scripts/catalog.mjs renders seed/040_custom_library.sql):
--   manifest: {content_version, change_note, ...}
--   payload:  {entries: [{exercise (slug), library_kind, default_target_kind ('reps'|'duration'),
--                          default_target (v1) | library_area + default_reps + default_duration_seconds (v2),
--                          recommended_rank (int|null)}]}
-- An entry without `library_area` is v1: its area comes from private.exercise_library_area_v1() and its default
-- fills the column its kind names. A v2 entry states the area and both defaults (either may be null, not the named
-- one); a stated `default_target` must equal the named default. Behaviour otherwise as 20261029120001.
create or replace function private.import_custom_library(
  p_manifest jsonb,
  p_payload jsonb,
  p_dry_run boolean default false)
returns table (scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_entries jsonb;
  v_entry jsonb;
  v_bad text;
  v_exercise uuid;
  v_kind public.custom_library_kind;
  v_target_kind public.target_kind;
  v_target smallint;
  v_area public.exercise_area;
  v_reps smallint;
  v_duration smallint;
  v_rank smallint;
  v_row public.custom_library_entries%rowtype;
  v_seen uuid[] := '{}'::uuid[];
  v_created integer := 0;
  v_updated integer := 0;
  v_skipped integer := 0;
  v_unlisted integer := 0;
begin
  if p_manifest is null or jsonb_typeof(p_payload) <> 'object' or jsonb_typeof(p_payload -> 'entries') <> 'array' then
    raise exception 'CONTENT_IMPORT_INVALID: a manifest object and a payload with an entries array are required';
  end if;
  v_entries := p_payload -> 'entries';
  if not has_table_privilege(current_user, 'public.custom_library_entries', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write the custom library; run the import as postgres (S04-D02)', current_user;
  end if;

  -- Preconditions: shape (v1 and v2 rules).
  select string_agg(coalesce(e ->> 'exercise', '(unnamed)'), ', ') into v_bad
  from (select e from jsonb_array_elements(v_entries) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'exercise', '') = ''
           or coalesce(e ->> 'library_kind', '') not in (select unnest(enum_range(null::public.custom_library_kind))::text)
           or coalesce(e ->> 'default_target_kind', '') not in ('reps', 'duration')
           or coalesce(jsonb_typeof(e -> 'recommended_rank'), 'null') not in ('number', 'null')
           or (jsonb_typeof(e -> 'recommended_rank') = 'number'
               and ((e ->> 'recommended_rank') !~ '^[0-9]{1,4}$' or (e ->> 'recommended_rank')::integer < 1))
           or coalesce(jsonb_typeof(e -> 'default_target'), 'null') not in ('number', 'null')
           or (jsonb_typeof(e -> 'default_target') = 'number' and (e ->> 'default_target') !~ '^[0-9]{1,3}$')
           or case when e ? 'library_area' then
                -- v2: a valid area; each default null or an integer in range; the named one present.
                coalesce(e ->> 'library_area', '') not in (select unnest(enum_range(null::public.exercise_area))::text)
                or coalesce(jsonb_typeof(e -> 'default_reps'), 'null') not in ('number', 'null')
                or coalesce(jsonb_typeof(e -> 'default_duration_seconds'), 'null') not in ('number', 'null')
                or (jsonb_typeof(e -> 'default_reps') = 'number'
                    and ((e ->> 'default_reps') !~ '^[0-9]{1,3}$' or (e ->> 'default_reps')::integer not between 1 and 100))
                or (jsonb_typeof(e -> 'default_duration_seconds') = 'number'
                    and ((e ->> 'default_duration_seconds') !~ '^[0-9]{1,3}$'
                         or (e ->> 'default_duration_seconds')::integer not between 5 and 600))
                or (e ->> 'default_target_kind' = 'reps' and jsonb_typeof(e -> 'default_reps') is distinct from 'number')
                or (e ->> 'default_target_kind' = 'duration' and jsonb_typeof(e -> 'default_duration_seconds') is distinct from 'number')
                or (jsonb_typeof(e -> 'default_target') = 'number'
                    and (e ->> 'default_target') is distinct from
                        case e ->> 'default_target_kind' when 'reps' then e ->> 'default_reps' else e ->> 'default_duration_seconds' end)
              else
                -- v1: the single default in the range of its kind.
                coalesce(jsonb_typeof(e -> 'default_target'), 'null') <> 'number'
                or not ((e ->> 'default_target_kind' = 'reps' and (e ->> 'default_target')::integer between 1 and 100)
                        or (e ->> 'default_target_kind' = 'duration' and (e ->> 'default_target')::integer between 5 and 600))
              end) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed library entries: %', v_bad;
  end if;
  select string_agg(s, ', ') into v_bad
  from (select e ->> 'exercise' as s from jsonb_array_elements(v_entries) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate exercise in the library: %', v_bad;
  end if;
  select string_agg(r, ', ') into v_bad
  from (select e ->> 'recommended_rank' as r from jsonb_array_elements(v_entries) e
        where jsonb_typeof(e -> 'recommended_rank') = 'number' group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate recommended_rank in the library: %', v_bad;
  end if;
  select string_agg(e ->> 'exercise', ', ') into v_bad
  from jsonb_array_elements(v_entries) e
  where not exists (
    select 1 from public.exercises x join public.exercise_releases r on r.exercise_id = x.id and r.status = 'published'
    where x.slug = e ->> 'exercise');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published release for exercise: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s entries (%s v2), content %s', jsonb_array_length(v_entries),
                   (select count(*) from jsonb_array_elements(v_entries) e where e ? 'library_area'),
                   coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  -- Swapping two ranks passes through a duplicate; the key is checked at commit instead.
  set constraints public.custom_library_entries_rank_key deferred;

  scope := 'entry';
  for v_entry in select e from jsonb_array_elements(v_entries) e loop
    select x.id into v_exercise from public.exercises x where x.slug = v_entry ->> 'exercise';
    v_seen := v_seen || v_exercise;
    v_kind := (v_entry ->> 'library_kind')::public.custom_library_kind;
    v_target_kind := (v_entry ->> 'default_target_kind')::public.target_kind;
    if v_entry ? 'library_area' then
      v_area := (v_entry ->> 'library_area')::public.exercise_area;
      v_reps := (v_entry ->> 'default_reps')::smallint;
      v_duration := (v_entry ->> 'default_duration_seconds')::smallint;
      v_target := case v_target_kind when 'reps' then v_reps else v_duration end;
    else
      v_area := private.exercise_library_area_v1(v_exercise);
      v_target := (v_entry ->> 'default_target')::smallint;
      v_reps := case when v_target_kind = 'reps' then v_target end;
      v_duration := case when v_target_kind = 'duration' then v_target end;
    end if;
    v_rank := case when jsonb_typeof(v_entry -> 'recommended_rank') = 'number' then (v_entry ->> 'recommended_rank')::smallint end;
    item := v_entry ->> 'exercise';
    detail := format('%s %s %s area=%s reps=%s seconds=%s rank=%s', v_kind, v_target_kind, v_target, v_area,
                     coalesce(v_reps::text, '-'), coalesce(v_duration::text, '-'), coalesce(v_rank::text, 'none'));

    select * into v_row from public.custom_library_entries c where c.exercise_id = v_exercise;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.custom_library_entries (
          exercise_id, library_kind, default_target_kind, default_target, recommended_rank,
          library_area, default_reps, default_duration_seconds)
        values (v_exercise, v_kind, v_target_kind, v_target, v_rank, v_area, v_reps, v_duration);
      end if;
    elsif v_row.library_kind = v_kind and v_row.default_target_kind = v_target_kind and v_row.default_target = v_target
          and v_row.recommended_rank is not distinct from v_rank and v_row.library_area = v_area
          and v_row.default_reps is not distinct from v_reps and v_row.default_duration_seconds is not distinct from v_duration
          and v_row.unlisted_at is null then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.custom_library_entries c
        set library_kind = v_kind, default_target_kind = v_target_kind, default_target = v_target,
            recommended_rank = v_rank, library_area = v_area, default_reps = v_reps,
            default_duration_seconds = v_duration, unlisted_at = null
        where c.exercise_id = v_exercise;
      end if;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.custom_library_entries c
    where c.unlisted_at is null and not (c.exercise_id = any (v_seen))
    order by c.exercise_id
  loop
    item := (select x.slug from public.exercises x where x.id = v_row.exercise_id);
    action := 'unlisted';
    detail := 'absent from the payload; unlisted_at = now(), rank cleared, the row is kept';
    v_unlisted := v_unlisted + 1;
    if not p_dry_run then
      update public.custom_library_entries c set unlisted_at = now(), recommended_rank = null
      where c.exercise_id = v_row.exercise_id;
    end if;
    return next;
  end loop;

  set constraints public.custom_library_entries_rank_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('library created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

revoke all on function private.exercise_library_area_v1(uuid) from public, anon, authenticated;
revoke all on function private.import_custom_library(jsonb, jsonb, boolean) from public, anon, authenticated;
