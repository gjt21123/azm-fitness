# CT24-BE isolated membership verification

Implements accepted D-062 / RFC-0009 B.3 and `program-tab-membership.v1.md` without changing that contract.
Migration `20261110120052_program_tab_membership.sql` adds the nullable version, relation, FK/index/CHECKs,
listed-read RLS and explicit authenticated SELECT. Existing listing grants deny marker writes; anon has
no read grant. Private revision/import tables enable RLS without client policies or grants. All new
functions are security invoker with empty search_path and revoked PUBLIC/client EXECUTE.

## Trusted import

The reviewed AZM source is `backend/content/program-tab-memberships.v1.json`. It contains only the
owner-approved p057 beginner/full-body Muscle inclusion. No other profile/tab decision or coach signoff
is added. Run `node backend/scripts/program-tab-memberships.mjs check` to validate it; `sql` prints a
transaction for operator inspection and **never connects or applies it**. It is deliberately not added
to seed/reset: curation is a separately reviewed import, and the linked project stays untouched.

The importer takes `(import_id uuid, payload_digest text, request jsonb)` in the private schema.
Request shape: `mode`, `approval {approved_by,evidence,revision}`, and `programs [{program,expected_hash,
decisions:[{tab,decision}]}]`. No approval/provenance means no upsert. These fields record a trusted
operator's review, not an authentication claim or coach publication approval. No public RPC is created.

`private.canonical_program_tab_membership_request(request)` sorts programmes and tab arrays; JSONB
canonicalizes object keys. Digest is lowercase hex SHA256 of its UTF8 PostgreSQL JSONB text. Include
mode, expected hashes, identities, decisions **and approval**. The SQL renderer uses this exact server
canonicalizer rather than assuming a JavaScript JSON serialization matches PostgreSQL. Duplicates are
rejected before upsert. `private.program_tab_membership_hash(program_id)` hashes the canonical marker,
map and monotonic private revision; revision prevents ABA stale writes.

Use READ COMMITTED. A transaction advisory lock `(241124,1)` serializes low-volume curation and replay
IDs; programme listing rows are then locked in slug order, also coordinating with the existing listing
importer. Identical ID/digest/request replays before expected-hash validation, returning the original
result without writes. A changed request under the same ID is rejected. A new stale ID is rejected.
Merge preserves unspecified decisions; replace removes them to unknown. Empty replacement retains
marker 1 and an empty relation. A new accepted ID increments the private revision even for a no-op map.
Result records before/after hashes; the private ledger stores the canonical reviewed request/result.

Before an operator applies a reviewed request, save each current marker/map/hash and the listing and
release snapshots. A stale hash requires a new review, ID and digest; never refresh it silently.
Failure or explicit transaction rollback removes all maps, markers, revisions and ledger writes.
After commit, restore a saved map with a reviewed replace, current hash and new ID. An empty replace
restores all-unknown legacy matching without dropping the additive schema. Keep the ledger; never
rewrite applied migrations. A schema defect needs a new corrective migration. Deploy schema before
any new client projection, reload the API schema cache, and verify role reads before enabling it.
No remote apply is authorized by this delivery.

## Reproduce without Docker or Supabase Local

Use an isolated PostgreSQL 17 UTF8 database bound to loopback, with bundled `btree_gist`/`pgcrypto`, and
PostgREST 14.1. This session used user-owned binaries from `embedded-postgres@17.7.0-beta.16`, pgTAP
1.3.4 SQL from the upstream `theory/pgtap` tag and the PostgREST 14.1 Linux static release, all under `/tmp`.
No packages or generated dependency files are added to the repository. `npm ci --prefix backend` installs
its existing locked tooling. A user-owned PostgreSQL binary can be initialized with
`initdb --encoding=UTF8 -D <temporary-data-dir> -U postgres -A trust`; start it with
`pg_ctl -D <temporary-data-dir> -l <temporary-log> -o '-h 127.0.0.1 -p 55424' start`.
Restrict temporary-directory access and stop that cluster after testing. Set `SUPABASE_DB_URL` in the
process environment to this disposable loopback database only. Do not use a linked URL.

Set `PGTAP_SQL_IN` to upstream `sql/pgtap.sql.in` and `PG_EXTENSION_DIR` to that disposable binary's
`share/postgresql/extension` directory. Run:

```sh
node backend/supabase/tests/bootstrap-tab-memberships.mjs
POSTGREST_BIN=/absolute/path/to/postgrest node backend/supabase/tests/program-tab-memberships.mjs
python3 contracts/backend/tests/verify_program_tab_membership.py
node backend/scripts/program-tab-memberships.mjs check
node backend/scripts/programs.mjs check
node backend/scripts/catalog.mjs check
```

Bootstrap refuses a non-loopback, non-UTF8 or populated database. It creates test-only Auth/Storage
schema adapters and a non-running `cron.schedule` stub. It applies the actual baseline migrations,
loads all configured seeds using equal-week programme seed `d65888f6336658714bda0866fc64034f25ad507f`
first, then real listings, then current re-releases. This avoids the existing DR13 fresh-seed circular
dependency (current short-week imports require pre-existing day-list listings). It saves the old
listing/release snapshot outside Git before applying this migration and verifies exact preservation.
The scoped runner rolls back pgTAP and the real p057 import; concurrency/REST use separately created
synthetic programme identities and remove only those fixtures and their ledger records in finally.

These adapters do not emulate GoTrue, Storage service or pg_cron operation. Full backend execution on
this adapter is **FAIL**, with 23 baseline subtest failures and the same 23 after the migration (no new
failed subtests). Causes include missing platform `auth.sessions`, `auth.identities`, `users.deleted_at`,
`encrypted_password`, `storage.objects.owner_id` and `cron.job`. This is not a full-platform PASS.
No linked database, device, production or remote migration was used. Integration still owes the real
AR/EN route, frontend compatibility and normal platform/hosted gates before issue 24 can close.

## Coordinator review correction and composed reads

Migration `20261110122839_program_tab_membership_approval.sql` is a forward-only correction; the first
migration stays byte-identical. The trusted SQL entry point now requires JSON strings for **all three**
approval fields and rejects strings consisting only of ECMAScript `String.trim()` whitespace, including
Unicode whitespace. Digest, canonicalization, ledger and valid replay semantics are unchanged.

The retained server was initially stopped (`ECONNREFUSED 127.0.0.1:55424`); restarting the same isolated
cluster succeeded. Before changing SQL, `test_t414_whitespace_approval` and `test_t415_object_approval`
failed: 12 assertions across the three fields proved that correctly digested requests were accepted
and changed marker/map/revision/import state. After the correction, all rejection and unchanged-state
assertions pass, including the full Unicode trim set. The scoped suite passes **146 assertions in 21
pgTAP subtests plus 27 integration checks**. A valid record made with the pre-fix SQL function is replayed
through the corrected function inside a rolled-back transaction, with identical result and no writes.
The Node validator separately rejected 21 invalid provenance inputs and accepted the reviewed source.

For [the cross-lane review](https://github.com/gjt21123/azm/pull/47#issuecomment-6767336934), run:

```sh
POSTGREST_BIN=/absolute/path/to/postgrest node backend/supabase/tests/program-tab-memberships-composed.mjs
```

This reads the actual select constants from PR48 source commit
`b95f9324f782358e9cbe2a94cecbe01b360e2bb2` using `git show` (fetch that known source commit first if absent).
It expands Dart constants and applies the SDK's select-whitespace normalization, retaining the actual
`program_releases` root, status/locale/ordinary-or-personal filters, root/day order, ordinary range
(offset 0, limit 50) and personal limit 1. Both methods' common filter/order expressions are checked
against that pinned source. No frontend files are changed or imported into this branch.

The test clones the existing loopback test database, commits the real reviewed p057 source only in
that disposable clone, runs real PostgREST, then drops the clone. **24 checks pass**: AR/EN ordinary and
personal identity; published/listed visibility; personal exclusion from ordinary; legacy left embeds;
the p057-only explicit inclusion with original goal; programme/workout translations compared with SQL;
week/day ordering; nested block item counts; authenticated guests and anon denial; unchanged ordinary,
goal and exercise reads; and absent/unlisted listing visibility. The original database's full listings,
releases and import ledger compare equal after clone removal. This proves the composed server reads,
not Flutter rendering, routing, capability fallback or a remote deployment.

## Windows filesystem-path portability follow-up

[Coordinator acceptance / Windows finding](https://github.com/gjt21123/azm/pull/47#issuecomment-6767629924)
accepts the R1 approval/composed-read findings and preserves the prior Linux evidence. The composed
runner now resolves its filesystem `cwd` with `fileURLToPath(new URL(...))`; database URL pathname
operations remain URL operations. No select, fixture, migration or import behavior changes.

The old runner reproduced `spawnSync git ENOENT` when executed from a real temporary path containing
spaces. After the fix, the same affected runner passed **all 24 composed-query checks** from that path
against the retained isolated loopback PostgreSQL/PostgREST setup. Only the script, reviewed data JSON
and a dependency symlink were staged in that temporary path; no reference assets were copied. Git reads
used the original repository object directory through `GIT_DIR`. The disposable database clone was
removed and the original test data/ledger remained identical. The cluster was stopped afterward.

Node's `fileURLToPath` conversion was also checked for `file:///C:/work/AZM%20Review/` with
`windows: true`, and a POSIX space-containing URL. Both passed on Linux. Native Windows execution is
NOT_RUN here; this is conversion proof, not a new Windows runtime claim. The prior 146 pgTAP assertions,
27 integration checks and baseline/full-suite evidence are retained from R1 and were not rerun for
this filesystem-only fix. Shared FE/BE product acceptance and hosted gates remain separate.
