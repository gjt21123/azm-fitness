# RFC-0010: Progress rules parity

- Status: **Accepted** 2026-10-29 by the coordinator under the owner's delegation (D-057), recommended answers; coach, physiotherapist and legal answers stay provisional until their reviews
- Author/owner: DOC8 docs session. The product owner is accountable; the coordinator decides under the
  owner's delegation (D-040).
- Reviewers:
  - backend/data owner: the schema, RPC and view changes in §C–§G, the migration order in §J, the pgTAP
    cases in §K, the privilege counts `P-002`/`P-004`/`P-005` and `T-184`/`T-204`;
  - frontend owner: the client rules in §C.5, §D.4, §E.3, §F.4 and §G, and the client rows in §M;
  - privacy reviewer and the external legal review (PDPL): §G.5 (body goals, BMR, body-fat estimate,
    plan answers), §F (reset), the export and deletion rows;
  - coach reviewer: the personalised-plan matrix (§G.1) and the target-weight prefill and caution (§G.2);
  - the owner (or the coordinator under delegation) accepts.
- Deadline: before SESSIONS row BEP2 starts (it waits for this RFC to be `Accepted`), and before ONB2 ships a
  personalised plan.
- Affected sessions/modules:
  - backend (BEP2): `public.session_status`, `public.workout_sessions`, `public.abandon_workout`, a new
    `public.resume_workout`, `public.start_workout`, `public.metrics_current_streak()`,
    `public.metrics_best_streak()`, `public.metrics_weekly_goal`, `public.metrics_totals`, a new
    `public.reset_progress`, a new `public.body_goals`, `private.destroy_training_records`,
    `public.export_my_data`;
  - contracts: `contracts/backend/{rpc-workout-runtime,metrics,rpc-account,data-access,data-export,error-codes}.v1.md`;
  - frontend (PRG1, PRG2, BOD1b, PLN1): the quit path, History "Continue x%", the programme map, the weekly-goal
    default, the Restart-progress row, target weight, BMR, the body-fat picker and the personalised-plan rule;
  - content (CNT4): the personalised-plan template releases (§G.1);
  - documents changed at implementation, not here: `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,THREAT_MODEL,
    SECURITY_AND_PRIVACY}.md`, `docs/design/UI_CONTRACT.md`, `release/{privacy-notice-delta,play-data-safety}.md`.
- Amends: **D-033** (zero-set workouts; partial sessions now count, §C), **RFC-0003 §5 rule M2** and
  **RFC-0007 §C.3** (the streak rule becomes M3, §D), **RFC-0009 Q-8** and the **D-026** rejection of ONB-11
  (personalised plan, §G.1), **RFC-0005 §B.3** (a narrower reset beside `delete_training_history`, §F). The
  Health Connect and body-metrics deltas are the separate amendments
  [RFC-0006 A1](RFC-0006-A1-health-connect-body-metrics.md) and
  [RFC-0007 A1](RFC-0007-A1-body-metrics-for-everyone.md).
- Builds on: D-044 (free), D-050 (RTL, WCAG colours), D-054 (nothing missing against 1.8.x Premium), D-055
  (the DEC1 answers), D-056 (PAR1-Q answers, Q9 reversed), ADR-0004 (online-first with recovery), ADR-0008
  (guests never store body data), RFC-0004 (feedback), RFC-0008 (custom sessions), TECHNICAL-1.8.2 Part B
  (B.5–B.7, B.12) and Part C (C17, C19, C21, C25, C27, C28, C31, C45).

This document is an engineering proposal, not legal or medical advice.

## Problem and non-goals

Sections A–M are referred to as §A..§M. The template's headings map onto them: problem (A), design (B
inventory, C partial sessions, D streak and goal, E sequential unlock, F reset, G plan and body goals, H
weekly-goal default), data and contracts (I), migrations (J), tests (K), open questions (L), bounded rows (M).

### A. Problem

D-054 says nothing may be missing against the design reference 1.8.x Premium. REA4 studied the reference's
progress rules (TECHNICAL-1.8.2 §B.5–§B.7) and found five places where AZM's rules differ by design, not by
omission. D-055 and D-056 chose the reference's behaviour for each and named this RFC as the place to
specify it, because each one changes server data or a privacy boundary and AGENTS.md requires an accepted
RFC first:

| # | Reference 1.8.2 (Part B) | AZM `main` at `c38fe31` | Decision |
|---|---|---|---|
| 1 | A session left after passing at least one exercise is saved and counts toward the streak, lifetime stats and (probably) the weekly goal; it does not unlock a programme day (B.5, B.6) | `abandon_workout` stores `abandoned` with no local date or time; it counts nowhere but `sessions_abandoned` (D-033) | D-055 (C17/C27): count it |
| 2 | The streak is a run of consecutive local calendar days; one missed day breaks it, with no grace (B.5) | Rule M2: scheduled rest days do not break it, three untrained days outside a schedule do (RFC-0003, RFC-0007 §C.3) | D-055: one missed day breaks it |
| 3 | History opens a partial session's preview with "Continue x%" (B.6, p074) | A server-ended session opens as a fresh start | D-056 Q9 reversed by D-055: resume it |
| 4 | Programme days unlock in sequence: only a fully completed day unlocks the next (B.5) | The client unlocks by calendar date (today and missed days); `start_workout` checks nothing | D-055 (C21): sequential |
| 5 | Workout settings has "Restart progress": it zeroes the counters and the plan progress (B.12) | Only `delete_training_history` (RFC-0005 §B.3), which also destroys body data | D-055 (C45): add the row |
| 6 | A personalised plan from the onboarding answers, a target weight with a default, BMR (Mifflin–St Jeor) and a body-fat picker (B.5, B.7) | Rejected by D-026 (ONB-11) and RFC-0009 Q-8 | D-054 reopens them |
| 7 | Weekly goal 1–7, default **4** (B.5) | Default 3 on the client, none on the server | D-055 (C19): 4 |

### Non-goals

- **No change to the MET calorie formula** (D-055 C1). BMR is shown, never fed into a calorie estimate.
- **No first-day-of-week change.** `profiles.week_starts_on` stays as RFC-0007 §C.2 built it. D-055 (C20) said
  "Saturday for ar", D-056 Q12 later said "Sunday default for ar"; the later decision wins and is a client
  default (PF4/PF5/ONB2), not a server change. Recorded as source conflict SC-1 (§L).
- **No rest-day marking.** The reference can mark an empty plan day complete with a synthetic record (B.5,
  "rest days"). AZM's programme days have no rest rows (`program_days` holds workout days only); RFC-0009's
  day-list model (PI1) owns rest rows, and REA4b checks whether a marked rest day counts in the streak (Q-4).
- **No generated workout content.** The personalised plan *selects* a coach-reviewed published release
  (§G.1); it never composes exercises at run time. Published content stays immutable.
- **No new consent kind, no medical claims.** BMR, body fat and target weight are labelled estimates or
  goals, never diagnoses.
- **No Health Connect design here.** Its deltas are in RFC-0006 A1.

## User and system impact

- **A user who quits after doing part of a workout** keeps the day in the streak and the weekly goal, sees the
  session in History with its time, calories and "x% done", and can tap **Continue x%** to finish the rest.
- **A user who skips a day** loses the streak the next morning, as in the reference. Rest days of a programme
  break it too unless the user trains (any workout, free or custom, counts).
- **A programme** opens one day at a time: finishing Day 3 opens Day 4 at once, on the same calendar day if
  the user wants. A partial Day 3 does not open Day 4.
- **Workout settings → Restart progress** clears workouts, programmes, streak and goal history but keeps body
  measurements, body goals, custom workouts and settings. **Privacy & your data → Delete my training history**
  keeps its RFC-0005 meaning (body data destroyed too).
- **Onboarding** ends with a plan "Customised for you", chosen from the answers. Report shows a target weight;
  the body screens show an estimated BMR and an optional body-fat estimate from pictures.
- **New users** get a weekly goal of 4.
- **System:** one enum value, three columns, one table, two new `security definer` RPCs, one replaced RPC
  signature, one new check in `start_workout`, rewritten streak and goal reads; contract bumps in §I.

## Proposed design

### B. Inventory

| ID | Item (source) | Decision | Where |
|---|---|---|---|
| R-01 | Partial sessions count (C17, C27, B.6) | **Server**: new status `partial` | §C |
| R-02 | Streak breaks on one missed day (C17, B.5) | **Server**: rule M3 in both streak functions | §D.1 |
| R-03 | Partial in the weekly goal (C27, B.5 "probably") | **Server**: counted | §D.2 |
| R-04 | Continue x% from History (PAR1-Q9, D-055) | **Server**: `resume_workout`; **client**: History and player | §C.4, §C.5 |
| R-05 | Sequential unlock (C21) | **Server**: check in `start_workout`; **client**: map | §E |
| R-06 | Restart progress (C45, p118, p135) | **Server**: `reset_progress`; **client**: the Workout settings row | §F |
| R-07 | Personalised plan (C25, d015, d016, p002, p040) | **Content** (template releases) + **client** (selection rule); no server data | §G.1 |
| R-08 | Target weight (C31, B.7) | **Server** `body_goals` (gated like `body_measurements`); device for guests | §G.2 |
| R-09 | BMR, Mifflin–St Jeor (C31, B.7) | **Device-only**, derived, never stored | §G.3 |
| R-10 | Body-fat picker (C31, B.7) | **Server**: the existing `body_measurements.body_fat_percent`; device for guests | §G.4 |
| R-11 | Weekly-goal default 4 (C19) | **Server** view fallback + **client** defaults | §H |

### C. Partial sessions (R-01, R-04)

#### C.1 Definition

A session is **partial** when it ends before the workout's last exercise and **at least one of its
`session_exercises` has at least one `set_logs` row with `completion_state = 'completed'`**. A session that
ends with no completed set stays **abandoned** (D-033's rule for zero sets is unchanged).

The reference counts a session once the user *moved past* one exercise, including by skipping it (B.6,
`ExerciseActivityNew`). AZM requires one completed set, so that skip-skip-quit does not buy a streak day in
five seconds. This is a recorded deviation (Q-2).

#### C.2 Storage

- `alter type public.session_status add value 'partial';` in its **own migration file** (M1): a value added by
  `ALTER TYPE … ADD VALUE` cannot be used in the transaction that adds it, and each migration file runs in
  one transaction.
- The `workout_sessions` status check (`20260902190008_execution.sql`) is replaced by a named constraint
  `workout_sessions_status_shape_ck` (M2) that adds:
  `(status = 'partial' and finished_at is not null and finished_local_date is not null and active_duration_seconds is not null)`.
  The `active`, `completed` and `abandoned` shapes are unchanged.
- No other table changes for R-01. `session_feedback` already accepts quit reasons on any ended session and a
  `feel` only on a completed one (`20261021210001` trigger); both stay as they are.

#### C.3 Ending a session: `abandon_workout` decides

The client keeps one quit path. `public.abandon_workout(uuid, timestamptz)` is **dropped and recreated** as

```sql
public.abandon_workout(p_client_session_id uuid, p_finished_at timestamptz,
                       p_active_duration_seconds integer default null) returns jsonb
```

in the same migration (M3), so PostgREST never sees two overloads (a two-argument call would be ambiguous).

1. Steps 1–5 of today's body are unchanged: auth, required arguments, find the caller's session, replay,
   timestamp and 24-hour bounds.
2. **Replay:** a session already `abandoned` **or `partial`** returns its stored row with
   `already_abandoned: true` and its `status`. `completed` → `SESSION_NOT_ACTIVE` as today.
3. **Decide:** if the session has a completed set (§C.1) it becomes `partial`, else `abandoned`.
4. **Partial:** `active_duration_seconds` is validated exactly like `complete_workout` (0–86 400, at most
   elapsed + 60 s, else `SESSION_DURATION_INVALID`); `finished_local_date := private.current_local_date(
   p_finished_at, tz)` with the profile timezone (default `Asia/Riyadh`), the same day rule as completion.
   **Legacy caller fallback:** when `p_active_duration_seconds` is null (the current client, until PRG1), the
   server stores `least(floor(elapsed seconds), 86400)`. The fallback over-counts pauses; PRG1 always sends the
   measured active seconds, and the contract marks the null form deprecated.
5. **The enrolment never completes** from a partial session (only `complete_workout` checks it).
6. **Response** (additive): `session_id`, `status` (`partial` or `abandoned`), `finished_at`,
   `finished_local_date`, `active_duration_seconds` (null when abandoned), `already_abandoned`, and
   `progress: {done, total, percent}` from §C.4.

`complete_workout` gains one line: a `partial` session answers `SESSION_NOT_ACTIVE` like an abandoned one.
`log_set` already refuses any non-active session.

#### C.4 Progress and resume: `resume_workout`

**Progress of a session** (one SQL helper, `private.session_progress(p_session_id uuid) returns jsonb`,
`stable`, used by `abandon_workout` and `resume_workout`; History computes the same rule on the client from
the embed in §I, and the same vector table drives the pgTAP case and PRG1's unit test):

- `total` = the number of the session's `session_exercises`;
- `offset` = `workout_sessions.resume_from_sort_order − 1` for a resumption (§ below), else 0;
- `done` = `offset` + the number of **leading** exercises from sort order `offset + 1` on, in `sort_order`,
  each having at least one `set_logs` row (completed or skipped); the first exercise with no log is the one
  the user was on, and it restarts, as the reference restarts the current exercise (B.6 "the current exercise
  is not added at exit");
- `percent` = `clamp(round(100 × done ÷ total), 0, 100)`; it is 0 when `total` is 0. This is C28's rule
  (index ÷ count), already matched by the client's work-step ratio.

**Columns (M2):**

```sql
alter table public.workout_sessions
  add column resumes_session_id uuid references public.workout_sessions (id) on delete set null,
  add column resume_from_sort_order smallint check (resume_from_sort_order is null or resume_from_sort_order >= 1),
  -- A link always carries its offset; the offset survives a `set null` of the link.
  add constraint workout_sessions_resume_pair_ck
    check (resumes_session_id is null or resume_from_sort_order is not null);
create unique index workout_sessions_resumes_uidx on public.workout_sessions (resumes_session_id)
  where resumes_session_id is not null;
```

The unique index allows **one resumption per partial session**. `on delete set null` only matters for a
whole-user delete (every reset and destruction removes both rows together); `T-184` names the new self edge
as it names CW1a's.

**The RPC (M4):** `public.resume_workout(p_client_session_id uuid, p_source_client_session_id uuid,
p_started_at timestamptz) returns jsonb`, `security definer`, `set search_path = ''`, granted to
`authenticated` only.

1. `AUTH_REQUIRED` without a user; `INVALID_ARGUMENT` (`field: required_parameters`) for a null argument.
2. **Replay:** a session with `p_client_session_id` exists → if its `resumes_session_id` is not the source's
   id, `IDEMPOTENCY_PAYLOAD_MISMATCH`; else return it (`created: false`).
3. Consent gate: `private.has_required_consents` (RFC-0005 §C.3), as every start.
4. The source: the caller's session with `p_source_client_session_id`; not found → `SESSION_NOT_FOUND`.
   **New code `SESSION_NOT_RESUMABLE` (`PT409`, `reason`):** `not_partial` (status is not `partial`),
   `already_resumed` (the unique index holds a row), `enrollment_not_active` (a programme session whose
   enrolment is no longer active), `release_unavailable` (the release is neither `published` nor `retired`,
   S14-D06's rule).
5. Entitlement re-check exactly as the source's start RPC did (free access under D-044 makes it pass).
6. `SESSION_ACTIVE_EXISTS` and the 14-day/5-minute `p_started_at` window, as `start_workout`.
7. Insert the new session: same `enrollment_id`, `program_day_id`, `workout_release_id`,
   `custom_workout_id`, `custom_title` as the source, status `active`, `resumes_session_id = source.id`,
   `resume_from_sort_order = source progress.done + 1`. A `unique_violation` on the resume index answers
   `already_resumed`.
8. **Copy the snapshot, not the release:** every `session_exercises` row of the source is copied with a new id
   and the same `sort_order`, `workout_item_id`, `prescribed_exercise_release_id`, `exercise_release_id`,
   `substitution_reason` and `prescription`. So a resumption plays exactly what the source played, even for a
   custom workout whose definition was edited or deleted since (RFC-0008), and a FB1 level change in between
   does not alter it. No set log is copied: each session's totals stay its own.
9. Return the start JSON (`private.session_json`) plus `resume: {source_session_id, next_sort_order, done,
   total, percent}`.

A **resumption is an ordinary session** from then on: it is completed with `complete_workout` (and then
satisfies the programme day, §E), or ended again with `abandon_workout`, becoming partial or abandoned on its
own; a partial resumption can itself be resumed (a chain, one child per link). Its `done` counts the source's
exercises through `resume_from_sort_order`.

**Sequential unlock and resume:** the source's day was startable when the source started, and the unlock
frontier only moves forward (§E), so `resume_workout` does not re-check the lock.

#### C.5 Client behaviour (PRG1)

- **Quit:** the end-workout sheet keeps today's flow; the client always calls `abandon_workout` with the
  measured active seconds and shows the server's verdict ("Saved as 40 % done" or, with no completed set,
  "Not saved") in the existing quit follow-up. The zero-set branch of D-033 moves from the client to the
  server; the client keeps its local check only to choose the copy before the call returns.
- **History:** a partial row shows its date, time, calorie estimate (RFC-0006 §B.4 with its active seconds) and
  "x %". Tapping it opens the workout preview (p074) with **Restart** (a fresh `start_workout`/
  `start_free_workout`/`start_custom_workout`) and **Continue x%** (`resume_workout`), mirrored for RTL
  (D-050). Continue is hidden when the row is already resumed, the enrolment is no longer active, or the
  session is not partial. Offline, Continue and Restart follow the existing start behaviour (ADR-0004): the
  buttons show the offline state and nothing is queued.
- **Player:** a resumption opens at `next_sort_order` with the earlier exercises shown as done; the
  get-ready screen plays as usual.
- **The local "Later" path is unchanged:** a session left for later stays active on the device and resumes
  from the device document; only a server-ended partial uses `resume_workout`.
- **Models:** `WorkoutSessionStatus.partial` is added. The model already maps unknown values to
  `unknown` (`core/models/workout.dart`), so a client older than PRG1 shows a partial row as unknown
  rather than crashing.

#### C.6 Effects

| Consumer | Completed | **Partial** | Abandoned |
|---|---|---|---|
| Streak (current and best, §D.1) | counts | **counts** | no |
| Weekly goal (§D.2) | counts | **counts** | no |
| `metrics_totals.sessions_completed` | counts | no | no |
| `metrics_totals.sessions_partial` (new column, appended) | no | **counts** | no |
| `metrics_totals.sessions_abandoned` | no | no | counts |
| `metrics_totals.active_duration_seconds`, reps, volume, sets | counts | **counts** | sets only, as today |
| `metrics_program_progress`, enrolment completion, unlock (§E) | counts | no | no |
| History (data-access) | listed | **listed with progress and resume link** | listed (as today) |
| Export (data-export) | included | **included** (`status: "partial"`, the two resume columns) | included |
| Health Connect (RFC-0006 A1 §D.2) | written | **written** | no |
| Feedback (RFC-0004) | feel and reasons | reasons only (trigger unchanged) | reasons only |
| Reminders "trained today" (RFC-0002 triggers) | yes | **yes** | no |

Sets of an abandoned session already count in `sets_completed`/`total_reps` today (`metrics_totals` reads all
the caller's set logs); that is unchanged.

### D. Streak and weekly goal (R-02, R-03)

#### D.1 Rule M3

A **counted day** is a local date that holds the `finished_local_date` of at least one `completed` or
`partial` session of the caller, of any origin (programme, free, custom).

- **Current streak:** let `last` be the latest counted day on or before today. If `last` is before yesterday,
  the streak is 0. Otherwise it is the length of the run of consecutive counted days ending at `last`.
  Today not yet trained never breaks it (the run through yesterday stays), as the reference
  (`eyb.z`: "0 if the last training day was before yesterday").
- **Best streak:** the longest run of consecutive counted days in the whole history; `best_ended_on` is its
  last day, the latest run on a tie (RFC-0007 §C.3 tie rule kept).
- **No schedule, no grace:** programme schedules, rest days and the three-day M2 gap no longer enter the
  rule. Several sessions on one day count once.

Both functions keep their names, signatures, columns and empty cases: `metrics_current_streak()` →
`(streak_days, as_of_date, completed_today)`, where `completed_today` now means "today is a counted day"
(the column name is kept for compatibility and the contract says so); `metrics_best_streak()` →
`(best_streak_days, best_ended_on, current_streak_days, as_of_date)`, with `current_streak_days` equal to
`metrics_current_streak().streak_days` (asserted). The bodies become one gaps-and-islands query over the
distinct counted days (`d − row_number() over (order by d)` as the island key), served by
`workout_sessions_user_started_idx`; no `generate_series` over the calendar and no enrolment probes remain,
which removes RFC-0007 Q-3's cost concern. `security invoker`, no `private.*` reference (S17's rule).

**Amends:** RFC-0003 §5 rule M2 and RFC-0007 §C.3 (rule only; the function contract stays). RFC-0008's
"custom counted like a free workout" holds under M3 unchanged.

#### D.2 Weekly goal

`metrics_weekly_goal` keeps its columns and order. Two changes:

- `completed_days_this_week` counts distinct `finished_local_date` of `status in ('completed', 'partial')`.
  The column name is kept; the contract documents "counted days".
- `weekly_goal_target` = `coalesce(training_days_per_week, 4)` (§H).

`week_start` still follows `week_starts_on` (RFC-0007 §C.2).

#### D.3 Client

Home's week row, the streak screen (p011 calendar and "Best"), Report's totals and the result card's week
view read the server values; any client-side copy of the M2 rule (the streak screen's local calendar marks
are display only) is removed or made to mark partial days like completed ones. A partial day is drawn like a
trained day (the reference does not distinguish them, B.5).

### E. Sequential unlock (R-05)

#### E.1 Rule

The days of a programme release are ordered by `(week_number, day_number)`. In an enrolment:

- a day is **done** when the enrolment has a `completed` session for it (a resumption that completes counts);
- the **frontier** is the first day in order that is not done; it is the only new day the user may start;
- every done day stays open (repeatable, as today); every day after the frontier is **locked**;
- a partial session does **not** move the frontier (B.5: "partial does not unlock").

Calendar dates no longer gate anything: two days can be done on one calendar day, and a missed calendar day
locks nothing. `program_enrollments.started_on` stays (the map's date labels and history), but no rule reads
it for unlocking or for the streak.

#### E.2 Server: `start_workout`

After loading the day (today's step "PROGRAM_DAY_NOT_FOUND") and before the entitlement check, a new step
(M5):

```sql
select pd.id into v_frontier
from public.program_days pd
where pd.program_release_id = v_enr.program_release_id
  and (pd.week_number, pd.day_number) < (v_day.week_number, v_day.day_number)
  and not exists (select 1 from public.workout_sessions s
                  where s.enrollment_id = v_enr.id and s.program_day_id = pd.id and s.status = 'completed')
order by pd.week_number, pd.day_number
limit 1;
if found then
  perform private.api_error('PROGRAM_DAY_LOCKED', 'PT409',
    jsonb_build_object('program_day_id', v_day.id, 'next_program_day_id', v_frontier));
end if;
```

- **New code `PROGRAM_DAY_LOCKED`** (`PT409`, details `program_day_id`, `next_program_day_id`; not retryable).
- The **replay step stays first**, so a retried start of a session the server holds is answered even if the
  frontier moved (idempotency).
- The probe uses `workout_sessions_enrollment_day_idx (enrollment_id, program_day_id, status)`; a programme has
  at most about 35 days.
- `metrics_program_progress` is unchanged (completed days ÷ total), which already equals the reference's
  ratio of unlocked days for a sequential plan (C22).
- **Level switching** (RFC-0009 Q-9) restarts at day 1 in a new enrolment and **Restart plan** (PI1, p042)
  abandons and re-enrols: both start a fresh frontier with history kept. Neither needs a change here.

#### E.3 Client map (PRG2)

- `currentScheduleDayIds` and `scheduleGoDay` (`programs/presentation/program_screens.dart`) and the schedule
  states in `programs/application/program_controller.dart` derive from the frontier, not the date: states
  **done**, **current** (the frontier; done days remain tappable), **locked**. The `missed` and `today`
  date states disappear from gating; the map may keep date labels.
- Home's "Start today" and the plan card open the frontier day; "N days left" = total − done.
- A `PROGRAM_DAY_LOCKED` answer (another device moved nothing backwards, so it means a stale client) refreshes
  the schedule and shows a localized message.
- Reminders (RFC-0002) are unaffected: they count days, not programme days.

### F. Reset progress (R-06)

#### F.1 What is deleted and what is kept

| Data | `reset_progress` (new, Workout settings) | `delete_training_history` (RFC-0005 §B.3, Privacy) | Health-notice withdrawal (RFC-0005 §C) |
|---|---|---|---|
| `program_enrollments` (+ `program_enrollment_adjustments`) | **deleted** | deleted | deleted |
| `workout_sessions` of every origin (+ `session_exercises`, `set_logs`, `session_feedback`) | **deleted** | deleted | deleted |
| `body_measurements` (weight, height, body fat) | **kept** | deleted | deleted |
| `body_goals` (§G.2) | **kept** | deleted | deleted |
| `custom_workouts` definitions (RFC-0008) | kept | kept | kept |
| profile, goals, equipment, `training_days_per_week`, `week_starts_on`, consents, entitlements | kept | kept | kept |
| Device: active workout, history and metrics caches, RX1 replacements, feedback marks, HC outbox entries for sessions | **cleared** | cleared | cleared |
| Device: settings, reminders, music, likes, body metrics (guest) | kept | body metrics cleared, rest kept | body metrics cleared (RFC-0005 §E.4) |

This matches the reference: "zeroes the counters and the progress of the plans" (B.12); the reference's
weight log is a separate store that the row does not touch.

#### F.2 The RPC

`public.reset_progress(p_client_request_id uuid, p_confirm text) returns jsonb`, `security definer`,
`set search_path = ''`, granted to `authenticated`, revoked from `public, anon` (M6).

1. `AUTH_REQUIRED` as `delete_training_history` (user exists in `auth.users`).
2. `p_confirm` must be `RESET_PROGRESS`, else `INVALID_ARGUMENT` (`field: p_confirm`); a null request id →
   `INVALID_ARGUMENT` (`field: p_client_request_id`).
3. **Cutoff, recorded once:** `insert into private.progress_resets (user_id, client_request_id, reset_at)
   values (v_user, p_client_request_id, now()) on conflict (user_id, client_request_id) do nothing`, then read
   the stored `reset_at`. A retry of the same request uses the **first** call's cutoff.
4. Delete the caller's `workout_sessions` with `created_at <= reset_at`, then the caller's
   `program_enrollments` with `created_at <= reset_at` (cascades as in §F.1).
5. Purge the caller's `private.progress_resets` rows older than 30 days.
6. Return `{"deleted": {"enrollments": n, "sessions": n}, "reset_at": "<timestamptz>"}`.

**Idempotency:** a retry of the same request deletes only rows created before the first call (already gone),
so it returns zero counts and **never deletes a workout started after the reset**, which a cutoff-less delete
would do on a late retry. `private.progress_resets (user_id uuid references auth.users on delete cascade,
client_request_id uuid, reset_at timestamptz not null, primary key (user_id, client_request_id))` is a private
table like `private.data_export_requests`: not exposed, no client grant, cascade-deleted with the account,
not exported (it holds no user content; RFC-0005 §F.3's rule for rate-limit rows).

**Active session:** an active session created before the cutoff is deleted like any other. The client
discards its local active document first (§F.4). Another device replaying writes for it receives
`SESSION_NOT_FOUND` (not retryable), as after `delete_training_history`.

**No ledger** beyond the 30-day request row (ADR-0010 §5).

#### F.3 RLS and the boundary

`reset_progress` is `security definer` because the RLS delete policies differ by table (sessions have no
client delete; the cascade crosses tables) and the reset must be one transaction. Every statement is
predicated on `auth.uid()`. It does not use the health notice: deleting one's own records is always allowed
(as `body_measurements` delete is). `P-005` gains it and `resume_workout` (14 → 16).

#### F.4 Client (PRG2) and its relation to SB3b

- **Workout settings → "Restart progress" / «إعادة ضبط التقدّم»** (p118, p135) opens a confirmation sheet
  listing what is cleared and what is kept (§F.1), with the RFC-0006 §F.3 unticked Health Connect checkbox
  ("Also remove AZM workouts from Health Connect on this phone"), then calls `reset_progress` with a request id
  kept until success, then clears the device data in §F.1 and refreshes Home.
- **PF3 builds the row** (PAR1 "Restart-progress row, reusing the SB3b reset"). This RFC changes its target:
  the row calls `reset_progress`, not `delete_training_history`. If PF3 merges before BEP2, its row is wired to
  a `ProgressResetPort` and hidden behind `reset_progress` availability; PRG2 implements the port (§M).
- **SB3b's row stays in Privacy & your data** and is relabelled "Delete my training history" / «حذف سجل
  تمارينك» (RFC-0005 §E.1 already uses that label; any remaining "Reset progress" wording there is
  corrected), so the two rows never share a name.
- Offline: the row shows the offline state; a reset is never queued (RFC-0005 §E.3's rule for destructive
  calls).

### G. Personalised plan and body goals (R-07..R-10)

D-054 reopens ONB-11 (D-026) and RFC-0009 Q-8. The recommended shape keeps AZM's two hard rules: published
content is coach-reviewed and immutable, and health data is stored only under the health notice.

#### G.1 The personalised plan

**What the reference does (B.5, d015, d016):** onboarding answers pick a daily workout set by difficulty
(0–2), focus area (0–3), period (1–3) and gender, with a full-body fallback; the plan shows as "Customised for
you" (p002, p016, p040), 28 days, 9–26 minutes a day. The goal and motivation mapping is obfuscated
(`NOT_RUN`).

**AZM design: selection among published template releases.**

- **Templates (CNT4, content):** a programme family `personal-plan` with **12 releases**: 3 levels (beginner,
  intermediate, advanced) × 4 focus groups (full body, core, upper body, lower body); 28 days in 4 weeks
  (sequential, §E); each day warm-up, main and cool-down (RFC-0009 phases). Coach-reviewed like every
  programme, AZM's own names and copy, male and female media through RFC-0001 media variants (gender picks
  media, never content). The period answer does not create more variants in v1 (Q-7).
- **Listing marker (PI1a, RFC-0009's `program_listings`):** two nullable columns `personal_level` and
  `personal_focus` with a check that both are set or neither; rows with them are **excluded** from the
  challenge catalog and search, and shown only as the selected "Customised for you" card. This is RFC-0009
  §C.3.3 schema work and is listed for PI1a, not BEP2.
- **Rule `personal-plan-rule` v1 (client, pure, PLN1):**

  | Input (source) | Use |
  |---|---|
  | `fitness_level` (server profile) | level 0/1/2 |
  | activity level (device, 4 values, RP5) | the lowest value lowers the level by one, never below 0 |
  | focus areas (device, RP5/ONB2) | all chosen areas in one group → that group; none, several groups, or "full body" → full body |
  | birth year (device, D-041) | age ≥ 60 lowers the level by one, never below 0 (Q-8) |
  | goal (`user_goals`) | copy only in v1 (Q-7) |
  | gender (device) | media variant only |

  Output: the `(level, focus)` pair → the listing whose markers match. **Fallbacks, in order:** the same
  level at full body; beginner full body; RFC-0009 Q-8's full-body challenge at `fitness_level`. The rule
  has a version number and a vector table in PLN1's tests (every input combination → expected pair).
- **Stored result:** nothing new. Onboarding's START NOW enrols in the selected release through the existing
  `enroll_in_program` and opens Day 1's preview (ONB2). Before enrolment, the Home card recomputes the
  selection on the device; on a new phone, device-only answers are missing and the rule falls back to full body
  at `fitness_level` (recorded; Q-9).
- **Copy:** the generating screen (d015) is a short honest progress screen ("Choosing a plan from your
  answers"), not a claim of computation AZM does not do.

#### G.2 Target weight

- **Table `public.body_goals` (M7):**

  ```sql
  create table public.body_goals (
    user_id uuid primary key references auth.users (id) on delete cascade,
    target_weight_kg numeric(5, 2) not null check (target_weight_kg between 20 and 300),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now());
  alter table public.body_goals enable row level security;
  ```

  - RLS mirrors `body_measurements`: select/insert/update/delete own; restrictive
    `body_goals_permanent_users_only` (no guest, every command); restrictive
    `body_goals_require_health_notice_insert`/`_update` (an in-force health notice, SB3c's predicate).
  - Column grants: insert `(user_id, target_weight_kg)`, update `(target_weight_kg)`; `updated_at` by the
    existing timestamp trigger.
  - Writes are a direct PostgREST upsert on the primary key (`on_conflict=user_id`, merge-duplicates):
    idempotent, no RPC (AGENTS.md: RLS is sufficient). Clearing = `DELETE` (allowed without the notice).
  - `private.destroy_training_records` deletes the row (withdrawal and `delete_training_history`) and returns
    a `body_goals` count; `reset_progress` keeps it; account deletion cascades. `export_my_data` adds a
    `body_goals` section (data-export bump).
- **Guests:** `azm.body_metrics.v1` gains `targetKg` (device-only, ADR-0008 §2); copied up once after the
  health notice like weight (RFC-0007 §E, Q-6 rule).
- **Prefill (reference B.7 table, with a floor):** BMI < 18.5 → current + 3 kg; 18.5–25 → current − 3 kg;
  25–30 → current − 4 kg; ≥ 30 → current − 5 kg; never below the weight of BMI 18.5 at the user's height. No
  height → prefill = current weight.
- **Safety:** a target whose BMI is below 18.5 can be saved but shows a caution line («هذا الوزن أقل من
  النطاق الصحي لطولك» / "This weight is below the healthy range for your height") whose wording the coach
  reviews; below the ruler's 20 kg floor it cannot be chosen. AZM never says how fast to reach the target.
- **Display (PF5/BOD1b):** the Report weight card shows the target line and "x kg to go" when both exist; the
  weight sheet has a "Target" tab or row per REA3's capture; empty states follow RFC-0007 A1.

#### G.3 BMR (Mifflin–St Jeor)

- `bmrKcal = round(10 × weightKg + 6.25 × heightCm − 5 × ageYears + s)`, `s = +5` for male, `−161` for female
  (B.7). `ageYears = currentYear − birthYear` (the device's birth year, D-041); `weightKg` the latest weight;
  `heightCm` the latest height.
- **Device-only and derived:** computed in one pure function (BOD1b, beside CAL1's calorie and BMI functions),
  never stored, never sent, never exported (derived values are not in the export), never written to Health
  Connect (RFC-0006 writes active calories only and AZM still writes no total), never used by the MET calorie
  estimate (D-055 C1).
- Any missing input → "--" with the hint of what is missing. Shown as "Estimated resting energy: 1 650
  kcal/day" with an "estimate" label and a one-line explanation; placement follows REA3 (the reference does
  not show it on a captured screen; likely the body-data or plan screen).

#### G.4 Body-fat picker

- Six body-shape illustrations per gender, **drawn for AZM** (D-046/ART1/ART2 media; never the reference's
  images), each mapped to a representative percentage. Proposed values, male 10/15/20/25/30/35 and female
  18/23/28/33/38/43, until the coach sets them (the reference ratios are obfuscated, REA4b item 9).
- The choice is stored as `body_measurements.body_fat_percent` on the day's row through RFC-0007 §C.1's upsert
  (the column, its check and its grants exist; RFC-0007 §C.1 said no client writes it, which this RFC
  changes). It is a **self-selected visual estimate**: the UI, the export summary and the contract say so.
  No method column is added (Q-11).
- Guests: device-only in `azm.body_metrics.v1`, like weight.

#### G.5 Privacy and health-data classification

| Value | Class (RFC-0005 §C.1, ADR-0008 §5) | Where | Consent | Export | Withdrawal / delete history | Reset progress | Account deletion |
|---|---|---|---|---|---|---|---|
| Weight, height | body data | server (permanent + notice), device (guest) | health notice | yes (exists) | destroyed | kept | cascade |
| Body-fat estimate | body data | same, `body_fat_percent` | health notice | yes (exists, labelled) | destroyed | kept | cascade |
| Target weight | body data (a goal about the body) | server `body_goals` / device | health notice | **new section** | destroyed | kept | cascade |
| BMR | derived, not stored | computed on device | — | no (derived) | nothing to delete | — | — |
| Birth year, gender | personal data, device-only (RFC-0007 P-14/P-15) | device | none new (the device note) | device summary section | device wipe on withdrawal | kept | local wipe |
| Activity level, focus areas | preference, device-only (P-16) | device | none | device summary section | kept | kept | local wipe |
| Partial sessions, resume links | training records | server | health notice (as every session) | yes | destroyed | **deleted** | cascade |

- **No new consent kind.** Target weight and body fat sit inside the health notice's stated purpose ("training
  and body data"); the legal review confirms (Q-12). The notice text adds: target weight; a picture-based
  body-fat estimate; that BMR is computed on the phone from birth year, gender, weight and height and never
  leaves it; that gender and birth year also choose the plan's media and level.
- **Data Safety:** no new data type. Body measurements are already declared with the training records
  (`release/play-data-safety.md`); target weight and body fat join them. Health Connect deltas are in
  RFC-0006 A1 §I.
- **Minimisation:** the plan selection runs on the device; the server learns only the enrolment it already
  learns today.

### H. Weekly-goal default 4 (R-11)

- **Server:** `metrics_weekly_goal.weekly_goal_target = coalesce(training_days_per_week, 4)` (§D.2). The column
  keeps no default and stays required for onboarding completion, so an answer is always the user's own; only
  a missing value reads as 4. Existing stored values are not rewritten.
- **Client:** onboarding preselects 4 (d010 shows 4 selected); every `?? 3` fallback becomes 4
  (`profile/presentation/profile_screen.dart`, `profile/presentation/settings_screens.dart`,
  `home/presentation/weekly_goal_editor.dart`); the reminder default day count follows the goal (RFC-0002).
  These edits are PRG2's (§M), or ONB2's for the onboarding preselection if ONB2 runs first.

## Data, contracts and compatibility

### I. Contracts (the next minor of each when BEP2 runs; versions current at `c38fe31` shown)

| Contract | From | Change |
|---|---|---|
| `rpc-workout-runtime` | 1.4.0 | `abandon_workout` three-argument form, partial verdict, `progress`, the null fallback (deprecated); `resume_workout` (steps of §C.4); `start_workout` step `PROGRAM_DAY_LOCKED`; `complete_workout` refuses `partial`. Minor bump; the dropped two-argument signature is a breaking change taken under the recorded **pre-launch exception** (RFC-0003 Q-6), because PostgREST resolves a two-argument call to the new form |
| `metrics` | 1.2.1 | rule **M3** for both streak functions (meaning change, pre-launch exception, as 1.1.0 did for M2); `completed_today` = counted day; weekly goal counts partial days and falls back to 4; `metrics_totals.sessions_partial` appended; active time includes partial |
| `rpc-account` | 1.1.0 | `reset_progress` |
| `data-access` | 1.6.0 (1.7.0 after CNT3b) | `workout_sessions.status` may be `partial`; `resumes_session_id`, `resume_from_sort_order` readable; the History select embeds `exercises:session_exercises(sort_order,logs:set_logs(count))` and `resumed_by:workout_sessions!resumes_session_id(id,status)` for "x %" and Continue; `body_goals` shapes; `body_measurements.body_fat_percent` written by the client |
| `data-export` | 1.3.0 | `workout_sessions` entries may be `partial` and carry the two resume columns; new `body_goals` section (also in `p_sections`); `format_version` stays 1 |
| `error-codes` | 1.7.0 | `PROGRAM_DAY_LOCKED` (`PT409`, `program_day_id`, `next_program_day_id`), `SESSION_NOT_RESUMABLE` (`PT409`, `reason`); `reset_progress` and `resume_workout` listed as raisers of existing codes |

Compatibility for a client older than PRG1/PRG2 (none is released before S21): a `partial` status decodes as
`unknown` (§C.5); a two-argument `abandon_workout` call still works through the default (§C.3); a calendar-today
start of a locked day answers `PROGRAM_DAY_LOCKED`, which the old client shows as a generic error. PRG1 and
PRG2 therefore follow BEP2 promptly; the coordinator merges them in one batch if possible.

**Privilege and table counts:** `P-004` 44 → **45** (`body_goals`); `T-184` user-owned tables 16 → **17** and
the new self `set null` edge named; `P-005` definer RPCs 14 → **16** (`resume_workout`, `reset_progress`;
`abandon_workout` is replaced, not added); `P-002` unchanged in functions (the streak functions are replaced
in place); `T-204` export completeness gains `body_goals`.

## Security, privacy and abuse

- **Authorisation:** both new RPCs and the replaced one predicate every read and write on `auth.uid()`;
  another user's client session id answers `SESSION_NOT_FOUND` with no detail (CW1a-D02's rule).
- **Streak gaming:** a partial needs a completed set (§C.1); one counted day per local date; `finished_at` and
  active time keep their existing bounds.
- **Resume abuse:** one resumption per partial (unique index); the resumption copies the source snapshot, so
  it cannot inject exercises; it does not unlock a day until completed.
- **Reset safety:** an explicit token and a cutoff; it cannot touch body data, custom definitions or consents.
- **Body data:** `body_goals` has the same restrictive policies as `body_measurements`; guests never store it
  (ADR-0008 §2).
- **Health and safety copy:** target weight below BMI 18.5 shows a caution; BMR and body fat are labelled
  estimates; nothing suggests a rate of weight loss.
- **Threat-model rows (BEP2 adds):** TM-44 partial sessions used to fake streak days (mitigation §C.1, T-cases);
  TM-45 a stale or retried reset deleting newer work (cutoff, T-cases); TM-46 a resumption replaying another
  user's or a non-partial session (owner predicate, reasons, T-cases).

## Alternatives

1. **Keep `abandoned` and add a boolean `counts_as_training`.** Fewer enum changes, but every reader would
   test two fields and History would need both; a status says what happened. Rejected.
2. **A separate `end_workout_partial` RPC.** Puts the D-033 decision on the client again and doubles the quit
   path. Rejected; the server decides (§C.3).
3. **Resume by reopening the partial session** (`partial → active`). Simpler, but the day the partial earned
   would be lost when the status flips, and a second device could resume the same row. Rejected for a linked
   new session (§C.4).
4. **Keep M2's schedule and grace.** Gentler, but D-055 chose the reference's rule. Rejected.
5. **Keep calendar unlock and also open the next day early** (REA4 C21's first recommendation). D-055 chose
   strict sequence. Rejected.
6. **Re-point SB3b's `delete_training_history` as "Restart progress".** It destroys body data the reference
   keeps. Rejected; two RPCs with two names.
7. **Generate plans at run time from the exercise library.** Unreviewed content and no immutability. Rejected
   for template selection (§G.1).
8. **Store plan answers, BMR or the selection on the server.** Not needed for any server feature; adds
   personal data. Rejected (device-only).
9. **Target weight as a `profiles` column.** It would escape the health-notice restrictive policies that
   `profiles` does not have. Rejected for `body_goals`.

## Rollout, migration and rollback/forward fix

### J. Migration order (BEP2; forward-only, ADR-0006; never editing an applied migration)

| # | File (prefix by BEP2) | Content |
|---|---|---|
| M1 | `…_session_status_partial` | `alter type public.session_status add value 'partial'` (alone) |
| M2 | `…_partial_sessions_shape` | the named status shape check with `partial`; `resumes_session_id`, `resume_from_sort_order`, their check and unique index; `private.session_progress()` |
| M3 | `…_abandon_workout_partial` | drop the two-argument `abandon_workout`; create the three-argument form; `complete_workout` refuses `partial` |
| M4 | `…_resume_workout` | `public.resume_workout` |
| M5 | `…_sequential_unlock_streak_m3` | `start_workout` with the lock step (the `20261022210001` body plus §E.2); `metrics_current_streak()` and `metrics_best_streak()` under M3; `metrics_weekly_goal` (partial, fallback 4); `metrics_totals` with `sessions_partial` appended (`create or replace view` keeps the existing columns in order) |
| M6 | `…_reset_progress` | `private.progress_resets`; `public.reset_progress` |
| M7 | `…_body_goals` | `public.body_goals`, RLS, grants; `private.destroy_training_records` deletes it; `export_my_data` section |

**Development data:** no partial rows exist; existing abandoned sessions stay abandoned (they have no local
date or active time to promote, and reconstructing them would invent data). Enrolments whose calendar
progress was ahead of their completed days become frontier-locked, which is the new rule; the development
users are synthetic or the owner's test data.

**Rollback / forward fix:** each migration is reverted by a corrective migration: restore the M2 rule bodies
and the two-argument `abandon_workout` (a partial row then reads as completed-like data with a status old
readers map to unknown; a forward fix may convert `partial` → `abandoned` and null its date and time, losing
the counted days, so it needs the owner's word); drop the lock step; `reset_progress` and `resume_workout` are
removable without data loss; `body_goals` is dropped only after an export notice. The enum value cannot be
removed in place (PostgreSQL), so a reversal leaves it unused.

## Test and observability plan

### K. pgTAP (`backend/supabase/tests/database/2300_progress_rules.sql`, rows `T-278`…; RFC-0009 holds T-256–T-277)

- **Partial (T-278..T-285):** quit with one completed set → `partial` with date and active time; with only
  skipped sets → `abandoned`; with none → `abandoned`; replay of either → `already_abandoned` with the same
  status; `complete_workout` on partial → `SESSION_NOT_ACTIVE`; the null fallback stores the capped elapsed
  time; active time over elapsed + 60 → `SESSION_DURATION_INVALID`; another user's id → `SESSION_NOT_FOUND`.
- **Resume (T-286..T-295):** resume copies every snapshot row and no set log; `resume_from_sort_order` = done +
  1; replay with the same pair returns it, with another source → `IDEMPOTENCY_PAYLOAD_MISMATCH`; second
  resumption → `already_resumed`; non-partial → `not_partial`; ended enrolment → `enrollment_not_active`;
  active session exists → `SESSION_ACTIVE_EXISTS`; withdrawn notice → `ONBOARDING_INCOMPLETE`; a completed
  resumption satisfies the day and completes the enrolment when it is the last day; a custom resumption after
  the definition was deleted plays the copied snapshot; chain progress counts the source's exercises.
- **Streak M3 and goal (T-296..T-305):** vectors through both functions — empty; today only; yesterday only;
  a gap of one day breaks; a programme rest day breaks; two sessions one day count once; partial counts;
  abandoned does not; best ≥ current and equal on the current run; tie picks the latest; weekly goal counts
  partial days and returns 4 for a null target; `metrics_totals.sessions_partial`.
- **Sequential unlock (T-306..T-311):** day 1 startable; day 2 locked until day 1 completed (with
  `next_program_day_id`); a partial day 1 keeps day 2 locked; a completed day stays repeatable; two days on one
  calendar day; replay of a held session ignores the lock.
- **Reset (T-312..T-319):** deletes sessions of every origin and enrolments with their children; keeps
  `body_measurements`, `body_goals`, `custom_workouts`, consents and profile; wrong token → `INVALID_ARGUMENT`
  and nothing deleted; retry with the same request id deletes nothing created after the first call; another
  user's rows untouched; anon → `AUTH_REQUIRED`; old request rows purged.
- **Body goals (T-320..T-327):** owner upsert with the notice; guest refused (every command); without the
  notice insert/update refused, delete allowed; other user invisible; range check; withdrawal and
  `delete_training_history` destroy it; reset keeps it; export section present and `T-204` complete.
- **Invariants updated with reasons:** `P-004` 45, `P-005` 16, `T-184` 17 tables and the self edge,
  `T-171`/`T-206`-style definer lists, `T-204`.
- **Mutation checks:** remove the completed-set test, the lock step, the cutoff, a restrictive policy — each
  must fail a case (the CW1a practice).
- **PostgREST:** the History select, `body_goals` upsert/delete and the three RPCs executed against development
  with synthetic users' JWTs, then the users deleted.

### Client tests

PRG1: quit verdict copy, History partial row and preview buttons, the resumption entry index, the unknown
status fallback. PRG2: frontier states and Home entry, `PROGRAM_DAY_LOCKED` handling, Restart-progress sheet and
local wipe, weekly default 4. BOD1b: BMR vectors (male, female, missing inputs), target prefill table and floor,
caution, picker storage, empty states. PLN1: the rule's full vector table and fallbacks. All with AR/EN, RTL,
200 % text and goldens listed for the coordinator's Windows render.

**Observability:** none on the network (D-009).

## Open questions and decision

### L. Open questions (with recommended answers)

| # | Question | For | Recommended answer |
|---|---|---|---|
| Q-1 | A new status `partial`, decided by the server inside `abandon_workout`? | coordinator, backend | **Yes** (§C.2, §C.3). |
| Q-2 | Does "passed one exercise" need a completed set, or does a skip count as in the reference? | owner | **A completed set.** Recorded deviation against streak gaming; REA4b item 8 shows the reference's practice. |
| Q-3 | Streak rule M3, pure consecutive days, no schedule, no grace? | owner | **Yes** (D-055). |
| Q-4 | Programme rest days break the streak? | owner | **Yes, as the reference.** Revisit with PI1's rest rows if REA4b shows a marked rest day counts. |
| Q-5 | Resume as a linked new session copying the snapshot, one resumption per partial, chains allowed, no age limit? | coordinator | **Yes** (§C.4). |
| Q-6 | Sequential unlock enforced on the server (`PROGRAM_DAY_LOCKED`), calendar ignored? | coordinator | **Yes** (§E). |
| Q-7 | Personalised plan: 12 templates (3 levels × 4 focus), period and goal not used in v1? | owner, coach | **Yes.** Add period variants only if REA3 shows lengths change with the answers. |
| Q-8 | Age ≥ 60 lowers the level by one? | coach | **Yes**, as a conservative default; the coach may change it. |
| Q-9 | Plan answers stay device-only (lost on a new phone before enrolment)? | owner | **Yes.** Minimisation; the enrolment survives. |
| Q-10 | Target weight on the server in `body_goals` under the health notice; the reference prefill table with a BMI-18.5 floor and a caution? | owner, coach, legal | **Yes.** |
| Q-11 | Body-fat estimate in `body_fat_percent` without a method column? | backend, privacy | **Yes**; the contract and export label it a visual estimate. A column is a later additive change. |
| Q-12 | No new consent kind for target weight, body fat and the on-device BMR? | legal | **Yes**, inside the health notice; the legal review may add one by forward fix. |
| Q-13 | `reset_progress` keeps body data and custom workouts; SB3b's row is labelled "Delete my training history"? | owner | **Yes** (§F). |
| Q-14 | Partial sessions written to Health Connect? | owner | **Yes** (RFC-0006 A1 §D.2). |
| Q-15 | Weekly-goal fallback 4 in the view, no column default? | coordinator | **Yes** (§H). |
| Q-16 | Merge PRG1 and PRG2 in the batch right after BEP2? | coordinator | **Yes** (§I compatibility). |

**SC-1 (source conflict):** D-055 (C20) "Saturday for ar" against D-056 Q12 "Sunday default for ar". D-056 is
later and wins; nothing in this RFC depends on it.

**SC-2 (source conflict):** the DOC8 SESSIONS row lists `contracts/**` and the RFC-0006 file as its paths, the
DOC8 brief lists `docs/architecture/rfc/**`, SESSIONS, handoffs and STATUS. The brief is narrower and newer;
this RFC changes no contract and specifies the bumps for BEP2.

### M. Bounded rows

#### M.1 BEP2 (backend, local, database; after this RFC is `Accepted`)

- **Objective:** §C–§H server side: M1–M7, contracts, pgTAP, development apply.
- **Allowed paths:** `backend/supabase/migrations/<new M1–M7>`, `backend/supabase/tests/database/2300_progress_rules.sql`
  (new) and the invariant files `000_setup.sql`, `100_privileges.sql`, `1000_metrics.sql`, `1400_free_workouts.sql`,
  `1600_account_deletion.sql`, `1900_data_subject_rights.sql`, `2100_parity_server.sql`, `2200_custom_workouts.sql`
  (only the updated counts and vectors, each with its reason); `contracts/backend/{rpc-workout-runtime,metrics,
  rpc-account,data-access,data-export,error-codes}.v1.md`; `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,
  THREAT_MODEL,SECURITY_AND_PRIVACY}.md`; `docs/handoffs/**`, `docs/STATUS.md`.
- **Non-goals:** any frontend file, PI1a's listing markers, content, rest-day marks, Health Connect.
- **Acceptance:** every T-case of §K green with the mutation checks; lint and advisors clean or recorded; the
  PostgREST pass with synthetic users; contracts bumped as §I; development at the new migration count.
- **Split if needed:** BEP2a (M1–M5: partial, resume, unlock, metrics) and BEP2b (M6–M7: reset, body goals).
- **Verification:** `supabase db lint`, `supabase test db` (pgTAP) against development per ADR-0006, the
  PostgREST script, `pwsh docs/delivery/verify-governance.ps1`, `git diff --check`.

#### M.2 PRG1 (frontend, cloud; after BEP2 merges): partial sessions and Continue

- **Allowed paths:** `frontend/lib/core/models/workout.dart` (+ generated), `frontend/lib/core/backend/**`,
  `frontend/lib/core/mocks/**`, `frontend/lib/features/workout/application/active_workout_controller.dart`,
  `frontend/lib/features/workout/presentation/{workout_screens,player_screen}.dart` (Continue and the resume
  entry only), `frontend/lib/features/progress/presentation/progress_screens.dart` (History rows),
  `frontend/lib/core/errors/**` (`SESSION_NOT_RESUMABLE`), the arb files (`prg1` block), `frontend/test/**`,
  `frontend/integration_test/**` (awaiting device).
- **Acceptance:** §C.5 and §C.6 client rows; AR/EN, RTL, 200 %, every state; goldens listed.
- **Order:** after PF1/PF2 if they hold `workout_screens.dart` (D-056 workout chain), else before them.

#### M.3 PRG2 (frontend, cloud; after BEP2 merges): sequential map, Restart progress, default 4

- **Allowed paths:** `frontend/lib/features/programs/{application,presentation}/**`,
  `frontend/lib/features/home/presentation/{home_screen,weekly_goal_editor,streak_screen}.dart`,
  `frontend/lib/features/profile/presentation/{profile_screen,settings_screens}.dart` (the `?? 3` fallbacks),
  `frontend/lib/features/workout/presentation/workout_settings_screen.dart` (the Restart-progress action only,
  after PF3), `frontend/lib/features/privacy/**` (the SB3b label only), `frontend/lib/core/backend/**`,
  `frontend/lib/core/mocks/**`, `frontend/lib/core/errors/**` (`PROGRAM_DAY_LOCKED`), the arb files (`prg2`
  block), `frontend/test/**`, `frontend/integration_test/**`.
- **Acceptance:** §D.3, §E.3, §F.4, §H; the Health Connect checkbox through HC1's existing hook.

#### M.4 BOD1a and BOD1b (frontend, cloud)

- **BOD1a** (no backend dependency, after PF5): Weight and BMI visible for everyone with empty states;
  specified and bounded in [RFC-0007 A1 §6](RFC-0007-A1-body-metrics-for-everyone.md).
- **BOD1b** (after BEP2b and BOD1a): target weight, BMR, body-fat picker, below.

- **BOD1b allowed paths:** `frontend/lib/features/progress/{application,presentation}/**` (`body_metrics.dart`,
  `body_metric_sheets.dart`, `report_widgets.dart`, `progress_screens.dart` weight card only),
  `frontend/lib/features/workout/domain/body_metrics.dart` (BMR beside CAL1's BMI), `frontend/lib/core/backend/**`,
  `frontend/lib/core/mocks/**`, `frontend/assets/body_shapes/**` (AZM art when delivered; placeholders until
  then), `frontend/pubspec.yaml` (asset entry only), the arb files (`bod1` block), `frontend/test/**`.
- **Depends on:** BEP2b, CAL1 (one BMI classifier), RFC-0007 A1 (empty states), the media for the picker (D-046;
  the picker ships hidden behind a placeholder check until the art exists).

#### M.5 PLN1 (frontend, cloud; before ONB2's plan step): personalised-plan rule

- **Allowed paths:** `frontend/lib/features/onboarding/domain/personal_plan_rule.dart` (new),
  `frontend/lib/features/programs/application/personal_plan.dart` (new, the listing lookup),
  `frontend/test/features/onboarding/**`.
- **Acceptance:** the §G.1 rule with its version, the full vector table, the fallbacks against fixtures; no
  UI (ONB2 and PF4 call it).
- **Depends on:** this RFC; the listing markers (PI1a) for live data; fixtures until then.

#### M.6 ONB2's dependency (PAR1 row, unchanged scope)

ONB2's "suggested plan opening Day 1" uses PLN1's rule and CNT4's 12 `personal-plan` releases with PI1a's
markers. Until those exist, ONB2 ships the RFC-0009 Q-8 fallback (full-body challenge at `fitness_level`)
through the same rule, so no second change to onboarding is needed later. ONB2 also adds the target-weight and
body-fat steps if REA3 shows them, calling BOD1b's sheets (call sites only).

#### M.7 HC2

See [RFC-0006 A1 §M](RFC-0006-A1-health-connect-body-metrics.md).

### Decision

**Proposed.** Acceptance needs the owner's (or the coordinator's, under delegation) answers to Q-1..Q-16, the
coach's to Q-7, Q-8 and Q-10, and the legal review's to Q-10..Q-12 (or their explicit deferral to it). On
acceptance the coordinator records the next D-number, updates the README index status, and opens BEP2, PRG1,
PRG2, BOD1a, BOD1b, PLN1 and HC2 in `docs/delivery/SESSIONS.md` (proposed below the "Proposed by DOC8" heading).
