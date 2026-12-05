-- CT24-BE: synthetic curation only. Existing pgTAP harness rolls each test back.
create function tests.tm_request(p_program text default 'personal-plan-beginner-full-body',
  p_decisions jsonb default '[{"tab":"muscle_building","decision":"include"}]', p_mode text default 'merge')
returns jsonb language sql as $$
  select jsonb_build_object('mode', p_mode,
    'approval', jsonb_build_object('approved_by','synthetic reviewer','evidence','synthetic test','revision','test-1'),
    'programs', jsonb_build_array(jsonb_build_object('program', p_program,
      'expected_hash', private.program_tab_membership_hash(tests.pl_program(p_program)), 'decisions', p_decisions)))
$$;
create function tests.tm_apply(p_request jsonb, p_id uuid default gen_random_uuid()) returns jsonb
language sql as $$
  select private.import_program_tab_memberships(p_id,
    encode(sha256(convert_to(private.canonical_program_tab_membership_request(p_request)::text,'UTF8')),'hex'), p_request)
$$;

create function tests.test_t410_tab_membership_import() returns setof text language plpgsql as $$
declare
  r jsonb;
  result jsonb;
  id uuid := gen_random_uuid();
  old_listings jsonb;
  old_releases jsonb;
begin
  perform tests.cp_clear_curation(); perform tests.cp_import_program_listings(tests.pl_payload());
  select jsonb_agg(to_jsonb(l) order by program_id) into old_listings from public.program_listings l;
  select jsonb_agg(to_jsonb(pr) order by pr.id) into old_releases from public.program_releases pr;
  return next is((select count(*) from public.program_listings where tab_membership_version is not null),0::bigint,'legacy listings have NULL markers');
  r := tests.tm_request(); result := tests.tm_apply(r,id);
  return next is((select count(*) from public.program_listing_tab_memberships),1::bigint,'only partial approved decision stored');
  return next is((select decision from public.program_listing_tab_memberships),'include','inclusion stored');
  return next is(tests.tm_apply(r,id),result,'lost-response replay precedes stale hash validation');
  return next is((select count(*) from private.program_tab_membership_imports where import_id=id),1::bigint,'replay ledger exactly once');
  return next is((select revision from private.program_tab_membership_revisions where program_id=tests.pl_program('personal-plan-beginner-full-body')),1::bigint,'replay does not advance revision');
  return next throws_like(format('select tests.tm_apply(%L)',r),'%TAB_MEMBERSHIP_STALE%','new ID with stale hash rejected');
  return next throws_like(format('select tests.tm_apply(%L,%L)',jsonb_set(r,'{mode}','"replace"'),id),'%TAB_MEMBERSHIP_REPLAY_CONFLICT%','same ID different payload rejected');
  perform tests.tm_apply(tests.tm_request(p_decisions=>'[{"tab":"weight_loss","decision":"exclude"}]'));
  return next is((select count(*) from public.program_listing_tab_memberships),2::bigint,'merge preserves earlier tab');
  perform tests.tm_apply(tests.tm_request(p_decisions=>'[{"tab":"full_body","decision":"include"}]',p_mode=>'replace'));
  return next is((select string_agg(tab,',') from public.program_listing_tab_memberships),'full_body','replace removes omitted decisions to unknown');
  perform tests.tm_apply(tests.tm_request(p_decisions=>'[]',p_mode=>'replace'));
  return next is((select count(*) from public.program_listing_tab_memberships),0::bigint,'empty replace clears to unknown');
  return next is((select tab_membership_version::integer from public.program_listings where program_id=tests.pl_program('personal-plan-beginner-full-body')),1,'empty map keeps version 1');
  perform tests.tm_apply(tests.tm_request());
  return next throws_like(format('select tests.tm_apply(%L)',r),'%TAB_MEMBERSHIP_STALE%','ABA restores map but not old revision');
  return next is((select jsonb_agg(to_jsonb(pr) order by pr.id) from public.program_releases pr),old_releases,'published/retired releases and coach metadata unchanged');
  return next is((select jsonb_agg(to_jsonb(l)-'tab_membership_version'-'updated_at' order by program_id) from public.program_listings l),
    (select jsonb_agg(e-'tab_membership_version'-'updated_at' order by e->>'program_id') from jsonb_array_elements(old_listings)e),
    'legacy listing fields including identity and ordering unchanged');
  -- Existing listing import does not erase marker or decisions.
  perform tests.cp_import_program_listings(tests.pl_payload());
  return next is((select count(*) from public.program_listing_tab_memberships),1::bigint,'old listing import preserves memberships');
end $$;

create function tests.test_t411_tab_membership_refusals() returns setof text language plpgsql as $$
declare r jsonb; before_hash text; begin
  perform tests.cp_clear_curation(); perform tests.cp_import_program_listings(tests.pl_payload());
  r:=tests.tm_request(); before_hash:=r#>>'{programs,0,expected_hash}';
  return next throws_like(format('select tests.tm_apply(%L)',r-'approval'),'%TAB_MEMBERSHIP_INVALID%','missing approval denied');
  return next throws_like(format('select tests.tm_apply(%L)',jsonb_set(r,'{approval,evidence}','""')),'%TAB_MEMBERSHIP_INVALID%','missing evidence denied');
  return next throws_like(format('select tests.tm_apply(%L)',jsonb_set(r,'{mode}','"guess"')),'%TAB_MEMBERSHIP_INVALID%','unknown mode denied');
  return next throws_like(format('select tests.tm_apply(%L)',jsonb_set(r,'{programs,0,decisions}','[{"tab":"all","decision":"include"}]')),'%TAB_MEMBERSHIP_INVALID%','implicit all cannot be stored');
  return next throws_like(format('select tests.tm_apply(%L)',jsonb_set(r,'{programs,0,decisions}','[{"tab":"muscle_building","decision":"unknown"}]')),'%TAB_MEMBERSHIP_INVALID%','unknown decision denied');
  return next throws_like(format('select tests.tm_apply(%L)',jsonb_set(r,'{programs,0,decisions}',(r#>'{programs,0,decisions}')||(r#>'{programs,0,decisions}'))),'%TAB_MEMBERSHIP_INVALID%','duplicate tab denied');
  return next throws_like(format('select tests.tm_apply(%L)',jsonb_set(r,'{programs}',(r->'programs')||(r->'programs'))),'%TAB_MEMBERSHIP_INVALID%','duplicate programme denied');
  return next throws_like(format('select private.import_program_tab_memberships(gen_random_uuid(),%L,%L)',repeat('0',64),r),'%TAB_MEMBERSHIP_DIGEST_MISMATCH%','tampered digest denied');
  -- A valid first item followed by stale second item must roll back the entire request and ledger.
  r:=jsonb_set(r,'{programs}',(r->'programs')||jsonb_build_array(jsonb_build_object('program','personal-plan-beginner-upper-body','expected_hash',repeat('0',64),'decisions','[]'::jsonb)));
  return next throws_like(format('select tests.tm_apply(%L)',r),'%TAB_MEMBERSHIP_STALE%','multi-programme stale request rejected atomically');
  return next is(private.program_tab_membership_hash(tests.pl_program('personal-plan-beginner-full-body')),before_hash,'failed batch restores earlier map and revision');
  return next is((select count(*) from public.program_listing_tab_memberships),0::bigint,'failed requests leave no decisions');
  return next throws_ok(format('insert into public.program_listing_tab_memberships values (%L,%L,%L)',gen_random_uuid(),'muscle_building','include'),'23503',null,'never-listed programme FK denied');
  return next throws_ok(format('update public.program_listings set tab_membership_version=2'),'23514',null,'unknown marker denied');
  return next throws_ok(format('insert into public.program_listing_tab_memberships values (%L,%L,%L)',tests.pl_program('full-body-challenge'),'all','include'),'23514',null,'tab CHECK denied');
end $$;

create function tests.test_t412_tab_membership_access() returns setof text language plpgsql as $$
declare n bigint; begin
  perform tests.cp_clear_curation(); perform tests.cp_import_program_listings(tests.pl_payload());
  perform tests.tm_apply(tests.tm_request());
  perform tests.tm_apply(tests.tm_request('personal-plan-beginner-core'));
  update public.program_listings set unlisted_at=now() where program_id=tests.pl_program('personal-plan-beginner-core');
  foreach n in array array[1,2]::bigint[] loop
    perform tests.as_user(case n when 1 then tests.user_a() else tests.user_b() end);
    return next is((select count(*) from public.program_listing_tab_memberships),1::bigint,'permanent users see only listed membership');
    return next throws_ok('insert into public.program_listing_tab_memberships select program_id, ''full_body'', ''exclude'' from public.program_listings','42501',null,'client insert denied');
    return next throws_ok('update public.program_listing_tab_memberships set decision=''exclude''','42501',null,'client update denied');
    return next throws_ok('delete from public.program_listing_tab_memberships','42501',null,'client delete denied');
    return next throws_ok('update public.program_listings set tab_membership_version=null','42501',null,'client marker write denied');
    return next throws_ok('select * from private.program_tab_membership_imports','42501',null,'private provenance denied');
    return next throws_ok('select private.import_program_tab_memberships(null,null,null)','42501',null,'client import denied');
    perform tests.as_postgres();
  end loop;
  perform tests.as_user(tests.user_a());
  perform set_config('request.jwt.claims','{"role":"authenticated","is_anonymous":true}',true);
  return next is((select count(*) from public.program_listing_tab_memberships),1::bigint,'guest authenticated role sees listed membership');
  perform tests.as_anon();
  return next throws_ok('select * from public.program_listing_tab_memberships','42501',null,'anon read denied');
  return next throws_ok('select tab_membership_version from public.program_listings','42501',null,'anon marker denied');
  perform tests.as_postgres();
  delete from public.program_listings where program_id=tests.pl_program('personal-plan-beginner-core');
  return next is((select count(*) from public.program_listing_tab_memberships),1::bigint,'listing delete cascades its memberships');
end $$;

create function tests.tm_marker_violation(p_clear boolean) returns void language plpgsql as $$
begin
  if p_clear then
    update public.program_listings set tab_membership_version=null
      where program_id=tests.pl_program('personal-plan-beginner-full-body');
  else
    insert into public.program_listing_tab_memberships values
      (tests.pl_program('personal-plan-beginner-core'),'muscle_building','include');
  end if;
  set constraints all immediate;
end $$;
create function tests.test_t413_tab_membership_invariants() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation(); perform tests.cp_import_program_listings(tests.pl_payload());
  return next throws_like('select tests.tm_marker_violation(false)','%TAB_MEMBERSHIP_MARKER_REQUIRED%','relation with NULL marker denied at constraint boundary');
  perform tests.tm_apply(tests.tm_request());
  return next throws_like('select tests.tm_marker_violation(true)','%TAB_MEMBERSHIP_MARKER_REQUIRED%','clearing marker beside decisions denied');
  return next is((select count(*) from public.program_listing_tab_memberships),1::bigint,'failed constraint changes rolled back');
  return next is((select tab_membership_version::integer from public.program_listings where program_id=tests.pl_program('personal-plan-beginner-full-body')),1,'marker retained');
end $$;

-- Direct SQL path: tests.tm_apply computes a valid canonical digest and calls the importer.
create function tests.tm_state() returns jsonb language sql as $$
  select jsonb_build_object(
    'listings',(select jsonb_agg(to_jsonb(l) order by program_id) from public.program_listings l),
    'decisions',(select jsonb_agg(to_jsonb(m) order by program_id,tab) from public.program_listing_tab_memberships m),
    'revisions',(select jsonb_agg(to_jsonb(v) order by program_id) from private.program_tab_membership_revisions v),
    'imports',(select jsonb_agg(to_jsonb(i) order by import_id) from private.program_tab_membership_imports i))
$$;
create function tests.test_t414_whitespace_approval() returns setof text language plpgsql as $$
declare field text; blank text; request jsonb; before_state jsonb; begin
  perform tests.cp_clear_curation(); perform tests.cp_import_program_listings(tests.pl_payload());
  foreach field in array array['approved_by','evidence','revision'] loop
    foreach blank in array array[E' \t\n\r ', U&'\0009\000A\000B\000C\000D\0020\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'] loop
    request:=jsonb_set(tests.tm_request(),array['approval',field],to_jsonb(blank));
    before_state:=tests.tm_state();
    return next throws_like(format('select tests.tm_apply(%L)',request),'%TAB_MEMBERSHIP_INVALID%',
      'whitespace-only '||field||' rejected with a valid digest');
    return next is(tests.tm_state(),before_state,'rejected whitespace '||field||' leaves marker/decisions/revisions/import ledger unchanged');
    end loop;
  end loop;
end $$;
create function tests.test_t415_object_approval() returns setof text language plpgsql as $$
declare field text; request jsonb; before_state jsonb; begin
  perform tests.cp_clear_curation(); perform tests.cp_import_program_listings(tests.pl_payload());
  foreach field in array array['approved_by','evidence','revision'] loop
    request:=jsonb_set(tests.tm_request(),array['approval',field],'{"unreviewed":"object"}'::jsonb);
    before_state:=tests.tm_state();
    return next throws_like(format('select tests.tm_apply(%L)',request),'%TAB_MEMBERSHIP_INVALID%',
      'object-valued '||field||' rejected with a valid digest');
    return next is(tests.tm_state(),before_state,'rejected object '||field||' leaves marker/decisions/revisions/import ledger unchanged');
  end loop;
end $$;
