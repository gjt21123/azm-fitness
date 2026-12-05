-- CT24-BE coordinator review: approval fields must be nonblank JSON strings.
-- Forward fix only; preserves existing ledger, digest and exact valid replay behavior.
-- All other importer logic is unchanged from 20261110120052.
create or replace function private.import_program_tab_memberships(p_import_id uuid, p_digest text, p_request jsonb)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
  v_request jsonb;
  v_previous private.program_tab_membership_imports%rowtype;
  v_entry jsonb;
  v_program uuid;
  v_before text;
  v_after text;
  v_result jsonb := '[]';
begin
  -- No public endpoint and no definer escalation. Only the trusted table owner/importer is granted access.
  if not has_table_privilege(current_user, 'private.program_tab_membership_imports', 'INSERT') then
    raise exception 'TAB_MEMBERSHIP_FORBIDDEN';
  end if;
  if p_import_id is null or p_digest is null or p_digest !~ '^[0-9a-f]{64}$'
     or jsonb_typeof(p_request) is distinct from 'object'
     or coalesce(p_request->>'mode', '') not in ('merge', 'replace')
     or jsonb_typeof(p_request->'programs') is distinct from 'array'
     or jsonb_typeof(p_request->'approval') is distinct from 'object'
     or exists (
       select 1 from unnest(array['approved_by','evidence','revision']) as fields(name)
       where jsonb_typeof(p_request->'approval'->fields.name) is distinct from 'string'
          -- Same whitespace set as ECMAScript String.trim() in the Node validator.
          or btrim(p_request->'approval'->>fields.name,
            U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF') = ''
     ) then
    raise exception 'TAB_MEMBERSHIP_INVALID: request/approval required';
  end if;
  if jsonb_array_length(p_request->'programs') = 0 then
    raise exception 'TAB_MEMBERSHIP_INVALID: empty programs';
  end if;
  for v_entry in select e from jsonb_array_elements(p_request->'programs') e loop
    if jsonb_typeof(v_entry) is distinct from 'object'
       or coalesce(v_entry->>'program', '') !~ '^[a-z0-9]+(-[a-z0-9]+)*$'
       or coalesce(v_entry->>'expected_hash', '') !~ '^[0-9a-f]{64}$'
       or jsonb_typeof(v_entry->'decisions') is distinct from 'array' then
      raise exception 'TAB_MEMBERSHIP_INVALID: programme';
    end if;
    if exists (select 1 from jsonb_array_elements(v_entry->'decisions') d
               where jsonb_typeof(d) is distinct from 'object'
                  or coalesce(d->>'tab', '') not in ('muscle_building', 'weight_loss', 'full_body')
                  or coalesce(d->>'decision', '') not in ('include', 'exclude'))
       or exists (select 1 from jsonb_array_elements(v_entry->'decisions') d group by d->>'tab' having count(*) > 1) then
      raise exception 'TAB_MEMBERSHIP_INVALID: decision or duplicate tab';
    end if;
  end loop;
  if exists (select 1 from jsonb_array_elements(p_request->'programs') e group by e->>'program' having count(*) > 1) then
    raise exception 'TAB_MEMBERSHIP_INVALID: duplicate programme';
  end if;
  v_request := private.canonical_program_tab_membership_request(p_request);
  if p_digest <> encode(sha256(convert_to(v_request::text, 'UTF8')), 'hex') then
    raise exception 'TAB_MEMBERSHIP_DIGEST_MISMATCH';
  end if;
  -- Low-volume trusted curation: one transaction lock serializes replay IDs and overlapping maps.
  -- Listing row locks also serialize against the existing listing importer. READ COMMITTED is required.
  if current_setting('transaction_isolation') <> 'read committed' then
    raise exception 'TAB_MEMBERSHIP_READ_COMMITTED_REQUIRED';
  end if;
  perform pg_advisory_xact_lock(241124, 1);
  select * into v_previous from private.program_tab_membership_imports where import_id = p_import_id;
  if found then
    if v_previous.payload_digest <> p_digest or v_previous.request <> v_request then
      raise exception 'TAB_MEMBERSHIP_REPLAY_CONFLICT';
    end if;
    return v_previous.result;
  end if;
  for v_entry in select e from jsonb_array_elements(v_request->'programs') e loop
    select l.program_id into v_program from public.program_listings l
      join public.programs p on p.id = l.program_id where p.slug = v_entry->>'program' for update of l;
    if not found then raise exception 'TAB_MEMBERSHIP_LISTING_REQUIRED: %', v_entry->>'program'; end if;
    v_before := private.program_tab_membership_hash(v_program);
    if v_before <> v_entry->>'expected_hash' then
      raise exception 'TAB_MEMBERSHIP_STALE: %', v_entry->>'program';
    end if;
    if v_request->>'mode' = 'replace' then
      delete from public.program_listing_tab_memberships where program_id = v_program;
    end if;
    update public.program_listings set tab_membership_version = 1
      where program_id = v_program and tab_membership_version is distinct from 1;
    insert into public.program_listing_tab_memberships(program_id, tab, decision)
      select v_program, d->>'tab', d->>'decision' from jsonb_array_elements(v_entry->'decisions') d
      on conflict (program_id, tab) do update set decision = excluded.decision
      where program_listing_tab_memberships.decision is distinct from excluded.decision;
    insert into private.program_tab_membership_revisions(program_id, revision) values (v_program, 1)
      on conflict (program_id) do update set revision = program_tab_membership_revisions.revision + 1;
    v_after := private.program_tab_membership_hash(v_program);
    v_result := v_result || jsonb_build_array(jsonb_build_object('program', v_entry->>'program', 'before_hash', v_before, 'after_hash', v_after));
  end loop;
  insert into private.program_tab_membership_imports(import_id, payload_digest, request, result)
    values (p_import_id, p_digest, v_request, v_result);
  return v_result;
end $$;
revoke all on function private.import_program_tab_memberships(uuid, text, jsonb) from public, anon, authenticated;
