# Programme tab membership v1

Version: 1.0.0 (accepted for implementation; not deployed). Owner: AZM contract coordinator (CT24).
Product authority: D-062 and [owner decision](https://github.com/gjt21123/azm/issues/24#issuecomment-6765860643).
RFC: [RFC-0009 §B.3](../../docs/architecture/rfc/RFC-0009-content-parity-at-scale.md).
Both the frontend listing and backend catalog reviewers accepted this contract and fixture. The coordinator recorded the [acceptance](https://github.com/gjt21123/azm/pull/40#issuecomment-6766202840).

## Scope and identity

Membership belongs to the stable programme (`program_id`), independently of release `goal_id`,
listing `focus`, personal `(personal_level, personal_focus)` and `sort_order`. Several tabs may include
one programme. Do not change a release, enrollment, difficulty, goal, entitlement, schedule or content
approval to classify it. The existing unique personal level/focus lookup and fallback sequence stay intact;
resolve the personal candidate first, then test that resolved programme's membership.

The v1 curated keys are `muscle_building`, `weight_loss`, `full_body`. `all` is implicit and never
stored. This extension does not redefine any additional tab, section membership or search behavior.

## Proposed additive storage/read (next session only)

- Add nullable `program_listings.tab_membership_version smallint`, constrained to 1 when set.
- Add `program_listing_tab_memberships(program_id, tab, decision)` with primary key `(program_id, tab)`, a foreign key
  to `program_listings(program_id)` with cascading delete, a CHECK for the three v1 keys, and
  `decision` constrained to `include` or `exclude`.
  Index `(tab, program_id)` supports category reads. No rank lives in this relation.
- Marker 1 enables explicit decisions per tab: one row says `include` or `exclude`. An absent
  row means **unknown**, so that tab alone retains its legacy goal/focus behavior. An empty relation
  is all-unknown, never an exclusion set. NULL marker is wholly legacy; relation rows with a NULL
  marker are invalid. Explicit exclusion from all three tabs requires three `exclude` rows.
  A partial approved mapping may therefore ship without guessing the other tabs.
- Writes of marker and reviewed decisions are atomic and trusted-import-only. Each import payload
  declares `mode=merge` (upsert only supplied tab decisions, preserve other reviewed decisions) or
  `mode=replace` (replace the whole stored decision map, omitted tabs become unknown). Require an
  expected prior revision/hash of the canonical programme decision map and abort stale concurrent writes.
  Each request also carries a unique `import_id` and canonical payload digest (including mode, expected
  hash, programme identities and decisions). In the same transaction, persist the result and digest in
  trusted import metadata. Check replay before expected-hash validation: identical `import_id` + digest
  returns the recorded result with no writes, even if the original success response was lost; the same
  ID with different content is rejected. Concurrent identical IDs serialize to one result. A new ID with
  a stale expected hash is rejected. Both modes are idempotent under this rule; clearing a decision
  to unknown is an explicit reviewed replacement, never a side effect of missing input. Import records
  decision provenance, approval and revision outside the public payload. No approval means no upsert.
- RLS and explicit SELECT grants must match listed `program_listings`: authenticated users including
  guests may read listed rows; unlisted/never-listed rows are invisible, anon is denied, clients cannot
  mutate either marker or relation. Preserve catalog publication and access gates. Backend review
  must supply positive/negative pgTAP and PostgREST cases before enabling this read.

Proposed read (not available today):

```text
GET /rest/v1/program_listings?select=program_id,personal_level,personal_focus,sort_order,tab_membership_version,
    tab_memberships:program_listing_tab_memberships(tab,decision),program:programs(slug,releases:program_releases(id,goal:goals(code)))
```

Extend the existing challenge and personal lookup projections, including their existing listed,
published-release and template predicates. Use a left embed so an empty decoded decision map does not drop
its programme from All. Load all membership rows for each candidate, not a category-filtered subset.
An absent embed, failed read or unknown marker is not an empty decision map: preserve an error/retry state,
never treat read failure as unknown evidence. The legacy rule applies only to a successfully decoded, absent tab decision. A server without the marker/relationship uses the old query
and legacy behavior only after a confirmed missing-field/relationship capability response; network or
authorization failures must not trigger capability downgrade. Do not cache that failure as legacy.

## Matching and order

1. Apply existing listing, publication and access rules and resolve the personal candidate by level/focus.
2. For All, retain every eligible candidate in the existing All order (including the personal card policy).
3. Marker 1: for the selected tab, `include` matches and `exclude` does not, independently of goal/focus.
   If that tab has no decision, use its existing legacy goal/focus rule. Never infer another tab's
   decision from an included tab. A decoded empty map retains all legacy matches.
4. NULL/absent marker in old payloads or old cached data: use existing goal `muscle_gain` / `fat_loss`
   and focus `full_body` behavior. This is compatibility, not an approved new classification.
5. After filtering, put the eligible resolved personal card first and keep its badge; ordinary cards keep
   their existing relative sort order. Never exempt a personal card from matching. Removing/changing
   order or user goal cannot grant eligibility. Deduplicate by programme identity.

The p057 approved delta is `personal-plan-beginner-full-body` + `muscle_building=include`.
It may ship alone with marker 1: missing `weight_loss` and `full_body` decisions keep their pre-change
behavior (general_fitness does not match weight loss; full_body still matches full body). This is
compatibility, not a newly approved classification. Other eleven profiles keep NULL markers and their
existing behavior unless their own evidence authorizes a decision. The fixture's negative and ordinary
rows are synthetic, not production classification decisions. No unconditional personal-card exemption.

A later content-owner review may replace an unknown tab with an explicit inclusion/exclusion. Store
that evidence with the reviewed import delta; do not promote a screenshot-derived guess. Coach signoff
for workout publication is still required separately; listing membership does not approve workout content.

## Compatibility and rollout

Old clients ignore these additive fields and keep current behavior; exact new tab parity requires an
updated client. New clients accept old payloads/caches using the legacy branch. Do not mutate published
workout releases or rewrite old cache/enrollment identities. A future schema/import session adds a forward
migration with constraints, grants, RLS, idempotent fixtures and forward-fix notes; it has no authorization
here to apply anything remotely. Publication still requires coach signoff, separately from listing approval.

## Executable acceptance vectors

[Fixture](fixtures/program-tab-membership.v1.json) and
[validator](tests/verify_program_tab_membership.py) specify contract behavior, not real-route proof.
The fixture is a normalized domain representation: a key/value map in `tab_memberships` corresponds to
wire rows `[{"tab":"muscle_building","decision":"include"}]`; the application must validate and decode that embed.
Reject duplicate wire tab keys rather than silently taking the last value; imports likewise reject duplicate
programme/tab input before upsert. These decoder/import constraints need actual tests in CT24-I.
`locale`, `user_goal` and `source` are case context only; this oracle receives an already resolved
personal ID and does not exercise localization, level/focus resolution, wire parsing or cache parsing.
Those require the next session's actual route/model tests; no AR/EN visual or cache-parser pass is claimed.
Run `python3 contracts/backend/tests/verify_program_tab_membership.py`.

Before closing issue 24, implementation must prove Home → More → Muscle building in AR and EN:
beginner/full-body first with personalized badge; a resolved ineligible personal programme absent;
free Start opens the same selected programme; Back preserves Muscle; All restores its original order.
Weight loss, full body and ordinary cards must retain their independently approved memberships.
Also verify user-goal changes preserve the resolved level/focus identity, old payloads, old cached data,
all-unknown empty maps, explicit exclusions, partial approved decisions, missing/failed embeds and unknown versions. No phone or remote DB writes here.
