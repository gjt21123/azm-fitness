#!/usr/bin/env node
// Destructive synthetic setup is restricted to a disposable loopback database.
import assert from 'node:assert/strict';
import { randomUUID, randomBytes, createHmac } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import pg from 'pg';
import { spawn } from 'node:child_process';
const url = process.env.SUPABASE_DB_URL;
assert.ok(url && ['localhost', '127.0.0.1'].includes(new URL(url).hostname), 'isolated loopback PostgreSQL required');
const connect = async () => { const c = new pg.Client({ connectionString: url }); await c.connect(); await c.query('set search_path=public,extensions'); return c; };
const c = await connect();
let checks = 0;
const check = (value, label) => { assert.ok(value, label); console.log(`PASS: ${label}`); checks++; };
const apply = async (client, id, request) => (await client.query(`select private.import_program_tab_memberships($1,
  encode(sha256(convert_to(private.canonical_program_tab_membership_request($2)::text,'UTF8')),'hex'),$2) result`, [id, request])).rows[0].result;
const hash = async (id) => (await c.query('select private.program_tab_membership_hash($1) hash', [id])).rows[0].hash;
const fixtures = [];
const imports = [];
try {
  await c.query('begin');
  for (const file of readdirSync(new URL('./database/', import.meta.url)).filter(f => f.endsWith('.sql')).sort())
    await c.query(readFileSync(new URL(`./database/${file}`, import.meta.url), 'utf8'));
  const { rows } = await c.query("select * from runtests('tests'::name, '^test_(p00[1-8]|t(26[2-5]|34[0-2]|41[0-5]))')");
  const lines = rows.map(r => r.runtests);
  console.log(lines.join('\n'));
  check(!lines.some(l => /^\s*not ok/.test(l)), 'pgTAP access/listing/membership regression');
  await c.query('rollback');
  // Production decision is exercised only within a rollback; baseline source rows stay intact.
  const source = JSON.parse(readFileSync(new URL('../../content/program-tab-memberships.v1.json', import.meta.url)));
  const listingSnapshot = (await c.query("select jsonb_agg(to_jsonb(l) order by program_id) snapshot from public.program_listings l")).rows[0].snapshot;
  const releaseSnapshot = (await c.query("select jsonb_agg(to_jsonb(r) order by id) snapshot from public.program_releases r")).rows[0].snapshot;
  await c.query('begin');
  // A valid approval recorded by the pre-fix SQL entry point must still replay after forward fix.
  const currentImporter = (await c.query("select pg_get_functiondef('private.import_program_tab_memberships(uuid,text,jsonb)'::regprocedure) definition")).rows[0].definition;
  const originalMigration = readFileSync(new URL('../migrations/20261110120052_program_tab_membership.sql',import.meta.url),'utf8');
  const originalImporter = originalMigration.slice(originalMigration.indexOf('create function private.import_program_tab_memberships('),originalMigration.indexOf('\nrevoke all on function')).replace('create function private.import_program_tab_memberships(', 'create or replace function private.import_program_tab_memberships(');
  await c.query(originalImporter);
  const originalResult = await apply(c, source.import_id, source.request);
  await c.query(currentImporter);
  const stateSql = `select jsonb_build_object('listings',(select jsonb_agg(to_jsonb(l) order by program_id) from public.program_listings l),
    'memberships',(select jsonb_agg(to_jsonb(m) order by program_id,tab) from public.program_listing_tab_memberships m),
    'revisions',(select jsonb_agg(to_jsonb(r) order by program_id) from private.program_tab_membership_revisions r),
    'imports',(select jsonb_agg(to_jsonb(i) order by import_id) from private.program_tab_membership_imports i)) state`;
  const stateBeforeReplay=(await c.query(stateSql)).rows[0].state;
  assert.deepEqual(await apply(c,source.import_id,source.request),originalResult);
  check(true,'valid pre-fix import replays the original result after corrective migration');
  assert.deepEqual((await c.query(stateSql)).rows[0].state,stateBeforeReplay);
  check(true,'valid replay across correction performs no marker/map/revision/ledger writes');
  check((await c.query('select tab,decision from public.program_listing_tab_memberships')).rows.length === 1, 'reviewed source adds one decision only');
  check((await c.query('select count(*)::int n from public.program_listings where personal_level is not null and tab_membership_version is null')).rows[0].n === 11, 'other eleven personal profiles remain legacy');
  check(JSON.stringify((await c.query("select jsonb_agg(to_jsonb(r) order by id) snapshot from public.program_releases r")).rows[0].snapshot) === JSON.stringify(releaseSnapshot), 'publication/coach state unchanged by source import');
  await c.query('rollback');
  check(JSON.stringify((await c.query("select jsonb_agg(to_jsonb(l) order by program_id) snapshot from public.program_listings l")).rows[0].snapshot) === JSON.stringify(listingSnapshot), 'rollback restores legacy listings byte for byte');
  for (let i = 0; i < 2; i++) {
    const id = randomUUID(), slug = `ct24-test-${id}`;
    fixtures.push({ id, slug });
    await c.query('insert into public.programs(id,slug) values($1,$2)', [id, slug]);
    await c.query(`insert into public.program_listings(program_id,family_key,level,focus,map_style,sort_order)
      select $1,$2,'beginner','full_body','week_grid',coalesce(max(sort_order),0)+1 from public.program_listings`, [id, slug]);
  }
  const request = async (mode = 'merge') => ({ mode, approval: { approved_by: 'synthetic test', evidence: 'concurrency', revision: '1' },
    programs: await Promise.all(fixtures.map(async f => ({ program: f.slug, expected_hash: await hash(f.id), decisions: [{ tab: 'muscle_building', decision: 'include' }] }))) });
  const a = await connect(), b = await connect();
  try {
    // Hold the first result uncommitted; the second must really wait, then replay.
    let r = await request(), id = randomUUID(); imports.push(id);
    await a.query('begin'); const first = await apply(a, id, r);
    const pid = (await b.query('select pg_backend_pid() pid')).rows[0].pid;
    const second = apply(b, id, r);
    let waiting = false;
    for (let i = 0; i < 30; i++) {
      waiting = (await c.query("select wait_event_type='Lock' waiting from pg_stat_activity where pid=$1", [pid])).rows[0]?.waiting;
      if (waiting) break; await new Promise(resolve => setTimeout(resolve, 20));
    }
    check(waiting, 'concurrent identical import ID blocks on transaction lock');
    await a.query('commit');
    assert.deepEqual(await second, first); check(true, 'concurrent identical IDs return same recorded result');
    check((await c.query('select count(*)::int n from private.program_tab_membership_imports where import_id=$1',[id])).rows[0].n === 1, 'concurrent replay persists one ledger entry');
    // Different IDs sharing the prior revision: loser sees the committed map and is stale.
    r = await request('replace'); id = randomUUID(); imports.push(id);
    const loser = randomUUID(); imports.push(loser);
    await a.query('begin'); await apply(a, id, r);
    const outcome = apply(b, loser, r).then(() => null, e => e);
    waiting = false;
    for (let i=0;i<30;i++) {
      waiting = (await c.query("select wait_event_type='Lock' waiting from pg_stat_activity where pid=$1",[pid])).rows[0]?.waiting;
      if (waiting) break; await new Promise(resolve => setTimeout(resolve,20));
    }
    check(waiting, 'concurrent different IDs really contend before winner commits');
    await a.query('commit');
    check((await outcome)?.message.includes('TAB_MEMBERSHIP_STALE'), 'overlapping new IDs reject stale writer');
    // Reordered programmes and tabs canonicalize to the same digest/result.
    r = await request(); r.programs.forEach(p => p.decisions.push({ tab: 'full_body', decision: 'exclude' }));
    id = randomUUID(); imports.push(id); const ordered = await apply(c, id, r);
    r.programs.reverse(); r.programs.forEach(p => p.decisions.reverse());
    assert.deepEqual(await apply(c, id, r), ordered); check(true, 'semantic order changes preserve exact replay');
    // Rollback after a successful call removes both ledger and map revision.
    const before = await hash(fixtures[0].id); r = await request('replace'); id = randomUUID(); imports.push(id);
    await a.query('begin'); await apply(a, id, r); await a.query('rollback');
    check(await hash(fixtures[0].id) === before, 'transaction rollback restores canonical map and revision');
    check((await c.query('select count(*)::int n from private.program_tab_membership_imports where import_id=$1',[id])).rows[0].n === 0, 'transaction rollback removes replay record');
  } finally { await a.query('rollback'); await b.query('rollback'); await a.end(); await b.end(); }
  // Real PostgREST, with local synthetic JWTs and the real relation FK/RLS/grants.
  assert.ok(process.env.POSTGREST_BIN, 'POSTGREST_BIN required for REST proof');
  const jwtSecret = randomBytes(32).toString('hex');
  const rest = spawn(process.env.POSTGREST_BIN, [], { env: { ...process.env,
    PGRST_DB_URI: url, PGRST_DB_SCHEMAS: 'public', PGRST_DB_ANON_ROLE: 'anon',
    PGRST_JWT_SECRET: jwtSecret, PGRST_SERVER_HOST: '127.0.0.1', PGRST_SERVER_PORT: '55425' }, stdio: 'ignore' });
  const token = (guest = false) => {
    const head = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
    const body = Buffer.from(JSON.stringify({ role: 'authenticated', sub: randomUUID(), is_anonymous: guest, exp: Math.floor(Date.now()/1000)+120 })).toString('base64url');
    return `${head}.${body}.${createHmac('sha256', jwtSecret).update(`${head}.${body}`).digest('base64url')}`;
  };
  const get = (path, jwt, options = {}) => fetch(`http://127.0.0.1:55425/${path}`, {
    ...options, headers: { ...(jwt ? { Authorization: `Bearer ${jwt}` } : {}), 'Content-Type': 'application/json', ...options.headers } });
  try {
    let ready = false;
    for (let i=0;i<100;i++) { try { const probe = await get(''); if (probe.status !== 503) { ready = true; break; } await new Promise(resolve => setTimeout(resolve,50)); } catch { await new Promise(resolve => setTimeout(resolve,50)); } }
    assert.ok(ready, 'PostgREST starts');
    const jwt = token(), guest = token(true);
    let response = await get(`program_listings?program_id=eq.${fixtures[0].id}&select=program_id,personal_level,sort_order,tab_membership_version,tab_memberships:program_listing_tab_memberships(tab,decision)`, jwt);
    assert.equal(response.status,200); let body = await response.json();
    check(body.length === 1 && body[0].tab_memberships.length === 2 && body[0].tab_membership_version === 1, 'PostgREST left embed decodes real FK membership rows');
    response = await get('program_listings?select=program_id,tab_membership_version,tab_memberships:program_listing_tab_memberships(tab,decision)&tab_membership_version=is.null&limit=1',jwt);
    body = await response.json();
    check(response.status === 200 && body.length === 1 && body[0].tab_membership_version === null && body[0].tab_memberships.length === 0, 'left embed retains legacy candidate with an empty relation');
    response = await get(`program_listing_tab_memberships?program_id=eq.${fixtures[0].id}`,guest);
    check(response.status === 200 && (await response.json()).length === 2, 'PostgREST guest read allowed');
    response = await get('program_listing_tab_memberships'); check(response.status === 401, 'PostgREST anon read denied');
    await c.query('update public.program_listings set unlisted_at=now() where program_id=$1',[fixtures[1].id]);
    response = await get(`program_listing_tab_memberships?program_id=eq.${fixtures[1].id}`,jwt);
    check(response.status === 200 && (await response.json()).length === 0, 'PostgREST hides unlisted child rows');
    response = await get(`program_listings?program_id=eq.${fixtures[1].id}&select=program_id,tab_memberships:program_listing_tab_memberships(tab,decision)`,jwt);
    check(response.status === 200 && (await response.json()).length === 0, 'PostgREST hides unlisted parent');
    response = await get(`program_listings?program_id=eq.${fixtures[0].id}&select=program_id,sort_order`,jwt);
    check(response.status === 200 && (await response.json()).length === 1, 'PostgREST old projection remains readable');
    for (const method of ['POST','PATCH','DELETE']) {
      response = await get(`program_listing_tab_memberships?program_id=eq.${fixtures[0].id}`,jwt,{method,
        ...(method === 'DELETE' ? {} : { body: JSON.stringify({ program_id:fixtures[0].id,tab:'weight_loss',decision:'exclude' }) })});
      check(response.status === 403, `PostgREST client ${method} denied`);
    }
    response = await get(`program_listings?program_id=eq.${fixtures[0].id}`,jwt,{method:'PATCH',body:JSON.stringify({tab_membership_version:null})});
    check(response.status === 403, 'PostgREST client marker update denied');
    response = await get('rpc/import_program_tab_memberships',jwt,{method:'POST',body:'{}'});
    check(response.status === 404, 'trusted import is absent from public RPC surface');
  } finally {
    rest.kill('SIGTERM'); await new Promise(resolve => { if (rest.exitCode !== null) resolve(); else rest.once('exit',resolve); });
  }
  console.log(`RESULT: PASS (${checks} integration checks; pgTAP assertions above)`);
} finally {
  await c.query('rollback');
  for (const { id } of fixtures) { await c.query('delete from public.program_listings where program_id=$1',[id]); await c.query('delete from public.programs where id=$1',[id]); }
  for (const id of imports) await c.query('delete from private.program_tab_membership_imports where import_id=$1',[id]);
  await c.end();
}
