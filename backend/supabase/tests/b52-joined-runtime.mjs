#!/usr/bin/env node
// B52: real Flutter client + standalone loopback PostgREST; never linked services.
import assert from 'node:assert/strict';
import {spawn, spawnSync} from 'node:child_process';
import {randomUUID,randomBytes,createHmac} from 'node:crypto';
import {readFileSync,writeFileSync,mkdtempSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import pg from 'pg';
const repository=fileURLToPath(new URL('../../../',import.meta.url));
const base=new URL(process.env.SUPABASE_DB_URL);
assert.ok(['localhost','127.0.0.1'].includes(base.hostname));
assert.ok(process.env.POSTGREST_BIN&&process.env.FLUTTER_BIN);
const connection=async url=>{const c=new pg.Client({connectionString:String(url)});await c.connect();return c;};
const adminUrl=new URL(base);adminUrl.pathname='/postgres';
const admin=await connection(adminUrl),name='b52_'+randomUUID().replaceAll('-','');
const original=await connection(base);
const snapshotSql="select jsonb_build_object('listings',(select jsonb_agg(to_jsonb(l) order by program_id) from public.program_listings l),'releases',(select jsonb_agg(to_jsonb(r) order by id) from public.program_releases r),'imports',(select jsonb_agg(to_jsonb(i) order by import_id) from private.program_tab_membership_imports i)) state";
const before=(await original.query(snapshotSql)).rows[0].state;await original.end();
const dir=mkdtempSync(join(tmpdir(),'azm-b52-'));
let c,rest,created=false;
try {
  await admin.query(`create database "${name}" template "${base.pathname.slice(1)}"`);created=true;
  const url=new URL(base);url.pathname='/'+name;c=await connection(url);
  await c.query('set search_path=public,extensions');
  await c.query(readFileSync(new URL('./database/000_setup.sql',import.meta.url),'utf8'));
  // Standalone PostgREST sets request.jwt.claims. Match Supabase auth.uid semantics in the test adapter.
  await c.query(`create or replace function auth.uid() returns uuid language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claim.sub',true),''),nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$`);
  const source=JSON.parse(readFileSync(new URL('../../content/program-tab-memberships.v1.json',import.meta.url)));
  await c.query("select private.import_program_tab_memberships($1,encode(sha256(convert_to(private.canonical_program_tab_membership_request($2)::text,'UTF8')),'hex'),$2)",[source.import_id,source.request]);
  const secret=randomBytes(32).toString('hex');
  const cases=[];
  for(const locale of ['ar','en']) for(const width of [360,425]) for(const back of ['platform','toolbar']) {
    const user=randomUUID();await c.query('select tests.onboard_user($1)',[user]);
    await c.query('update public.profiles set locale=$2 where user_id=$1',[user,locale]);
    const h=Buffer.from('{"alg":"HS256","typ":"JWT"}').toString('base64url');
    const b=Buffer.from(JSON.stringify({role:'authenticated',sub:user,exp:Math.floor(Date.now()/1000)+3600})).toString('base64url');
    const token=`${h}.${b}.${createHmac('sha256',secret).update(`${h}.${b}`).digest('base64url')}`;
    cases.push({locale,width,back,user,token});
  }
  const rows=(await c.query(`select r.id,r.program_id,p.slug,l.sort_order,l.personal_level,
    (select jsonb_agg(jsonb_build_object('locale',t.locale,'title',t.title,'description',t.description) order by t.locale) from public.program_translations t where t.program_release_id=r.id) translations,
    (select jsonb_agg(jsonb_build_object('id',d.id,'workout',d.workout_release_id,'week',d.week_number,'day',d.day_number,'translations',(select jsonb_agg(jsonb_build_object('locale',t.locale,'title',t.title) order by t.locale) from public.workout_release_translations t where t.workout_release_id=d.workout_release_id)) order by d.week_number,d.day_number) from public.program_days d where d.program_release_id=r.id) days
    from public.program_releases r join public.programs p on p.id=r.program_id join public.program_listings l on l.program_id=p.id where r.status='published' and l.unlisted_at is null order by l.sort_order,r.id`)).rows;
  const hidden=(await c.query("select id from public.program_releases where status<>'published'")).rows.map(r=>r.id);
  const fixture=join(dir,'fixture.json');writeFileSync(fixture,JSON.stringify({cases,rows,hidden}),{mode:0o600});
  rest=spawn(process.env.POSTGREST_BIN,[],{env:{...process.env,PGRST_DB_URI:String(url),PGRST_DB_SCHEMAS:'public',PGRST_DB_ANON_ROLE:'anon',PGRST_JWT_SECRET:secret,PGRST_SERVER_HOST:'127.0.0.1',PGRST_SERVER_PORT:'55427'},stdio:'ignore'});
  let ready=false;for(let i=0;i<100;i++){try{await fetch('http://127.0.0.1:55427/');ready=true;break;}catch{}await new Promise(r=>setTimeout(r,30));}assert.ok(ready);
  const run=spawnSync(process.env.FLUTTER_BIN,['test','--no-pub','test/features/programs/b52_joined_runtime_test.dart'],{cwd:join(repository,'frontend'),env:{...process.env,B52_FIXTURE:fixture},stdio:'inherit'});
  assert.equal(run.status,0,'Flutter joined runtime gate');
  const enrollments=(await c.query('select user_id,program_release_id,count(*)::int n from public.program_enrollments group by user_id,program_release_id')).rows;
  assert.equal(enrollments.length,8);assert.ok(enrollments.every(r=>r.n===1));
  assert.deepEqual(enrollments.map(r=>r.user_id).sort(),cases.map(r=>r.user).sort());
  const personal=rows.find(r=>r.slug==='personal-plan-beginner-full-body');
  assert.ok(enrollments.every(r=>r.program_release_id===personal.id));
  console.log('PASS: SQL confirms exactly one real enrollment per joined AR/EN width/back journey');
  console.log('RESULT: PASS (8 real Flutter/PostgREST enrollment journeys; synthetic local auth only)');
} finally {
  if(rest){rest.kill();await new Promise(resolve=>rest.exitCode!==null?resolve():rest.once('exit',resolve));}
  if(c)await c.end();if(created)await admin.query(`drop database "${name}"`);await admin.end();rmSync(dir,{recursive:true,force:true});
}
const preserved=await connection(base);try {assert.deepEqual((await preserved.query(snapshotSql)).rows[0].state,before);console.log('PASS: original listings, releases and import ledger unchanged after joined clone removal');}finally {await preserved.end();}
