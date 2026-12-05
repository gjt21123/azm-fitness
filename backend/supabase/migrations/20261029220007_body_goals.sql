-- BEP2 M7 (RFC-0010 §G.2, §G.5, §J; D-057 Q-10, Q-12): target weight in public.body_goals.
--
-- Forward-only; no applied migration is edited.
--   1. public.body_goals: one row per user, the target weight in kg (20..300). RLS mirrors body_measurements:
--      select/insert/update/delete own; restrictive `body_goals_permanent_users_only` (no guest, every command,
--      ADR-0008 §2); restrictive `body_goals_require_health_notice_insert`/`_update` (an in-force health notice, the
--      SB3c predicate inlined as on body_measurements). Delete is allowed without the notice. Writes are a direct
--      PostgREST upsert on the primary key (`on_conflict=user_id`, merge-duplicates), so no RPC (AGENTS.md: RLS is
--      sufficient). Column grants: insert (user_id, target_weight_kg); update (user_id, target_weight_kg), because a
--      PostgREST upsert sets every sent column, the conflict key included (BEP2-D09; the profiles and
--      body_measurements practice, P-002); the update policy pins user_id to the caller. `updated_at` by the existing
--      private.set_updated_at() trigger.
--   2. private.destroy_training_records(), redefined from 20261022210001: it also deletes the caller's body_goals row
--      (health-notice withdrawal and delete_training_history) and returns a `body_goals` count. reset_progress (M6)
--      keeps it; account deletion cascades.
--   3. public.export_my_data(), redefined from the body current on development (20261029120001): a `body_goals`
--      section (also accepted in `p_sections`, appended last to the section order; data-export 1.4.0, format_version
--      stays 1). The `workout_sessions` entries carry `resumes_session_id` and `resume_from_sort_order` through
--      to_jsonb() and may be `partial`.
--   4. The private revoke sweep (S06-D06).
--
-- Rollback/forward fix: dropping body_goals deletes user goals and is done only after an export notice (RFC-0010 §J);
-- a broken policy gets a corrective migration. Seed/fixture impact: none.

-- 1. body_goals ------------------------------------------------------------------------------------------------------------
create table public.body_goals (
  user_id uuid primary key references auth.users (id) on delete cascade,
  target_weight_kg numeric(5, 2) not null check (target_weight_kg between 20 and 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.body_goals is
  'RFC-0010 §G.2: the user''s target weight (body data under the health notice; permanent users only). Kept by '
  'reset_progress, destroyed by withdrawal and delete_training_history, exported in the body_goals section.';

create trigger trg_body_goals_updated_at
  before update on public.body_goals
  for each row execute function private.set_updated_at();

alter table public.body_goals enable row level security;
revoke all on table public.body_goals from public, anon, authenticated;
grant select, delete on table public.body_goals to authenticated;
grant insert (user_id, target_weight_kg) on table public.body_goals to authenticated;
grant update (user_id, target_weight_kg) on table public.body_goals to authenticated;

create policy body_goals_select_own on public.body_goals
  for select to authenticated using (user_id = (select auth.uid()));
create policy body_goals_insert_own on public.body_goals
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy body_goals_update_own on public.body_goals
  for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy body_goals_delete_own on public.body_goals
  for delete to authenticated using (user_id = (select auth.uid()));

create policy body_goals_permanent_users_only on public.body_goals
  as restrictive
  for all
  to authenticated
  using (((select auth.jwt()) ->> 'is_anonymous')::boolean is not true)
  with check (((select auth.jwt()) ->> 'is_anonymous')::boolean is not true);

create policy body_goals_require_health_notice_insert on public.body_goals
  as restrictive
  for insert
  to authenticated
  with check (exists (
    select 1
    from public.user_consents uc
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where uc.user_id = (select auth.uid()) and v.document_kind = 'health_notice' and v.is_current
      and coalesce((
        select c.change from public.user_consent_changes c
        where c.consent_id = uc.id
        order by c.sequence_number desc
        limit 1), 'renewed') = 'renewed'));

create policy body_goals_require_health_notice_update on public.body_goals
  as restrictive
  for update
  to authenticated
  using (true)
  with check (exists (
    select 1
    from public.user_consents uc
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where uc.user_id = (select auth.uid()) and v.document_kind = 'health_notice' and v.is_current
      and coalesce((
        select c.change from public.user_consent_changes c
        where c.consent_id = uc.id
        order by c.sequence_number desc
        limit 1), 'renewed') = 'renewed'));

-- 2. destroy_training_records ----------------------------------------------------------------------------------------------
create or replace function private.destroy_training_records(p_user uuid)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_sessions integer;
  v_enrollments integer;
  v_body integer;
  v_goals integer;
begin
  delete from public.workout_sessions s where s.user_id = p_user;
  get diagnostics v_sessions = row_count;
  delete from public.program_enrollments e where e.user_id = p_user;
  get diagnostics v_enrollments = row_count;
  delete from public.body_measurements b where b.user_id = p_user;
  get diagnostics v_body = row_count;
  delete from public.body_goals g where g.user_id = p_user;
  get diagnostics v_goals = row_count;
  return jsonb_build_object('enrollments', v_enrollments, 'sessions', v_sessions, 'body_measurements', v_body,
    'body_goals', v_goals);
end $$;

-- 3. export_my_data --------------------------------------------------------------------------------------------------------
create or replace function public.export_my_data(p_client_request_id uuid, p_sections text[] default null, p_after_session_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_limits jsonb := private.data_rights_limits();
  v_window interval := make_interval(secs => (private.data_rights_limits() ->> 'window_seconds')::integer);
  v_all_sections constant text[] := array['account', 'profile', 'goals', 'equipment', 'consents',
    'body_measurements', 'entitlements', 'enrollments', 'workout_sessions', 'export_requests', 'custom_workouts',
    'body_goals'];
  v_paged boolean := p_sections is not null;
  v_sections text[];
  v_page_size integer := (private.data_rights_limits() ->> 'export_session_page_size')::integer;
  v_after_at timestamptz;
  v_count integer;
  v_oldest timestamptz;
  v_locale public.locale_code;
  v_export jsonb;
  v_bytes integer;
begin
  if v_user is null or not exists (select 1 from auth.users u where u.id = v_user) then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_request_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_client_request_id'));
  end if;
  if v_paged and (cardinality(p_sections) = 0 or array_position(p_sections, null) is not null
                  or not p_sections <@ v_all_sections) then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_sections'));
  end if;
  v_sections := case when v_paged then p_sections else v_all_sections end;
  if p_after_session_id is not null then
    if not 'workout_sessions' = any(v_sections) or not v_paged then
      perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_after_session_id'));
    end if;
    -- Another user's session and a missing one answer the same.
    select s.started_at into v_after_at from public.workout_sessions s
    where s.id = p_after_session_id and s.user_id = v_user;
    if v_after_at is null then
      perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_after_session_id'));
    end if;
  end if;

  -- Timestamps in the file are UTC (data-export.v1.md); local to this transaction.
  perform set_config('TimeZone', 'UTC', true);

  -- Rate limit (RFC-0005 §D.5): purge the caller's expired rows; a replayed request id is free, so every
  -- call of one paged export uses the one slot its first call took.
  delete from private.data_export_requests r where r.user_id = v_user and r.requested_at <= now() - v_window;
  if not exists (select 1 from private.data_export_requests r
                 where r.user_id = v_user and r.client_request_id = p_client_request_id) then
    select count(*), min(r.requested_at) into v_count, v_oldest
    from private.data_export_requests r where r.user_id = v_user;
    if v_count >= (v_limits ->> 'exports_per_window')::integer then
      perform private.api_error('RATE_LIMITED', 'PT429', jsonb_build_object('retry_after_seconds',
        greatest(1, ceil(extract(epoch from (v_oldest + v_window - now())))::integer)));
    end if;
    insert into private.data_export_requests (user_id, client_request_id) values (v_user, p_client_request_id)
    on conflict (user_id, client_request_id) do nothing;
  end if;

  select coalesce((select p.locale from public.profiles p where p.user_id = v_user), 'ar') into v_locale;

  -- One statement, so one snapshot per call. A section that was not asked for is not read (its CASE branch
  -- is never evaluated) and its key is removed below.
  with page as (
    select s.id, row_number() over (order by s.started_at, s.id) as rn
    from public.workout_sessions s
    where 'workout_sessions' = any(v_sections) and s.user_id = v_user
      and (p_after_session_id is null or (s.started_at, s.id) > (v_after_at, p_after_session_id))
    order by s.started_at, s.id
    limit case when v_paged then v_page_size + 1 end)
  select jsonb_build_object(
    'format', 'azm-data-export',
    'format_version', 1,
    'generated_at', now(),
    'user_id', v_user,
    'locale', v_locale,
    'account', case when 'account' = any(v_sections) then (
      select jsonb_build_object('id', u.id, 'email', u.email, 'is_anonymous', u.is_anonymous,
        'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at,
        'providers', coalesce((select jsonb_agg(distinct i.provider order by i.provider) from auth.identities i
                               where i.user_id = v_user), '[]'::jsonb))
      from auth.users u where u.id = v_user) end,
    'profile', case when 'profile' = any(v_sections) then (
      select to_jsonb(p) from public.profiles p where p.user_id = v_user) end,
    'goals', case when 'goals' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('code', g.code,
               'name', (select t.name from public.goal_translations t where t.goal_id = g.id
                        order by (t.locale = v_locale) desc, t.locale limit 1),
               'created_at', ug.created_at) order by g.code)
      from public.user_goals ug join public.goals g on g.id = ug.goal_id
      where ug.user_id = v_user), '[]'::jsonb) end,
    'equipment', case when 'equipment' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('code', e.code,
               'name', (select t.name from public.equipment_translations t where t.equipment_id = e.id
                        order by (t.locale = v_locale) desc, t.locale limit 1),
               'created_at', ue.created_at) order by e.code)
      from public.user_equipment ue join public.equipment e on e.id = ue.equipment_id
      where ue.user_id = v_user), '[]'::jsonb) end,
    'consents', case when 'consents' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('consent_id', uc.id, 'document_kind', v.document_kind,
               'locale', v.locale, 'version_label', v.version_label, 'content_sha256', v.content_sha256,
               'source_url', v.source_url, 'accepted_at', uc.accepted_at, 'is_current_version', v.is_current,
               'in_force', private.consent_in_force(uc.id),
               'changes', coalesce((
                 select jsonb_agg(jsonb_build_object('change_id', c.id, 'client_change_id', c.client_change_id,
                          'sequence_number', c.sequence_number, 'change', c.change, 'changed_at', c.changed_at)
                        order by c.sequence_number)
                 from public.user_consent_changes c where c.consent_id = uc.id and c.user_id = v_user), '[]'::jsonb))
             order by uc.accepted_at, uc.id)
      from public.user_consents uc join public.legal_document_versions v on v.id = uc.legal_document_version_id
      where uc.user_id = v_user), '[]'::jsonb) end,
    'body_measurements', case when 'body_measurements' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(b) order by b.measured_at, b.id)
      from public.body_measurements b where b.user_id = v_user), '[]'::jsonb) end,
    -- The grant's source reference column is excluded: it may hold a store purchase token (RFC-0005 §D.2).
    'entitlements', case when 'entitlements' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('grant_id', ug.id, 'entitlement_key', d.key, 'source_type', ug.source_type,
               'valid_from', ug.valid_from, 'valid_until', ug.valid_until, 'revoked_at', ug.revoked_at,
               'revoke_reason', ug.revoke_reason, 'created_at', ug.created_at) order by ug.created_at, ug.id)
      from public.user_entitlement_grants ug join public.entitlement_definitions d on d.id = ug.entitlement_id
      where ug.user_id = v_user), '[]'::jsonb) end,
    'enrollments', case when 'enrollments' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(e) || jsonb_build_object(
               'program_key', pg.slug,
               'program_title', (select t.title from public.program_translations t where t.program_release_id = e.program_release_id
                                 order by (t.locale = v_locale) desc, t.locale limit 1),
               'adjustments', coalesce((
                 select jsonb_agg(to_jsonb(a) order by a.sequence_number)
                 from public.program_enrollment_adjustments a where a.enrollment_id = e.id and a.user_id = v_user), '[]'::jsonb))
             order by e.created_at, e.id)
      from public.program_enrollments e
      join public.program_releases pr on pr.id = e.program_release_id
      join public.programs pg on pg.id = pr.program_id
      where e.user_id = v_user), '[]'::jsonb) end,
    -- Left joins: a custom session has no release (RFC-0008 §B.6); its `workout_key` is null and its title is the
    -- name the user gave it at the start.
    'workout_sessions', case when 'workout_sessions' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(s) || jsonb_build_object(
               'workout_key', w.slug,
               'workout_title', coalesce((select t.title from public.workout_release_translations t where t.workout_release_id = s.workout_release_id
                                          order by (t.locale = v_locale) desc, t.locale limit 1), s.custom_title),
               'feedback', (select to_jsonb(f) from public.session_feedback f where f.session_id = s.id and f.user_id = v_user),
               'exercises', coalesce((
                 select jsonb_agg(to_jsonb(x) || jsonb_build_object(
                          'exercise_key', (select ex.slug from public.exercise_releases er join public.exercises ex on ex.id = er.exercise_id
                                           where er.id = x.exercise_release_id),
                          'exercise_name', (select t.name from public.exercise_translations t where t.exercise_release_id = x.exercise_release_id
                                            order by (t.locale = v_locale) desc, t.locale limit 1),
                          'set_logs', coalesce((
                            select jsonb_agg(to_jsonb(l) order by l.round_number, l.set_number, l.id)
                            from public.set_logs l where l.session_exercise_id = x.id and l.session_id = s.id), '[]'::jsonb))
                        order by x.sort_order)
                 from public.session_exercises x where x.session_id = s.id), '[]'::jsonb))
             order by s.started_at, s.id)
      from page pg
      join public.workout_sessions s on s.id = pg.id
      left join public.workout_releases wr on wr.id = s.workout_release_id
      left join public.workouts w on w.id = wr.workout_id
      where s.user_id = v_user and (not v_paged or pg.rn <= v_page_size)), '[]'::jsonb) end,
    'export_requests', case when 'export_requests' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('client_request_id', r.client_request_id, 'requested_at', r.requested_at)
             order by r.requested_at, r.client_request_id)
      from private.data_export_requests r where r.user_id = v_user), '[]'::jsonb) end,
    -- The user's definitions with their items; the exercise name in the export locale from the exercise's newest
    -- published release (any release when none is published).
    'custom_workouts', case when 'custom_workouts' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('id', cw.id, 'name', cw.name, 'rest_seconds', cw.rest_seconds,
               'revision', cw.revision, 'created_at', cw.created_at, 'updated_at', cw.updated_at,
               'items', coalesce((
                 select jsonb_agg(jsonb_build_object('sort_order', ci.sort_order,
                          'exercise_key', (select ex.slug from public.exercises ex where ex.id = ci.exercise_id),
                          'exercise_name', (select t.name from public.exercise_releases er
                                            join public.exercise_translations t on t.exercise_release_id = er.id
                                            where er.exercise_id = ci.exercise_id
                                            order by (er.status = 'published') desc, er.release_number desc,
                                                     (t.locale = v_locale) desc, t.locale limit 1),
                          'target_kind', ci.target_kind, 'target_value', ci.target_value) order by ci.sort_order)
                 from public.custom_workout_items ci where ci.custom_workout_id = cw.id and ci.user_id = v_user), '[]'::jsonb))
             order by cw.created_at, cw.id)
      from public.custom_workouts cw where cw.user_id = v_user), '[]'::jsonb) end,
    -- BEP2 (RFC-0010 §G.2): the target weight, or null when the user has none.
    'body_goals', case when 'body_goals' = any(v_sections) then (
      select jsonb_build_object('target_weight_kg', g.target_weight_kg, 'created_at', g.created_at, 'updated_at', g.updated_at)
      from public.body_goals g where g.user_id = v_user) end,
    'page', case when v_paged then jsonb_build_object(
      'sections', to_jsonb(array(select x from unnest(v_all_sections) with ordinality as a (x, n)
                                 where x = any(v_sections) order by n)),
      'session_page_size', v_page_size,
      'after_session_id', p_after_session_id,
      'next_after_session_id', (select pg.id from page pg where pg.rn = v_page_size
                                  and exists (select 1 from page p2 where p2.rn > v_page_size))) end)
  into v_export;

  v_export := v_export - array(select x from unnest(v_all_sections) x where not x = any(v_sections));
  if not v_paged then
    v_export := v_export - 'page';
  end if;

  v_bytes := octet_length(v_export::text);
  if v_bytes > (v_limits ->> 'export_limit_bytes')::integer then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object(
      'limit_bytes', (v_limits ->> 'export_limit_bytes')::integer, 'received_bytes', v_bytes));
  end if;
  return v_export;
end $$;

-- Grants and the owner are kept by `create or replace`; restated for the reader.
revoke all on function public.export_my_data(uuid, text[], uuid) from public, anon;
grant execute on function public.export_my_data(uuid, text[], uuid) to authenticated;

-- 4. Revoke the built-in PUBLIC EXECUTE from the private functions (S06-D06).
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
