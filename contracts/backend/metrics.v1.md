# Progress metrics contract v1

Status: Accepted by S17; corrected before merge by the S17 review pass (migration `20260906090003`; the streak formula, `as_of_date` nullability, and the free-access mirror's integrity rules). Backend-owned.
Version: `1.3.0` (BEP2, RFC-0010 §C.6, §D, §H / D-055, D-057: **rule M3** replaces M2 in both streak functions — a counted day is a local date holding a `completed` **or `partial`** session of any origin, the current run is the consecutive counted days ending at the latest counted day on or before today and reads 0 when that day is before yesterday, with no schedule and no grace (programme rest days break it, Q-3/Q-4); `completed_today` keeps its name and now means "today is a counted day". `metrics_weekly_goal` counts partial days and `weekly_goal_target` falls back to **4** while the profile has no answer; `metrics_totals` appends `sessions_partial` and its `active_duration_seconds` includes partial sessions. A change of meaning bumped under the recorded **pre-launch exception** (RFC-0003 Q-6), as 1.1.0 did for M2; names, signatures, columns and empty cases are unchanged. pgTAP `T-305`..`T-314`; the M2 vectors of `T-128`..`T-137`, `T-170`, `T-230`, `T-231` and `T-250` were rewritten for M3 with their reasons. 1.2.1 (CW1a, RFC-0008 §B.3 / D-052, wording only: a completed **custom** session (`start_custom_workout`, a session with `workout_release_id`, `enrollment_id` and `program_day_id` null and a `custom_title`) is counted exactly like a free session — in `metrics_totals`, `metrics_weekly_goal`, `metrics_current_streak()` and `metrics_best_streak()` (rule M2 outside an enrolment span; inside a span it satisfies a scheduled day) — and never in `metrics_program_progress`; an abandoned one counts nowhere but `sessions_abandoned`. No SQL change: every object already scopes by `user_id` and status, not by release (pgTAP `T-250`). 1.2.0 (BEP1, RFC-0007 / D-049, Q-3, Q-8, Q-9: new `public.metrics_best_streak()` — the longest run under the current streak's rule M2, its last day, the current run and `as_of_date` — and `metrics_weekly_goal.week_start` follows `profiles.week_starts_on` (same columns; the default 1 keeps the 1.1.0 numbers). Additive. 1.1.0 (FW1, RFC-0003 / D-036): free sessions (no enrollment) are included in `metrics_totals`, `metrics_weekly_goal` and the streak and excluded from `metrics_program_progress`; the streak gains rule **M2**, a change of meaning bumped in place under the recorded **pre-launch exception** (RFC-0003 answer 6: no client is released before S21, and FW3 is the integration session the compatibility rule requires). 1.0.0 — the corrections are folded into 1.0.0 rather than bumped, because 1.0.0 was never merged to `main` or consumed by a client. Every version published from here on follows the compatibility rule below.
Owner: data/backend owner.
Schema authority: [Data model](../../docs/architecture/DATA_MODEL.md) (S17 implementation notes), [Access matrix](../../docs/architecture/ACCESS_MATRIX.md) (`T-120` to `T-132`). Errors follow [Error codes v1](error-codes.v1.md); every object here is additive to [Data access v1](data-access.v1.md), which stays the authority for `body_measurements` and the execution tables these metrics read.

Compatibility: adding a nullable column to a view, or a new metrics object, is a minor bump. Changing a formula's meaning, renaming a column, or tightening a client-visible type is breaking and needs an RFC plus an integration session (S18).

## Conventions

- Every object is read-only, `security invoker`, and scoped to the caller (`auth.uid()`); none is a `SECURITY DEFINER` function (P-005 lists exactly seven since FW1: `enroll_in_program`, `leave_program`, `start_workout`, `start_free_workout`, `record_set_logs`, `complete_workout`, `abandon_workout`).
- Every read is one PostgREST call — `GET` for the four views/table, `POST /rest/v1/rpc/metrics_current_streak` for the streak function — no pagination parameters, since each answers with at most one row (or, for `metrics_program_progress`, at most one row per enrollment the caller has ever had).
- Units are canonical: seconds, kilograms, reps as integers. The client converts for display exactly as it already does for `profiles.unit_system` and workout summaries.
- A signed-out call fails with `401`/`403` exactly like every other object (D-015); an anonymous caller cannot reach any object below (`T-132`).

## G-07: the free-access read path

`docs/handoffs/SD1-design-reconciliation.md` gap G-07 and `docs/product/OPEN_DECISIONS.md` D-018: all content is free until `free_access_until` (owner-set at launch, 12 months out per D-018). The value is managed as a `private.runtime_config` row (`key = 'free_access_until'`, Studio-edited, exactly like the existing `environment` row) and cannot be read directly by any Data API role — `private` has no `USAGE` grant for `anon`/`authenticated` (S04-D01), and exposing it directly would need either a new `SECURITY DEFINER` function (P-005 forbids one beyond the six RPCs) or a plain view over a private table (Security Advisor lint `0010`, "security definer view", since a view without `security_invoker = true` runs with its owner's privileges). Neither is acceptable, so `public.free_access_state` is a **read-only mirror table**, kept in sync by a trigger on `private.runtime_config` (S17-D01):

| Resource | Shape | Notes |
|---|---|---|
| `public.free_access_state` | `{"id": true, "free_access_until": "2027-09-06T00:00:00+00:00" \| null, "updated_at": "..."}` | Singleton row (`id boolean primary key default true`, `check (id)`). `free_access_until` is `null` until the owner sets it (no MVP launch program carries an entitlement requirement today, `T-070`, so nothing is gated regardless). |

```text
GET /rest/v1/free_access_state
```

Answers `200` with exactly one row for any authenticated caller (`T-122`); `anon` gets `401`/`42501` (`T-132`). The client derives `is_free_access_active = free_access_until != null && now < free_access_until`; the server does the equivalent comparison itself when deciding access (below), so a client-side clock skew only affects the client's own banner text, never the actual grant.

**Mirror integrity (corrected in the S17 review pass, migration `20260906090003`).** Because the readable value and the authoritative value live in two places, every way the source can lose its window now clears the mirror as well: setting the key, updating it, deleting it, **renaming it away**, and **truncating `private.runtime_config`** (`T-135`). Without the last two the mirror could keep serving a window the server no longer honoured, so the app would show "everything is free" while `enroll_in_program` answered `ENTITLEMENT_REQUIRED`. Separately, a stored value that cannot be parsed as a `timestamptz` now reads as "no window" instead of raising: `private.free_access_until()` is on `enroll_in_program`'s and `start_workout`'s critical path, so raising there would have failed every enrolment and every workout start for every caller, including those holding a real entitlement. The trigger still refuses to *store* a malformed value at the source (`T-135`), so this is defence in depth.

**Access-helper change.** `private.can_access_program_release()` (called by `enroll_in_program`) and `start_workout`'s own inline entitlement check (a separate code path since S14-D06, because its release may be `retired`) both now treat a release as accessible when `now() < free_access_until`, exactly as if the caller held an effective entitlement grant — with no client-visible signature or error-shape change. `ENTITLEMENT_REQUIRED` is unreachable while the free period is active; once it lapses, the existing entitlement rules (`error-codes.v1.md`) resume unchanged. Proven by `T-120` (`enroll_in_program`) and `T-121` (`start_workout`'s own check, exercised independently of enroll's).

## Metric definitions

Since 1.2.1 every "free session" rule below also covers a **custom** session (CW1a, RFC-0008): no enrolment, no release, counted by its `finished_local_date` like any completed session.

Every metric below is computed over the tables in [Data model](../../docs/architecture/DATA_MODEL.md) (Execution and progress); none introduces a new writable column or a denormalized total. `body_measurements` and BMI need no new object (see the end of this section).

### `public.metrics_totals` — lifetime totals

```text
GET /rest/v1/metrics_totals
```

Always answers exactly one row (independent scalar subqueries, not a `group by`), so a brand-new user reads zeros instead of `[]` (`T-123`).

| Column | Formula | Notes |
|---|---|---|
| `sessions_completed` | `count(workout_sessions where status = 'completed')` | |
| `sessions_abandoned` | `count(workout_sessions where status = 'abandoned')` | |
| `active_duration_seconds` | `sum(active_duration_seconds) where status in ('completed', 'partial')` (1.3.0) | `abandon_workout` never sets `active_duration_seconds` — the schema's own status check requires it null for `abandoned` (and for `active`) — so an abandoned session has no reported active time to add (S17-D01). |
| `total_reps` | `sum(reps) filter (where completion_state = 'completed')` over every `set_logs` row of every session the caller has ever had, **any session status** | Mirrors `private.session_totals()` (the same formula `complete_workout`'s response uses for one session), aggregated lifetime. A set already logged is real work regardless of whether its session later completed or was abandoned; a set on a still-`active` session counts too. |
| `total_volume_kg` | `sum(load_kg * reps) filter (where completion_state = 'completed')`, same scope as `total_reps` | A set missing `load_kg` or `reps` contributes nothing — a bodyweight set with no recorded load has zero recorded volume, not an unknown one. |
| `sets_completed` / `sets_skipped` | `count(*) filter (where completion_state = 'completed' \| 'skipped')`, same scope | |
| `sessions_partial` | `count(workout_sessions where status = 'partial')` | 1.3.0, appended last (`create or replace view` keeps the eight earlier columns in order, `T-314`). A partial session (RFC-0010 §C) is counted here, not in `sessions_completed` or `sessions_abandoned`. |

**The row mixes terminal and in-flight sessions on purpose, and S16 must not present it as one block.** `sessions_completed`/`sessions_abandoned`/`active_duration_seconds` count only *terminal* sessions, while `total_reps`/`total_volume_kg`/`sets_completed`/`sets_skipped` include sets already logged on a session that is still `active`. A caller partway through their very first workout therefore reads `sessions_completed = 0` alongside a non-zero `total_volume_kg`. That is intended — a logged set is real work — but a UI that renders the seven numbers as a single "lifetime" panel will look self-contradictory mid-workout. Render the set-level totals and the session-level counters as distinct groups, or exclude the active session client-side when a workout is in progress.

RLS: scoped by the view's own `auth.uid()` filter and by the underlying `workout_sessions`/`set_logs` policies (`security_invoker = true` applies both); `T-124` proves a second user reads their own (empty) row, never the first user's.

Free sessions (1.1.0): scoped by `user_id` only, so a free session's counts, time and sets are included with no SQL change (`T-170`).

### `public.metrics_weekly_goal` — this week's progress toward the profile's goal

```text
GET /rest/v1/metrics_weekly_goal
```

| Column | Formula | Notes |
|---|---|---|
| `weekly_goal_target` | `coalesce(profiles.training_days_per_week, 4)` (1.3.0) | Reads **4** while the profile has no answer (RFC-0010 §H, D-055 C19); the column itself keeps no default and stays required for onboarding completion, and stored values are never rewritten (`T-314`). Before 1.3.0 it was null until onboarding set it. |
| `week_start` / `week_end` | `local_today - ((isodow(local_today) - week_starts_on + 7) % 7)` .. `+ 6` | Since 1.2.0 the latest day on or before today whose ISO weekday is `profiles.week_starts_on` (1 = Monday … 7 = Sunday; default 1, which equals 1.1.0's `date_trunc('week', local_today)`), in the caller's own `profiles.timezone`. With `6` the week is Saturday..Friday. Columns and order unchanged (`T-233`). |
| `completed_days_this_week` | `count(distinct finished_local_date)` of `workout_sessions where status in ('completed', 'partial')` inside `[week_start, week_end]` | **Distinct counted days, not sessions** — two workouts on the same local day count once (`T-125`). A completed free session counts like any other (1.1.0, `T-170`); a partial session counts too (1.3.0, RFC-0010 §D.2, `T-314`). The column name is kept. |

No row at all when the caller has no `profiles` row yet (`T-126`); the client treats an empty result the same way it already treats a missing profile elsewhere in the app.

### `public.metrics_program_progress` — per-enrollment progress

```text
GET /rest/v1/metrics_program_progress
```

One row per enrollment the caller has **ever** had, any status (active, completed, abandoned) — a left program still shows how far it got.

| Column | Formula | Notes |
|---|---|---|
| `program_total_days` | `count(program_days where program_release_id = <the enrollment's pinned release>)` | The pinned release's total day count, including a retired one (retired releases stay readable, `data-access.v1.md`). |
| `completed_days` | `count(distinct program_day_id)` of `workout_sessions where enrollment_id = <this enrollment> and status = 'completed'` | **Distinct program days, not sessions** — repeating or replaying a day does not inflate progress past 100% (`T-127`). A free session never counts, even of the same workout on the same day: it has no enrollment (1.1.0, RFC-0003 answer 4, `T-170`). |

RLS: `program_enrollments_select_own` already scopes the base rows; a second user reads zero rows for another user's enrollment (`T-127`).

### `public.metrics_current_streak()` — current daily streak

```text
POST /rest/v1/rpc/metrics_current_streak
{}
```

Returns exactly one row: `{"streak_days": integer, "as_of_date": "date", "completed_today": boolean}`. All three are always present and non-null, including for a caller who has no `profiles` row yet — `as_of_date` then falls back to the `profiles.timezone` column default (`Asia/Riyadh`) rather than returning null (`T-136`).

**Formula, rule M3 (1.3.0, BEP2, RFC-0010 §D.1).** A **counted day** is a local date that holds the
`finished_local_date` of at least one `completed` or `partial` session of the caller, of any origin (programme, free,
custom), stamped in the caller's `profiles.timezone` at the end of the session. Let `last` be the latest counted day on
or before today: when there is none, or `last` is before yesterday, `streak_days = 0`; otherwise `streak_days` is the
length of the run of consecutive counted days ending at `last`. Today not yet trained never breaks the run through
yesterday. Several sessions on one day count once. Programme schedules, rest days and the M2 three-day allowance no
longer enter the rule: **one missed day breaks the run**, a programme's rest day included (RFC-0010 Q-3, Q-4; D-055).
`completed_today` keeps its name and means "today is a counted day" (a partial session today sets it). The body is one
gaps-and-islands pass over the distinct counted days (`security invoker`, no `private.*` reference, no calendar series),
so RFC-0007 Q-3's cost concern is gone.

Examples (`T-305`..`T-313`; the older vectors rewritten for M3):

| Scenario | Result |
|---|---|
| No counted day | `streak_days = 0`, `completed_today = false` (`T-305`, `T-130`) |
| Only today | `1`, `completed_today = true` (`T-306`, `T-136`) |
| Yesterday and the day before, today untrained | `2` — today pending does not break it (`T-307`) |
| Trained 4, 3, 1 and 0 days ago | `2` — the missed day 2 splits the runs (`T-308`) |
| The last counted day two or more days ago | `0` — no grace (`T-308`, `T-128`, `T-133`, `T-170`) |
| A programme's rest days between two trained programme days | the rest days break the run (`T-309`, `T-230`, `T-170`) |
| Two sessions on one day | one counted day (`T-310`) |
| A partial session | counts like a completed one (`T-311`) |
| An abandoned session | counts nowhere (`T-312`) |

> **History.** S17 (`20260906090002`..`090004`) counted completed sessions against programme schedules (RPT-01) with
> the S17-D06 and S17-D09 corrections; FW1 (1.1.0) added rule M2 (three untrained days outside a programme span break
> the run). Both are superseded by M3 at 1.3.0; their regression tests `T-128`..`T-137` now assert M3's answers, with
> the reason recorded at each assertion.

**TM-27 ("streak/day metrics drift when a user changes timezone") — what is and is not mitigated.** The days already
*earned* cannot drift: `finished_local_date` is stamped once (S04-D16) and never recomputed. `T-131` proves the stamping
boundary (a session finished at 23:30 UTC stamps the next day in `Asia/Riyadh`, and a run of two consecutive Riyadh days
reads 2), and `T-134` proves that moving the profile 11 hours east and 25 hours west leaves the stored dates and the
best run unchanged. What is **not** mitigated: `as_of_date` — the caller's "today" — follows the *current*
`profiles.timezone` on every call, as does `metrics_weekly_goal`'s `week_start`; under M3 a timezone change that advances
the local date can turn "yesterday" into "two days ago" and end the current run. S16 should not present the streak as
unbreakable across a timezone change.

### `public.metrics_best_streak()` — longest run and current run (1.2.0)

```text
POST /rest/v1/rpc/metrics_best_streak   {}
-> 200 [{"best_streak_days": 1, "best_ended_on": "2026-10-24", "current_streak_days": 1, "as_of_date": "2026-10-24"}]
```

| Column | Meaning |
|---|---|
| `best_streak_days` | the longest run of consecutive counted days (rule M3, 1.3.0) in the caller's whole history up to today |
| `best_ended_on` | the last counted day of that run (the latest run on a tie, RFC-0007 §C.3); `null` when there is none |
| `current_streak_days` | always equal to `metrics_current_streak().streak_days` (`T-230`, `T-231`, `T-313`), so `best_streak_days >= current_streak_days` |
| `as_of_date` | today in the caller's `profiles.timezone` (`Asia/Riyadh` when there is no profile) |

No history: `[{0, null, 0, today}]`. Without a subject `AUTH_REQUIRED` (`PT401`); `anon` `401 42501`. Guests may
call it. Computed on read, never stored (Q-3): a synthetic 1 100-day history read in 7.7–11.9 ms inside the
database (`docs/handoffs/evidence/bep1/best-streak-cost.txt`). Replaces the client's RP4-D03 "consecutive calendar
days" figure for signed-in users at BEP1c (Q-8).

### Body measurements and BMI

No new read model. `body_measurements` is already a direct, owner-scoped read (`data-access.v1.md`, S04-D07); since data-access 1.5.0 it holds one row per local day and the series is read by `local_date`. BMI is `weight_kg / height_m^2`, computed client-side from that series exactly as `docs/architecture/DATA_MODEL.md` has said since S04 ("derivable from the client... no backend change", D-011-conditional). Adding a server-computed BMI column would duplicate a one-line client formula for no RLS or correctness benefit.

## RLS and privilege summary

| Object | Kind | `authenticated` grant | RLS / scoping |
|---|---|---|---|
| `public.free_access_state` | table | `SELECT` | RLS enabled, `using (true)` — the value is global, not per-user; no write grant for any Data API role |
| `public.metrics_totals` | view (`security_invoker`) | `SELECT` | filters `user_id = (select auth.uid())`; underlying `workout_sessions`/`set_logs` RLS applies too |
| `public.metrics_weekly_goal` | view (`security_invoker`) | `SELECT` | filters via `profiles` on `auth.uid()` |
| `public.metrics_program_progress` | view (`security_invoker`) | `SELECT` | filters via `program_enrollments` on `auth.uid()` |
| `public.metrics_current_streak` | function (`security invoker`, not `security definer`) | `EXECUTE` | reads `auth.uid()` internally; raises `AUTH_REQUIRED` (`PT401`) if null, matching the six RPCs' own first check |
| `public.metrics_best_streak` (1.2.0) | function (`security invoker`) | `EXECUTE` (not `anon`) | the same scoping and `AUTH_REQUIRED` as `metrics_current_streak` |

No object here references the `private` schema: an invoker view or function runs with the calling role's own privileges, and `authenticated` has no `USAGE` on `private` (S04-D01), so any such reference would fail for every real caller. Local-date conversion (`at time zone`) is inlined instead of calling `private.current_local_date()` for the same reason.

## Frontend impact

- **G-07 (S16/S18):** read `public.free_access_state` once (it changes rarely) and treat `now < free_access_until` as "every program accessible"; `ENTITLEMENT_REQUIRED` still needs its existing localized handling for after the free period ends or for a program that names a real entitlement.
- **S16 progress UI:** `metrics_totals` for the summary counters, `metrics_weekly_goal` for the weekly-goal ring/card, `metrics_program_progress` for the active program's progress bar (and history for past ones), `metrics_current_streak()` for the streak badge. None needs pagination.
- **S16 streak badge:** `streak_days` counts **days trained**, not calendar days elapsed, so it is bounded by the workouts actually done and reads `0` after a missed scheduled day — copy it as "days trained in a row", never as "days since you started". Mocks must reproduce the zero case (`streak_days = 0` with a real `as_of_date`), which is what a lapsed or brand-new caller reads.
- **S16 totals panel:** see the `metrics_totals` note above — do not render the session counters and the set-level totals as one block, or the panel contradicts itself while a workout is in progress.
- Every numeric column decodes as `num`/`int` per the existing S05 rule for Postgres `numeric`/`bigint` over PostgREST (`total_volume_kg` arrives as a JSON number, e.g. `450`; `bigint` counts arrive as numbers, not strings, confirmed over the real REST call, `T-123`/live verification below).
- No RPC signature changed; no existing contract's read shape changed.
- **1.3.0 (PRG1, PRG2):** M3 — one missed day ends the run and a partial day counts; mark partial days like trained days on Home's week row and the streak calendar (the reference does not distinguish them); remove any client copy of M2; read `sessions_partial` if History or Report shows it; the weekly goal default is 4 (RFC-0010 §D.3, §H).
- **1.2.0 (BEP1c):** read `metrics_best_streak()` for the streak screen's "Best: N days" instead of computing it locally; write `week_starts_on` in onboarding and Settings so Home's day cells and the server week agree.
- **1.1.0 (FW1):** the streak badge's number can now drop to `0` after three idle days outside a programme (M2). No shape change; the mocks' streak scenarios and the copy "days trained in a row" stay valid. FW2/FW3 align the mock streak with M2 under the S18 rule.
