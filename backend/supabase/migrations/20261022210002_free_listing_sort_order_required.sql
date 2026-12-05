-- SB3a (RV1-F09, folded in from BE3): the free-workout listing import refuses an entry without
-- `sort_order` during validation. Before, a missing key made the three sort_order terms NULL, the OR
-- chain NULL rather than true, so the dry run reported `created` and the real run raised 23502 (not-null)
-- instead of CONTENT_IMPORT_INVALID. The body is 20261021180001's with one term changed:
-- `coalesce(jsonb_typeof(e -> 'sort_order'), 'null') <> 'number'`. Covered by T-214.
-- Rollback/forward fix: a corrective migration restoring 20261021180001's body (not recommended).

create or replace function private.import_free_workout_listings(p_manifest jsonb, p_payload jsonb, p_dry_run boolean DEFAULT false)
returns TABLE(scope text, item text, action text, detail text)
language plpgsql
set search_path = ''
as $$
declare
  v_listings jsonb;
  v_entry jsonb;
  v_bad text;
  v_workout uuid;
  v_entitlement uuid;
  v_focus public.workout_focus;
  v_difficulty public.fitness_level;
  v_sort smallint;
  v_row public.free_workout_listings%rowtype;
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
  if not has_table_privilege(current_user, 'public.free_workout_listings', 'INSERT') then
    raise exception 'CONTENT_IMPORT_FORBIDDEN: % may not write listings; run the import as postgres (S04-D02)', current_user;
  end if;

  -- Preconditions.
  select string_agg(coalesce(e ->> 'workout', '(unnamed)'), ', ') into v_bad
  from (select e from jsonb_array_elements(v_listings) e
        where jsonb_typeof(e) <> 'object'
           or coalesce(e ->> 'workout', '') = ''
           or coalesce(e ->> 'focus', '') not in (select unnest(enum_range(null::public.workout_focus))::text)
           or coalesce(e ->> 'difficulty', '') not in (select unnest(enum_range(null::public.fitness_level))::text)
           or coalesce(jsonb_typeof(e -> 'sort_order'), 'null') <> 'number'
           or (e ->> 'sort_order') !~ '^[0-9]{1,4}$'
           or (e ->> 'sort_order')::integer < 1
           or (e ? 'entitlement' and jsonb_typeof(e -> 'entitlement') not in ('string', 'null'))) x;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: malformed listing entries: %', v_bad;
  end if;
  select string_agg(w, ', ') into v_bad
  from (select e ->> 'workout' as w from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate workout in listings: %', v_bad;
  end if;
  select string_agg(p, ', ') into v_bad
  from (select concat_ws('/', e ->> 'focus', e ->> 'difficulty', e ->> 'sort_order') as p
        from jsonb_array_elements(v_listings) e group by 1 having count(*) > 1) d;
  if v_bad is not null then
    raise exception 'CONTENT_IMPORT_INVALID: duplicate position in listings: %', v_bad;
  end if;
  select string_agg(e ->> 'workout', ', ') into v_bad
  from jsonb_array_elements(v_listings) e
  where not exists (
    select 1 from public.workouts w join public.workout_releases r on r.workout_id = w.id and r.status = 'published'
    where w.slug = e ->> 'workout');
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: no published release for workout: %', v_bad;
  end if;
  select string_agg(e ->> 'entitlement', ', ') into v_bad
  from jsonb_array_elements(v_listings) e
  where jsonb_typeof(e -> 'entitlement') = 'string'
    and not exists (select 1 from public.entitlement_definitions d where d.key = e ->> 'entitlement' and d.is_active);
  if v_bad is not null then
    raise exception 'CONTENT_REFERENCE_MISSING: unknown or inactive entitlement key: %', v_bad;
  end if;

  scope := 'precondition'; item := 'trusted_admin'; action := 'ok';
  detail := format('current_user=%s', current_user); return next;
  item := 'payload';
  detail := format('%s listings, content %s', jsonb_array_length(v_listings), coalesce(p_manifest ->> 'content_version', '?'));
  return next;

  -- Swapping two positions passes through a duplicate; the key is checked at commit instead.
  set constraints public.free_workout_listings_position_key deferred;

  scope := 'listing';
  for v_entry in select e from jsonb_array_elements(v_listings) e loop
    select w.id into v_workout from public.workouts w where w.slug = v_entry ->> 'workout';
    v_seen := v_seen || v_workout;
    v_focus := (v_entry ->> 'focus')::public.workout_focus;
    v_difficulty := (v_entry ->> 'difficulty')::public.fitness_level;
    v_sort := (v_entry ->> 'sort_order')::smallint;
    v_entitlement := null;
    if jsonb_typeof(v_entry -> 'entitlement') = 'string' then
      select d.id into v_entitlement from public.entitlement_definitions d where d.key = v_entry ->> 'entitlement';
    end if;
    item := v_entry ->> 'workout';
    detail := format('%s/%s #%s %s', v_focus, v_difficulty, v_sort, coalesce(v_entry ->> 'entitlement', 'free'));

    select * into v_row from public.free_workout_listings l where l.workout_id = v_workout;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order, entitlement_id)
        values (v_workout, v_focus, v_difficulty, v_sort, v_entitlement);
      end if;
    elsif v_row.focus = v_focus and v_row.difficulty = v_difficulty and v_row.sort_order = v_sort
          and v_row.entitlement_id is not distinct from v_entitlement and v_row.unlisted_at is null then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.free_workout_listings l
        set focus = v_focus, difficulty = v_difficulty, sort_order = v_sort, entitlement_id = v_entitlement, unlisted_at = null
        where l.workout_id = v_workout;
      end if;
    end if;
    return next;
  end loop;

  for v_row in
    select * from public.free_workout_listings l
    where l.unlisted_at is null and not (l.workout_id = any (v_seen))
    order by l.focus, l.difficulty, l.sort_order
  loop
    item := (select w.slug from public.workouts w where w.id = v_row.workout_id);
    action := 'unlisted';
    detail := 'absent from the payload; unlisted_at = now(), the row is kept';
    v_unlisted := v_unlisted + 1;
    if not p_dry_run then
      update public.free_workout_listings l set unlisted_at = now() where l.workout_id = v_row.workout_id;
    end if;
    return next;
  end loop;

  set constraints public.free_workout_listings_position_key immediate;

  scope := 'summary'; item := case when p_dry_run then 'dry_run' else 'applied' end; action := 'ok';
  detail := format('listings created=%s updated=%s skipped=%s unlisted=%s', v_created, v_updated, v_skipped, v_unlisted);
  return next;
end $$;

revoke all on function private.import_free_workout_listings(jsonb, jsonb, boolean) from public, anon, authenticated;
