-- MED1 (DR7's server half), RFC-0011 MED-M2 (§F.3, §F.4; D-060 Q6, D-061): Restart plan.
--
--   1. `program_enrollments.restarted_from_enrollment_id`: the enrolment a restart replaced. `on delete set null`, so
--      `reset_progress` (cutoff deletes) and `delete_training_history` never fail on the link; never the row itself
--      (check); indexed for that foreign key. Readable through the existing select-own policy; still no client write.
--      `export_my_data` builds enrolments with `to_jsonb(e)`, so the export carries it (data-export 1.5.0).
--   2. `public.restart_program(p_enrollment_id, p_client_enrollment_id)`, the seventeenth `security definer` RPC
--      (P-005 16 -> 17): ends the caller's enrolment of a programme and starts a new one at day 1 on the programme's
--      currently published release, in one transaction, idempotent on the new enrolment's client id. It deletes
--      nothing: sessions, set logs, feedback, the streak and the weekly goal stay; RFC-0004's adjustment level starts
--      at 0 because adjustments belong to an enrolment. Every statement is predicated on auth.uid().
--
-- Rollback/forward fix: revoke execute on restart_program (the client hides the action, no data loss); the column
-- stays. Seed/fixture impact: none.

-- 1. The restart link -------------------------------------------------------------------------------------------------------------
alter table public.program_enrollments
  add column restarted_from_enrollment_id uuid
    references public.program_enrollments (id) on delete set null,
  add constraint program_enrollments_restart_not_self_ck check (restarted_from_enrollment_id <> id);
create index program_enrollments_restarted_from_idx on public.program_enrollments (restarted_from_enrollment_id);

comment on column public.program_enrollments.restarted_from_enrollment_id is
  'RFC-0011 §F.4: the enrolment that restart_program() replaced with this one; null for a plain enrolment or after the '
  'old row was deleted.';

-- 2. restart_program -------------------------------------------------------------------------------------------------------------
create or replace function public.restart_program(p_enrollment_id uuid, p_client_enrollment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_old public.program_enrollments%rowtype;
  v_new public.program_enrollments%rowtype;
  v_active public.program_enrollments%rowtype;
  v_sess public.workout_sessions%rowtype;
  v_program uuid;
  v_target uuid;
  v_timezone text;
  v_key text;
begin
  -- 1. Caller and arguments.
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_enrollment_id is null or p_client_enrollment_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field',
      case when p_enrollment_id is null then 'p_enrollment_id' else 'p_client_enrollment_id' end));
  end if;

  -- 2. Replay first: a retried restart is answered although the old enrolment is no longer active.
  select * into v_new from public.program_enrollments e
  where e.user_id = v_user and e.client_enrollment_id = p_client_enrollment_id;
  if found then
    if v_new.restarted_from_enrollment_id is distinct from p_enrollment_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_new.id));
    end if;
    return private.restart_json(v_new, false);
  end if;

  -- 3. Consents in force (as enroll_in_program, SB3a).
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  -- 4. The caller's enrolment, locked; a concurrent restart of it waits here and then sees it abandoned.
  select * into v_old from public.program_enrollments e
  where e.id = p_enrollment_id and e.user_id = v_user
  for update;
  if not found then
    perform private.api_error('ENROLLMENT_NOT_FOUND', 'PT404', jsonb_build_object('enrollment_id', p_enrollment_id));
  end if;
  -- A same-id retry that waited on this lock is answered by the restart it waited for, not refused.
  select * into v_new from public.program_enrollments e
  where e.user_id = v_user and e.client_enrollment_id = p_client_enrollment_id;
  if found then
    if v_new.restarted_from_enrollment_id is distinct from p_enrollment_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_new.id));
    end if;
    return private.restart_json(v_new, false);
  end if;
  if v_old.status = 'abandoned' then
    perform private.api_error('ENROLLMENT_NOT_ACTIVE', 'PT409', jsonb_build_object('enrollment_id', v_old.id, 'status', v_old.status));
  end if;
  if v_old.status = 'completed' then
    select * into v_active from public.program_enrollments e where e.user_id = v_user and e.status = 'active';
    if found then
      perform private.api_error('ENROLLMENT_ACTIVE_EXISTS', 'PT409',
        jsonb_build_object('active_enrollment_id', v_active.id, 'active_client_enrollment_id', v_active.client_enrollment_id));
    end if;
  end if;

  -- 5. No workout in progress in it (RFC-0011 Q-12): the client offers to end or discard it first.
  select * into v_sess from public.workout_sessions s where s.enrollment_id = v_old.id and s.status = 'active' limit 1;
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_sess.id, 'client_session_id', v_sess.client_session_id));
  end if;

  -- 6. The programme's currently published release (the pinned one if still published) and its entitlement.
  select pr.program_id into v_program from public.program_releases pr where pr.id = v_old.program_release_id;
  select pr.id into v_target from public.program_releases pr where pr.program_id = v_program and pr.status = 'published';
  if v_target is null then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', v_old.program_release_id));
  end if;
  if not private.can_access_program_release(v_user, v_target) then
    select d.key into v_key
    from public.program_release_entitlements pre
    join public.entitlement_definitions d on d.id = pre.entitlement_id
    where pre.program_release_id = v_target;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('program_release_id', v_target, 'entitlement_key', v_key));
  end if;

  -- 7. An active old enrolment is abandoned; a completed one stays completed.
  if v_old.status = 'active' then
    update public.program_enrollments e
    set status = 'abandoned', abandoned_at = now()
    where e.id = v_old.id;
  end if;

  -- 8. The new enrolment at day 1, on the caller's local date.
  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  begin
    insert into public.program_enrollments (user_id, client_enrollment_id, program_release_id, status, started_on,
                                            restarted_from_enrollment_id)
    values (v_user, p_client_enrollment_id, v_target, 'active', private.current_local_date(now(), coalesce(v_timezone, 'UTC')),
            v_old.id)
    returning * into v_new;
  exception when unique_violation then
    -- Only another plan that became active since step 4 can collide here (the client id was checked in step 2, and a
    -- concurrent call with the same id waits on the step-4 lock); the old enrolment's update is rolled back with it.
    select * into v_active from public.program_enrollments e where e.user_id = v_user and e.status = 'active';
    perform private.api_error('ENROLLMENT_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('active_enrollment_id', v_active.id, 'active_client_enrollment_id', v_active.client_enrollment_id));
  end;

  -- 9. The enrolment, the link, the release and whether it changed.
  return private.restart_json(v_new, true);
end $$;

-- The restart answer: enrollment_json plus the link, the release and release_changed against the replaced enrolment
-- (false when that row has since been deleted).
create or replace function private.restart_json(p_enrollment public.program_enrollments, p_created boolean)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select private.enrollment_json(p_enrollment, p_created) || jsonb_build_object(
    'restarted_from_enrollment_id', p_enrollment.restarted_from_enrollment_id,
    'program_release_id', p_enrollment.program_release_id,
    'release_changed', coalesce((select o.program_release_id <> p_enrollment.program_release_id
                                 from public.program_enrollments o where o.id = p_enrollment.restarted_from_enrollment_id), false));
$$;

comment on function public.restart_program(uuid, uuid) is
  'RFC-0011 §F.3: abandons the caller''s active enrolment (a completed one stays completed) and starts a new one at day 1 '
  'on the programme''s published release; deletes nothing; idempotent on p_client_enrollment_id.';

revoke all on function private.restart_json(public.program_enrollments, boolean) from public, anon, authenticated;
revoke all on function public.restart_program(uuid, uuid) from public, anon;
grant execute on function public.restart_program(uuid, uuid) to authenticated;
