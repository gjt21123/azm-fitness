# RFC-0004: Post-session feedback and difficulty adaptation

- Status: **Accepted** (coordinator, 2026-10-20, under the owner's standing delegation of 2026-10-20 ("take the recommended option"); the owner may reverse any answer with one line)
- Proposed: 2026-10-20 (DOC2b, cloud docs session)
- Author/owner: DOC2b docs session. The product owner is accountable.
- Reviewers:
  - backend/data owner: schema, RLS, the new RPC, `start_workout` and P-005;
  - frontend owner: the result, quit and schedule surfaces, offline replay and the mock;
  - coach and physiotherapist: the scaling rules and the safety copy, as marked in §C.5;
  - external legal review: the PDPL classification in §E.
  - The owner accepts.
- Deadline: before sessions `FB1` (backend) and `FB2` (frontend) proposed in §I start.
- Affected sessions/modules:
  - `start_workout` and the prescription snapshot;
  - `contracts/backend/{data-access,rpc-workout-runtime,error-codes}.v1.md`;
  - the frontend player result screen (UI-12), the exit flow (WKO-18) and the programme schedule
    (UI-09);
  - the mock backend.
  - It interacts with RFC-0001 (snapshot version) and RFC-0003 (workouts outside a programme).

## Problem and non-goals

Sections A–J are referred to as §A..§J. The template's sections map onto them: problem (A), impact
(below), proposed design (B data, C adaptation, D UI), security and privacy (E), contracts (F),
interactions (G), open questions (H), rollout and tests (I), decision (J). Alternatives are weighed
in place (§B.1, §C.1) and summarised under *Alternatives*.

### A. Problem

#### A.1 Evidence

The 2026-10-20 comparison with the design reference recorded three gaps
that AZM cannot close with today's schema. The reports sit in an private design analysis folder on
the owner's machine. This RFC describes them from the session brief, and nothing below cites those
files directly.

| Gap | Reference behaviour (observed) | AZM today |
|---|---|---|
| **G-12**: how did it feel | The result screen asks "how do you feel?" with three answers: *too hard*, *just right*, *too easy*. | WKO-21 `14:72` "Difficulty feedback" is **deferred** (`FIGMA_AUDIT.md`, gap G-04: "no session-level feedback columns"). `set_logs.rpe` exists, but it is per set, optional, and never asked. |
| **G-15**: why did you quit | When the user quits a workout, a sheet asks for a reason: *just looking*, *too hard*, *don't know how*. | WKO-18 offers *continue*, *save and exit* or *finish without completing* (`abandon_workout`), with no reason. WKO-22 `15:14` "Pain & fit feedback" is **deferred**: its safety copy needs legal review. |
| **G-16**: adjust plan | "Adjust plan" offers four steps: *much easier*, *a little easier*, *a little harder*, *much harder*. It regenerates the remaining weeks and shows a before/after table of reps. *A little harder* scaled reps by about ×1.5, and timed stretches were unchanged. The user can revert to the previous plan. | Nothing. Published releases are immutable (ADR-0003). UI_CONTRACT rejects WKO-03 "edit prescriptions", D-026 keeps ONB-11 "auto-generated plan" rejected, and D-022 froze the data model for the design. |

AZM therefore cannot learn that a programme is too hard for a user, and the user has no way to
make it fit. On a home-fitness app with AI-drafted content that a coach has not yet signed off, the
missing *make it easier* path is also a safety gap, not only a retention gap.

#### A.2 Non-goals

- **No plan generation.** ONB-11 stays rejected and D-026 stands. The plan's structure (days,
  exercises, sets, rest, order) is still the coach's published release. Only the numeric targets of
  work sets are scaled, by coach-approved rules (§C).
- **No per-item editing by the user.** WKO-03 stays rejected. The user chooses one level for the
  whole enrolment, never a number per exercise.
- **No automatic change.** Feedback may *suggest* an adjustment. It never applies one without a tap
  and a preview (§D.4).
- **No pain, injury or symptom storage** in this RFC (§E). A *pain* answer is handled on the device
  and is not sent to the server.
- **No exercise regression or progression swaps.** Moving to an easier exercise needs RFC-0001's
  typed relations. That is a later rule version (§C.6).
- **No new progress metric** and no analytics. D-009 stands, so nothing leaves the system (§F).
- **No change to programmes outside an enrolment.** RFC-0003 (DOC2a) designs those; see §G.3.

## User and system impact

- **Users** can say how a workout felt and why they stopped, in one tap each, and can make the rest
  of their programme easier or harder. They see a before/after preview, and one tap undoes it.
- **Coaches** get bounded, versioned scaling rules that nothing can enable outside development
  without their sign-off. The operator gets aggregate fit signals, subject to Q-5.
- **System:** two new tables, one new RPC (P-005 goes from six to seven), one `start_workout`
  snapshot change, three contract minor bumps, and no change to any published content row
  (ADR-0003).

## Proposed design

### B. Data: where the feel rating and the quit reason are stored

#### B.1 Options

| | Option | For | Against |
|---|---|---|---|
| B1 | Columns `feel` and `quit_reason` on `workout_sessions` | No join. The history read already returns the session. | `workout_sessions` has **no** client write grant: every write goes through an RPC (S04-D06). A column therefore needs either a new `security definer` RPC, or an `UPDATE` grant on one column of an execution table whose integrity the RPCs guard. The answer is also asked **after** `complete_workout` has been sent, so it cannot ride on that call without delaying completion. Retention cannot differ from the session's. |
| B2 | Extra parameters on `complete_workout` / `abandon_workout` | Single write, already idempotent. | Signature change on two accepted RPCs, for an answer the user gives later or not at all. The result screen would have to hold completion back until the user answers, which breaks the "never show synced before the server confirms" flow and would lose answers on a closed app. |
| B3 | New RPC `record_session_feedback(...)` | Explicit validation and idempotency. | It adds a seventh or eighth `security definer` function for a single-row owner write that RLS can protect on its own (AGENTS.md: use an RPC only where RLS is not sufficient). |
| **B4** | **New owner-scoped table `public.session_feedback`, written directly through the Data API with column grants, RLS and a validation trigger** | Same pattern as `body_measurements` and `user_consents` (S04-D07). It keeps P-005 unchanged for this half. One row per session gives natural idempotency. It cascades with the session and the account. It can later be split or purged on its own if the legal review requires it. | One more table in the inventory and the access matrix, and one join for history. |

**Recommendation: B4.**

#### B.2 Schema (logical, for FB1)

```sql
create type public.session_feel as enum ('too_easy', 'just_right', 'too_hard');
create type public.session_quit_reason as enum
  ('just_looking', 'too_hard', 'dont_know_how', 'no_time', 'other');

create table public.session_feedback (
  session_id   uuid primary key references public.workout_sessions (id) on delete cascade,
  user_id      uuid not null default auth.uid() references auth.users (id) on delete cascade,
  feel         public.session_feel,
  quit_reason  public.session_quit_reason,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint session_feedback_answer_ck check (feel is not null or quit_reason is not null)
);
create index session_feedback_user_idx on public.session_feedback (user_id, created_at desc);
```

- **Validation.** Trigger `private.validate_session_feedback()` runs `before insert or update`. It
  follows the `private.validate_consent()` precedent.
  - The session must exist and belong to `auth.uid()`.
  - The session must not be `active`.
  - `feel` is allowed only when the session is `completed`.
  - `quit_reason` is allowed on any finished session: `abandoned`, or `completed` when the user
    ended early with at least one set (D-033 keeps a zero-set end `abandoned`). The server does not
    try to tell the two apart.
  - On update, `session_id` and `user_id` cannot change.
  - `user_id` must equal the session's `user_id`.
  - Any violation raises the new `FEEDBACK_INVALID` (`PT422`), with `details.field`.
  - `private.set_updated_at()` maintains `updated_at`.
- **No free text, and no client timestamp.** The answer is dated by its session's
  `finished_local_date`. `created_at`/`updated_at` are server-stamped. No clock-window rule is
  needed.
- **Quit reasons.** The reference's three reasons are kept. `no_time` and `other` are added because
  without them a user who quit for another reason is pushed into a wrong answer. A sixth, client-only
  option, *I felt pain or discomfort*, is **not** an enum value (§E.2).

#### B.3 RLS and grants

| Object | `authenticated` | Policy |
|---|---|---|
| `public.session_feedback` | `select`; `insert (session_id, feel, quit_reason)`; `update (session_id, feel, quit_reason)` | `session_feedback_select_own`, `_insert_own`, `_update_own`: `user_id = (select auth.uid())` in `using` and `with check` |
| `anon` | nothing | none |
| delete | no grant | rows leave only by cascade (session or account) |

PostgREST's merge upsert sets every column in the payload, the conflict key included. That is why
`session_id` is in the update grant. The trigger refuses a changed `session_id` or `user_id`, so the
key stays fixed in practice. `FB1` executes the upsert over PostgREST rather than assuming its SQL,
which is the S12/S14 lesson.

Guests (ADR-0008) are `authenticated` with `is_anonymous = true`. They may answer: the answer is not
sensitive (§E.1), and the 30-day guest cleanup removes it through the `T-071` cascade. If a later
RFC ever stores pain, that RFC must add an `is_anonymous` restrictive policy as ADR-0008 did for
`body_measurements`.

#### B.4 Idempotent writes and offline replay

- **Write.**
  `POST /rest/v1/session_feedback?on_conflict=session_id` with
  `Prefer: resolution=merge-duplicates,return=minimal`.
  - An identical replay changes nothing a reader can see.
  - A changed answer (the user taps another option) overwrites it: one answer per session, and the
    last write wins.
  - Only the device that ran the session writes it, so no cross-device ordering rule is needed.
- **The server id is needed.** The client must know the server's `session_id`, which it gets from
  `start_workout`. A session started offline gets it on replay; this is already the S13 rule.
- **Replay order.** It extends `rpc-workout-runtime.v1.md`'s order:
  1. `start_workout`;
  2. the `record_set_logs` batches;
  3. `complete_workout` or `abandon_workout`;
  4. **then the feedback upsert**.

  The answer is part of the persisted workout document, as `pendingFeedback`, until the upsert
  succeeds. The document is not forgotten while it is pending.
- **Convergence.** A `FEEDBACK_INVALID` answer means the server's session state differs from the
  device's. Example: the device rated a completed workout, but the server had already closed that
  session as abandoned from another path (`summary-closed-elsewhere`), so `feel` is refused.
  The client **drops** the answer, never retries it, and logs nothing personal. A network or `401`
  failure retries with the existing backoff. Feedback never blocks or delays the completion sync,
  and the UI never shows a feedback sync state.

#### B.5 Metrics impact

- `metrics.v1.md` is **unchanged**. No formula reads `session_feedback`, and feedback never changes
  a session's status, totals, programme progress or the streak.
- D-033 is unchanged: answering *quit* never turns a completed session into an abandoned one.
- Later (not this RFC): an operator-only content-quality view. It would be `private`, never
  exposed, and run as `postgres` in Studio. Example: "share of *too hard* per workout release". It
  is only allowed if the owner answers Q-5 (§H) yes and the privacy notice states the purpose.

### C. Adaptation without mutating published content

#### C.1 Options

| | Option | Verdict |
|---|---|---|
| **C1** | **A per-enrolment difficulty level, applied by `start_workout` when it snapshots the prescription.** The published release is untouched. Each session's `session_exercises.prescription` records the scaled targets **and** the published base values. | **Recommended.** ADR-0003 holds: content rows never change, history stays reproducible, and the snapshot already exists to freeze what the user was given. Revert is a new level row, so nothing is deleted. Remaining days pick the level up when they start. That is what "regenerates the remaining weeks" means here, with no regeneration step. |
| C2 | Per-user derived releases: a private copy of the programme and workout release for each user and level. | **Rejected.** Content rows are globally readable once published (RLS on `status <> 'draft'`), so a per-user release leaks or needs a new RLS model on every content table. It bypasses the reviewed import, fingerprints and `release_events`. The catalogue would grow by users × levels, and every copy is an unreviewed release. |
| C3 | Client-only scaling: the app shows scaled numbers, the server snapshot stays as published. | **Rejected.** The snapshot would no longer describe what the user was asked to do. History (RPT-04) and the summary would disagree with the player, and a second device or a reinstall loses the level. It is the client/server divergence class the S18 rule exists to prevent. |
| C4 | Coach-authored difficulty variants: sibling programmes or releases per level, and the user switches between them. | **Deferred.** It is fully coach-reviewed and needs no scaling code, but it multiplies the content by up to five, and switching enrolment resets progress. It is a good later complement for *much easier* on beginner programmes once the content exists. It is compatible with C1. |

#### C.2 Level model

- **Level.** `level smallint` in `[-2, +2]`:
  - −2 *much easier* (أسهل بكثير);
  - −1 *a little easier* (أسهل قليلاً);
  - 0 *as designed* (كما صُممت);
  - +1 *a little harder* (أصعب قليلاً);
  - +2 *much harder* (أصعب بكثير).
- **The level is absolute**, relative to the published prescription, so effects never compound. The
  four buttons move the current level by −2, −1, +1 or +2. A move that would leave `[-2, +2]` is
  disabled, and *Back to the original plan* sets 0. This is owner question Q-7.
- **Per enrolment.** A new enrolment starts at 0. The level does not carry over to another
  programme (Q-6).
- **History table** (append-only, no client write grant):

```sql
create type public.adjustment_source as enum ('user_choice', 'undo', 'suggestion');

create table public.program_enrollment_adjustments (
  id                    uuid primary key default gen_random_uuid(),
  user_id               uuid not null references auth.users (id) on delete cascade,
  enrollment_id         uuid not null references public.program_enrollments (id) on delete cascade,
  client_adjustment_id  uuid not null,
  sequence_number       integer not null check (sequence_number >= 1),
  level                 smallint not null check (level between -2 and 2),
  previous_level        smallint not null check (previous_level between -2 and 2),
  source                public.adjustment_source not null,
  rule_version          smallint not null,
  created_at            timestamptz not null default now(),
  unique (user_id, client_adjustment_id),
  unique (enrollment_id, sequence_number)
);
create index program_enrollment_adjustments_enrollment_idx
  on public.program_enrollment_adjustments (enrollment_id, sequence_number desc);
```

- **Current level.** It is the row with the highest `sequence_number`; no row means 0.
  `sequence_number` gives the read a total order: the S12/S18 rule, since `created_at` is not
  unique.

#### C.3 The write: `adjust_program_difficulty` RPC

```sql
public.adjust_program_difficulty(
  p_client_adjustment_id uuid,
  p_enrollment_id uuid,
  p_level smallint,
  p_source public.adjustment_source default 'user_choice') returns jsonb
```

This is a **`security definer` RPC, not a direct insert.** The write is a transactional workflow:

- lock the enrolment row;
- read the current level;
- assign the next `sequence_number`;
- validate that the enrolment is active.

It also belongs to the execution domain, which S04-D06 reserves for RPCs, because it changes what
`start_workout` will snapshot. A direct insert would let two devices race on `sequence_number` and
surface a raw `23505`. **P-005 moves from six to seven `security definer` functions.** This is a
deliberate, reviewed change that `FB1` records in P-005 and `ACCESS_MATRIX.md`.

Ordered behaviour, in the style of the existing RPCs:

1. `AUTH_REQUIRED` when the user is null. `INVALID_ARGUMENT` for a null required parameter.
2. Existing `(user_id, p_client_adjustment_id)`:
   - same enrolment and level: return the stored row with `created = false`;
   - otherwise: `IDEMPOTENCY_PAYLOAD_MISMATCH`.
3. Enrolment missing or not owned: `ENROLLMENT_NOT_FOUND`. Not `active`: `ENROLLMENT_NOT_ACTIVE`.
4. `p_level` outside `[-2, 2]`, or equal to the current level: `ADJUSTMENT_INVALID` with
   `details.rule`, either `out_of_range` or `no_change`.
5. No **approved** rule version for this environment: `ADJUSTMENT_UNAVAILABLE` (§C.5). This fails
   closed, like placeholder media outside development (S04-D15).
6. More than 10 adjustments on this enrolment in the last 24 hours: `ADJUSTMENT_INVALID` with
   `details.rule = 'rate_limit'`. This bounds the rows; it is not a product rule.
7. Lock the enrolment (`for update`) and insert the row with `previous_level` = the current level,
   `sequence_number` = the current one + 1, and the approved `rule_version`. Return the row with
   `created = true`.

- **Revert (undo).** The client calls the RPC again with `p_level = previous_level` of the row it
  undoes, a new client id, and `p_source = 'undo'`. Nothing is deleted, and the history shows both
  steps.
- **Undo depth.** The UI offers undo of the **last** change only, as the reference does. Older rows
  stay as history.
- **Network.** Adjusting needs the network. The schedule shows an offline state instead of queueing
  a plan change: it is a deliberate choice, not a workout write, and queueing it would make the
  offline start prediction (§C.4) guess at an unconfirmed level.

#### C.4 How `start_workout` applies it (snapshot)

- **Which level.** `start_workout` (step 9) reads the enrolment's level **effective at
  `p_started_at`**: the highest `sequence_number` whose `created_at <= p_started_at`. Using the
  start time, not the replay time, makes an offline start replayed later deterministic. A level
  changed on another device after the user started offline does not rewrite the workout they
  already did.
- **Idempotent replays** return the stored snapshot (step 2), so they never re-scale.
- **Which items.** Each item's targets are scaled by `private.adjusted_target(...)` (§C.5), only for
  `straight` and `circuit` blocks.
- **Snapshot.** The `item` object keeps its existing keys with the **effective** values, so every
  current reader (player, summary, history, mock) works unchanged. A new top-level `adjustment`
  object records the provenance:

```json
{
  "snapshot_version": 2,
  "block": {"sort_order": 2, "kind": "straight", "rounds": 1, "rest_between_rounds_seconds": 0},
  "item": {"sort_order": 1, "target_kind": "reps", "target_min": 12, "target_max": 14, "sets": 3, "rest_seconds": 45, "tempo": null},
  "adjustment": {
    "level": 1,
    "rule_version": 1,
    "adjustment_id": "…",
    "applied": true,
    "base_target_min": 10,
    "base_target_max": 12
  }
}
```

  - `adjustment` is **absent** when the effective level is 0. A level-0 snapshot therefore stays
    byte-identical to today's, apart from the version number. This is test `T-176`.
  - When the level is not 0, every row carries `adjustment`. An exempt item has `applied: false`,
    and `exempt` is `warmup`, `cooldown`, `kind` or `exercise`.
  - **Coordination with RFC-0001.** RFC-0001 §D also claims `snapshot_version` 2, for `per_side`
    and `target_rpe`. Whichever RFC is implemented first takes 2, and the second takes 3 as a strict
    superset. A reader treats a missing `adjustment` as level 0, as RFC-0001 treats a missing
    `per_side` as false. The S06 check on the snapshot's top-level keys is replaced, in a forward
    migration, by one that also accepts `adjustment`.
- **Offline prediction.** The client already predicts the snapshot offline, exactly as step 9 builds
  it (S13).
  - It now applies the same rule to the level it last read from the server.
  - When `start_workout` answers, the server snapshot **wins** (ADR-0004). The client adopts the
    server's targets for every not-yet-logged step, and already-logged sets keep their values.
  - A divergence can only come from another device changing the level during an offline workout. It
    is shown once, as "your plan was updated on another device".
- `record_set_logs` does not validate against targets, so scaled targets need no change there.

#### C.5 Rules, bounds and coach safety

The rules live in a `private` table that only `postgres` writes. They are versioned so that a coach
can change them without reinterpreting history, because each snapshot already holds its numbers:

```sql
create table private.prescription_adjustment_rules (
  rule_version        smallint not null,
  level               smallint not null check (level between -2 and 2),
  reps_factor_permille     integer not null,  -- 1000 = ×1.0
  duration_factor_permille integer not null,
  approved_by         text,                   -- coach name; null = not approved
  approved_at         timestamptz,
  primary key (rule_version, level)
);
```

Factors are **integers per mille**, so SQL `numeric` and Dart integer arithmetic produce identical
results, with no floating point.

**Proposed rule version 1** (defaults for the coach to confirm or change, Q-2):

| Level | Reps factor | Work-duration factor |
|---|---|---|
| −2 *much easier* | ×0.60 | ×0.60 |
| −1 *a little easier* | ×0.80 | ×0.80 |
| 0 | ×1.00 | ×1.00 |
| +1 *a little harder* | ×1.20 | ×1.10 |
| +2 *much harder* | ×1.40 | ×1.20 |

The reference's *a little harder* measured about ×1.5. That is steeper than this table's *much
harder*. The conservative default reflects AZM's beginner-heavy catalogue, its 16+ audience
including 16–17-year-olds (D-004), and content that is AI-drafted and not yet signed off by a coach.

The function is `private.adjusted_target(p_rule_version, p_level, p_block_kind, p_target_kind,
p_value)`, and its result is deterministic. It applies to `target_min` and `target_max` separately,
then sets `target_max = max(target_max, target_min)`:

1. **Exempt blocks.** `warmup` and `cooldown` are unchanged at every level. Timed stretches stay as
   written, as in the reference.
2. **Exempt kinds.** `distance` targets are unchanged in rule version 1.
3. **Reps.** `round_half_up(base × factor)`, then clamped:
   - **floor** = `min(base, 3)`: never below 3 reps unless the coach wrote fewer, and never 0;
   - **cap** = 50 reps per set.
4. **Work durations** (timed holds and intervals in `straight`/`circuit` blocks):
   `round_half_up(base × factor)` in whole seconds, then clamped.
   - **Easier:** floor = `min(base, 10 s)`.
   - **Harder:** never more than **+15 s** over the published value, and never above **60 s**,
     unless the published value is already longer, in which case it is left unchanged. This is the
     "never scale timed holds beyond a safe cap" rule.
5. **Unchanged at every level:** `sets`, `rounds`, `rest_seconds`, `rest_between_rounds_seconds`,
   `tempo`, and the exercise itself, including substitutions. Load is never prescribed (the user
   logs it), so there is nothing to scale.
6. **Exempt exercises.** None in rule version 1. Once RFC-0001's `impact` tag exists, a `high`
   impact exercise is exempt from **harder** levels, so jumps never scale up (rule version 2).

- **Shared test vectors.** A contract fixture (`FB1`) lists base value × level × block kind × target
  kind → expected value. Both pgTAP (`T-177`) and the Dart tests (`FB2`) consume it, which applies
  the S18 rule: the mock is proven equal to the server on the same inputs.

**Rules that need the coach (and physiotherapist where marked) before any environment other than
development enables adjustment:**

| Rule | Who |
|---|---|
| The five factors per level, reps and duration separately | coach |
| The reps floor (3) and cap (50) | coach |
| The duration cap (+15 s, 60 s) and whether holds such as plank or wall sit scale up at all | coach, physio |
| Whether warm-up and cool-down stay exempt | coach |
| Which exercises are exempt from harder levels before RFC-0001 tags exist; the proposal is none, but the coach may name the plyometric moves | coach |
| Whether *much harder* is offered on beginner programmes, and in their first week | coach |
| The suggestion thresholds in §D.4 | coach |
| The *too hard* and *pain* safety copy in §D.2 and §E.2 | physio, legal |

- **Enforcement.** A rule version is usable only when `approved_by`/`approved_at` are set, or when
  `private.environment()` is `development`.
- **Approval.** Approval is a reviewed `update` as `postgres`, with a runbook entry. It is the same
  trusted-admin path as content (S04-D02/D-005). `FB1` ships rule version 1 **unapproved**.

#### C.6 What adaptation does not do (yet)

- It does not swap an exercise for its regression or progression. That needs RFC-0001 §B's typed
  relations and becomes a rule-version-2 design.
- It does not change the schedule, the rest days or the programme length. The reference
  "regenerates the remaining weeks" by scaling numbers. AZM does the same, and lets `start_workout`
  apply the numbers when each remaining day starts.

### D. UI flow (design only, Arabic first)

Every surface handles loading, empty, error, success and offline. Every string is in both ARB
files. Each surface is validated in Arabic RTL and English LTR at 100 % and 200 % text scale.

**Visual references:**

- WKO-21 `14:72` (difficulty feedback) and WKO-22 `15:14` (pain and fit, used for its layout only)
  exist in Figma.
- The **adjust-plan sheet and preview have no frame**. Per AGENTS.md's definition of ready, `FB2`
  needs either a designer frame or an approved functional wireframe. The latter is the D-007
  default, built from `TOKENS.md` and the `core/ui` components from DS2.

#### D.1 Result screen: "how did it feel?" (WKO-20 plus WKO-21)

- **Placement.** Below the totals on the completion screen. It is shown at once, with no wait for
  the sync.
- **Title.** «كيف كان التمرين؟» / "How did that feel?"
- **Options.** Three large option cards, with radio semantics for screen readers: «سهل جداً» /
  "Too easy", «مناسب» / "Just right", «صعب جداً» / "Too hard". The order is the same in both
  directions, and the row mirrors in RTL. There is a quiet «تخطٍّ» / "Skip".
- **States:**
  - unanswered;
  - answered: the option is selected and can be changed while the screen is open, with
    «شكراً، سنستخدم إجابتك لاقتراح ما يناسبك.» / "Thanks — we'll use this to suggest what fits
    you.";
  - pending on the device: silent, with no sync badge (§B.4);
  - skipped.
- **Errors.** A write error is never shown. The upsert retries in the background, and an invalid
  answer is dropped.
- **When not shown.** Not for an abandoned session, and not for a session closed by the server or
  by the 24-hour cap.

#### D.2 Quit-reason sheet (WKO-18 extension)

- **When it opens.** After the user confirms *finish without completing* in WKO-18, or ends early,
  and **before** the closing call is queued. It never appears for a stale session closed
  automatically.
- **Title.** «لماذا توقفت؟» / "Why are you stopping?" The subtitle says it is optional:
  «اختياري — يساعدنا على تحسين خطتك» / "Optional — it helps us improve your plan".
- **Options and follow-ups:**

| Option (AR / EN) | Stored as | Follow-up on the device |
|---|---|---|
| «كنت أتصفح فقط» / "Just looking around" | `just_looking` | none |
| «التمرين صعب جداً» / "It's too hard" | `too_hard` | «هل تريد جعل الخطة أسهل؟» / "Make the plan easier?" → the preview at −1 (§D.3) |
| «لا أعرف كيف أؤدي التمارين» / "I don't know how to do the exercises" | `dont_know_how` | a hint pointing at the instructions button (WKO-15) for next time |
| «ليس لدي وقت الآن» / "No time right now" | `no_time` | none |
| «شعرت بألم أو انزعاج» / "I felt pain or discomfort" | **not stored** (§E.2) | safety copy: «توقف عن التمرين الآن. إذا كان الألم شديداً أو استمر، استشر طبيباً أو أخصائي علاج طبيعي.» / "Stop exercising now. If the pain is severe or doesn't go away, see a doctor or physiotherapist." It then offers "make the plan easier". **Copy pending physio and legal review.** |
| «سبب آخر» / "Something else" | `other` | none |
| «تخطٍّ» / "Skip" | nothing | none |

- **Offline.** The abandon proceeds and the reason waits in `pendingFeedback`.
- **Ordering.** The sheet never delays the closing call beyond the user's tap. Dismissing the sheet
  equals *Skip*.

#### D.3 "Adjust plan" on the programme schedule (UI-09 / TRN-04)

- **Entry.** A row on the active enrolment's schedule: «تعديل صعوبة الخطة» / "Adjust plan
  difficulty". It shows the current level: «الصعوبة الحالية: كما صُممت» / "Current: as designed".
- **When it is hidden:**
  - for a completed or left enrolment;
  - when the build flag is off;
  - when the server answers `ADJUSTMENT_UNAVAILABLE`.
- **Sheet.** Four options: «أسهل بكثير» / "Much easier", «أسهل قليلاً» / "A little easier",
  «أصعب قليلاً» / "A little harder", «أصعب بكثير» / "Much harder".
  - When the level is not 0, «العودة إلى الخطة الأصلية» / "Back to the original plan" is added.
  - An option outside `[-2, +2]` is disabled with «هذا أقصى تعديل متاح» / "This is the largest
    change available".
- **Preview screen** (before/after):
  - Grouped by remaining workout, in schedule order, with completed days excluded. Columns:
    exercise | «الآن» / "Now" | «بعد التعديل» / "After".
  - Example at +1 under rule version 1, with `full-body-a`'s main block from
    `program-catalog.v1.json` 1.1.0:

    | Exercise | Now | After |
    |---|---|---|
    | Bodyweight squat | 10–12 reps × 3 | 12–14 reps × 3 |
    | Incline push-up | 8–12 reps × 3 | 10–14 reps × 3 |
    | Glute bridge | 12–15 reps × 3 | 14–18 reps × 3 |
    | Superman hold | 20 s × 2 | 22 s × 2 |

    The reference's ×1.5 would give 15–18, 12–18 and 18–23: see Q-2.
  - Fixed notes: «الإحماء والتهدئة لا تتغير.» / "Warm-up and cool-down stay the same." and
    «التمارين المكتملة لا تتغير.» / "Workouts you've completed don't change."
  - A count: «ينطبق على 9 أيام تدريب متبقية» / "Applies to your 9 remaining training days".
  - Digits follow the app's existing locale number formatting.
  - Accessibility: each row reads as one semantics node, for example "Bodyweight squat, now 10 to
    12 reps, after 12 to 14 reps".
- **Preview computation.** The client computes the preview from the releases it already caches for
  the schedule (SF2b's schedule read), using the contracted rule (§C.5). No new read RPC is needed.
- **Buttons.** «تطبيق» / "Apply" and «إلغاء» / "Cancel".
- **After Apply:**
  - a snackbar «تم تعديل خطتك» / "Your plan was updated" with «تراجع» / "Undo";
  - a persistent «التراجع عن آخر تعديل» / "Undo last change" row on the schedule until the next
    change.
- **Preview and apply states:**
  - loading;
  - offline: Apply is disabled with «تحتاج إلى اتصال بالإنترنت لتعديل الخطة» / "Connect to the
    internet to change your plan";
  - a workout in progress: «يُطبَّق من التمرين القادم» / "Applies from your next workout";
  - error with retry;
  - `ENROLLMENT_NOT_ACTIVE`: refresh the schedule;
  - success.
- **Labels after a change.** The player and the history detail (RPT-04) show a small «معدّلة: أصعب
  قليلاً» / "Adjusted: a little harder" label from the snapshot's `adjustment`.

#### D.4 Suggestions from feedback (never automatic)

- **Trigger.** Proposed thresholds, for the coach to confirm: when **2 consecutive** completed
  sessions *in the same enrolment* are rated the same non-neutral way, the next result screen shows
  one card.
  - *too easy*: «آخر تمرينين كانا سهلين عليك. هل نجعل الخطة أصعب قليلاً؟» / "Your last two workouts
    felt too easy. Make the plan a little harder?"
  - *too hard*: the mirror text, pointing to easier.
- **Buttons.** «عرض التغيير» / "Preview change" opens §D.3 at ±1 with `p_source = 'suggestion'`.
  «ليس الآن» / "Not now" is the other choice.
- **Frequency.** At most one suggestion per enrolment per 7 days. No *harder* suggestion in the
  enrolment's first week.
- **Computation.** The client computes it from the user's own `session_feedback` rows (a select
  read), with no server job.

## Security, privacy and abuse

### E. Classification and controls

#### E.1 PDPL classification

This is not legal advice; the open legal review decides. The PDPL lists health data, meaning data
about a person's physical, mental or psychological condition, among **sensitive** data. Processing
sensitive data carries stricter consent and handling duties.

- **Feel rating and quit reasons:** proposed as **training feedback, not health data**. They rate a
  workout's difficulty, not the person's body, and are the same class as `set_logs.rpe`, which AZM
  already stores under the accepted `privacy` and `health_notice` consents.
  - `too_hard` and `dont_know_how` describe the content's fit.
  - The legal review should confirm this classification. If it disagrees, the client stops writing
    the answers. The table can be purged by a forward migration without touching sessions.
- **Pain, injury, symptoms:** **health data.** They are not collected in this RFC (§E.2).
- **The adjustment level:** a plan preference, not health data.

#### E.2 Pain is handled on the device only

- The *pain or discomfort* option exists because hiding it would push a user in pain to answer *too
  hard*, or nothing. Its job is to show safety copy at the moment it matters.
- It is **not** an enum value, is **never** sent, and is not written to the local document beyond
  the screen's lifetime.
- Storing it, so that pain could suggest an easier plan across devices, needs:
  - the legal review's answer;
  - possibly a new explicit consent kind;
  - the `is_anonymous` question (§B.3);
  - its own RFC.

  See Q-1.

#### E.3 Other controls

- **Retention.** Feedback lives exactly as long as its session: it cascades on session deletion,
  account deletion (SB2) and guest cleanup (ADR-0008). Adjustments live as long as their
  enrolment. Neither has a retention period of its own. Both appear in any future data export
  beside the session.
- **No analytics.** Neither table is sent to any third party. D-009 and the
  `SECURITY_AND_PRIVACY.md` rule "no health answers … in analytics/error reports" apply. Client
  logs never contain an answer.
- **Purpose.** Answers are used for the user's own plan suggestions. Aggregate content review by the
  operator is a second purpose: it is allowed only with Q-5 answered yes and stated in the privacy
  notice.
- **Integrity.**
  - The user chooses a level in `[-2, 2]`, never a factor or a target.
  - Scaling runs on the server from the private rule table.
  - Published content and its fingerprints are provably unchanged (`T-178`).
- **Abuse.** Feedback is at most one row per session. Adjustments are rate-limited per enrolment
  (§C.3 step 6). Neither table has a client delete grant.
- **Threat model.** `FB1` adds one row to `THREAT_MODEL.md`: a forged level or factor. It is
  mitigated because the level is clamped, the rules are private and the approval gate exists.

## Data, contracts and compatibility

### F. Contract versions

Every change is additive. Version numbers assume this RFC lands **before** RFC-0001's
implementation; otherwise each takes the next minor.

| Contract | From → to | Change |
|---|---|---|
| `rpc-workout-runtime.v1.md` | 1.0.2 → **1.1.0** | Snapshot `snapshot_version` 2 (or 3, §C.4) with the optional `adjustment` object; the new `adjust_program_difficulty` section; the replay order gains the feedback upsert (§B.4). `start_workout`'s signature is unchanged. |
| `data-access.v1.md` | 1.0.5 → **1.1.0** | New `session_feedback` resource: the select read and the upsert, with `on_conflict=session_id`. New `program_enrollment_adjustments` read, both the current level (`order=sequence_number.desc&limit=1`) and the history. The history read may embed `session_feedback(feel, quit_reason)`. |
| `error-codes.v1.md` | 1.1.1 → **1.2.0** | `FEEDBACK_INVALID` (PT422, `field`), `ADJUSTMENT_INVALID` (PT422, `rule`), `ADJUSTMENT_UNAVAILABLE` (PT412, `precondition`, not retryable). `ENROLLMENT_NOT_FOUND`/`_NOT_ACTIVE`, `IDEMPOTENCY_PAYLOAD_MISMATCH` and `INVALID_ARGUMENT` gain `adjust_program_difficulty`. |
| `metrics.v1.md` | 1.0.0, unchanged | (§B.5) |
| new fixture | — | The scaling test vectors (§C.5). The path is chosen by `FB1` under `contracts/backend/`, owned by the backend and reviewed by the frontend. |

- **Older clients.**
  - A client that ignores `adjustment` still shows the right numbers, because `item` carries the
    effective targets.
  - A client that does not know the new tables simply never writes them.
  - A `snapshot_version` check that refuses unknown versions would break. The S05/S13 decoder reads
    the version but must accept 2. `FB2` verifies this, and `FB1`'s contract note says so.

### G. Interactions with other decisions

1. **D-022** froze the data model for the design and deferred WKO-21/22. Accepting this RFC
   **supersedes D-022 for session feedback only**. The owner records it as a new D-number at
   acceptance; source-of-truth order puts the product decision first. **D-026/ONB-11** and
   **WKO-03** stay rejected (§A.2).
2. **ADR-0009.** Adjustment and feedback are **free** for every tier (Q-3). A paywall must never
   stand between a user and *make it easier*. ADR-0009's future "weekly personalised plan" is a
   different feature.
3. **RFC-0003** (free workout outside a programme, DOC2a, in parallel). This RFC's level is per
   enrolment. A session without an enrolment, if RFC-0003 allows one, starts at level 0 and may
   still receive feedback, since `session_feedback` keys on the session only. If RFC-0003 makes
   `workout_sessions.enrollment_id` nullable, §C.4's level lookup reads "no enrolment → level 0".
   Neither RFC blocks the other.
4. **RFC-0001.** This RFC shares the snapshot version (§C.4). Rule version 2 uses RFC-0001's
   `impact` tags and typed relations.
5. **D-033 and SR3.** A zero-set end stays `abandoned`, and the quit sheet appears on that path too.

## Alternatives

- Storage: columns on `workout_sessions`, extra parameters on the closing RPCs, or a dedicated
  feedback RPC (§B.1). All were rejected in favour of an owner-scoped table.
- Adaptation: per-user derived releases and client-only scaling (§C.1). Both were rejected because
  they break ADR-0003 or the snapshot's truth. Coach-authored difficulty variants are deferred, and
  are compatible with this design.
- Adjustment write: a trigger-validated direct insert, which keeps P-005 at six but leaves a
  cross-device race on `sequence_number` (§C.3). This is the technical lead's call.
- Automatic adaptation from feedback: rejected (§A.2, Q-4).

## Open questions

### H. Open questions for the owner (with recommended answers)

| # | Question | Recommended answer |
|---|---|---|
| Q-1 | Store a *pain* answer? | **No**, not in this RFC. Show the safety copy on the device only (§E.2). Revisit after the legal review, in its own RFC. |
| Q-2 | Scaling strength: the reference's ×1.5 for *a little harder*, or the conservative table in §C.5? | **The conservative table**, as an unapproved rule version 1. The coach sets the final numbers before staging or production enable it. |
| Q-3 | Free or Premium? | **Free for everyone**, including guests. Making a plan easier is a safety path and must never be paywalled. |
| Q-4 | May feedback change the plan automatically? | **No.** Suggest only, with the coach-confirmed thresholds in §D.4. Every change goes through the preview and a tap. |
| Q-5 | May the operator look at aggregate feedback per workout to improve content? | **Yes**, aggregated, through `private` SQL only, never exposed or sent to a third party. The purpose is stated in the privacy notice before beta. |
| Q-6 | Does the level carry over to the next programme? | **No**: a new enrolment starts as designed. |
| Q-7 | Relative steps, as in the reference, or pick an absolute level? | **Relative steps** (−2, −1, +1, +2) on an absolute level clamped to ±2, plus *Back to the original plan*. |
| Q-8 | Quit reasons beyond the reference's three? | **Add *no time* and *other*.** No free text. |
| Q-9 | Undo depth? | **The last change only.** History is kept. |

The technical lead also decides: the snapshot version order with RFC-0001; and accepting P-005 at
seven `security definer` functions (§C.3), or rejecting it in favour of a trigger-validated direct
insert with its race (§C.3).

## Rollout, migration and rollback/forward fix

### I. Migration, tests and follow-up sessions

#### I.1 Forward-only migration outline (`FB1`; ADR-0006, never editing an applied migration)

1. Enums `session_feel`, `session_quit_reason`, `adjustment_source`.
2. `public.session_feedback`:
   - the table and its check;
   - the index;
   - `enable row level security` with the three policies;
   - explicit column grants to `authenticated`, nothing to `anon`;
   - `private.validate_session_feedback()` and the `set_updated_at` trigger.
3. `private.prescription_adjustment_rules`, with rule version 1 rows **unapproved**, and
   `private.adjusted_target(...)` (`stable`: it reads the rule row and then does integer arithmetic
   only).
4. `public.program_enrollment_adjustments`: the table, its unique keys and index, RLS with the
   select-own policy, `select` only for `authenticated`.
5. `public.adjust_program_difficulty(...)`: `security definer`, `search_path = ''`, owner
   `postgres`, `revoke execute from public, anon`, `grant execute to authenticated`.
6. `start_workout` redefined with only the step-9 change (§C.4). The snapshot top-level-key check
   constraint is replaced to accept `adjustment`.
7. The revoke sweep over `private` (S06-D06), and the P-005 inventory updated to seven.

The development seed may approve rule version 1 for development only. `private.environment()`
already allows it there without approval.

**Rollback is a forward fix.** To stop adaptation:

- clear `approved_by` (the RPC answers `ADJUSTMENT_UNAVAILABLE` and the UI hides the entry);
- or turn the client build flag off.

Sessions already started keep their scaled snapshots, which is correct history. Dropping the tables
needs a corrective migration and a data-access major version, and nothing requires it.

#### I.2 Test and observability plan: pgTAP (ids `T-170`+, positive and negative)

| Id | Proves |
|---|---|
| `T-170` | `session_feedback` RLS. The owner inserts, selects and updates their own row. Another user cannot select, insert or update it. `anon` has no access. No role can delete. |
| `T-171` | Feedback validation: `FEEDBACK_INVALID` for `feel` on an abandoned session; for any answer on an active session; for another user's session; for a mismatched `user_id`. The both-null check holds. |
| `T-172` | An idempotent upsert: an identical replay keeps one row with the same values, and a changed answer updates it. |
| `T-173` | Cascades. Deleting the session, or the `auth.users` row (`T-071` extended), removes feedback and adjustments with no orphan. Guest cleanup does too. |
| `T-174` | `program_enrollment_adjustments`: no insert, update or delete for `authenticated`; select of own rows only. |
| `T-175` | `adjust_program_difficulty`: happy path (`sequence_number`, `previous_level`, `rule_version`); idempotent replay; `IDEMPOTENCY_PAYLOAD_MISMATCH`; not-found or not-active enrolment; `ADJUSTMENT_INVALID` for out of range, no change and the rate limit; `ADJUSTMENT_UNAVAILABLE` with an unapproved rule outside development. |
| `T-176` | `start_workout` applies the level effective at `p_started_at`, not the replay time, and records base and effective values. A level-0 snapshot has no `adjustment` key. An idempotent replay does not re-scale. |
| `T-177` | Bounds, checked against every contract vector: warm-up and cool-down exempt; distance exempt; reps floor and cap; duration +15 s / 60 s cap and the long-hold exemption; `target_max >= target_min`; sets, rest and tempo unchanged. |
| `T-178` | ADR-0003: after adjustments and adjusted starts, every content release's canonical fingerprint and `release_events` are unchanged. |
| `T-179` | Undo restores the previous level for the next start, and earlier session snapshots are byte-identical. |
| `T-180` | Metrics are unchanged. `metrics_totals`, `metrics_weekly_goal`, `metrics_program_progress` and the streak give the same results with and without feedback rows. |
| `P-005` | Updated to seven `security definer` functions, including `adjust_program_difficulty`. |

Advisors run before and after; the only expected new WARN is `0029` on the new RPC.

#### I.3 Bounded follow-up sessions

**FB1 (backend).** Recommended Claude Opus 5.5 / high.

- **Depends on:** this RFC `Accepted`; INF0 (a reachable development project at the recorded
  baseline); RFC-0001's implementation either merged or explicitly sequenced after it (snapshot
  version).
- **Allowed paths:**
  - `backend/supabase/migrations/<new>`
  - `backend/supabase/tests/**`
  - `backend/supabase/seed.sql`: the development approval of rule version 1 only
  - `contracts/backend/{data-access,rpc-workout-runtime,error-codes}.v1.md`
  - the new vectors fixture under `contracts/backend/`
  - `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,THREAT_MODEL}.md`
  - `docs/runbooks/**`: approving a rule version
  - `docs/handoffs/**`
  - `docs/STATUS.md`
- **Acceptance criteria:**
  - §I.1 is applied with `supabase db push`;
  - two `db reset --linked --yes` replays give an identical snapshot digest;
  - `db lint --linked` is clean;
  - the full pgTAP suite passes, including `T-170`..`T-180` and the updated `P-005`;
  - the advisors show only the expected `0029`;
  - every new contract example is executed over PostgREST with a synthetic user (deleted
    afterwards);
  - the project is left clean;
  - rule version 1 stays **unapproved** outside development.

**FB2 (frontend).** Recommended Claude Opus 5.5 / high. If the work passes about 15 hand-authored
files, split it into **FB2a** (feedback: §D.1, §D.2, §D.4) and **FB2b** (adjust plan: §D.3).

- **Depends on:**
  - FB1 merged, or at least its contracts accepted, so FB2 can run on mocks;
  - SR3 merged, because both touch `features/workout` and there is one writer at a time;
  - SF2b merged, for the schedule read the preview uses;
  - a frame, or an approved functional wireframe, for §D.3.
- **Allowed paths:**
  - `frontend/lib/features/{workout,programs}/**`
  - `frontend/lib/core/backend/**`
  - `frontend/lib/core/mocks/**`
  - `frontend/lib/app/l10n/**` plus the generated l10n
  - `frontend/test/**`
  - `frontend/integration_test/**`
  - `docs/design/UI_CONTRACT.md`: the WKO-21 row and the adjust-plan state rows
  - `docs/handoffs/**`
  - `docs/STATUS.md`
- **Acceptance criteria:**
  - the three surfaces in §D work, with every state;
  - `pendingFeedback` survives `am force-stop` and replays after the closing call;
  - `FEEDBACK_INVALID` drops the answer;
  - the preview equals the server snapshot for the same level. Tested against the shared vectors,
    and compared once against the real server on the same enrolment under the S18 rule;
  - undo works;
  - the *pain* option sends nothing: a widget test asserts no network write;
  - goldens are inspected by eye in AR/EN at 100/200 %;
  - the device pass runs on `azm_api35`.

## Decision (§J)

**Accepted 2026-10-20** by the coordinator under the owner's delegation, with the **recommended answer to every question Q-1..Q-9**: (Q-1) no pain answer is stored; (Q-2) the conservative table, as unapproved rule version 1; (Q-3) free for everyone, guests included; (Q-4) suggest only, never automatic; (Q-5) aggregate private-SQL analysis only, stated in the privacy notice before beta; (Q-6) no carry-over to the next programme; (Q-7) relative steps on a level clamped to ±2, plus "back to the original plan"; (Q-8) add "no time" and "other", no free text; (Q-9) undo of the last change only. Technical-lead choices: the new `security definer` RPC is accepted over the trigger-race alternative (P-005 rises by one; RFC-0003's `start_free_workout` adds another, so whichever of FW1/FB1 lands second records the higher count); FB1 takes the next snapshot version and RFC-0001's implementation (still Proposed) follows it. The D-022 supersession is recorded as **D-035**. The coach's sign-off of §C.5 still gates **enabling** adaptation outside development. The original gating conditions were:

- the owner accepts this RFC and answers Q-1..Q-9;
- the backend and frontend owners review it;
- the D-022 supersession is recorded as a new decision.

The coach's sign-off of the rules in §C.5 gates **enabling** adaptation outside development, not
building it.
