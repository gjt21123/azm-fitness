-- BEP2 M4 (RFC-0010 §C.4, §J; D-056 Q9 reversed by D-055, D-057 Q-5): Continue x% from History.
--
-- Forward-only; no applied migration is edited.
--   public.resume_workout(p_client_session_id, p_source_client_session_id, p_started_at), the fifteenth
--   `security definer` RPC (P-005 = sixteen with M6). It starts a new active session linked to one of the caller's
--   `partial` sessions and copies the source's snapshot rows (not the release), so a resumption plays exactly what the
--   source played, even for a custom workout edited or deleted since (RFC-0008) or after a FB1 level change. No set
--   log is copied: each session's totals stay its own. A resumption is an ordinary session from then on.
--
--   Steps (§C.4): auth and arguments; replay on (user_id, client_session_id), IDEMPOTENCY_PAYLOAD_MISMATCH unless the
--   stored row resumes this source; the consent gate; the source (SESSION_NOT_FOUND for a missing or another user's
--   id); the new SESSION_NOT_RESUMABLE reasons `not_partial`, `already_resumed`, `enrollment_not_active`,
--   `release_unavailable`; the entitlement re-check of the source's start RPC (free under D-044); one active session;
--   the 14-day/5-minute window; the insert and the snapshot copy; the start JSON plus `resume`.
--
--   BEP2-D04: `resume_from_sort_order` is the source's done + 1, capped at the snapshot's last position, so a partial
--   that had logged every exercise resumes at its last one (a resumption past the end could never be completed,
--   because complete_workout refuses a session with no completed set).
--   BEP2-D05: the sequential lock is not re-checked (§C.4: the frontier only moves forward).
--
-- Rollback/forward fix: revoke execute on resume_workout (no data loss; resumption rows stay ordinary sessions).
-- Seed/fixture impact: none.

create or replace function public.resume_workout(
  p_client_session_id uuid,
  p_source_client_session_id uuid,
  p_started_at timestamptz)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_src public.workout_sessions%rowtype;
  v_active public.workout_sessions%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_wr public.workout_releases%rowtype;
  v_listing public.free_workout_listings%rowtype;
  v_progress jsonb;
  v_next smallint;
  v_key text;
  v_constraint text;
begin
  -- 1. Caller and arguments.
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_source_client_session_id is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_src from public.workout_sessions s
  where s.user_id = v_user and s.client_session_id = p_source_client_session_id;

  -- 2. Replay: the stored resumption of this source, whatever its status now.
  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    if v_src.id is null or v_sess.resumes_session_id is distinct from v_src.id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    v_progress := private.session_progress(v_src.id);
    return private.session_json(v_sess, false) || jsonb_build_object('resume', jsonb_build_object(
      'source_session_id', v_src.id, 'next_sort_order', v_sess.resume_from_sort_order,
      'done', v_progress -> 'done', 'total', v_progress -> 'total', 'percent', v_progress -> 'percent'));
  end if;

  -- 3. The four consents in force (RFC-0005 §C.3), as every start.
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  -- 4. The source and whether it can be resumed. Another user's id answers like a missing one (CW1a-D02).
  if v_src.id is null then
    perform private.api_error('SESSION_NOT_FOUND', 'PT404', jsonb_build_object('client_session_id', p_source_client_session_id));
  end if;
  if v_src.status <> 'partial' then
    perform private.api_error('SESSION_NOT_RESUMABLE', 'PT409', jsonb_build_object('session_id', v_src.id, 'reason', 'not_partial'));
  end if;
  if exists (select 1 from public.workout_sessions s where s.resumes_session_id = v_src.id) then
    perform private.api_error('SESSION_NOT_RESUMABLE', 'PT409', jsonb_build_object('session_id', v_src.id, 'reason', 'already_resumed'));
  end if;
  if v_src.enrollment_id is not null then
    select * into v_enr from public.program_enrollments e where e.id = v_src.enrollment_id and e.user_id = v_user;
    if not found or v_enr.status <> 'active' then
      perform private.api_error('SESSION_NOT_RESUMABLE', 'PT409', jsonb_build_object('session_id', v_src.id, 'reason', 'enrollment_not_active'));
    end if;
  end if;
  if v_src.workout_release_id is not null then
    -- S14-D06: a retired release keeps serving what pinned it; a draft never does.
    select * into v_wr from public.workout_releases r where r.id = v_src.workout_release_id;
    if not found or v_wr.status not in ('published', 'retired') then
      perform private.api_error('SESSION_NOT_RESUMABLE', 'PT409', jsonb_build_object('session_id', v_src.id, 'reason', 'release_unavailable'));
    end if;
  end if;

  -- 5. The entitlement re-check of the source's start RPC (free access under D-044 makes it pass; a custom session
  --    has none, RFC-0008 Q-9).
  if v_src.enrollment_id is not null then
    if exists (
        select 1 from public.program_release_entitlements pre
        where pre.program_release_id = v_enr.program_release_id
          and not private.has_effective_entitlement(v_user, pre.entitlement_id))
       and not private.free_access_active() then
      select d.key into v_key
      from public.program_release_entitlements pre
      join public.entitlement_definitions d on d.id = pre.entitlement_id
      where pre.program_release_id = v_enr.program_release_id;
      perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
        jsonb_build_object('program_release_id', v_enr.program_release_id, 'entitlement_key', v_key));
    end if;
  elsif v_src.workout_release_id is not null then
    select * into v_listing from public.free_workout_listings l where l.workout_id = v_wr.workout_id;
    if found and v_listing.entitlement_id is not null
       and not private.has_effective_entitlement(v_user, v_listing.entitlement_id)
       and not private.free_access_active() then
      select d.key into v_key from public.entitlement_definitions d where d.id = v_listing.entitlement_id;
      perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
        jsonb_build_object('workout_id', v_wr.workout_id, 'entitlement_key', v_key));
    end if;
  end if;

  -- 6. One active session of any kind, and the offline window.
  select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end if;
  if p_started_at < now() - interval '14 days' or p_started_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'started_at'));
  end if;

  -- 7. The new session, linked to the source (BEP2-D04: capped at the last position).
  v_progress := private.session_progress(v_src.id);
  v_next := greatest(1, least((v_progress ->> 'done')::int + 1, (v_progress ->> 'total')::int))::smallint;
  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id,
                                         custom_workout_id, custom_title, status, started_at,
                                         resumes_session_id, resume_from_sort_order)
    values (v_user, p_client_session_id, v_src.enrollment_id, v_src.program_day_id, v_src.workout_release_id,
            v_src.custom_workout_id, v_src.custom_title, 'active', p_started_at, v_src.id, v_next)
    returning * into v_sess;
  exception when unique_violation then
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint = 'workout_sessions_resumes_uidx' then
      perform private.api_error('SESSION_NOT_RESUMABLE', 'PT409', jsonb_build_object('session_id', v_src.id, 'reason', 'already_resumed'));
    end if;
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      if v_sess.resumes_session_id is distinct from v_src.id then
        perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
      end if;
      return private.session_json(v_sess, false) || jsonb_build_object('resume', jsonb_build_object(
        'source_session_id', v_src.id, 'next_sort_order', v_sess.resume_from_sort_order,
        'done', v_progress -> 'done', 'total', v_progress -> 'total', 'percent', v_progress -> 'percent'));
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  -- 8. Copy the snapshot, not the release; no set log.
  insert into public.session_exercises (session_id, sort_order, workout_item_id, prescribed_exercise_release_id,
                                        exercise_release_id, substitution_reason, prescription)
  select v_sess.id, x.sort_order, x.workout_item_id, x.prescribed_exercise_release_id,
         x.exercise_release_id, x.substitution_reason, x.prescription
  from public.session_exercises x
  where x.session_id = v_src.id
  order by x.sort_order;

  -- 9. The start JSON plus the resume block.
  return private.session_json(v_sess, true) || jsonb_build_object('resume', jsonb_build_object(
    'source_session_id', v_src.id, 'next_sort_order', v_next,
    'done', v_progress -> 'done', 'total', v_progress -> 'total', 'percent', v_progress -> 'percent'));
end $$;

comment on function public.resume_workout(uuid, uuid, timestamptz) is
  'RFC-0010 §C.4: starts an active session that resumes one of the caller''s partial sessions from its next '
  'exercise, copying the source''s snapshot. One resumption per partial session.';

revoke all on function public.resume_workout(uuid, uuid, timestamptz) from public, anon;
grant execute on function public.resume_workout(uuid, uuid, timestamptz) to authenticated;
