# RV1 — independent correctness review of wave W14f

- **Scope:** `git diff 8ce1271..6a03c7f`, the whole W14f wave (SA1c, SE1, SE1b, SE1c, SF3c, FW1, FW2a, FW2b, FW3, SR3,
  FB1, FB2a, FB2b, SR5, SP1, SP1b, SR6, SR6b, SF2b, SF2c, SB2, SF3-A3, S21a). That is 490 files and about 50k lines; 114
  of the files are in `backend/`, `frontend/lib` and `contracts/`.
- **Session:** RV1 (cloud, D-040), branch `codex/rv1-code-review`, start `6a03c7f` (`origin/main`; `d5279e4` is an ancestor).
- **Method:**
  - I read every code path end to end, and drop any finding I could not trace.
  - Findings RV1-F01..F05 each have a failing reproduction in
    [`frontend/test/review/rv1_w14f_findings_test.dart`](../../../frontend/test/review/rv1_w14f_findings_test.dart),
    skipped so the suite stays green.
  - I ran each of them with its `skip` removed in this environment, and each fails on the reviewed `main` with the
    message quoted below.
  - The SQL findings are from reading the code only: this environment has no Supabase or Postgres.
- **What I looked for:** wrong behaviour, data loss, RLS and security holes, replay and idempotency bugs, races,
  broken RTL or localization, crashes, migrations that fail on a fresh database, vacuous tests, and mismatches
  between the contracts, the SQL and the Flutter code. I did not look at style or refactors.
- **No product code was changed.**

## Findings

| ID | Severity | Area | Summary | Repro | Fix owner |
|---|---|---|---|---|---|
| RV1-F01 | high | workout / auth | Signing out keeps an unsent free workout, and its replay lands in whichever account signs in next | test, fails | integration |
| RV1-F02 | medium | account deletion (SB2) | Leaving SET-12 by a tab while `delete_my_account` is in flight leaves the app signed in to the deleted account | test, fails | frontend |
| RV1-F03 | medium | feedback (FB2a/FB2b) | The "make the plan easier/harder" card cannot appear in the normal flow | test, fails | frontend |
| RV1-F04 | low | reminders (SR6b) | A pending snooze still fires after the user has trained that day | test, fails | frontend |
| RV1-F05 | low | reminders (SR6) | Saving an edit turns a switched-off reminder back on | test, fails | frontend |
| RV1-F06 | low | post-workout surfaces | After a restart, the same summary can show the paywall offer after it already showed the reminder offer | code trace | frontend |
| RV1-F07 | low | post-workout surfaces | A review-store future is not always awaited; a store error escapes the `try` meant to catch it | code trace | frontend |
| RV1-F08 | low | feedback replay | A second parked feedback document waits for the next app start when an earlier parked delivery is in flight | code trace | frontend |
| RV1-F09 | low | backend import (FW1) | A listing with no `sort_order` passes validation, so the dry run reports success and the real run raises 23502 | code trace | backend |
| RV1-F10 | low | backend (SA1c) | The new active-session exemption in `delete_idle_guests` never decides anything; T-146 passes without it | code trace | backend |
| RV1-F11 | low | contract (FB1) | Step 9 of `start_workout` compares the server's `created_at` with the device's `p_started_at`; clock skew drops a fresh adjustment | code trace | backend + coordinator (RFC-0004) |
| RV1-F12 | low | governance | The implemented order of post-workout surfaces (review > reminder > paywall) contradicts accepted RFC-0002 answer 7 | docs | coordinator |

There are no blockers. Nothing I found would make a migration fail on a fresh database, and I found no RLS hole.

## Details

### RV1-F01 (high): signing out keeps an unsent free workout, and its replay lands in the next account

**Evidence**
- `frontend/lib/features/auth/application/session_controller.dart:184`: `signOut()` only calls `_backend.signOut()` and
  sets `signedOut`. It never resets `activeWorkoutControllerProvider` or clears `workoutSessionStoreProvider`. Only
  account deletion does that, in `account_deletion_controller.dart` `wipeLocalAccountData`.
- `frontend/lib/features/profile/presentation/profile_screen.dart:159`: the Settings sign-out button has no gate for
  unsynced work.
- The stored `LocalWorkoutSession` does not record which user owns it.
- `frontend/lib/features/workout/application/active_workout_controller.dart:1568`: the flush replays
  `startFreeWorkout(clientSessionId: …)` under whoever is signed in at that moment.
- On the server, `start_free_workout` step 3 looks the id up by `(auth.uid(), client_session_id)`. A different user
  has no such row, so the server inserts a new session for that user. The set logs and the completion follow it.

**Failure scenario**
1. User A starts or finishes a free workout offline, so `startSynced` is false.
2. A signs out, and user B (or a new guest) signs in on the same device.
3. The in-memory and stored workout survive. The next flush, a retry or a cold start creates A's workout in B's
   account: B's history, totals, streak and weekly goal now include it.
4. A's parked feedback answers are also sent under B. The server rejects them with `FEEDBACK_INVALID` and they are
   dropped.

A programme workout fails safely here (`ENROLLMENT_NOT_FOUND`). Free workouts (FW2a) are what made this path
dangerous. It breaks ADR-0008's "no merge" between accounts and lets one user's activity show in another user's
history.

**Repro:** `RV1-F01 sign-out …`. After `signOut()` it expects `activeWorkoutControllerProvider` to be null and the
store to be empty. Today it fails with `Expected: null, Actual: <Instance of 'ActiveWorkout'>`.

**Suggested fix (integration, because it touches auth and workout):**
- On sign-out, either refuse while unsynced work exists or wipe the workout document the way deletion does.
- Separately, store the owner's user id in the document and refuse to replay it under a different user.

### RV1-F02 (medium): leaving the deletion screen by a tab while the delete is in flight leaves a deleted account signed in

**Evidence**
- `frontend/lib/app/router/app_router.dart:122/216`: `DeleteDataScreen` is inside the `ShellRoute`, so the
  `NavigationBar` stays tappable (`app_shell.dart:87`, `context.go`).
- `settings_screens.dart:578`: `PopScope(canPop: !busy)` blocks only back and pop.
- `settings_screens.dart:518`: the only fallback is `if (_deleted) …endDeletedSession`, and `_deleted` is true only
  in the `deleted` phase.
- `account_deletion_controller.dart:94`: the controller is auto-dispose. At `:83` it wipes and then sets `deleted`,
  but it never ends the session itself. Only `finish()` does that.

**Failure scenario**
1. The user confirms the deletion and taps Delete on a slow network.
2. While the spinner shows, they tap the Train tab.
3. The screen disposes with `_deleted == false`.
4. The server deletes the account and `SupabaseBackend.deleteMyAccount` removes the local auth session. The wipe
   still runs.
5. `SessionController` stays `signedIn` with the deleted profile. The router never returns to welcome, and every
   backend call fails `AUTH_REQUIRED` until the app restarts.

**Repro:** `RV1-F02 account deletion …`. It holds `deleteMyAccount` open, goes to Home, then releases it. Today it
fails with `Expected: SessionStatus.signedOut, Actual: SessionStatus.signedIn`. `backend.deletedAccounts == 1`
passes, so the deletion itself happened.

**Suggested fix (frontend, SB2):** end the session from the controller once the wipe is done whenever no screen is
listening, or keep the provider alive for the length of `delete()`. Also hide or disable the shell's tabs while
`deleting`.

### RV1-F03 (medium): the RFC-0004 §D.4 suggestion card cannot appear in the normal flow

**Evidence**
- `frontend/lib/features/workout/presentation/workout_screens.dart:2263`: the card mounts on the summary as soon as
  the phase is `completed`. That is the same moment `SessionFeelCard` asks for this session's rating.
- `feedback_suggestion.dart:80`: `feedbackSuggestionProvider` reads sessions and feedback rows once. Nothing in `lib`
  invalidates it after `rateFeel`.
- `feedback_suggestion.dart:63`: the rule starts from the newest completed session,
  `final latest = feelBySessionId[completed.first.id]; if (latest == null …) return null;`. On the summary, the newest
  session is always the current one, which is still unrated.

**Failure scenario**
1. Workouts 1 and 2 are each rated *too hard*.
2. On workout 2's summary the provider ran before the rating, and the result is cached, so there is no card.
3. On workout 3's summary (the "next result screen" of §D.4), workout 3 is unrated, so the rule returns null again.
4. The card only appears if the rating lands before the read, which in practice means a slow completion sync.

The FB2a/FB2b widget tests mount the card against sessions that are all rated already, so they never see this.

**Repro:** `RV1-F03 feedback suggestion …`. Two *too hard* sessions, then a third completed one; the provider is read
on the third summary. Today it fails with `Expected: SuggestionDirection.easier, Actual: <null>`. As a control
(run, not committed): rating the third session and invalidating the provider gives `easier`, so the data is there
and the rule's starting point is what is wrong.

**Suggested fix (frontend):** evaluate only the rated sessions before the current one, or skip the current one while
it is unrated. Also re-read after `rateFeel` is answered.

### RV1-F04 (low): a pending snooze still fires after the user trains that day

**Evidence:** `frontend/lib/features/reminders/application/reminders_controller.dart:297`:
`if (id == snoozeNotificationId && plan.isNotEmpty) continue;`. `recordCompletion` sets `lastTrainedOn = today`, and
the planner drops today's occurrences, but it keeps snooze 11000 whenever any future occurrence exists. RFC-0002
says `lastTrainedOn` exists to drop the rest of today's reminders once the user has trained.

**Failure scenario**
1. At 18:00 the user taps "Remind me in 30 min".
2. They finish a workout at 18:20.
3. At 18:30 they are still told "today's session is ready".

**Repro:** `RV1-F04 …` (Riyadh clock, 18:00, then 18:20). Today it fails with `Expected: false, Actual: <true>`.

**Suggested fix:** cancel 11000 in `recordCompletion`, or whenever its local date is `lastTrainedOn`.

### RV1-F05 (low): saving an edit turns a switched-off reminder back on

**Evidence:** `frontend/lib/features/reminders/presentation/reminder_screens.dart:666-670` builds
`Reminder(id:, minuteOfDay:, weekdays:)` without `enabled`, which defaults to `true` (`reminder.dart`).

**Failure scenario:** the user switches r1 off, then opens it only to change the time and saves. r1 is on again and
notifications are scheduled. The per-day cap can also now refuse the save ("Sunday already has three reminders")
because it counts a reminder the user meant to keep off.

**Repro:** `RV1-F05 …`. Today it fails with `Expected: false, Actual: <true>`.

**Suggested fix:** `enabled: _existing?.enabled ?? true`.

### RV1-F06 (low): after a restart, one summary can show the reminder offer and then the paywall offer

**Evidence**
- `paywall_offer_controller.dart:75` (`_seenSummaries`) and `reminder_offer_controller.dart:25` (`_decided`) live in
  memory only.
- After a restart, Home's pending-sync card reopens the restored summary (`home_screen.dart:791`).
- The reminder gate then answers "not mine", because `offerShown` is persisted. The paywall gate
  (`paywall_offer_controller.dart:100-110`) then shows its offer if the account has 3 or more server completions.

**Failure scenario:** a returning user on a new device sees the reminder card on a summary, kills the app, and reopens
the same summary from Home. Now it shows the paywall offer. That is two asks for one completion, against SP1b-D01.

**Suggested fix:** persist which summary (client session id) claimed a surface.

### RV1-F07 (low): a review-store error escapes the `try` meant to catch it

**Evidence:** `paywall_offer_controller.dart:90-93` reads:

```dart
final askedBefore = ref.read(reviewPromptStoreProvider).hasAsked();
...
try {
  reviewTakesSummary = !askedThisRun && !await askedBefore;
} on Object { ... }
```

When `askedThisRun` is true, `&&` short-circuits and the future is never awaited. If `SharedPreferences` rejects, the
error goes to the zone as an uncaught async error instead of the "unreadable store" branch. That means crash
reporting in production and a failed test in a `testWidgets` body.

**Suggested fix:** create the future only when it is needed.

### RV1-F08 (low): a second parked feedback document can wait until the next app start

**Evidence:** `active_workout_controller.dart:1412`, `return _parkedDelivery ??= () async {…}`, returns the delivery
already in flight for an older parked document. That delivery then exits at `:1418`
(`stored.clientSessionId != parked.clientSessionId`) without sending the newer document.

**Failure scenario:** document P0's delivery hangs on a slow request. Meanwhile the user finishes and rates another
workout, then taps Done, which parks P1. P1 is not sent until the next cold start or the next workout. Nothing is
lost, only delayed.

**Suggested fix:** after the running delivery finishes, re-check the stored document and deliver it if it is a
different parked one.

### RV1-F09 (low): the listing import accepts an entry with no `sort_order`

**Evidence:** `backend/supabase/migrations/20261021180001_free_workouts.sql:459-461`:

```sql
or jsonb_typeof(e -> 'sort_order') <> 'number'
or (e ->> 'sort_order') !~ '^[0-9]{1,4}$'
or (e ->> 'sort_order')::integer < 1
```

If the key is missing, all three terms are NULL. The `OR` chain is then NULL rather than true, so the entry is not
flagged as malformed.

**Failure scenario:** `{"workout":"full-body-a","focus":"core","difficulty":"beginner"}` gets `created`/`updated`
from `p_dry_run = true`. The real run then raises `23502` (not-null `sort_order`) instead of `CONTENT_IMPORT_INVALID`.
The transaction rolls back, so no data is corrupted, but the dry run on the trusted admin path is wrong. T-161 has no
missing-key case.

**Suggested fix:** a corrective migration that redefines the function with
`coalesce(jsonb_typeof(e -> 'sort_order'), 'null') <> 'number'`, plus a pgTAP case.

### RV1-F10 (low): the guest-cleanup active-session exemption is dead code, and its test passes without it

**Evidence:** `20261021090003_guest_cleanup_active_window.sql:51` already counts `w.started_at` (and `updated_at`) as
activity, so it is subject to the idle window of at least 30 days. The exemption at `:58`
(`a.started_at + interval '24 hours' > p_now`) can therefore only match a guest who is already not idle. Removing it
changes no result.

`backend/supabase/tests/database/1100_guest_identity.sql:248-262` (T-146, `v_mid_workout_recent`) starts the session
one hour before the clock, so the guest is kept by the activity check alone.

**Impact:** there is no wrong result today. A later edit that narrows the activity check would silently remove the
protection for mid-workout guests, and the test would still pass.

**Suggested fix (backend):** drop the clause and say so, or add a case where the active session is the only activity.

### RV1-F11 (low): the adjustment level lookup in `start_workout` compares server time with device time

**Evidence:** `20261021210001_session_feedback_adaptation.sql:522`, `a.created_at <= p_started_at`.
- `created_at` is the server's `now()`.
- `p_started_at` is the device clock (`active_workout_controller.dart` `_start`, `_clock.now()`).
- The code matches rpc-workout-runtime 1.2.0 step 9 exactly, so this is a gap in the contract, not a code slip.

**Failure scenario:**
1. A device whose clock is N seconds slow applies "make it easier" online. The client never queues it (§C.3).
2. It starts the next workout within N seconds.
3. The server snapshots level 0, while the client predicted level −1. The server wins, and the targets jump back.

Adjusting and starting straight away is the natural path from the suggestion card's preview.

**Suggested fix:** an RFC-0004 or contract decision, for example a tolerance window, or accepting the client's
`last seen adjustment_id`. Owners: backend and the coordinator.

### RV1-F12 (low, governance): the post-workout order contradicts accepted RFC-0002

**Evidence**
- RFC-0002 is Accepted. Its line 188 and its decision text, answer 7 (line 301), order the summary as guest
  save-progress, then the reminder card, then the review on the next completed workout.
- The code and `UI_CONTRACT.md:157` implement review > reminder > paywall (SP1b-D01, SR6b), which is also the rule
  in the RV1 brief.
- The override is recorded only in a handoff, `SR6-reminders.md:118` (SR6-D02). Under AGENTS.md's source-of-truth
  order, an accepted RFC (rank 2) outranks the UI contract (4) and handoffs (6), so the documents disagree.

**Suggested fix (coordinator):** add an amendment note to RFC-0002 answer 7, or the decisions log entry, recording
review > reminder > paywall.

## Checked and dropped

- **`delete_my_account` cascades:**
  - Every FK into `auth.users` is `on delete cascade`, and no delete-blocking trigger exists.
  - The function deletes only `auth.uid()`, and the confirmation token is checked before anything is deleted.
  - A retry answers `AUTH_REQUIRED`, as the contract says.
  - No storage object is owned by a user.
- **Local wipe after deletion:**
  - Every app-owned preference key starts with `azm.`, and the sweep keeps only locale and theme.
  - Reminders are cancelled through `clearAll`, including the snooze.
  - The workout controller is invalidated before its store is cleared, and its flush re-reads `state` after each
    await, so nothing is written back.
- **Founders' trigger:**
  - ADR-0009 sets a time window, not a counter, so there is no cap to race.
  - The unique `(source_type, source_reference, entitlement_id)` key plus `on conflict do nothing` makes the trigger
    and the reconciliation idempotent together.
  - A trigger error can never fail a sign-up.
  - A deleted account loses its grant by cascade, as ADR-0010 intends.
- **`start_workout` / `start_free_workout` redefinitions:** every earlier step is kept. Null-safe `is distinct from`
  is used in both the replay and the `unique_violation` paths. A replay returns before step 9, so nothing is scaled
  twice. The scaling arithmetic (round half up, clamps, `target_max >= target_min`, warmup/cooldown/distance exempt)
  matches RFC-0004 §C.5.
- **`adjust_program_difficulty`:** the enrolment row is locked `for update`, so sequence numbers cannot race, and the
  same-id replay is covered by the unique key.
- **`session_feedback`:**
  - RLS and the validation trigger refuse another user's session.
  - `user_id` is set by the server, and there is no delete grant.
  - The mock agrees with the SQL on feel-only-on-completed.
- **Fresh-database ordering:** no forward references, no duplicate policies, and no public overloads left callable.
  The PUBLIC-execute revoke sweep runs after the new functions are created.
- **D-033 abandon rule:** the zero-completed-sets check in `_beginCompletion` matches UI_CONTRACT on every path,
  including the empty plan.
- **Substitution:** `substitutionsOf` rebuilds the substitutions from the stored plan, so a replay or resume sends
  what the first attempt sent.
- **Reminder scheduler:**
  - ISO weekday mapping and the Saturday-first locale are correct.
  - DST gaps and repeated hours are resolved.
  - Ids are 10000–10055 plus 11000, at most 57 pending, under the iOS limit of 64.
  - Rescheduling after a reboot is configured.
  - The 23:00–05:00 snooze guard is correct.
  - Text is in the in-app language at schedule time.
- **Localization:** the `en` and `ar` ARB files have the same keys. I found no hard-coded user-visible string in the
  new screens.
- **Vacuous tests:** every `throwsA` in the diff is synchronous or behind `await expectLater`. The golden
  `capture()` helpers are awaited. The `findsNothing` ordering checks have a `findsOneWidget` control.
