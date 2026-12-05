#!/usr/bin/env node
// Coordinator #47/#48 check: execute the pinned real Flutter selects against disposable PostgREST.
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { randomUUID, randomBytes, createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
const feSha = 'b95f9324f782358e9cbe2a94cecbe01b360e2bb2';
const repository = fileURLToPath(new URL('../../../',import.meta.url));
const gitFile = path => execFileSync('git',['show',`${feSha}:${path}`],{cwd:repository,encoding:'utf8',maxBuffer:1000000});
const dart = gitFile('frontend/lib/core/backend/supabase_backend.dart');
const dayLiterals = dart.match(/static const String _programDayColumns =\s*([\s\S]*?);/)[1];
const days = [...dayLiterals.matchAll(/'([^']*)'/g)].map(m=>m[1]).join('');
const releaseSelect = dart.match(/static const String programReleaseSelect = '''([\s\S]*?)'''/)[1].replace('$_programDayColumns',days);
const legacySelect = dart.match(/static const String programListingSelect =\s*'''([\s\S]*?)'''/)[1].replace('$programReleaseSelect',releaseSelect);
// postgrest-dart select() strips whitespace outside quoted identifiers before HTTP encoding.
const select = legacySelect.replace('personal_focus))','personal_focus,tab_membership_version,tab_memberships:program_listing_tab_memberships(tab,decision)))').replace(/\s/g,'');
assert.ok(dart.includes("'personal_focus,tab_membership_version,tab_memberships:program_listing_tab_memberships(tab,decision)))'"));
const limit = Number(gitFile('frontend/lib/core/config/app_config.dart').match(/maxCatalogPageSize = (\d+)/)[1]);
for(const method of ['fetchProgramListings','fetchPersonalPlanListing']) {
  const body=dart.slice(dart.indexOf(` ${method}(`),dart.indexOf(` ${method}(`)+3000);
  for(const expression of [".from('program_releases')",".eq('status', 'published')",".eq('program_translations.locale', locale)",".eq('days.workout.translations.locale', locale)",".order('id', ascending: true)",".order('week_number', ascending: true, referencedTable: 'days')",".order('day_number', ascending: true, referencedTable: 'days')"]) assert.ok(body.includes(expression),`${method}: ${expression}`);
}
const base = new URL(process.env.SUPABASE_DB_URL);
assert.ok(['localhost','127.0.0.1'].includes(base.hostname),'disposable loopback DB only');
assert.ok(process.env.POSTGREST_BIN,'POSTGREST_BIN required');
const connect = async url => {const c=new pg.Client({connectionString:url.toString()});await c.connect();return c;};
const snapshot = async url => {const c=await connect(url);try{return (await c.query("select jsonb_build_object('listings',(select jsonb_agg(to_jsonb(l) order by program_id) from public.program_listings l),'releases',(select jsonb_agg(to_jsonb(r) order by id) from public.program_releases r),'imports',(select jsonb_agg(to_jsonb(i) order by import_id) from private.program_tab_membership_imports i)) state")).rows[0].state;}finally{await c.end();}};
const before=await snapshot(base);
const controlUrl=new URL(base);controlUrl.pathname='/postgres';
const control=await connect(controlUrl), database=`ct24_composed_${randomUUID().replaceAll('-','')}`;
const quote=value=>'"'+value.replaceAll('"','""')+'"';
let created=false,c,rest;
let checks=0;const check=(value,label)=>{assert.ok(value,label);console.log(`PASS: ${label}`);checks++;};
try {
  // Clone only; preserve the pre-existing test database, including its timestamps and replay ledger.
  await control.query(`create database ${quote(database)} template ${quote(decodeURIComponent(base.pathname.slice(1)))}`);created=true;
  const clone=new URL(base);clone.pathname='/'+database;c=await connect(clone);
  const secret=randomBytes(32).toString('hex');
  rest=spawn(process.env.POSTGREST_BIN,[],{env:{...process.env,PGRST_DB_URI:clone.toString(),PGRST_DB_SCHEMAS:'public',PGRST_DB_ANON_ROLE:'anon',PGRST_JWT_SECRET:secret,PGRST_SERVER_HOST:'127.0.0.1',PGRST_SERVER_PORT:'55426'},stdio:'ignore'});
  const token=guest=>{const h=Buffer.from('{"alg":"HS256","typ":"JWT"}').toString('base64url'),b=Buffer.from(JSON.stringify({role:'authenticated',sub:randomUUID(),is_anonymous:guest,exp:Math.floor(Date.now()/1000)+180})).toString('base64url');return `${h}.${b}.${createHmac('sha256',secret).update(`${h}.${b}`).digest('base64url')}`;};
  const jwt=token(false),guest=token(true);
  const get=async(path,auth=jwt)=>{const r=await fetch(`http://127.0.0.1:55426/${path}`,{headers:auth?{Authorization:`Bearer ${auth}`}:{}});const body=await r.json();assert.equal(r.status,200,JSON.stringify(body));return body;};
  let ready=false;for(let i=0;i<100;i++){try{const r=await fetch('http://127.0.0.1:55426/');if(r.status!==503){ready=true;break;}}catch{}await new Promise(r=>setTimeout(r,30));}assert.ok(ready);
  const query=(personal,locale,level='beginner',focus='full_body')=>{
    const q=new URLSearchParams({select,status:'eq.published','program.listing.personal_level':personal?`eq.${level}`:'is.null','program_translations.locale':`eq.${locale}`,'days.workout.translations.locale':`eq.${locale}`,order:'id.asc','days.order':'week_number.asc,day_number.asc',limit:String(personal?1:limit)});
    if(personal)q.set('program.listing.personal_focus',`eq.${focus}`);else q.set('offset','0');
    return 'program_releases?'+q;
  };
  const ordinaryIds=(await c.query("select r.id from public.program_releases r join public.program_listings l using(program_id) where r.status='published' and l.unlisted_at is null and l.personal_level is null order by r.id limit $1",[limit])).rows.map(r=>r.id);
  const source=JSON.parse(readFileSync(new URL('../../content/program-tab-memberships.v1.json',import.meta.url)));
  const personalId=(await c.query("select r.id,r.program_id from public.program_releases r join public.programs p on p.id=r.program_id where r.status='published' and p.slug=$1",[source.request.programs[0].program])).rows[0];
  const retired=(await c.query("select id from public.program_releases where status='retired'")).rows.map(r=>r.id);assert.ok(retired.length);
  const unrelated = () => Promise.all([get('goals?select=id,code&order=id'),get('exercises?select=id,slug&order=id&limit=3')]);
  const unrelatedBefore=await unrelated();
  const blockCounts=(await c.query('select b.workout_release_id,b.block_kind,count(i.id)::int count from public.workout_blocks b left join public.workout_items i on i.workout_block_id=b.id group by b.id,b.workout_release_id,b.block_kind')).rows;
  const counts = rows => rows.map(r=>`${r.block_kind}:${r.count}`).sort();
  const ordinaryBefore={};
  for(const locale of ['ar','en']) {
    ordinaryBefore[locale]=await get(query(false,locale));
    assert.deepEqual(ordinaryBefore[locale].map(r=>r.id),ordinaryIds);
    check(ordinaryBefore[locale].every(r=>r.status==='published'&&!retired.includes(r.id)&&r.program.listing.personal_level===null&&r.program.listing.tab_membership_version===null&&r.program.listing.tab_memberships.length===0),`${locale}: exact ordinary query retains listed legacy candidates, excludes personal and retired releases`);
    const p=await get(query(true,locale));check(p.length===1&&p[0].id===personalId.id&&p[0].program.listing.tab_membership_version===null&&p[0].program.listing.tab_memberships.length===0,`${locale}: exact personal query resolves p057 with legacy empty left embed`);
  }
  await c.query("select private.import_program_tab_memberships($1,encode(sha256(convert_to(private.canonical_program_tab_membership_request($2)::text,'UTF8')),'hex'),$2)",[source.import_id,source.request]);
  for(const locale of ['ar','en']) {
    const ordinary=await get(query(false,locale)),personal=await get(query(true,locale));
    assert.deepEqual(ordinary,ordinaryBefore[locale]);check(true,`${locale}: approved p057 import leaves ordinary projection unchanged`);
    check(personal.length===1&&personal[0].id===personalId.id&&personal[0].program_id===personalId.program_id&&personal[0].program.slug===source.request.programs[0].program&&personal[0].goal.code==='general_fitness',`${locale}: exact personal filters retain programme/release identity and original goal`);
    assert.deepEqual(personal[0].program.listing.tab_memberships,[{tab:'muscle_building',decision:'include'}]);check(personal[0].program.listing.tab_membership_version===1,`${locale}: p057 contains only approved explicit inclusion`);
    for(const row of [...ordinary,...personal]) {
      const titles=(await c.query('select title,description from public.program_translations where program_release_id=$1 and locale=$2',[row.id,locale])).rows;
      assert.deepEqual(row.translations,titles);
      const orderedDays=(await c.query(`select d.id,d.workout_release_id,w.estimated_duration_seconds,
        (select jsonb_agg(jsonb_build_object('title',t.title)) from public.workout_release_translations t where t.workout_release_id=w.id and t.locale=$2) translations
        from public.program_days d join public.workout_releases w on w.id=d.workout_release_id where d.program_release_id=$1 order by d.week_number,d.day_number`,[row.id,locale])).rows;
      assert.deepEqual(row.days.map(d=>d.id),orderedDays.map(d=>d.id));
      for(const [i,day] of row.days.entries()) {
        assert.equal(day.workout_release_id,orderedDays[i].workout_release_id);
        assert.equal(day.workout.estimated_duration_seconds,orderedDays[i].estimated_duration_seconds);
        assert.deepEqual(day.workout.translations,orderedDays[i].translations);
        assert.ok(day.workout.blocks.length&&day.workout.blocks.every(b=>b.items.length===1&&Number.isInteger(b.items[0].count)));
        assert.deepEqual(counts(day.workout.blocks.map(b=>({block_kind:b.block_kind,count:b.items[0].count}))),counts(blockCounts.filter(b=>b.workout_release_id===day.workout_release_id)));
      }
    }
    check(true,`${locale}: both exact projections preserve localized programme/workout translations, ordered days and nested block counts`);
    const denied = await fetch(`http://127.0.0.1:55426/${query(true,locale)}`);
    check(denied.status === 401 && (await denied.json()).code === '42501',`${locale}: anon cannot read composed projection`);
    assert.deepEqual(await get(query(true,locale),guest),personal);check(true,`${locale}: authenticated guest reads the same composed personal candidate`);
    const legacy=await get(query(true,locale,'intermediate','full_body'));check(legacy.length===1&&legacy[0].program.listing.tab_membership_version===null&&legacy[0].program.listing.tab_memberships.length===0,`${locale}: other personal pair retains unknown legacy map`);
  }
  assert.deepEqual(await unrelated(),unrelatedBefore);check(true,'unrelated goal and exercise reads unchanged');
  await c.query('update public.program_listings set unlisted_at=now() where program_id=$1',[personalId.program_id]);
  for(const locale of ['ar','en']) check((await get(query(true,locale))).length===0,`${locale}: exact release-parent personal query hides unlisted candidate`);
  await c.query('update public.program_listings set unlisted_at=now() where program_id=(select program_id from public.program_releases where id=$1)',[ordinaryIds[0]]);
  const remaining=await get(query(false,'en'));assert.deepEqual(remaining.map(r=>r.id),ordinaryIds.slice(1));check(true,'exact release-parent ordinary query hides unlisted candidate, retaining other candidates');
  await c.query('delete from public.program_listings where program_id=(select program_id from public.program_releases where id=$1)',[ordinaryIds[0]]);
  assert.deepEqual((await get(query(false,'en'))).map(r=>r.id),ordinaryIds.slice(1));check(true,'published programme with no listing row is absent from composed ordinary query');
} finally {
  if(rest){rest.kill('SIGTERM');await new Promise(r=>{if(rest.exitCode!==null)r();else rest.once('exit',r);});}
  if(c)await c.end();if(created)await control.query(`drop database ${quote(database)}`);await control.end();
}
assert.deepEqual(await snapshot(base),before);check(true,'original isolated test data and ledger unchanged after disposable clone removal');
console.log(`RESULT: PASS (${checks} composed-query checks; exact SupabaseBackend source ${feSha}, ordinary limit ${limit})`);
