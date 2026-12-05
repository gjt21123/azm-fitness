#!/usr/bin/env node
// Offline validator / SQL renderer only. This command never opens a database connection.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const source = fileURLToPath(new URL('../content/program-tab-memberships.v1.json', import.meta.url));
export function validate(doc) {
  assert.match(doc.import_id, /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);
  const r = doc.request;
  assert.ok(['merge', 'replace'].includes(r.mode));
  for (const k of ['approved_by', 'evidence', 'revision']) assert.ok(typeof r.approval[k] === 'string' && r.approval[k].trim());
  assert.ok(Array.isArray(r.programs) && r.programs.length);
  const programs = new Set();
  for (const p of r.programs) {
    assert.match(p.program, /^[a-z0-9]+(-[a-z0-9]+)*$/);
    assert.ok(!programs.has(p.program), 'duplicate programme'); programs.add(p.program);
    assert.match(p.expected_hash, /^[0-9a-f]{64}$/);
    assert.ok(Array.isArray(p.decisions)); const tabs = new Set();
    for (const d of p.decisions) {
      assert.ok(['muscle_building', 'weight_loss', 'full_body'].includes(d.tab));
      assert.ok(['include', 'exclude'].includes(d.decision));
      assert.ok(!tabs.has(d.tab), 'duplicate tab'); tabs.add(d.tab);
    }
  }
  return doc;
}
const command = process.argv[2];
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const doc = validate(JSON.parse(readFileSync(source, 'utf8')));
  if (command === 'check') {
    assert.equal(doc.request.programs.length, 1, 'only the reviewed p057 delta ships');
    assert.equal(doc.request.programs[0].program, 'personal-plan-beginner-full-body');
    assert.deepEqual(doc.request.programs[0].decisions, [{ tab: 'muscle_building', decision: 'include' }]);
    console.log('PASS: reviewed p057 delta only; no coach publication approval');
  } else if (command === 'sql') {
    const literal = JSON.stringify(doc.request).replaceAll("'", "''");
    console.log(`-- Trusted operator only. Review on an isolated clone; this tool never executes SQL.\nbegin;\nwith request as (select private.canonical_program_tab_membership_request('${literal}'::jsonb) body)\nselect private.import_program_tab_memberships('${doc.import_id}'::uuid,\n  encode(sha256(convert_to(body::text, 'UTF8')), 'hex'), body) from request;\ncommit;`);
  } else { console.error('usage: node backend/scripts/program-tab-memberships.mjs check|sql'); process.exitCode = 2; }
}
