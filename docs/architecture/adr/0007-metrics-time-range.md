# ADR-0007: a time range for the progress metrics

- Status: **Accepted (owner, 2026-09-09) — Option A: no time-range selector for the MVP.**
  No launch user has enough history for a range to say anything the lifetime totals do not; a new
  install starts empty. Option B stays the correct shape if the product answer ever changes, and
  must then carry the `(user_id, finished_local_date)` index in the same migration (S17-D04
  recorded that the column is indexed in no position). Option C was rejected outright: a
  client-side aggregate would give two numbers for one fact, which is the exact mock/server
  divergence class this project has already fixed three times.
- Date: 2026-09-09
- Owners: product owner (decision); data/backend owner (contract and implementation); frontend
  (UI-14)

## Context

`docs/design/UI_CONTRACT.md`'s UI-14 (RPT-01, Figma `17:2`) shows a time-range selector above the
progress figures — week / month / all time — and a distinct "not enough data yet" state. Neither is
built. S16 recorded why, and the reason has not changed:
[`contracts/backend/metrics.v1.md`](../../../contracts/backend/metrics.v1.md) 1.0.0 offers exactly
two windows and no way to ask for a third.

| Object | Window it answers | Can it answer another? |
|---|---|---|
| `metrics_totals` | lifetime, every session the caller has ever had | no — the window is inlined in the view's own scalar subqueries |
| `metrics_weekly_goal` | the current ISO week in the caller's profile timezone | no — `week_start` is `date_trunc('week', local_today)` |
| `metrics_program_progress` | one enrollment's whole life | not a time window at all |
| `metrics_current_streak()` | the current unbroken run | not a time window at all |

A view takes no parameters, so "totals for the last 30 days" is not expressible against today's
contract. PostgREST cannot filter it either: `metrics_totals` returns one already-aggregated row,
so a `finished_local_date=gte.…` filter has nothing to apply to.

This is a **contract change of the kind `metrics.v1.md`'s own compatibility rule reserves for an
RFC**: adding a new metrics object is a minor bump, but the three candidate shapes below differ in
whether they add an object, change one, or change what a client is allowed to read, and the choice
is driven by a product question rather than a technical one. S18 is an integration session and
declines to make it alone.

The device pass in S18 confirmed the surface is otherwise correct against real data: the lifetime
totals, the weekly goal, the per-program progress and the streak all reconcile exactly with raw
`workout_sessions`/`set_logs` aggregates. Nothing here is a defect; it is unbuilt designed scope.

## Decision required

**Does a launch user need to see their figures for a chosen period, or is "lifetime plus this
week" enough for the MVP?** Everything below follows from that answer.

Two sub-questions the owner should answer at the same time:

1. **Which ranges?** The frame shows three chips. Fixed ranges (this week / this month / all time)
   are materially cheaper than an arbitrary date picker, and no other screen needs an arbitrary one.
2. **What is "not enough data"?** UI-14's separate empty state needs a rule — for example fewer
   than two completed sessions in the selected range. Today the zero state doubles as it, which S16
   recorded as a simplification, not a defect.

## Options

### A. Do nothing for the MVP (no contract change)

Keep the lifetime totals and the current week. Record the range selector as post-MVP scope in
`SESSIONS.md`, next to WKO-11/WKO-17.

- Cost: none. Risk: the shipped UI-14 does not match its own Figma frame, which S19/S20 will see.
- Honest position, since no launch user has enough history for a range selector to say anything
  the lifetime totals do not — a new install starts empty.

### B. A parameterized RPC, `metrics_totals_range(p_from date, p_to date)` (recommended shape *if*
the answer to the product question is yes)

One `security invoker` `plpgsql` function returning the same seven columns as `metrics_totals`,
bounded by `finished_local_date` for the session-level counters and by the owning session's
`finished_local_date` for the set-level ones.

- Keeps `P-005` intact: `security invoker`, so the count of `security definer` functions in
  `public` stays at exactly six, the same way `metrics_current_streak()` does.
- Keeps `metrics_totals` untouched, so S16's screen and every existing test keep working; the
  range view is additive. `metrics.v1.md` goes to 1.1.0.
- Needs the caller's own timezone for "this month", which the function already has via
  `profiles.timezone` — the same rule `metrics_weekly_goal` uses, now covered by `T-138`.
- Needs an index. `S17-D04` recorded that `finished_local_date` is covered by **no** index in any
  position; a lifetime aggregate scans the caller's sessions once, which is fine at MVP volumes, but
  a range query invited from a UI control is called on every chip tap. `(user_id,
  finished_local_date)` should land in the same migration.

### C. Expose the rows and let the client aggregate

Drop the idea of a server-side range and have UI-14 aggregate the history the client already reads
(`data-access.v1.md` 1.0.5's whole-history read, which S18 added for UI-13).

- No new backend object at all, and the client already holds every completed session's
  `finished_local_date`.
- But the history read does not carry `set_logs`, so reps and volume would need the heavier
  `session_exercises`/`set_logs` embed for every session in the range, and the client would then
  re-implement the per-set formula `private.session_totals()` owns. That is exactly the mock/server
  divergence class S16's streak bug came from and S18 spent this session closing.
- Rejected on that ground unless the owner wants only session counts and active time in the range.

## Consequences if B is chosen

- `metrics.v1.md` 1.1.0, additive; one forward migration adding the function, its grant and the
  index; pgTAP rows for the boundary cases (a session exactly on `p_from`, a session in an
  `active` session's range, an empty range, `p_from > p_to`), and `MockBackend` must reproduce the
  same formula or the divergence returns.
- Frontend: one new read method, a range control on UI-14, and the "not enough data" rule from the
  product answer above.
- Estimated at a small backend session plus a small frontend one; it does not belong inside S19 or
  S20, which are audit and QA.

## Consequences if A is chosen

- `SESSIONS.md` gains a post-MVP backlog row, and S19/S20 are told the gap is a decision, not an
  omission. No code changes.
