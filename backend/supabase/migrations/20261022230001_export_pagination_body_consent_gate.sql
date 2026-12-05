-- SB3c: export pagination (SB3a-F01, RFC-0005 §D.5 `p_sections`) and the body-measurement consent gate
-- (SB3a-F02, RFC-0005 Q-1 as decided by the coordinator).
--
--   1. private.data_rights_limits() gains `export_session_page_size` (100): the most workout sessions one
--      paged export call returns. SB3a measured about 4-16 ms of server time per 8-exercise session, so a
--      page stays near 1-2 s against the 8 s `authenticated` statement timeout.
--   2. public.export_my_data(uuid) is replaced by export_my_data(p_client_request_id uuid,
--      p_sections text[] default null, p_after_session_id uuid default null). A call without p_sections
--      is the data-export 1.0.0 call, unchanged (one statement, every section, no page). A call with
--      p_sections returns only those sections plus a `page` object; `workout_sessions` then holds at most
--      one page after p_after_session_id, and `page.next_after_session_id` is the cursor for the next
--      call (null on the last page). A request id is one export: every call of a paged export reuses it,
--      so only the first call takes one of the three daily slots (RFC-0005 §D.5's replay rule).
--      The signature changes, so the old function is dropped and the new one granted again; PostgREST
--      resolves both call forms by named arguments.
--   3. A restrictive RLS policy for insert and for update on public.body_measurements: the caller must
--      hold an in-force health_notice grant of the current version (the predicate of
--      private.consent_in_force, inlined because client roles have no usage on schema private). Select
--      and delete stay open to the owner, so a user can still read and erase their own data.
--
-- Rollback is a forward fix: restore the 20261022210001 body under the old signature, or drop the policies
-- `body_measurements_require_health_notice_insert` and `..._update`. Seed/fixture impact: none.

-- 1. Limits ---------------------------------------------------------------------------------------------------
create or replace function private.data_rights_limits()
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'window_seconds', 86400,
    'exports_per_window', 3,
    'consent_changes_per_window', 20,
    'export_limit_bytes', 20971520,
    'export_session_page_size', 100);
$$;

-- 2. export_my_data with sections and a session page (contracts/backend/data-export.v1.md 1.1.0) -----------
drop function public.export_my_data(uuid);

-- Every read is predicated on v_user. Adding a user-owned table without reading it here fails T-204.
create function public.export_my_data(
  p_client_request_id uuid,
  p_sections text[] default null,
  p_after_session_id uuid default null)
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
    'body_measurements', 'entitlements', 'enrollments', 'workout_sessions', 'export_requests'];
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
    'workout_sessions', case when 'workout_sessions' = any(v_sections) then coalesce((
      select jsonb_agg(to_jsonb(s) || jsonb_build_object(
               'workout_key', w.slug,
               'workout_title', (select t.title from public.workout_release_translations t where t.workout_release_id = s.workout_release_id
                                 order by (t.locale = v_locale) desc, t.locale limit 1),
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
      join public.workout_releases wr on wr.id = s.workout_release_id
      join public.workouts w on w.id = wr.workout_id
      where s.user_id = v_user and (not v_paged or pg.rn <= v_page_size)), '[]'::jsonb) end,
    'export_requests', case when 'export_requests' = any(v_sections) then coalesce((
      select jsonb_agg(jsonb_build_object('client_request_id', r.client_request_id, 'requested_at', r.requested_at)
             order by r.requested_at, r.client_request_id)
      from private.data_export_requests r where r.user_id = v_user), '[]'::jsonb) end,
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

revoke all on function public.export_my_data(uuid, text[], uuid) from public, anon;
grant execute on function public.export_my_data(uuid, text[], uuid) to authenticated;

-- 3. body_measurements writes need an in-force health notice (RFC-0005 §C.1, Q-1) ---------------------------
-- The inlined predicate is private.consent_in_force()'s: a current-version grant whose latest change, if
-- any, is `renewed`. It runs as the caller, whose own consents and changes are readable (select-own RLS).
create policy body_measurements_require_health_notice_insert on public.body_measurements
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

create policy body_measurements_require_health_notice_update on public.body_measurements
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

-- The private revoke sweep (S06-D06) is not needed: this migration creates no private function.
