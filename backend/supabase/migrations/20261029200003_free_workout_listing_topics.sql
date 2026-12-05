-- CNT3b, RFC-0009 M4 (§C.3.2; D-056): workout topics for the search "workout type" browse and "popular goals".
--
--   1. `public.workout_topic` (append-only): fat_burn, muscle_building, keep_fit, hiit, warm_up, stretch, mobility.
--      "With equipment" and "quick" are derived by the client, never stored (§C.3.2).
--   2. `public.free_workout_listing_topics (workout_id → free_workout_listings, topic)`, primary key
--      `(workout_id, topic)`, index `(topic, workout_id)` for the topic read. Curation keyed by the stable workout
--      identity, so a topic change never creates a release (RFC-0003 §3.1 pattern).
--      RLS: `authenticated` (guests included) selects the topics of a **listed** listing; `anon` holds nothing (P-001,
--      CNT3a-D14); no client write (S04-D03).
--   3. `private.import_free_workout_listings()` replaced: the body is 20261024120004's with an optional `topics`
--      array (unique values of the enum; absent = no topics). Topics are part of the change comparison, so a topic
--      change alone is `updated`. A topic membership is not content: the import deletes the topic rows a listing no
--      longer names (CNT3b-D04); the listing row itself is still only ever unlisted.
--
-- Rollback/forward fix: re-import the listings with the corrected topics; a broken import gets a corrective
-- migration restoring 20261024120004's body (which leaves the topic rows as they are).

create type public.workout_topic as enum ('fat_burn', 'muscle_building', 'keep_fit', 'hiit', 'warm_up', 'stretch', 'mobility');

create table public.free_workout_listing_topics (
  workout_id uuid not null references public.free_workout_listings (workout_id) on delete restrict,
  topic public.workout_topic not null,
  created_at timestamptz not null default now(),
  primary key (workout_id, topic)
);
create index free_workout_listing_topics_topic_idx on public.free_workout_listing_topics (topic, workout_id);

alter table public.free_workout_listing_topics enable row level security;
revoke all on table public.free_workout_listing_topics from public, anon, authenticated;
grant select on table public.free_workout_listing_topics to authenticated;

create policy free_workout_listing_topics_select_listed on public.free_workout_listing_topics
  for select to authenticated using (exists (
    select 1 from public.free_workout_listings l
    where l.workout_id = free_workout_listing_topics.workout_id and l.unlisted_at is null));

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
  v_area public.workout_area;
  v_topics text[];
  v_current_topics text[];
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
           or (e ? 'entitlement' and jsonb_typeof(e -> 'entitlement') not in ('string', 'null'))
           or (e ? 'area' and jsonb_typeof(e -> 'area') not in ('string', 'null'))
           or (jsonb_typeof(e -> 'area') = 'string'
               and (e ->> 'area') not in (select unnest(enum_range(null::public.workout_area))::text))
           or (e ? 'topics' and jsonb_typeof(e -> 'topics') <> 'array')
           or exists (select 1 from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'topics')) t
                      where jsonb_typeof(t) <> 'string'
                         or (t #>> '{}') not in (select unnest(enum_range(null::public.workout_topic))::text))
           or jsonb_array_length(private.jsonb_array_or_empty(e -> 'topics'))
              <> (select count(distinct t) from jsonb_array_elements(private.jsonb_array_or_empty(e -> 'topics')) t)) x;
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
    v_area := case when jsonb_typeof(v_entry -> 'area') = 'string' then (v_entry ->> 'area')::public.workout_area end;
    v_topics := array(select t from jsonb_array_elements_text(private.jsonb_array_or_empty(v_entry -> 'topics')) t order by t);
    v_current_topics := array(select t.topic::text from public.free_workout_listing_topics t
                              where t.workout_id = v_workout order by t.topic::text);
    v_entitlement := null;
    if jsonb_typeof(v_entry -> 'entitlement') = 'string' then
      select d.id into v_entitlement from public.entitlement_definitions d where d.key = v_entry ->> 'entitlement';
    end if;
    item := v_entry ->> 'workout';
    detail := format('%s/%s #%s %s area=%s topics=%s', v_focus, v_difficulty, v_sort, coalesce(v_entry ->> 'entitlement', 'free'),
      coalesce(v_area::text, 'none'), coalesce(nullif(array_to_string(v_topics, ','), ''), 'none'));

    select * into v_row from public.free_workout_listings l where l.workout_id = v_workout;
    if not found then
      action := 'created';
      v_created := v_created + 1;
      if not p_dry_run then
        insert into public.free_workout_listings (workout_id, focus, difficulty, sort_order, entitlement_id, area)
        values (v_workout, v_focus, v_difficulty, v_sort, v_entitlement, v_area);
      end if;
    elsif v_row.focus = v_focus and v_row.difficulty = v_difficulty and v_row.sort_order = v_sort
          and v_row.entitlement_id is not distinct from v_entitlement and v_row.area is not distinct from v_area
          and v_current_topics = v_topics and v_row.unlisted_at is null then
      action := 'skipped';
      v_skipped := v_skipped + 1;
    else
      action := 'updated';
      v_updated := v_updated + 1;
      if not p_dry_run then
        update public.free_workout_listings l
        set focus = v_focus, difficulty = v_difficulty, sort_order = v_sort, entitlement_id = v_entitlement, area = v_area,
            unlisted_at = null
        where l.workout_id = v_workout;
      end if;
    end if;
    if not p_dry_run and v_current_topics is distinct from v_topics then
      delete from public.free_workout_listing_topics t
      where t.workout_id = v_workout and not (t.topic::text = any (v_topics));
      insert into public.free_workout_listing_topics (workout_id, topic)
      select v_workout, x::public.workout_topic from unnest(v_topics) x
      on conflict (workout_id, topic) do nothing;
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
    detail := 'absent from the payload; unlisted_at = now(), the row and its topics are kept (hidden with the listing)';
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
