# RFC-0003: A free workout outside a programme

- Status: **Accepted** (coordinator, 2026-10-20, under the owner's standing delegation of 2026-10-20 ("take the recommended option"); the owner may reverse any answer with one line)
- Proposed: 2026-10-20 (DOC2a, docs-only cloud session)
- Author/owner: DOC2a; the accountable owner is the product owner
- Reviewers: backend/data owner (schema, RPC, RLS, metrics), frontend owner (player, Discover,
  history), product owner (entitlement, streak meaning, open questions), coordinator (sequencing)
- Deadline: before the first implementation session below starts
- Affected sessions/modules: `backend/supabase` (execution tables, runtime RPCs, metrics streak,
  a new curation table and its import), `contracts/backend/{data-access,rpc-workout-runtime,error-codes,metrics}.v1.md`,
  `frontend/lib/features/workout` (player runtime and stored session document),
  `frontend/lib/features/{catalog,progress,home}` (Discover list, history, Home), `frontend/lib/core/{backend,mocks,models}`
- Closes, once implemented: gap G-10 (P1) of the 2026-10-20 reference comparison, and SD1's design
  gap G-01 ("standalone workout catalog", [SD1 handoff](../../handoffs/SD1-design-reconciliation.md))

## Problem and non-goals

### Problem

AZM can start a workout only inside an enrolled programme day. `public.start_workout` requires
`p_enrollment_id` and `p_program_day_id` and refuses anything else
([rpc-workout-runtime 1.0.2](../../../contracts/backend/rpc-workout-runtime.v1.md), steps 3-5). The
schema says so on purpose: `workout_sessions.enrollment_id` and `program_day_id` are `not null`
([migration 8](../../../backend/supabase/migrations/20260902190008_execution.sql)) and S04-D11 reads
"workouts start only from a `program_days` row of the user's active enrollment; standalone workouts are
out of MVP" ([DATA_MODEL](../DATA_MODEL.md)).

The 2026-10-20 design comparison with the design reference ranked this
gap **G-10, P1**. The reference lets a user start a body-area and level workout (abs, chest, arm, leg,
shoulder × beginner, intermediate, advanced) and the workouts in its Discover collections without any
plan. The comparison reports are in an untracked folder on the owner's machine, not in Git. This RFC
therefore describes the gap from the session brief and from the repository's own files only.

The repository already shows the same gap from the design side:

- Figma draws workout lists that AZM cannot serve. DSC-05 "Body Area Catalog" `16:147` shows workout
  rows; the app renders exercises there instead. TRN-06 `86:73`, TRN-07 `86:112` and TRN-08 `86:151`
  (curated workout lists) are not built ([FIGMA_AUDIT](../../design/FIGMA_AUDIT.md)).
- SD1 recorded it as gap G-01: `data-access.v1.md` reads a `workout_releases` row only by id from a
  programme day; there is no list read, no category and no level for a workout.

A new user today must enrol before the first set. A returning user who finished or left a programme
has nothing to train until they enrol again.

### What the content can and cannot express

The 11 launch workouts in [program-catalog.v1.json](../../../backend/content/program-catalog.v1.json)
(content 1.1.0) carry a slug, an estimated duration, two translations and their blocks. **A workout has
no level and no body area.** Difficulty lives on programme releases and exercise releases; muscles live
on exercise releases. Any "body area × level" list needs a rule or a curated value, and this RFC must
choose one (section 3).

### Non-goals

- No new training content. A "today's 7-minute workout" or a women's track is content work under
  CONTENT_PLAN_V2 and ADR-0009 §3.
- No curated collections ("fat burn", "warm-up and stretch", TRN-07/TRN-08) in the first slice. They
  are an additive table later (open question 8).
- No custom or user-built workout, no "for you" recommendation (D-022 keeps TRN-09 deferred), no
  favourites or recently viewed (DSC-06/DSC-07, gap G-02).
- No change to how a programme day is started, scheduled, or counted toward programme progress.
- No offline catalog. ADR-0004 stays: the list is read online; only the active workout is persisted.
- No code and no migration in this session. Everything below is a design for later sessions.

## User and system impact

- A user, guest or permanent, opens Discover, picks a body area and a level, previews a workout and
  starts it. No enrolment is needed.
- The workout runs in the same player (get-ready, timers, sound, haptics, +20 s, previous, resume after
  a kill, offline replay). The player is driven by the workout plan, not by the enrolment.
- History, totals and the weekly goal include the session. Programme progress does not (section 2.4).
- A Premium workout shows a lock and the paywall instead of "Start" (ADR-0009, open question 2).
- The server keeps every invariant it has today: one active session per user, idempotent replays on
  `client_session_id`, immutable snapshots of a published release, and writes only through
  `security definer` RPCs (S04-D06).

## Proposed design

### 1. Options weighed

Three shapes were asked for. Each is assessed on the same eight consequences.

| Consequence | (a) Nullable enrolment/day + new RPC `start_free_workout` | (b) A system "free practice" enrolment per user | (c) `start_workout` gains an optional `p_workout_release_id` |
|---|---|---|---|
| **Schema/RLS** | `workout_sessions.enrollment_id`/`program_day_id` become nullable with a both-or-neither check. One new curation table `free_workout_listings` (section 3) with select-only RLS. Existing policies are unchanged: `workout_sessions_select_own` is `user_id = auth.uid()` and never reads the enrolment. | No nullable column, but a synthetic programme and release per user, or one shared "practice" release. `program_days` cannot hold an arbitrary workout list (`day_number` 1-7, unique `(release, week, day)`, `week_number <= duration_weeks <= 52`). The partial unique index "one active enrolment per user" (S04-D10) forbids a practice enrolment next to a real one, so it needs an enrolment-kind column and an index change anyway. | Same nullable columns and the same curation table as (a). |
| **RPC contract** | `start_workout` keeps its signature. One new RPC with its own ordered behaviour and error list. P-005 becomes **seven** `security definer` functions. | `start_workout` unchanged in signature, but every free start needs a hidden enrolment and a synthetic day per workout; `enroll_in_program` and `leave_program` need special cases. | A new parameter changes the argument list, so the function must be dropped and re-created (`create or replace` cannot add a parameter, and two overloads with defaults make PostgREST answer `PGRST203`). `p_enrollment_id`/`p_program_day_id` stop being required, so `INVALID_ARGUMENT required_parameters` changes meaning. Two validation trees share one 200-line body that S14, S17 and SE1 have each redefined. P-005 stays at six. |
| **Idempotency and offline replay** | Same key, `(user_id, client_session_id)`. The two RPCs must refuse each other's ids (`IDEMPOTENCY_PAYLOAD_MISMATCH`). **Today's `start_workout` cannot**: its replay check is `v_sess.enrollment_id <> p_enrollment_id` ([20260906090001](../../../backend/supabase/migrations/20260906090001_free_access_window.sql), step 2), which is NULL for a free session, so a free session's id replayed through `start_workout` would be returned as if it were a programme session. Both (a) and (c) must change that comparison to `is distinct from`. | Unchanged on paper, but the hidden enrolment must exist before an offline start can replay. Creating it lazily inside the start makes the start two writes with two idempotency keys. | Same key; the mismatch rules live in one function, which is simpler to read but larger to change. |
| **Metrics and streak** | Totals and the weekly goal include free sessions with no SQL change; programme progress excludes them by its join. The streak needs a decision (section 2.4). | **Breaks the streak.** `metrics_current_streak()` treats every `program_days` row of every enrolment as a missable scheduled day; a practice release's days would be phantom training days that break the run (the S17-D09 defect class). `metrics_program_progress` would show a bogus "practice" row. | Same as (a). |
| **History (UI-13)** | Free rows have null enrolment and day. The S18 whole-history read must embed the workout release to label them. | Free rows look like a programme's rows and are labelled with a fake programme. | Same as (a). |
| **Entitlement (ADR-0009)** | The new RPC checks the listing's own requirement (section 3.3) with the existing helpers. | Gating needs a per-workout requirement that a synthetic release cannot carry without mutating a published child (`guard_release_child`). | Same check as (a), inside `start_workout`. |
| **Tests (pgTAP)** | New `T-160`..`T-171` (section 7); `T-100`..`T-112` stay valid; `P-005` and `T-133` change. | Every streak and progress test must learn to ignore the practice enrolment. | Same new tests, plus re-running every `start_workout` test against the re-created function. |
| **Client** | A new backend method. The stored session document allows null enrolment and day. | Hidden enrolment state in the client. | One method with optional arguments. |

**Recommendation: option (a).** It leaves the most-proven function's signature and validation tree
alone. It needs the same schema change as (c) and avoids the drop-and-recreate of `start_workout`. It
gives the free path its own contract and error list. Option (b) is rejected because it corrupts the
streak and programme progress by construction. Raising P-005 from six to seven is the cost. It is the
rule S04-D06 already states ("every user write with retry exposure is a `security definer` RPC"), not
an exception to it.

### 2. The recommended design in detail

#### 2.1 Schema (forward migration, section 6)

```sql
alter table public.workout_sessions
  alter column enrollment_id drop not null,
  alter column program_day_id drop not null,
  add constraint workout_sessions_plan_ck
    check ((enrollment_id is null) = (program_day_id is null)) not valid;
alter table public.workout_sessions validate constraint workout_sessions_plan_ck;
```

- A session with both columns null is a **free session**. No `session_kind` column is added, because
  it would duplicate what the nulls already say.
- `workout_release_id` stays `not null`. For a free session it is the release the user previewed.
- Kept: the partial unique index "one active session per user", the 24-hour cap, the status check,
  and every index. `(enrollment_id, program_day_id, status)` simply holds nulls for free rows.
- `on delete cascade` from `program_enrollments` does not touch free sessions. They cascade from
  `auth.users` like every other user row, so the guest cleanup in ADR-0008 also removes them.

#### 2.2 RPC `public.start_free_workout`

```sql
public.start_free_workout(
  p_client_session_id uuid,
  p_workout_release_id uuid,
  p_started_at timestamptz,
  p_substitutions jsonb default '[]'::jsonb) returns jsonb
```

The RPC uses `security definer`, `set search_path = ''` and owner `postgres`. It runs
`revoke all ... from public, anon` and `grant execute ... to authenticated`. Guests are
`authenticated` (ADR-0008), so they can call it.

It takes the **release id**, not the stable workout id. The client previews one release and predicts
the offline plan from it (`frontend/lib/features/workout/domain/workout_plan.dart`). A server that
resolved "the current release" could snapshot different items than the device logged against.

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null.
2. `INVALID_ARGUMENT` (`field: required_parameters`) when any of the three required parameters is null.
3. If `(user_id, p_client_session_id)` exists:
   - it is a programme session, or its `workout_release_id` differs: `IDEMPOTENCY_PAYLOAD_MISMATCH`;
   - otherwise: return it with `created = false`, whatever its status.
4. The caller lacks the required consents (`private.has_required_consents`):
   `ONBOARDING_INCOMPLETE` with `details.missing = ["consents"]`, a value that is already in the
   vocabulary. A free workout needs the health notice but not the goal, level or training days (open
   question 5).
5. Availability. Otherwise `RELEASE_NOT_AVAILABLE` (`PT404`) with `workout_release_id` and a `reason`
   of `not_found`, `not_published` or `not_listed`. The release must:
   - exist;
   - be `published`, or be `retired` with `p_started_at < retired_at`;
   - belong to a workout with a `free_workout_listings` row whose `unlisted_at` is null or later than
     `p_started_at`.

   The two "started before" clauses exist for **offline replay**. A workout started offline while
   live, then retired or unlisted before the device reconnects (at most 14 days, S04-D19), must still
   land. A new start after the change is refused. This is the free-session analogue of S14-D06.
6. Entitlement. The listing names an `entitlement_id`, `private.has_effective_entitlement` is false,
   and `private.free_access_active()` is false: `ENTITLEMENT_REQUIRED` with `workout_id` and
   `entitlement_key`. This mirrors `start_workout`'s inline check, re-evaluated at `now()` on every
   start (open question 9).
7. Another `active` session, of either kind: `SESSION_ACTIVE_EXISTS` with `session_id` and
   `client_session_id` (also on a concurrent race, by the unique index).
8. `p_started_at` outside `[now() - 14 days, now() + 5 minutes]`: `TIMESTAMP_OUT_OF_RANGE`.
9. Substitutions, with the same rules and errors as `start_workout` step 8 (`PAYLOAD_TOO_LARGE`,
   `SUBSTITUTION_INVALID` with `index`), against the items of `p_workout_release_id`.
10. Insert the session (`status = 'active'`, `enrollment_id` and `program_day_id` null) and its
    `session_exercises` snapshot v1. The snapshot is produced by **one** private helper shared with
    `start_workout`, so a free start and a programme start of the same release produce the same rows.
    This is tested (`T-161`), because S16 and S18 showed that a copied formula drifts.
11. Return `private.session_json(...)` with `created = true`. The response has the same shape as
    `start_workout`, with `enrollment_id` and `program_day_id` null.

Changes to the existing RPCs, all forward redefinitions:

- `start_workout` step 2 compares with `is distinct from`, so a free session's id replayed through it
  answers `IDEMPOTENCY_PAYLOAD_MISMATCH` (`T-162` discriminates: today's body returns `created = false`).
  Its step 9 calls the shared snapshot helper. Nothing else changes.
- `complete_workout` needs no body change: step 7 already skips when the enrolment record is null.
  But `private.completion_json` would emit `"enrollment": {"enrollment_id": null, ...}`, an object of
  nulls. It is redefined to emit `"enrollment": null` for a free session.
- `record_set_logs` and `abandon_workout` are unchanged. They resolve the session by
  `(user_id, client_session_id)` and never read the enrolment.
- `leave_program` is unchanged. Its active-session check is scoped to `s.enrollment_id = v_enr.id`
  ([20260902190009](../../../backend/supabase/migrations/20260902190009_rpcs.sql)), so a user may leave
  a programme while a free workout is active. That is the intended behaviour.

#### 2.3 Idempotency and offline replay

- The replay order stays `start`, then `record_set_logs` batches, then completion or abandonment. The
  only difference is which start RPC step 1 calls, decided by the stored document (section 4.2).
- `client_session_id` stays the single key across both start RPCs, and each RPC refuses the other's
  ids. A device can therefore never turn a programme session into a free one, or the reverse, by
  replaying.
- The client resolves `SESSION_NOT_ACTIVE` convergence and `SESSION_ACTIVE_EXISTS` by reading the
  session back. Today it does that through `fetchEnrollmentSessions(enrollmentId)`
  (`active_workout_controller.dart`, `_startedAtOf` and `_convergeWithServer`), which cannot find a
  free session. The contract adds a read by `client_session_id` (section 5.1). It serves both kinds and
  is simpler than the enrolment-scoped read.

#### 2.4 Metrics and streak

What the current read models do with a free session, read from their SQL:

| Object | Effect of a completed free session | Change needed |
|---|---|---|
| `metrics_totals` | Counted: sessions, active seconds, reps, volume and sets are scoped by `user_id` only | None. The contract states that free sessions are included. |
| `metrics_weekly_goal` | Counted: distinct `finished_local_date` of completed sessions | None. A trained day is a trained day. |
| `metrics_program_progress` | Not counted: `completed_days` joins on `enrollment_id` | None. A free session of the same workout does **not** complete a programme day (open question 4). |
| `metrics_current_streak()` | Counted as a trained day, and it satisfies a scheduled day: the break check asks "no completed session on that day", for any session ([20260906090004](../../../backend/supabase/migrations/20260906090004_streak_enrollment_window.sql)) | **A decision is needed**, below. |

The streak problem: the function breaks a run only on a **missed scheduled day of a live enrolment**.
A user who trains only through free workouts has no scheduled day, so their run never breaks.
`streak_days` becomes the count of every day they ever trained, displayed as "days trained in a row".
After one month away it would still show last season's number. T-133 already accepts the milder form
of this for a finished programme: the streak stays at 2 after 10 idle days. The free path makes it the
normal case for the population this RFC exists to serve.

Two choices:

- **M1: no formula change.** Free sessions count as trained days and keep a scheduled day alive. A
  free-only streak never breaks. metrics 1.0.1 documents the population; no test changes.
- **M2 (recommended): a rest allowance outside a programme.** RPT-01 stays as it is inside a live
  enrolment's schedule span: a scheduled miss breaks the run, and a rest day neither counts nor
  breaks. On days **not covered by any live enrolment's span**, three consecutive untrained days break
  the run, so two rest days in a row are allowed.
  - Why two: every one of the six launch programmes has a longest rest gap of exactly 2 days
    (computed from `program-catalog.v1.json` 1.1.0). A free-only user on the same cadence as a
    programme therefore keeps the same streak.
  - What changes: a finished programme followed by three or more idle days now reads 0. At least
    `T-128` (schedule ended 7 days ago) and `T-133`'s first case (10 days ago) move from 2 to 0, and
    so do the matching rows of the metrics contract's example table. FW1 re-derives every streak
    test's expectation instead of assuming the others are unaffected. This is a change of meaning, so
    it falls under metrics' own compatibility rule ("breaking, needs an RFC plus an integration
    session") and is open question 3.
  - The TM-27 grace day stays a separate, still-open decision.

Sketch of M2 inside `metrics_current_streak()`: a day is *covered* when some enrolment of the caller
has `started_on <= d <= least(end_local_date, started_on + last_schedule_offset)`.
`v_gap_break` is the latest day `g < today` such that `g`, `g-1` and `g-2` are all uncovered with no
completed session. The function then uses `v_break := greatest(v_break, v_gap_break)` and leaves
everything else as it is.

#### 2.5 History (UI-13)

- The S18 whole-history read (`workout_sessions` with no `enrollment_id` filter) returns free rows with
  `enrollment_id` and the `program_days` embed both null. Today the client decodes
  `WorkoutSessionSummary.programDayId` as a non-null `String`
  (`frontend/lib/core/models/workout.dart`), so **a single free row would fail the history decode**.
- The read gains a direct `workout_release` embed, title in both locales, through the single foreign
  key `workout_sessions_workout_release_id_fkey`. A free row is labelled with the workout title and a
  "Free workout / تمرين حر" chip instead of a programme name. The calendar already marks days by
  `finished_local_date` (S18), so it needs no change.

### 3. Which workouts are eligible, and how Discover lists them

#### 3.1 Curation is not content

ADR-0003 freezes a published release and its children. A body area, a level and a "listed" flag are
catalog placement, not training content, in the same way ADR-0003 already treats commercial access
("Free/Premium requirements live in separate explicit relations"). Putting them on `workout_releases`
would need `release_number + 1` of every workout. S14-D04 would then force a new release of every
programme that schedules each one, and every enrolled user would be announced "programme updated"
(S15-D02) for no training change. So the listing is a separate table, keyed by the **stable** workout
identity:

```sql
create type public.workout_focus as enum ('full_body', 'upper_body', 'lower_body', 'core', 'conditioning');

create table public.free_workout_listings (
  workout_id uuid primary key references public.workouts (id) on delete restrict,
  focus public.workout_focus not null,
  difficulty public.fitness_level not null,
  sort_order smallint not null check (sort_order >= 1),
  entitlement_id uuid references public.entitlement_definitions (id) on delete restrict, -- null = free
  unlisted_at timestamptz,                                                             -- null = listed
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (focus, difficulty, sort_order)
);
```

- RLS is enabled. Policy `free_workout_listings_select_listed` is `for select to authenticated using
  (unlisted_at is null)`. There is a column-level `grant select` to `authenticated`, nothing to `anon`,
  and no write grant (S04-D03).
- Writes go through `private.import_free_workout_listings(p_manifest, p_payload, p_dry_run)`, using the
  S11-D02 and S14-D02 pattern: `security invoker`, preconditions, a dry run and a
  created/updated/unlisted/skipped report. Its source is a new authoring file,
  `backend/content/free-workouts.v1.json`. `backend/scripts/programs.mjs check` validates it: every
  slug exists, there is no duplicate position, and the entitlement key is known. It renders into
  `backend/supabase/seed/030_free_workout_listings.sql`.
- A listing row is **mutable by the trusted admin**. Re-levelling or unlisting a workout changes no
  history, because every session snapshots its `workout_release_id`. Unlisting sets `unlisted_at`; the
  row is never deleted. That is what makes step 5's offline-replay rule possible.
- A re-released workout stays listed automatically, because the key is the stable identity.
- `focus` is a read enum on the client with an `unknown` member (S12-D02), labelled from ARB, since
  five closed values do not justify a translated reference table.

#### 3.2 The 11 launch workouts

The level rule is the highest `difficulty` among the exercises of the main (non-warm-up, non-cool-down)
blocks, so a level never understates the hardest move in the workout. `focus` is curated from the
workout's stated intent and checked against its exercises' primary muscles. The tier follows
ADR-0009 §3: a workout is free when a free programme (`home-start`, `bodyweight-foundations`) schedules
it, and Premium otherwise.

| Workout (slug) | Focus | Level by rule | Min | Required equipment | Scheduled by | Tier (recommended) |
|---|---|---|---|---|---|---|
| `full-body-a` | full_body | beginner | 17 | none | home-start | free |
| `full-body-b` | full_body | beginner | 16 | none | home-start, bodyweight-foundations | free |
| `lower-body-basics` | lower_body | beginner | 19 | none | bodyweight-foundations, endurance-builder | free |
| `upper-body-bodyweight` | upper_body | intermediate | 15 | none | bodyweight-foundations | free |
| `core-foundations` | core | intermediate | 14 | none | bodyweight-foundations, fat-loss-circuits | free |
| `full-body-circuit` | full_body | intermediate | 18 | none | fat-loss-circuits, dumbbell-strength | Premium |
| `cardio-circuit` | conditioning | intermediate | 21 | none | fat-loss-circuits, endurance-builder, advanced-conditioning | Premium |
| `endurance-intervals` | conditioning | intermediate | 20 | jump_rope | endurance-builder | Premium |
| `dumbbell-lower` | lower_body | intermediate | 22 | dumbbells | dumbbell-strength | Premium |
| `dumbbell-upper` | upper_body | intermediate | 25 | dumbbells | dumbbell-strength, advanced-conditioning | Premium |
| `kettlebell-conditioning` | conditioning | advanced | 23 | kettlebell, jump_rope, pull_up_bar | advanced-conditioning | Premium |

Minutes are `estimated_duration_seconds / 60`, rounded down. Muscles, difficulties and equipment are
read from `exercise-catalog.v1.json` 1.1.0.

What this means:

- All 11 are eligible. Five are free and six Premium.
- The grid is sparse:
  - beginner has only full-body and lower-body;
  - upper body and core start at intermediate;
  - advanced holds one workout.

  The reference's 15 body-area × level cells (abs, chest, arm, leg, shoulder) cannot be filled from 11
  workouts. Five coarse focus values are what the content supports today (open question 7). The enum
  is append-only, so `chest`, `arms` and `shoulders` are added when CONTENT_PLAN_V2 content exists.
- `upper-body-bodyweight` and `core-foundations` sit in a beginner programme but list as intermediate
  because one exercise in each is intermediate. The rule is kept honest; the listing file may override
  a level with a recorded reason.

#### 3.3 Entitlement

- The listing's own `entitlement_id` gates the free path. The workout content does not, and the
  programme requirement does not either. A workout scheduled by a Premium programme would otherwise be
  reachable for free through Discover, which would undo ADR-0009 §3.
- The gate holds no matter when SE1 publishes the gated programme releases.
- `free_access_until` (the D-018 operator switch kept by ADR-0009 §1) opens free workouts exactly as it
  opens programmes.
- The paywall placement rules of ADR-0009 §5 apply unchanged. Rule 1 ("never before the first free
  workout is completed") means a fresh guest must find at least one free workout. The five free rows
  guarantee that.

#### 3.4 Discover (design only)

- **Where:** the Discover tab (اكتشف) gains a "Workouts / التمارين الجاهزة" section above the
  exercise catalog. It holds:
  - focus chips: الجسم كاملاً, الجزء العلوي, الجزء السفلي, الجذع, لياقة وتحمّل;
  - a level selector: all, مبتدئ, متوسط, متقدم.

  The existing body-area shortcut chips (SD3a) keep filtering exercises.
- **Visual reference:** DSC-05 `16:147` for the workout rows. TRN-06 `86:73` is the reference for a
  card that names its equipment. TRN-07/TRN-08 are reserved for collections later. A new UI-contract
  row (proposed UI-18) names these nodes.
- **Card:** the title in the active locale, the duration, the level, "no equipment" or the equipment
  names from the reference table (never a hard-coded label, S12-D08), and a lock chip for Premium.
- **Read:** one PostgREST call, ordered `focus, difficulty, sort_order` (a total order by the unique
  key). It is not paged: there are 11 rows, and the list stays well under one page. "Fits your
  equipment" can be marked from `user_equipment` on the client.
- **States:** loading (skeleton), empty cell ("no workout at this level yet" with the nearest level
  offered), error with retry, offline (the shared state view), success, and entitlement-locked.
- **Tap:** opens the existing preview (UI-10) by release id, then "Start".
- **Home without an enrolment** keeps the suggested-programme card (SF2) and adds a secondary "or try a
  free workout" link.

### 4. Frontend impact on the player (design only)

#### 4.1 Backend boundary (`frontend/lib/core/{backend,mocks,models}`)

- New methods: `startFreeWorkout(...)`, `fetchFreeWorkoutListings()`, and
  `fetchSessionByClientId(clientSessionId)`.
- `MockBackend` reproduces each one, including the step-5 offline-replay rule. Under the S18 rule, its
  results are compared with the real server on the same record.
- `StartWorkoutResult.enrollmentId`/`programDayId` and `WorkoutSessionSummary.programDayId` become
  nullable.
- `CompleteWorkoutResult.enrollment` becomes nullable. Today it is non-null, so `"enrollment": null`
  would fail the decode.

#### 4.2 Stored session document (`domain/local_workout_session.dart`)

- `enrollment_id` and `program_day_id` become nullable. `fromJson` reads them with `as String?`; it
  reads `as String` today.
- `schema_version` is **not** bumped. Every document an existing build wrote carries both keys and still
  parses, so an upgrade never loses a workout in flight. A new document with nulls is never read by an
  older build except after a downgrade, which is unsupported.
- This is an offline-sync shape change, so it is covered by this RFC (AGENTS.md).

#### 4.3 Runtime (`application/active_workout_controller.dart`)

- `startFree(workoutReleaseId, ...)` sits next to the programme start. It builds the plan from the
  release exactly as the programme start does (S13).
- On replay step 1, the controller calls `startFreeWorkout` when the document's enrolment is null.
- `_startedAtOf` and `_convergeWithServer` switch to `fetchSessionByClientId`.
- The S15-D05 "refused for good" list gains `RELEASE_NOT_AVAILABLE` and `ENTITLEMENT_REQUIRED` from the
  free path, with the same localized message and discard.
- `SESSION_ACTIVE_EXISTS` keeps its "end the other workout" action. The conflicting session may now be
  either kind.

#### 4.4 What stays unchanged

The step sequence, timers, the get-ready countdown (SR1), cues and haptics (SF3), +20 s and previous,
pause/resume, the 24-hour close rule (S15-D03) and the sync banners. The player is plan-driven and never
reads the enrolment for these.

#### 4.5 Presentation

- The preview route gains `/workout?release=<workoutReleaseId>`, next to today's `?day=<programDayId>`
  (`app/router/routes.dart`).
- The summary hides SD3b's "Plan progress" card for a free session and offers "More workouts".
- Home's resume card names the workout title instead of a programme day.
- History labels free rows (section 2.5).
- Every new string is in both ARB files and is checked in Arabic RTL and English LTR.

## Data, contracts and compatibility

### 5.1 Contract bumps

| Contract | Version | Change |
|---|---|---|
| `data-access.v1.md` | 1.1.0 | New readable resource `free_workout_listings`, with an example query to be **executed** before acceptance (the S12-D01 lesson). The whole-history read gains the `workout_release` embed. New read by `client_session_id`. **`workout_sessions.enrollment_id`/`program_day_id` become nullable in every read.** For a 1.0.x reader of the resume and whole-history reads this changes semantics, which the contract's own rule calls breaking (open question 6). |
| `rpc-workout-runtime.v1.md` | 1.1.0 | New `start_free_workout` section. `start_workout` step 2 now refuses a free session's id. `complete_workout` answers `"enrollment": null` for a free session. The client recovery notes gain the read by client id. |
| `error-codes.v1.md` | 1.2.0 | No new code. `start_free_workout` is added as a raiser of `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`), `RELEASE_NOT_AVAILABLE` (details `workout_release_id`, `reason`), `ENTITLEMENT_REQUIRED` (details `workout_id`, `entitlement_key`), `SESSION_ACTIVE_EXISTS`, `TIMESTAMP_OUT_OF_RANGE`, `PAYLOAD_TOO_LARGE` and `SUBSTITUTION_INVALID`. |
| `metrics.v1.md` | 1.0.1 under M1; 1.1.0 under M2 | Both: free sessions are included in totals and the weekly goal and excluded from programme progress. M2 also changes the streak's break rule, which is breaking by the contract's own rule (open questions 3 and 6). |

`contracts/README.md` gains one change-log row per bump. `DATA_MODEL.md` changes:

- S04-D11 is superseded;
- P-005's count becomes seven;
- the inventory gains `free_workout_listings`, `workout_focus` and `start_free_workout`.

`ACCESS_MATRIX.md` gains the rows and the `T-160`..`T-171` cases.

### 5.2 Compatibility

- The schema change is a loosening: `drop not null` plus a check that every existing row satisfies. No
  applied migration is edited.
- Old clients never call the new RPC. The breaking surface is reads only:
  - a 1.0.x client sees a null `program_day_id` in the resume read (`status=eq.active`) and in the
    whole-history read;
  - this happens only for a user who started a free workout with a newer build, for example on a second
    device.
- No client is released yet (S21 has not run), so no deployed consumer exists to protect. That is the
  basis for open question 6.

## Security, privacy and abuse

- **Access boundary (ADR-0002).** Writes stay RPC-only. `start_free_workout` resolves `auth.uid()`
  first and scopes every read and write to it. The new table is select-only with RLS. No `service_role`
  path and no Edge Function is added.
- **P-005** is raised to seven by name. The test lists the seven functions explicitly and still asserts
  a pinned `search_path`, no `PUBLIC`/`anon` execute, and that no other `public` function is
  `security definer`.
- **Privilege leaks checked:**
  - A user cannot start another user's session: the key includes `user_id`.
  - A user cannot reach a draft release: step 5 refuses it.
  - A user cannot reach an unlisted workout after it was unlisted: the step-5 instant rule.
  - A user cannot reach a Premium workout without a grant: step 6.
  - A user cannot pass a client-supplied requirement: the requirement is read server-side from the
    listing.
- **Abuse.** A script can loop start and abandon to create many session rows. That is already true of
  programme sessions today, and one active session at a time bounds it. Rate limiting stays an S19
  audit item, not a new risk.
- **Privacy.** No new personal-data category. A chosen workout reveals a body-focus interest, the same
  class of data as the existing session history, under the same RLS and the same deletion cascade. The
  Data Safety answers are unchanged. No analytics event is added (D-009).

## Alternatives

Beyond options (b) and (c) in section 1:

- **A client-only free mode that never syncs.** Rejected. It would lose the session on reinstall and
  diverge from the server's totals (the S16 class of defect). It would also need a second history
  store, which ADR-0004 rules out.
- **Credit a free session to a programme day of the same workout.** Rejected for the first slice.
  Which day would be credited is ambiguous: the same workout appears on several days and in several
  programmes. It would also let a premium-programme day be completed through a free path (open
  question 4).
- **Level and focus columns on `workout_releases`.** Rejected (section 3.1). They would force
  `release_number + 1` for every workout and every programme that schedules it.
- **A translated `workout_focus` reference table** (the S04-D18 pattern). Workable. It was deferred
  because five closed values do not need it; the enum can move to a table when the focus list becomes
  editorial.

## Rollout, migration and rollback/forward fix

### 6.1 Migration outline

The migration is forward-only, one file, created with `supabase migration new free_workouts`. No
applied migration is edited.

1. `create type public.workout_focus`.
2. `create table public.free_workout_listings`, with:
   - indexes `(entitlement_id)` and the unique key;
   - the `set_updated_at` trigger;
   - RLS, the select policy, the column-level `grant select` to `authenticated`, and an explicit
     revoke from `anon`.
3. On `workout_sessions`: `drop not null` on `enrollment_id` and `program_day_id`; add
   `workout_sessions_plan_ck` `not valid`, then `validate constraint`.
4. `private.snapshot_session_exercises(...)`, the shared snapshot helper.
5. `create or replace public.start_workout`, built from the body that is **current on `main` at the
   time**, not from this document. It changes step 2 to `is distinct from` and makes step 9 call the
   helper; nothing else. Coordinate with any SE1 redefinition.
6. `create or replace private.completion_json`, so that a free session answers `"enrollment": null`.
7. `create function public.start_free_workout`, with its revoke and grant.
8. `create function private.import_free_workout_listings`.
9. Under M2 only: `create or replace public.metrics_current_streak()`, built from the
   `20260906090004` body.
10. The `private` revoke sweep (S06-D06).

Seed and content:

- `backend/content/free-workouts.v1.json`, content 1.0.0 with the 11 rows of section 3.2;
- the generated `seed/030_free_workout_listings.sql`;
- one entry in `config.toml` `[db.seed] sql_paths`.

### 6.2 Rollback and forward fix

- **Turning the feature off** needs no schema change: set `unlisted_at` on every listing. New starts
  are refused; sessions already recorded stay in history.
- **A broken RPC** gets a corrective migration that revokes `execute` or redefines it.
- **The nullability is not reverted** once a free row exists. Re-adding `not null` would require
  deleting user history.
- **A broken client** is fixed by not calling the new RPC. Old documents and old reads stay valid.

### 6.3 Implementation sessions that follow acceptance

The coordinator names the rows; the names below are proposals. Each session is near 10-15 touched
files.

**FW1 (backend).** Recommended model: Claude Opus / high. Runs on the owner's machine (database-bound).

- **Depends on:** this RFC `Accepted` with answers to open questions 3, 5 and 6; INF0 (a reachable
  development project at baseline).
- **Ordering:** not concurrent with SE1, because both write `ACCESS_MATRIX.md`, `DATA_MODEL.md` and the
  contracts. Either order works; after SE1 is recommended, so step 5 starts from SE1's `main`.
- **Allowed paths:**
  - `backend/supabase/migrations/<new>`;
  - `backend/supabase/tests/**`;
  - `backend/supabase/seed/030_free_workout_listings.sql` (generated);
  - `backend/supabase/config.toml` (`[db.seed] sql_paths` only);
  - `backend/content/free-workouts.v1.json` (new);
  - `backend/scripts/programs.mjs` (listing validation and render);
  - `contracts/backend/{data-access,rpc-workout-runtime,error-codes,metrics}.v1.md`;
  - `contracts/README.md`;
  - `docs/architecture/{DATA_MODEL,ACCESS_MATRIX}.md`;
  - `docs/handoffs/**`;
  - `docs/STATUS.md`.
- **Acceptance criteria:**
  - Every `T-160`..`T-171` case passes.
  - `P-005` passes at seven.
  - `T-100`..`T-138` pass. Under M2 only, the streak expectations that the new break rule moves
    (`T-128`, `T-133` and any other the session re-derives) are updated, each with the reason.
  - Two `db reset --linked --yes` replays produce an identical snapshot digest.
  - `db lint --linked` is clean.
  - Advisors show no new finding other than one more `0029` WARN for the new RPC.
  - The listing query, the history embed and the read by client id are each executed over PostgREST
    under a synthetic user's JWT, and the synthetic user is deleted afterwards.
  - The project is left clean.
- **Verification:**
  - `node scripts/programs.mjs check`;
  - `supabase db push --dry-run`;
  - `supabase db reset --linked --yes` twice, with the snapshot digest;
  - `supabase db lint --linked`;
  - the pgTAP runner;
  - `pwsh docs/delivery/verify-governance.ps1`;
  - `git diff --check`.

**FW2 (frontend, on mocks).** Recommended model: Claude Opus / high.

- **Split:** into FW2a (runtime) and FW2b (Discover and history) if it passes about 15 hand-written
  files.
- **Depends on:** FW1's contract bumps reviewed. Per AGENTS.md, the frontend may then run in parallel
  with FW1's tail. It also follows SR4/SR2b/SR3, which own `features/workout` in W14c: one writer at a
  time.
- **Allowed paths:**
  - `frontend/lib/features/workout/**`;
  - `frontend/lib/features/{catalog,home,progress}/presentation/**`;
  - `frontend/lib/core/{backend,mocks,models}/**`;
  - `frontend/lib/app/router/**`;
  - `frontend/lib/app/l10n/**`;
  - `frontend/test/**`;
  - `frontend/integration_test/**`;
  - `docs/design/UI_CONTRACT.md` (the UI-18 row);
  - `docs/handoffs/**`;
  - `docs/STATUS.md`.
- **Acceptance criteria:**
  - A free workout starts from Discover and from the preview with no enrolment, in both locales.
  - It survives `am force-stop` and an offline start with replay.
  - A free row and a programme row both decode in history.
  - A pre-RFC stored document still restores.
  - `SESSION_ACTIVE_EXISTS` across kinds offers the existing resolution.
  - A Premium row shows the lock.
  - Every list state (loading, empty cell, error, offline, success) has a widget test.
  - Goldens are inspected in AR/EN at 100% and 200%.
  - The S20 accessibility guidelines pass.
- **Verification:**
  - `dart format --set-exit-if-changed lib test integration_test`;
  - `flutter analyze`;
  - `flutter test`;
  - `flutter build apk --debug`;
  - `flutter build apk --release --split-per-abi`;
  - `pwsh docs/delivery/verify-governance.ps1`;
  - `git diff --check`;
  - a device pass on `azm_api35` against mocks.

**FW3 (integration).** Recommended model: Claude Opus / high.

- **Why it exists:** the contracts' own rule requires an integration session for the read-semantics
  change, and the S18 rule requires a mock-versus-server comparison.
- **Depends on:** FW1 and FW2 both `READY_FOR_NEXT`.
- **Allowed paths:**
  - `frontend/lib/core/{backend,mocks}/**`;
  - `frontend/integration_test/**`;
  - `frontend/test/**`;
  - the contracts above (corrections only);
  - `docs/handoffs/**`;
  - `docs/STATUS.md`.
- **Acceptance criteria:**
  - On `azm_api35` against the development project with one synthetic user, deleted afterwards:
    - a free workout starts, has two sets logged in airplane mode, is replayed, and completes;
    - the server's totals equal the device's;
    - the streak and the weekly goal agree across SQL, the read models and the app;
    - a release retired during the offline window still lands (step 5);
    - a free session and a programme session conflict and are resolved;
    - the history shows both kinds.

## Test and observability plan

### 7.1 pgTAP, ids `T-160`..`T-171`

Each test has positive and negative cases. `A` and `B` are users, `ANON` is anonymous and `PG` is the
trusted admin.

| Id | Actor | Case | Expected |
|---|---|---|---|
| `T-160` | `A`, `ANON` | Read `free_workout_listings`; write it; read an unlisted row | `A` reads listed rows only; `A`'s insert/update/delete is `42501`; `ANON` is denied |
| `T-161` | `A` | `start_free_workout` and `start_workout` (on a day scheduling the same release) in two transactions | Identical `session_exercises` order, release ids and `prescription` snapshots; free row has null enrolment and day |
| `T-162` | `A` | Replay the same free id; same id with another release; a programme id through `start_free_workout`; a free id through `start_workout` | `created = false`; `IDEMPOTENCY_PAYLOAD_MISMATCH` three times. The last case **fails on today's `start_workout`** (returns `created = false`), so it is the regression for the `<>` NULL defect |
| `T-163` | `A`, `PG` | Unknown id; a draft release; a workout with no listing; retire or unlist after `p_started_at`; retire or unlist before it | `RELEASE_NOT_AVAILABLE` with `not_found`/`not_published`/`not_listed`; the "after" cases start; the "before" cases are refused |
| `T-164` | `A`, `PG` | A Premium listing with no grant; with a grant; with the grant expired; with `free_access_until` in the future | `ENTITLEMENT_REQUIRED` (`workout_id`, `entitlement_key`); ok; refused; ok |
| `T-165` | `A` | A free session active, then a programme start; the reverse; `leave_program` while a free session is active | `SESSION_ACTIVE_EXISTS` both ways; leave succeeds |
| `T-166` | `A` | `p_started_at` 15 days ago or 10 minutes ahead; 51 substitutions; a substitution not in the item's alternatives | `TIMESTAMP_OUT_OF_RANGE`; `PAYLOAD_TOO_LARGE`; `SUBSTITUTION_INVALID` with `index` |
| `T-167` | `A` | Log sets, complete, replay the completion; abandon another free session after 26 h | Totals by the shared formula; `"enrollment": null`; `finished_local_date` stamped; no enrolment row touched; `already_completed = true`; `SESSION_DURATION_INVALID` |
| `T-168` | new user; guest | No consents; a guest (`is_anonymous`) with the four consents | `ONBOARDING_INCOMPLETE` `missing = ["consents"]`; the guest starts. The guest half is `NOT_RUN` until SA1 lands |
| `T-169` | `A` | A completed free session, for each metric | Included in `metrics_totals` and `metrics_weekly_goal`; absent from `metrics_program_progress`; counted as a trained day by the streak; keeps a scheduled day alive. Under M2 also: free-only training with a 2-day gap continues, a 3-day gap reads 0; `T-128` and `T-133` case 1 move to 0 |
| `T-170` | `PG` | Insert a session with exactly one of enrolment or day null; inspect `pg_proc` | `23514` from `workout_sessions_plan_ck`; `P-005` lists exactly seven `security definer` functions in `public`, each with a pinned `search_path` and no `PUBLIC`/`anon` execute |
| `T-171` | `A`, `B` | `B` reads `A`'s free sessions; `B` starts with `A`'s `client_session_id` | Zero rows; `B` gets its own new session (the key is per user) |

### 7.2 Client tests

- Unit tests for the controller's two start paths and both replay paths.
- A decoder test for every nullable field, including a stored document written before this RFC.
- Widget tests for each Discover state and the lock chip.
- RTL/LTR goldens.
- One integration test across `am force-stop`.

### 7.3 Observability

There is no analytics (D-009). The coordinator measures adoption with SQL on the development or staging
project, for example `count(*) where enrollment_id is null` grouped by status. Advisors after FW1 should
show only the one expected `0029` row for the new RPC.

## Open questions and decision

Each question has a recommended answer. The owner may accept the recommendations as a set.

1. **Which option?** Recommended: **(a)**, a nullable enrolment and day plus `start_free_workout`
   (section 1).
2. **Are free workouts free or Premium?** Recommended: mirror ADR-0009 §3. The five workouts scheduled
   by a free programme are free; the six reachable only through Premium programmes are Premium. The
   owner can move any row by editing the listing, with no content release.
3. **What does a free session do to the streak?** Recommended: **M2**. Free sessions count as trained
   days. Outside a live enrolment's span, three consecutive untrained days break the run; inside it,
   RPT-01 is unchanged. Without M2, the population this feature is for reads a lifetime count labelled
   "in a row". If declined, ship M1 and say so in the streak copy.
4. **Does a free session of the same workout complete a programme day?** Recommended: **no**.
   Programme progress stays explicit. The streak already treats the day as trained, and the schedule
   offers the day as a catch-up.
5. **What must a user have done before a free workout?** Recommended: the four required consents only
   (the health notice above all), not the full onboarding. A guest who has passed ADR-0008's consent
   screen can train at once. The "≤ 8 taps to the first set" goal favours this path.
6. **How are the breaking read change (data-access) and the M2 meaning change (metrics) versioned?**
   Recommended: bump in place (data-access 1.1.0, metrics 1.1.0) under a recorded **pre-launch
   exception**. No released client exists before S21, and FW3 is the integration session the rule
   requires. The alternative is new files, `data-access.v2.md` and `metrics.v2.md`, kept alongside
   v1 until the single consumer migrates. That is correct but costs two large documents for no
   deployed reader.
7. **Is the level rule and five coarse focus values right for launch?** Recommended: yes. Level is the
   highest main-block exercise difficulty, overridable in the listing with a recorded reason. Focus is
   `full_body`, `upper_body`, `lower_body`, `core` or `conditioning`. Finer codes (chest, arms,
   shoulders) are appended when CONTENT_PLAN_V2 provides workouts to fill them.
8. **Curated collections (TRN-07 "fat burn", TRN-08 "warm-up and stretch")?** Recommended: defer to
   an additive `free_workout_collections` table after FW3. The first slice lists by focus and level
   only.
9. **Entitlement at offline replay: `now()` or `p_started_at`?** Recommended: keep `now()`, as
   `start_workout` does (`T-110`, `T-121`). A grant that expires inside the 14-day offline window
   refuses the replay with the existing localized discard. Judging the grant at a client-supplied
   instant would let a client backdate into a past grant.

**Decision (2026-10-20): Accepted** by the coordinator under the owner's delegation, with the **recommended answer to every question 1–9**: (1) option (a), a nullable enrolment/day plus `start_free_workout`; (2) the five workouts scheduled by a free programme are free, the six Premium-only ones Premium; (3) streak meaning **M2**; (4) a free session does not complete a programme day; (5) the four required consents only, no full onboarding; (6) in-place bumps data-access 1.1.0 and metrics 1.1.0 under a recorded pre-launch exception; (7) the level rule and five coarse focus values; (8) curated collections deferred; (9) entitlement judged at `now()` on replay. Recorded as D-036. Backend and frontend reviews happen at FW1/FW2's merge gates. Original gating text:

**Clarification of answer 9 (coordinator, 2026-10-22, from FW3's server evidence; FW2a-D02).** Entitlement is judged at `now()` for every start the server has not yet recorded, including an offline start that reaches it late. A start the server already accepted is replayed by step 3 before the check, so a grant that lapses afterwards does not strand the session or refuse its sets and completion; this matches `start_workout` and the idempotency rule. No backend change; rpc-workout-runtime 1.2.1 says the same.
No implementation may start until this RFC is `Accepted` by the owner and reviewed by
the backend and frontend owners. AGENTS.md requires an accepted RFC for schema, RLS and offline-sync
changes, and this RFC touches all three.
