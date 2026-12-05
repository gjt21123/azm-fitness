# RFC-0006: Health Connect workout writes

- Status: **Accepted** 2026-10-23 by the coordinator under the owner's delegation (D-047), recommended answers Q-1..Q-15; Q-9, Q-11 and Q-14 are confirmed at S21 (Play Console, legal review)
- Proposed: 2026-10-23 (DOC4)
- Amendment: [A1](RFC-0006-A1-health-connect-body-metrics.md), weight and height read and write and partial
  sessions (DOC8, **Accepted** 2026-10-29, D-057); it replaces Q-12 and §A.3/§B.3's "no reads, workouts only"
- Amendment note: §C.3 step 1, the onboarding offer (2026-10-29, D-054 / ONB2-C02; note after §C.3)
- Author/owner: DOC4 docs session. The product owner is accountable (decision D-045).
- Reviewers:
  - frontend owner: the Android platform channel, the outbox, the manifest entries, the Settings and result
    rows (§C–§G, §J);
  - privacy reviewer and the external legal review (PDPL): §B.4 (calorie honesty), §F (deletion), §I (notice and
    Data Safety), the questions marked *legal* in the last section;
  - release owner (S21): the Play Console declarations in §H;
  - the owner accepts.
- Deadline: before HC1 starts (SESSIONS row HC1 waits for this RFC to be `Accepted`), and before the first Play
  upload that carries a Health Connect permission (§H).
- Affected sessions/modules:
  - frontend only: a new `features/health_connect` module, a small Kotlin platform channel and a privacy-policy
    rationale activity in the Android runner, the Android manifest and Gradle file (`minSdk`), the Settings list,
    the workout result screen, the account-deletion (SET-12), reset (SET-10) and health-notice withdrawal flows;
  - documents changed at implementation, not here: `OVERVIEW.md` (dependency), `THREAT_MODEL.md`,
    `SECURITY_AND_PRIVACY.md`, `UI_CONTRACT.md`, `release/play-data-safety.md`,
    `release/privacy-notice-delta.md`, `docs/runbooks/RELEASE_ANDROID.md`;
  - **no backend, schema, RLS, RPC or `contracts/` change.**
  - It builds on D-045, D-033 (zero-set workouts are abandoned), D-041 (18+), D-043/D-044 (parity, free first
    version), ADR-0004 (online-first with active-workout recovery), ADR-0010 (account deletion), RFC-0002 (the
    device-local feature pattern this RFC copies) and RFC-0005 (health-notice withdrawal, reset progress).

**This document is an engineering proposal, not legal advice.** Facts about Android, Health Connect and Google
Play were read from the official pages listed in §L on **2026-10-23**; where a page could not be read or did
not state a fact, the text says so and HC1 re-verifies it.

## Problem and non-goals

Sections A–L are referred to as §A..§L. The template's sections map onto them: problem (A), proposed design
(B records, C permissions, D when, E offline and retry, F deletion, G UI, H Play, I notice and Data Safety,
J dependency, K iOS), sources (L); security, alternatives, rollout, tests and open questions follow the
template headings.

### A. Problem

#### A.1 Evidence

- **D-045 (owner, 2026-10-23):** "AZM writes completed workouts (exercise sessions, active time, calories
  estimate) to Android Health Connect with the user's explicit permission, like the design reference's health
  sync (gap G-29)."
- **The design reference** (the private design captures): F15, the result page, has a "Sync to
  Google Fit" switch under weight and BMI (screen `d057`); F26, Settings, has "Sync to Google Fit" and "Sync to
  Health Connect" switches (`d077`), syncing weight, height, calories and workouts. Its static analysis lists
  an exported `GoogleHealthService` (§11 of the analysis). Its connection flow was not exercised (`NOT_RUN`, it
  needs a Google account and the Health Connect app).
- **Google Fit is not an option.** Every Health Connect developer page read for this RFC carries the banner
  "Google Fit APIs will be supported until the end of 2026" with a migration guide to Health Connect. AZM
  launches after that window opens and must not build on Google Fit.
- **AZM today:** nothing leaves AZM for another health app. A completed workout is stored on AZM's server
  (`workout_sessions`, `set_logs`) and shown in AZM's own history and progress only.

#### A.2 Problem

A user who tracks fitness across apps (a watch app, a step counter, a general health dashboard) cannot see
AZM's workouts there. The owner wants AZM to contribute them to the device's shared health store, with the
user's permission, without AZM reading anything back and without a new server-side data flow.

#### A.3 Non-goals

- **No reads.** AZM requests no `READ_*` Health Connect permission, no background-read permission and no
  history permission. It never imports steps, weight, heart rate or other apps' workouts (Q-12).
- **No Google Fit**, no Samsung Health SDK, no Fitbit Web API, no server-to-server sync. Health Connect is the
  only target on Android.
- **No new server data.** No profile column, table, RPC or contract records whether a user syncs; the switch is
  device state, like reminders (RFC-0002 §2).
- **Workouts only.** No weight, height or BMI records, even though the design reference syncs them (§B.3, Q-12).
- **No per-exercise segments, laps, routes, heart rate, RPE or notes** in HC1 (§B.2, Q-13).
- **No backfill** of workouts completed before the user turned the switch on (Q-5).
- **No background work.** No `WorkManager` job, no foreground service; writes happen while AZM is open (§E).
- **No iOS in HC1.** Apple Health is a later mirror under its own session (§K).
- **No analytics** about who syncs (D-009).

## User and system impact

- **User:** one switch, "Sync to Health Connect", in Settings and on the workout result screen (the reference's
  two entry points). Turning it on shows AZM's explanation, then Health Connect's own permission screen. After
  that, each **completed** workout appears in Health Connect as an exercise session with its title, start and
  end, and, when the user has entered a body weight, an **estimated** active-calorie record. Turning the switch
  off disconnects AZM in Health Connect. Deleting the account, resetting progress or withdrawing the health
  notice offers to remove AZM's records from Health Connect on this phone.
- **System:** one Jetpack dependency (`androidx.health.connect:connect-client`, §J), about two hundred lines of
  Kotlin in the Android runner, a Dart module with a fake for tests, two health permissions, a `<queries>`
  entry and an exported rationale activity in the manifest, and `minSdk` 24 → 26. No network call, no server
  cost, no migration. Writes are local IPC calls to the Health Connect service on the device.

## Proposed design

### B. What AZM writes

#### B.1 Records

Per completed workout, at most **two** records, written in one `insertRecords` call (the reference says
"Insertion of multiple records is executed in a transaction - if one fails, none is inserted",
`HealthConnectClient.insertRecords`):

| Record (Jetpack class) | Permission | Written when | Fields AZM sets |
|---|---|---|---|
| `ExerciseSessionRecord` | `android.permission.health.WRITE_EXERCISE` | every confirmed completed workout (§D) | `startTime`, `startZoneOffset`, `endTime`, `endZoneOffset`, `exerciseType`, `title`, `metadata`; `notes`, `segments`, `laps`, `exerciseRoute`, `plannedExerciseSessionId` left empty (`rateOfPerceivedExertion` exists only in the 1.2.0-alpha06 constructor and is not used) |
| `ActiveCaloriesBurnedRecord` | `android.permission.health.WRITE_ACTIVE_CALORIES_BURNED` | the same workout, **only** when the estimate in §B.4 has an input weight and the permission is granted | `startTime`, `startZoneOffset`, `endTime`, `endZoneOffset`, `energy` (kilocalories), `metadata` |

The Jetpack reference defines `ActiveCaloriesBurnedRecord` as "the estimated active energy burned by the user
(in kilocalories), excluding basal metabolic rate (BMR)", with `energy` "Required field. Valid range:
0-10000". AZM writes **active**, never `TotalCaloriesBurnedRecord`, because AZM's estimate excludes resting
energy (§B.4) and a total would claim a BMR AZM does not know.

#### B.2 Field mapping

| Health Connect field | AZM source | Rule |
|---|---|---|
| `startTime` | the local session's `startedAt` (the same client instant `start_workout`/`start_free_workout` stored as `workout_sessions.started_at`) | UTC instant |
| `endTime` | the completion's `finishedAt` (stored as `finished_at`; capped at `started_at + 24 h` by the client and the server, S14-D07) | must be after `startTime`; if not, nothing is written and the entry is dropped with a debug-only log (it cannot happen with a server-accepted session) |
| `startZoneOffset`, `endZoneOffset` | the device's offset for each instant at write time (`ZoneId.systemDefault().rules.getOffset(instant)`) | the reference says these "help history aggregations results stay consistent should user travel"; the `health` plugin passes `null` here (§J) |
| `exerciseType` | constant `ExerciseSessionRecord.EXERCISE_TYPE_CALISTHENICS` (13) | every AZM workout is a home bodyweight session (Q-3); the reference also lists `EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING` (36), `EXERCISE_TYPE_STRENGTH_TRAINING` (70), `EXERCISE_TYPE_STRETCHING` (71) and `EXERCISE_TYPE_OTHER_WORKOUT` (0) for a later content-driven mapping |
| `title` | the workout title the session captured at start (`WorkoutPlan.title`, from the release translation in the in-app language) | absent title → "AZM workout" / «تمرين عزم» from the ARB file (Q-4) |
| `metadata` | `Metadata.activelyRecorded(clientRecordId, clientRecordVersion = 1, device)` | "the user initiated the start or end of the recording session on a device" (metadata guide); `device = Device(type = Device.TYPE_PHONE, manufacturer = Build.MANUFACTURER, model = Build.MODEL)` — the metadata guide says a device type is required for actively recorded data and asks for manufacturer and model "if known"; this information stays in the on-device store |
| `clientRecordId` | `azm-session-<client_session_id>` for the session, `azm-kcal-<client_session_id>` for calories | §E.3: the upsert key that makes every retry harmless |

**Active time.** D-045 names "active time". Health Connect derives a session's length from `startTime` and
`endTime`, so readers will show the wall-clock span, pauses and rests included. AZM's own active time
(`workout_sessions.active_duration_seconds`, pauses excluded) feeds the calorie estimate but is not written as
its own value: the only way to express pauses is `ExerciseSegment` with `EXERCISE_SEGMENT_TYPE_PAUSE` (39), and
the local workout document keeps only the accumulated active seconds (`accumulatedActiveSeconds`), not the pause
intervals. Recording pause intervals and writing pause segments is the bounded follow-up HC2 (Q-13). HC1 never
shortens `endTime` to fake an active duration: the timestamps stay true.

#### B.3 What AZM never writes or reads

- No body weight, height or BMI (`WeightRecord`, `HeightRecord`), although RP3/BEP1 add weight and BMI to AZM.
  Writing them would add two permissions, two Play justifications and a second data category to disclose; the
  owner's decision names workouts only. A later RFC amendment may add them (Q-12).
- No `TotalCaloriesBurnedRecord`, `StepsRecord`, `DistanceRecord`, `HeartRateRecord`, `ExerciseRoute`.
- No reads of any kind (§A.3), so Health Connect's read-history and background-read rules do not apply.
- No free text from the user: the title comes from AZM's published content.

#### B.4 The calorie estimate and its honesty

**Method (one pure function, shared with the result screen).**

```text
activeKcal = round( (MET − 1) × weightKg × activeSeconds / 3600 )
```

- **MET:** 3.8, the 2024 Adult Compendium of Physical Activities value for code **02022** "Calisthenics (e.g.,
  pushups, sit ups, pull-ups, lunges), moderate effort" (pacompendium.com, Conditioning Exercise; Herrmann et
  al., *J Sport Health Sci* 2024;13(1):6–12, doi:10.1016/j.jshs.2023.10.010). Neighbouring codes, kept for a
  later per-workout mapping: 02024 light calisthenics 2.8, 02020 vigorous calisthenics 7.5, 02032 circuit
  training with body-weight exercises 6.0, 02210 moderate high-intensity interval exercise 7.0, 02101 mild
  stretching 2.3. One value for every AZM workout is the MVP choice (Q-2): AZM's content carries no intensity
  class today, and a per-workout MET would need a content field (RFC-0001 successor or CNT1).
- **Minus 1 MET:** by the usual convention 1 MET is the resting rate (about 3.5 mL O₂·kg⁻¹·min⁻¹, roughly
  1 kcal·kg⁻¹·h⁻¹). Subtracting it gives a **net** figure that matches Health Connect's "excluding BMR"
  definition. The Compendium page read here does not state the formula; the convention is the author's and the
  reviewer confirms it. Resting metabolic rate and BMR are not identical; the difference is small against the
  error below and is named in the copy rule.
- **activeSeconds:** the session's `active_duration_seconds` (pauses excluded, rests between sets included),
  the value AZM already stores and the server bounds (0–86 400, at most elapsed + 60 s).
- **weightKg:** the most recent body weight **the user entered** in AZM (the weight entry RP3/RP5 add and BEP1
  stores in `body_measurements`). **No default weight, no estimate from height or gender.** No weight → no
  calorie record; the session record is still written (Q-2). Guests cannot store `body_measurements`
  (ADR-0008 restrictive policy), so a guest's sessions are written without calories unless RP3 gives guests a
  device-local weight, in which case that value is the input.
- **Rounding and bounds:** whole kilocalories; a result below 1 writes no calorie record; above 10 000 (the
  record's valid range) is impossible within the 24-hour cap at plausible weights and is clamped defensively.
- **Example:** 70 kg, 25 minutes active: (3.8 − 1) × 70 × 1500 / 3600 = 81.7 → **82 kcal**.

**Honesty rules.**

1. **It is an estimate and every surface says so.** The result screen shows "≈ 82 kcal (estimate)" / «≈ ٨٢
   سعرة (تقديرية)»; the explanation screen (§G.3) says the calories are estimated from the workout's length and
   the user's weight. No copy calls them "burned" without "estimated".
2. **The error is large and stated plainly.** Compendium values are averages measured on groups of adults aged
   19–59 (the 2024 update removed data from people ≥ 60); they do not know the user's fitness, body composition,
   effort, form or rest discipline, and AZM has no heart rate. AZM does not claim a percentage accuracy (no
   source read here gives one for this use).
3. **No invented inputs.** No default weight; no calories from a weight the user did not give.
4. **One number everywhere.** The result screen (RP3), AZM's own history and Health Connect show the same
   `activeKcal` from the same function and inputs, so no surface contradicts another.
5. **Health Connect cannot carry the word "estimate".** The record has no estimate flag; the metadata says the
   session was actively recorded on a phone, which is true of the session, and AZM writes no device sensor
   claim. Apple's guideline 5.1.3(ii) ("Apps must not write false or inaccurate data into HealthKit or any
   other medical research or health management apps") is the bar this RFC applies on Android too: a missing
   weight means a missing record, never a guessed one.
6. **Feeling rating is not an input.** The post-workout "too easy / just right / too hard" answer
   (`session_feedback`) does not change the MET in HC1; mapping it to light/moderate/vigorous is tempting but
   unvalidated (Q-2).

### C. Availability and permissions

#### C.1 Platform matrix

| Device | Health Connect | AZM behaviour |
|---|---|---|
| Android 14+ (API 34+) | "part of the Android Framework", accessed in Settings → Security & Privacy → Privacy → Health Connect; "you cannot uninstall it" | switch available |
| Android 9–13 (API 28–33) | a Play Store app, package `com.google.android.apps.healthdata`; may be missing or outdated | switch available; if `getSdkStatus` is `SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED`, the row says "Install or update Health Connect" and opens the Play Store page |
| Android 8 (API 26–27) | the SDK supports API 26 but "the Health Connect app is compatible only with Android 9 (API level 28) or higher" | `SDK_UNAVAILABLE`: the rows are hidden ("Apps should hide any integration points to Health Connect in this case", `getSdkStatus` reference) |
| Android 7 and lower | — | AZM no longer installs (§C.3, `minSdk` 26) |
| Work profile | "Health Connect is not supported on devices with work profiles … no data will be written" (availability page) | treated as unavailable when the SDK says so; otherwise a failed write stays in the outbox and the row shows the error state |
| No Google Play services | "requires … Android 9 (API 28) or higher with Google Play services installed" | `SDK_UNAVAILABLE`: hidden |

`getSdkStatus` returns `SDK_AVAILABLE` (3), `SDK_UNAVAILABLE` (1) or `SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED`
(2) (`HealthConnectClient` reference). AZM reads it at app start, on resume and before every write.

#### C.2 Manifest (HC1)

All from the "Get started" guide:

- `<uses-permission android:name="android.permission.health.WRITE_EXERCISE"/>` and
  `<uses-permission android:name="android.permission.health.WRITE_ACTIVE_CALORIES_BURNED"/>`. Nothing else
  health-related: no `READ_*`, no `READ_HEALTH_DATA_IN_BACKGROUND`, no `WRITE_EXERCISE_ROUTE`,
  `WRITE_TOTAL_CALORIES_BURNED` or `WRITE_PLANNED_EXERCISE`. "The permissions should match the data types
  declared in the Play Console."
- `<queries><package android:name="com.google.android.apps.healthdata"/></queries>`, "so the app can check
  whether Health Connect is installed".
- **The privacy-policy rationale entry points.** The manifest "needs to have an Activity that displays your
  app's privacy policy"; it is opened by the privacy-policy link on Health Connect's permission screen, and
  "The activity must display the same privacy policy you provide for your app in the Google Play Console":
  - Android 13 and lower: an activity with the intent filter
    `androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE`, `android:exported="true"` (required for Health
    Connect to start it);
  - Android 14+: an `activity-alias` with action `android.intent.action.VIEW_PERMISSION_USAGE`, category
    `android.intent.category.HEALTH_PERMISSIONS`, `android:exported="true"` and
    `android:permission="android.permission.START_VIEW_PERMISSION_USAGE"`, targeting the same activity.
  - AZM's activity, `HealthPermissionsRationaleActivity`, is a few lines of Kotlin that open the **hosted
    privacy-policy URL** (the same URL entered in Play Console) with `ACTION_VIEW` and finish. It reads nothing
    from the incoming intent, has no deep-link filter and starts no Flutter route (TM-38). The URL comes from a
    Gradle-injected resource value; while it is a placeholder, the Health Connect feature flag stays off in
    release builds (§H.3, Q-11).
- `minSdk` raised from Flutter's default **24** (Flutter 3.47.2 `FlutterExtension.minSdkVersion`) to **26**,
  the SDK's minimum (Q-8). `compileSdk` stays at Flutter's 36, which `connect-client` 1.1.0 requires
  ("`connect-client` 1.1.0 and later require `compileSdk = 36` and AGP 8.9.1 or higher"; AZM has AGP 9.1.0).
- HC1 lists the **merged** release manifest in its handoff (the library may merge its own entries) and asserts
  the health permissions are exactly the two above.

#### C.3 Permission flow

1. **Entry:** the user flips "Sync to Health Connect" on (Settings or the result screen). Nothing is ever
   requested without that action; nothing is offered during onboarding or a workout.
2. **AZM's explanation (prominent disclosure, §G.3)**, before any system screen: what is written, when, that
   AZM reads nothing, that other apps the user allows in Health Connect can see it, that calories are
   estimates, and how to turn it off. Buttons "Continue" and "Not now". "Not now" leaves the switch off.
3. **Availability:** `SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED` → the Play Store page for
   `com.google.android.apps.healthdata` (Health Connect test case 02-01 asks apps to "directly load the Health
   Connect page in the Google Play store"); the switch stays off until the user returns with Health Connect
   available.
4. **Health Connect's permission screen:** `PermissionController.createRequestPermissionResultContract()` with
   the two write permissions. AZM's `MainActivity` is a plain `FlutterActivity`, not a `ComponentActivity`, so
   the channel uses the contract's `createIntent` with `startActivityForResult` and `parseResult` in an
   `ActivityResultListener` registered through the plugin binding. If that proves unworkable on a device,
   switching `MainActivity` to `FlutterFragmentActivity` is the recorded fallback (it is what the `health`
   plugin requires, §J).
5. **Result:**
   - both granted → switch on, state "On";
   - exercise granted, calories denied → switch on, the row says "Calories not shared"; sessions are written
     without calorie records;
   - exercise denied (calories alone is useless) → switch off; the row offers "Open Health Connect";
   - **cancelled twice in a row:** Health Connect's permissions guide says that after two cancels "users need to
     re-enable permissions from within the Health Connect Settings menu"; AZM shows the "insufficient access"
     panel with "Open Health Connect" (`HealthConnectClient.getHealthConnectManageDataIntent`, or
     `ACTION_HEALTH_CONNECT_SETTINGS`) and never loops the request.
6. **Every write re-checks** `getGrantedPermissions()` ("users can grant or revoke permissions at any time, so
   the app must check permissions before each use"). A revocation found at resume or write turns the row into
   the revoked state (§G.2), keeps pending outbox entries for up to 30 days (§E.2), and does not nag.
7. **Turning it off ("Disconnect"):** AZM calls `PermissionController.revokeAllPermissions()` (Health Connect
   test case 02-03 requires that an app can unlink "through the app … It must revoke all permissions"), clears
   the outbox and sets the local switch off. The permissions guide warns that a programmatic revocation is "not
   immediately reflected in Health Connect without an app restart"; the off state therefore also offers "Manage
   in Health Connect". Records already written stay (§F) unless the user ticks the §F.2 checkbox in the
   "Disconnect" sheet; the deletion then runs **before** the revocation, while AZM still holds the permission.

**Amendment note (DOC9, 2026-10-29, ONB2-C02; the decision is D-054):** step 1's "nothing is offered during
onboarding" no longer holds for one case. The reference's 1.3.2 `d012` shows a Health Connect offer over the
weight-and-height step, so D-054 (parity) applies. The ONB2 row of
the private design captures adds it "if the reference shows it". The ONB2 handoff records the
conflict as ONB2-C02 (implementation `46656a6`, branch `codex/onb2-onboarding-parity`, unmerged at this note's
commit). The accepted product scope (D-054) wins over this RFC.

When the offer appears:
- the first time the body step opens, once per run;
- only while the feature flag is on and the Settings row's state is `off` (available, not granted);
- never during a workout.

What still holds:
- The offer is the Settings row's flow, unchanged: step 2's explanation (§G.3) comes first with "Continue" and
  "Not now", then Health Connect's own screen (steps 3–5).
- A loading, hidden, install-needed or already-on row skips it (ONB2-D06).
- No system screen ever opens by itself.

A guest's onboarding rulers go through the body-metrics save path on the phone (HC2-F05). Health Connect therefore
receives them under A1 §C when it is on.

The Android 14 framework and the Android 13 app present the same contract to the SDK; the visible permission
screen is Health Connect's, not AZM's, on both. The migration guide notes that when a device upgrades from 13 to
14, the framework module migrates permissions and data, de-duplicating on `clientRecordId` when one is given,
which AZM always gives.

### D. When AZM writes

#### D.1 The rule

AZM writes a workout **once, after the server has confirmed it as completed**: the same event that already
drives the reminder bookkeeping (`watchReminderTriggers` in `lib/app/state/reminder_triggers.dart`: a
`complete` synced with the server, not a session the server closed elsewhere). The new listener sits beside
it and enqueues an outbox entry (§E) when the switch is on and the exercise permission is granted at that time.

#### D.2 Cases

| Case | Written? | Why |
|---|---|---|
| Completed, with at least one completed set, confirmed by `complete_workout` | **yes** | the definition of a completed workout everywhere in AZM |
| Ended with **zero completed sets** | **no** | D-033: recorded as **abandoned** (`active_workout_controller.dart` `_beginCompletion`), never a training day |
| "End workout" / quit sheet → `abandon_workout` | **no** | abandoned; the quit reason stays in `session_feedback` only |
| A session closed on the server by another device or a new start (`SESSION_NOT_FOUND`, replaced) | **no** | not a confirmed completion on this device |
| Completed while offline, confirmed later by the ADR-0004 replay | **yes, at confirmation** | the entry is created when the server confirms, not at the local tap |
| Completed on **another** device | **no** | each phone writes only the workouts it ran; Health Connect stores are per device |
| Completed before the switch was turned on | **no** | no backfill (Q-5) |
| Completed while the switch is on but the permission was revoked | **no** (queued only if the permission returns within 30 days, §E.2) | |
| Free workout (RFC-0003) | **yes** | a completed session like any other |
| Guest | **yes**, without calories unless a weight exists (§B.4) | Q-10 |
| After `health_notice` was withdrawn (RFC-0005) | **impossible** | the server refuses every start; §F.3 also turns the switch off |

#### D.3 Timing

A completed workout is confirmed while the user looks at the result screen, so the write normally happens in the
foreground within seconds. Health Connect's write guide says active tracking apps should "write after the event
ends … Don't keep Health Connect running for the whole event", which is exactly this. AZM writes one call of at
most two records per workout, far below the 1 000-record request limit and any rate quota; the rate-limiting
guide gives no figures but says "background rate limiting is stricter than foreground", another reason for
foreground-only writes.

### E. Offline, retry and idempotency

#### E.1 The outbox

One `shared_preferences` key in the style of `azm.reminders.v1`: `azm.health_connect.v1`.

```json
{
  "version": 1,
  "enabled": true,
  "caloriesGranted": true,
  "cancelCount": 0,
  "outbox": [
    {
      "clientSessionId": "9f1c…",
      "startedAt": "2026-10-23T15:02:11Z",
      "finishedAt": "2026-10-23T15:31:40Z",
      "activeSeconds": 1500,
      "title": "Full body · Day 3",
      "activeKcal": 82,
      "queuedAt": "2026-10-23T15:31:42Z",
      "attempts": 0
    }
  ],
  "writtenSessionIds": ["…the last 50…"]
}
```

- The entry is a frozen snapshot: the title in the language at completion, the calorie value computed once
  (so a later weight change does not rewrite history), `activeKcal` null when there is no weight.
- **Limits:** at most 50 outbox entries (the oldest dropped first) and a 30-day lifetime per entry; `written`
  keeps the last 50 ids only to skip redundant calls.
- A corrupt or unknown-version document is treated as empty and switched off, without a crash, and is not
  overwritten until the user acts (RFC-0002 §2 rule).
- **Device storage policy:** Auto Backup and device transfer are already off for every AZM preference
  (SEC1-D04), so the outbox never reaches a Google backup or a new phone.

#### E.2 Drain triggers and failure handling

The outbox drains, serially, on: app start, app resume, a new confirmed completion, and a permission grant.
Each drain re-reads `getSdkStatus` and `getGrantedPermissions` first.

| Outcome (exceptions named by the write guide) | Action |
|---|---|
| success | remove the entry; add its id to `writtenSessionIds` |
| `SecurityException` (permission missing) | stop draining; row in the revoked state; keep entries for up to 30 days; a later grant drains them |
| SDK unavailable or provider update required | stop; keep entries; row shows the install/update state |
| `IllegalStateException`, `IOException`, `RemoteException` | `attempts + 1`; retry at the next trigger; after **5** failed attempts the entry is dropped and the row shows "A workout couldn't be saved to Health Connect" once, with nothing else asked of the user |
| calories permission revoked, exercise still granted | write the session alone (drop `activeKcal` from that entry) |
| entry older than 30 days | dropped without a write |

The rate-limiting guide asks apps to retry "from where the exception occurred" and not to delete and rewrite
everything; one entry per workout and the upsert key satisfy that.

#### E.3 Idempotency

AGENTS.md requires idempotent writes where retries can occur. Health Connect provides it natively: "`insertRecords`
upserts: if a record matching the given client record IDs exists, it is overwritten", and with
`clientRecordVersion` "the upsert happens only if the inserted version is higher than the existing version.
Otherwise the change is ignored." AZM sends `clientRecordId = azm-session-<client_session_id>` /
`azm-kcal-<client_session_id>` and `clientRecordVersion = 1` on every attempt, so a replay after a crash between
the write and the outbox update is ignored by Health Connect rather than duplicated. A later correction (none
is planned) would send version 2.

### F. Deletion and lifecycle

#### F.1 What AZM can and cannot delete

Health Connect is a store on the phone, controlled by the user through Android; it is not AZM's server and is
outside AZM's account deletion (ADR-0010). What AZM can do there:

| AZM **can** | AZM **cannot** |
|---|---|
| delete records **it wrote**: `deleteRecords(recordType, timeRangeFilter)` "Deletes any Record of the given recordType in the given timeRangeFilter (automatically filtered to Record belonging to the calling application)", or by `clientRecordIdsList` | delete another app's records: the filter is applied by Health Connect, not by AZM |
| do so **on this phone only** | reach another phone's Health Connect store |
| do so **while it holds the write permission** for that record type; otherwise the call throws `SecurityException` "for requests with unpermitted access" (author's reading of the reference: HC1 proves on a device that deletion needs the write permission and that a revoked permission blocks it) | delete after the user revoked AZM's permission, or after AZM was uninstalled |
| | delete copies other apps already **read** from Health Connect (a watch app or cloud service that synced the workout): Health Connect's help page says "Other apps or devices may have a copy of your data. If you want to completely delete the data from all apps and devices, you may need to delete the data on each individual app or device" |

So AZM's honest promise is: it can remove what it put into Health Connect **on this phone, now**, and it tells
the user how to remove the rest.

#### F.2 Account deletion (SET-12)

- When the switch is on and the exercise permission is held on this device, the SET-12 confirmation gains one
  **unticked** checkbox: "Also remove AZM workouts from Health Connect on this phone" / «إزالة تمارين عزم من
  Health Connect على هذا الهاتف أيضًا» (Q-6).
- Order: the server deletion (`delete_my_account`) first, exactly as today; then, if ticked,
  `deleteRecords(ExerciseSessionRecord, all time)` and `deleteRecords(ActiveCaloriesBurnedRecord, all time)`
  (each filtered to AZM by Health Connect); then `revokeAllPermissions()`; then the existing local wipe, which now
  includes `azm.health_connect.v1`. A failure of the Health Connect step never blocks or reverts the account
  deletion; the done screen then says the Health Connect records may remain and how to delete them.
- **Unticked** (the default): records stay in Health Connect; permissions are still revoked, the outbox is
  cleared, and the done screen says: "Workouts AZM saved to Health Connect stay there. You can delete them in
  Health Connect → App permissions → AZM → Delete app data." That path is Health Connect's own ("Delete a
  specific app's data … tap Delete app data. Select a time period"), so it works after AZM is gone.
- Why unticked by default: the records were written at the user's request into the user's own on-device store,
  as a copy for other apps, much like the export file of RFC-0005 §D; removing them unasked could break a
  dashboard the user relies on. Q-6 gives the opposite default as the alternative.
- Why not without the permission: AZM has no way to do it; the copy then shows only the help line.
- The web deletion route (`release/web/account-deletion/`) cannot reach a phone at all; its page gains the same
  help line (§I).

#### F.3 Reset progress (SET-10) and health-notice withdrawal (RFC-0005)

- **Reset progress** (`delete_training_history`): the same unticked checkbox and the same order (server first,
  then the optional Health Connect deletion). The switch stays as it was; new workouts keep syncing.
- **Withdrawing the health notice** ("Stop recording my training"): the server destroys training records and
  refuses new ones. AZM additionally **turns the switch off**, clears the outbox and revokes the permissions,
  because there will be nothing to write; the same unticked checkbox decides whether the written records go
  too. "Resume recording" leaves the switch off; the user turns it on again if they want.

#### F.4 Sign-out

The Health Connect permission belongs to the app, not to the AZM account, and the store belongs to the phone's
user. Sign-out (which already clears the active workout, feedback marks and reminders, SEC1-D03) also sets the
switch **off** and clears the outbox, so a second account signing in on a shared phone does not silently write
into the first person's store. It does not revoke the permission (the next sign-in can turn the switch on
without a new system prompt) and deletes nothing in Health Connect. Q-7.

#### F.5 Uninstall and new phone

Uninstalling AZM removes the outbox but not the records: Health Connect's help says an app is listed under
"Inactive apps" when "The app is uninstalled but still has data stored in Health Connect". A new or restored
phone starts with the switch off and nothing pending (backup is off).

#### F.6 Help text required by Play

Play's Health Connect policy requires "User help documentation explaining how users can manage and delete their
data from the app, and what happens to the data when an account is deactivated and/or deleted". §F.2–§F.5 are
that text in substance; HC1 puts the short version on the explanation screen and in the SET-12 sheet, and §I puts
the full version in the privacy notice.

### G. UI

No Figma node exists for these rows (D-043 replaced Figma with the reference-parity pack). This section is the
**functional wireframe** for HC1 (AGENTS.md definition of ready), matched to reference screens `d077`
(Settings switch row) and `d057` (result switch row), restyled with RP1's tokens.

#### G.1 Surfaces

| Surface | Where | Content |
|---|---|---|
| Settings row | Settings list, beside "Reminders" (RP5's layout) | Health Connect icon (Android's own icon is a third-party mark: HC1 uses a neutral heart-sync glyph from AZM's icon set unless Google's brand guidance is read and followed), label "Sync to Health Connect", a switch, a one-line state below |
| Result row | the workout result screen (RP3's layout), below weight and BMI, as in `d057` | the same switch and state; shown only when `getSdkStatus` is not `SDK_UNAVAILABLE` |
| Explanation sheet | opens when the switch is turned on and AZM has not yet been granted | §G.3 copy; "Continue" / "Not now" |
| Insufficient-access panel | inline under the row | text and "Open Health Connect" |
| SET-12 / SET-10 / withdrawal checkbox | inside those existing sheets (§F) | one unticked checkbox and its help line |

#### G.2 States

| State | Settings/result row | Action |
|---|---|---|
| Loading (status and permissions being read) | switch disabled, no state line | — |
| Unavailable (`SDK_UNAVAILABLE`) | **row hidden** | — |
| Install or update needed | switch off, "Install or update Health Connect" | opens the Play Store page |
| Off | switch off, "Save finished workouts to Health Connect" | explanation → permission |
| On | switch on, "On · last saved {time}" or "On" | — |
| On, calories not shared | switch on, "On · calories not shared" | "Manage in Health Connect" |
| Pending | switch on, "{n} workout(s) waiting to be saved" | drains on its own |
| Revoked later | switch off, "Health Connect access was turned off" | "Open Health Connect"; no badge, no Home banner |
| Cancelled twice | switch off, the insufficient-access panel | "Open Health Connect" |
| Write failed (after 5 attempts) | switch on, "A workout couldn't be saved" once | dismiss |
| Offline | no difference: Health Connect is on-device; only the server confirmation waits (§D.2) | — |

Every state has a widget test and AR/EN goldens; the row is checked at 200 % text scale, TalkBack reads the label,
the switch state and the state line in order, and nothing is conveyed by colour alone.

#### G.3 Strings (drafts for the L10N review; one `healthConnect` block at the end of each ARB file)

| Key | Arabic draft | English draft |
|---|---|---|
| `healthConnectRowLabel` | المزامنة مع Health Connect | Sync to Health Connect |
| `healthConnectExplainTitle` | حفظ تمارين عزم في Health Connect | Save your AZM workouts to Health Connect |
| `healthConnectExplainBody` | عند إكمال أي تمرين، يضيفه عزم إلى Health Connect على هذا الهاتف: اسم التمرين، ووقت بدئه وانتهائه، وتقدير للسعرات المحروقة إن كان وزنك مسجّلًا في عزم. ويمكن للتطبيقات المسموح لها في Health Connect رؤية هذه التمارين. لا يقرأ عزم أي بيانات من Health Connect، ويمكن إيقاف المزامنة في أي وقت من الإعدادات. | When you finish a workout, AZM adds it to Health Connect on this phone: the workout name, its start and end time and, if you have entered your weight in AZM, an estimate of the calories burned. Apps you allow in Health Connect can see these workouts. AZM reads nothing from Health Connect, and you can stop syncing at any time in Settings. |
| `healthConnectExplainCalories` | السعرات تقدير عام مبني على مدة التمرين ووزنك، وليست قياسًا دقيقًا. | Calories are a general estimate from the workout's length and your weight, not a measurement. |
| `healthConnectExplainContinue` / `…NotNow` | متابعة / ليس الآن | Continue / Not now |
| `healthConnectKeepNote` | تبقى التمارين المحفوظة في Health Connect حتى بعد حذف حسابك، ويمكن حذفها من Health Connect ← أذونات التطبيقات ← عزم ← حذف بيانات التطبيق. | Workouts saved to Health Connect stay there even after you delete your account. You can delete them in Health Connect → App permissions → AZM → Delete app data. |
| `healthConnectRemoveCheckbox` | إزالة تمارين عزم من Health Connect على هذا الهاتف أيضًا | Also remove AZM workouts from Health Connect on this phone |
| `healthConnectFallbackTitle` | تمرين عزم | AZM workout |

Arabic copy follows the RFC-0002 §7 rule: noun phrases and statements about AZM, no gendered imperative ("احفظ"
is avoided in favour of «حفظ»); "Health Connect" stays in Latin script as the product name Android shows; the
Health Connect menu names in `healthConnectKeepNote` must match the Arabic system UI, which HC1 checks on an
Arabic-locale emulator and corrects. Numbers follow the app's numeral policy.

### H. Google Play requirements

#### H.1 The policy, as read on 2026-10-23

From "Permissions and APIs that Access Sensitive Information" → "Health Connect by Android Permissions" (Play
Console Help):

| Requirement | AZM's answer |
|---|---|
| Approved use cases "include: fitness and wellness, rewards, fitness coaching, corporate wellness, medical care, health research, and games"; permitted apps include ones "allowing users to store their physical activity … on their device, and share their data with other on-device apps" | fitness and wellness; AZM stores the user's workouts so other on-device apps can use them |
| **Limited use:** "Data use should be limited to providing or improving the appropriate use case or features visible in the application's user interface"; no transfer or sale to advertisers or data brokers, no ads use, no credit or lending use | AZM reads nothing, sends nothing derived from Health Connect anywhere; no ads (D-044), no analytics (D-009) |
| **Minimum scope:** "You must only request access to the permissions that are necessary" | two write permissions, no reads |
| **Transparent notice:** a privacy policy covering identity, data types, use, "how users can manage and delete their data from the app, and what happens to the data when an account is deactivated and/or deleted", and secure handling | §I and §F.6 |
| Not "headless"; not apps that "solely target children" | AZM has a launcher icon; adults 18+ only (D-041) |
| Health Connect data is "personal and sensitive user data subject to the User Data policy", and a health app must also follow the Health apps policy | the User Data policy's prominent disclosure is §G.3, shown before the system permission screen and accepted by a user action |

From "Android Health Permissions: Guidance and FAQs": "All access requests for health & fitness and body sensor
permissions will be subject to review"; each permission needs "a clear and detailed justification"; "Needed for
app functionality." is given as an incomplete justification. The page gives no review timeline.

#### H.2 The Play Console declarations (S21, owner)

From the developer guide "Publish your health app on Google Play" (last updated 2026-03-10): three steps — review
the policies, fill in Data safety, and fill in the **Health apps declaration form** on the App content page. The
form must be filed "for all publishing requests", and again when the set of data types changes; "The data type
accesses are allow-listed for a package name regardless of app version." The privacy policy on the store page
"must be the same privacy policy that is displayed to users when they click the privacy policy link in Health
Connect."

Draft answers for the owner:

- **Health features:** Health and fitness → **Activity and fitness**.
- **Exercise (write):** "When the user turns on 'Sync to Health Connect' in AZM, each home workout they complete
  in AZM is saved to Health Connect as an exercise session with its title, start and end time, so the user can
  see their AZM training alongside their other fitness apps and devices. AZM writes nothing until the user turns
  the feature on, and does not read any Health Connect data."
- **Active calories burned (write):** "For each completed AZM workout, and only when the user has entered a body
  weight in AZM, AZM saves an estimated active-calorie value for the workout's time span, computed from the
  workout's active duration, the user's weight and a published MET value for calisthenics. The user sees the same
  estimate on AZM's workout result screen. AZM does not read any Health Connect data."

Even without Health Connect, AZM is a fitness app and would answer the Health apps form ("Activity and
fitness"); `release/play-data-safety.md` does not mention the form yet (§I.2).

#### H.3 Release gating

- Declaring the two permissions in the manifest is what triggers the Play review of the declaration, whether or
  not the feature is reachable. HC1 therefore also adds a Dart feature flag, `AZM_HEALTH_CONNECT` (a
  `--dart-define`, default **false**), which hides both rows; S21 turns it on for a build only when the hosted
  privacy-policy URL exists (S19-F04) and the declaration has been filed. Debug and development builds may turn
  it on for testing.
- If the owner wants a first Play upload **without** the declaration, the two permissions and the rationale
  entries must be absent from that build; HC1 keeps them together in one clearly marked manifest block so S21
  can remove them with `tools:node="remove"` in a release overlay (Q-11).

### I. Privacy notice and Data Safety deltas

The current proposals in `release/privacy-notice-delta.md` and `release/play-data-safety.md` (S21a, read at
`d5279e4`) predate SEC1 (backup off), D-041 (18+) and RFC-0005 (export, withdrawal); those staleness fixes are
not this RFC's. The Health Connect additions, applied by HC1 or the next release-docs session:

#### I.1 Privacy notice (`privacy-notice-delta.md` §2, new row 17, and the notice text)

| # | What the notice must say | Why | What makes it true |
|---|---|---|---|
| 17 | **Health Connect (Android, optional).** If the user turns on "Sync to Health Connect", AZM saves each completed workout (title, start and end time) and, if the user entered a weight, an **estimated** active-calorie value, into Health Connect on the phone. Health Connect is part of Android and controlled by the user; apps the user allows there can read the workouts. AZM reads nothing from Health Connect, sends nothing from it to AZM's servers, and uses it for no other purpose. The user can stop at any time (Settings, or Health Connect's app permissions). Deleting the AZM account does **not** delete what is already in Health Connect unless the user ticks the removal option on this phone; otherwise the user deletes it in Health Connect → App permissions → AZM → Delete app data; copies other apps took are governed by those apps | D-045; Play Health Connect policy ("what happens to the data when an account is deactivated and/or deleted"); §F | §B, §F |

Notice text additions (drafts, legal review):

- EN, under "What stays on your phone": "**Health Connect (Android).** If you turn on 'Sync to Health Connect',
  AZM saves your completed workouts — name, start and end time and, if you have entered your weight, an estimate
  of the calories burned — in Health Connect on your phone, where apps you allow can see them. AZM never reads
  from Health Connect. You can turn this off at any time. Workouts already saved stay in Health Connect after you
  delete your AZM account, unless you choose to remove them from this phone when you delete it; you can also
  delete them in Health Connect → App permissions → AZM → Delete app data."
- AR: «**Health Connect (أندرويد).** عند تفعيل "المزامنة مع Health Connect" يحفظ عزم تمارينك المكتملة — اسم
  التمرين ووقت بدئه وانتهائه، وتقديرًا للسعرات المحروقة إن كان وزنك مسجّلًا — في Health Connect على هاتفك، حيث
  يمكن للتطبيقات المسموح لها رؤيتها. لا يقرأ عزم أي شيء من Health Connect، ويمكن إيقاف ذلك في أي وقت. تبقى
  التمارين المحفوظة في Health Connect بعد حذف حسابك في عزم، إلا عند اختيار إزالتها من هذا الهاتف أثناء الحذف،
  ويمكن أيضًا حذفها من Health Connect ← أذونات التطبيقات ← عزم ← حذف بيانات التطبيق.» (Gender-neutral as in
  §G.3; the L10N review aligns it with the rest of the notice.)
- Under "What we do not collect": unchanged — AZM collects nothing new.
- The web deletion page (`release/web/account-deletion/index.html`) gains the same Health Connect line.

#### I.2 Data Safety (`play-data-safety.md`)

| Question | Proposed answer | Reason |
|---|---|---|
| New **collected** data types | **None.** Fitness info is already declared as collected (training records on the server) | Play: "'Collect' means transmitting data from your app off a user's device"; the Health Connect write never leaves the phone, and AZM sends nothing from Health Connect to its server |
| **Shared** — Fitness info to Health Connect | **Not declared as sharing**, owner to confirm (Q-9) | Play counts an "On-device transfer to another app" as sharing, **but** lists among transfers that "do not need to be disclosed as 'sharing'": "User-initiated action or prominent disclosure and user consent. Transferring user data to a third party based on a specific user-initiated action, where the user reasonably expects the data to be shared, or based on a prominent in-app disclosure and consent that meets the requirements described in our User Data policy." The write happens only after the user's switch, AZM's explanation (§G.3) and Health Connect's grant. Conservative fallback if the owner prefers: declare Fitness info as **shared**, optional, purpose "App functionality" |
| Data deleted on request | unchanged ("Yes", account deletion and RFC-0005's reset); the Health Connect copy is the user's own on-device store (§F) | |
| Health apps declaration (new section in the file) | §H.2 answers | |
| Permissions listed in Play Console | the two health permissions appear with the declaration; no other permission changes | |
| Re-file triggers (owner item 11) | add: any new Health Connect data type or a read permission | the Play guide: "If your app has a new data type requirement … fill out the Health apps declaration form again" |

`SECURITY_AND_PRIVACY.md` gains a "Health Connect (D-045, RFC-0006, HC1)" section in the style of the reminders
section: on-device scope, permissions, cleanup, the deletion limits of §F.1.

### J. Dependency choice

Checked on 2026-10-23.

| Option | Version and licence | For | Against |
|---|---|---|---|
| **A. AZM-owned platform channel over Jetpack Health Connect** (recommended) | `androidx.health.connect:connect-client:1.1.0` — the latest **stable** on the Jetpack release page (alpha 1.2.0-alpha06); Apache License 2.0 (its POM); requires `compileSdk 36`, AGP ≥ 8.9.1; brings `kotlinx-coroutines-android` 1.7.3 at runtime, which HC1 declares explicitly at the same version (Apache 2.0) for the channel's coroutine scope | idempotent upsert with `clientRecordId` (§E.3); `ActiveCaloriesBurnedRecord` (§B.1); real zone offsets; exactly two permissions; a stable library; no `MainActivity` change; nothing transitive on the Dart side | AZM maintains ~200 lines of Kotlin (status, permissions, insert, delete, revoke, the rationale activity) and its tests; iOS later needs its own Swift channel (§K) |
| B. `health` (pub.dev) | **13.3.2**, published 2026-08-14 by verified publisher `carp.dk`, MIT, 160/160 pub points, 681 likes; Android needs `minSdk 26`, `compileSdk 36` | one Dart API for Health Connect **and** HealthKit; mature; `deleteByClientRecordId` | its Android side depends on **`connect-client:1.2.0-alpha02`** (an alpha, CHANGELOG 13.3.0); `writeWorkoutData` passes **no `clientRecordId`** to the session (source read: `HealthDataWriter.kt`), so a retry after an uncertain failure duplicates the workout; it writes calories as **`TotalCaloriesBurnedRecord`**, which includes BMR (wrong for a net estimate) unless AZM writes calories separately; zone offsets are `null`; its README requires `MainActivity` to extend `FlutterFragmentActivity`; adds `device_info_plus ^13.2.0` and `carp_serializable` |
| C. Other pub.dev wrappers (`health_kit_wrapper`, `flutter_health_wrapper`, `flutter_health_connect`) | various | — | smaller, less established, one of them still wraps Google Fit; rejected |

**Recommendation: A.** The two properties that matter most here, idempotent writes and an honest calorie record
type, are first-class in Jetpack and missing from B's workout call. B is the recorded fallback if HC1 cannot
make the permission contract work from a `FlutterActivity` and the owner prefers a plugin over switching to
`FlutterFragmentActivity` (Q-1); taking B then requires pinning `health: 13.3.2` exactly, writing calories
through `writeHealthData(ACTIVE_ENERGY_BURNED, clientRecordId: …)` and accepting rare duplicate sessions.

HC1 adds `connect-client` and the coroutine library with exact versions in `build.gradle.kts`, records them in
`OVERVIEW.md` "Baseline libraries" with their licences, and lists the merged manifest. A test dependency,
`androidx.health.connect:connect-testing:1.0.0-alpha03` (`FakeHealthConnectClient`, `FakePermissionController`;
"in alpha"), is allowed for JVM unit tests only (`testImplementation`), never shipped.

### K. iOS: Apple Health as a later mirror

Not in HC1. When an iOS build exists (a Mac or macOS CI, S21 blocker), a session **HK1** mirrors §B–§G on
HealthKit under a short amendment of this RFC: a workout (`HKWorkout`, built with `HKWorkoutBuilder`) with an
activity type chosen then (HealthKit has no calisthenics type; candidates are functional strength training or
high-intensity interval training), an active-energy sample with the same §B.4 value, and sync identifiers in the
workout metadata for idempotent re-saves; write-only authorisation with the usage-description string Apple
requires; deletion limited to objects AZM saved. Apple's guideline 5.1.3 already binds AZM: (i) no use or
disclosure of HealthKit data for advertising or data mining, (ii) "Apps must not write false or inaccurate data
into HealthKit … and may not store personal health information in iCloud". The HealthKit API names above are the
author's knowledge, not read from Apple's documentation in this session; HK1 verifies each one. Option B in §J
would cover iOS too; that is the main argument for it and is weighed again at HK1.

## Data, contracts and compatibility

- **Backend:** none. No migration, RPC, RLS, Edge Function or `contracts/` change; ADR-0002 boundaries untouched.
  Account deletion and RFC-0005's RPCs are unchanged; the Health Connect steps are client-side additions around
  them (§F).
- **Frontend-owned:** `UI_CONTRACT.md` gains a "Health Connect" row (Settings and result rows, explanation,
  states); the D-043 parity map row for F15/F26 points to it.
- **Device storage:** one new versioned key, `azm.health_connect.v1`, additive; a downgrade ignores it.
- **Android build:** `minSdk` 24 → 26; two Gradle dependencies; manifest additions in §C.2; one Kotlin channel
  (`com.azm.fit/health_connect`) and one activity.
- **Compatibility:** Android 8 installs but hides the rows; Android 9–13 needs the Health Connect app; Android
  14+ has it built in. Raising `minSdk` drops Android 7.x devices from Play eligibility; no AZM build is
  published yet, so no installed user is stranded.
- **Other sessions:** RP3 (result screen, calorie line) must use §B.4's function so the numbers match; BEP1 owns
  the stored weight; RP5 owns the Settings layout. HC1 runs after RP3 and RP5 merge so each file has one writer
  (Q-10).

## Security, privacy and abuse

- **PDPL (legal review).** The write is a disclosure of training data (possibly health data, ADR-0008 §5 (d)) from
  AZM to an on-device store the user controls, at the user's request, for their own use. It relies on the
  existing `health_notice` consent for recording training at all (RFC-0005 §C.1) and on a second, specific,
  revocable opt-in: the switch, AZM's explanation and Health Connect's own grant. No server-side consent row is
  added: the state is on the device, revocation is immediate, and nothing is sent to AZM. The legal reviewer
  confirms that this opt-in meets the explicit-consent standard for sensitive data, or names what to add (Q-14).
- **Transparency:** §G.3 is shown before the system screen; the privacy notice (§I.1) and the Health Connect
  rationale link point at the same hosted policy.
- **Minimisation:** two write types; no reads; no free text; title from AZM's content; calories only with a weight
  the user gave.
- **Shared devices:** sign-out switches the sync off (§F.4); the outbox holds at most 50 small entries and is
  wiped on sign-out and deletion.
- **Exported components:** the rationale activity and alias must be exported for Health Connect to start them.
  The alias is protected by `START_VIEW_PERMISSION_USAGE` (a system permission). The Android 13 activity is
  reachable by any app; it only opens a fixed URL, reads no extras, and starts no Flutter code.
- **Abuse:** no other app or link can trigger a write; the channel is AZM-internal; one write per confirmed
  completion bounds volume.

Proposed **THREAT_MODEL** rows (HC1 adds them; boundary B6, device-local OS services and other installed apps):

| ID | Threat | Mitigations | Verified by | Residual risk |
|---|---|---|---|---|
| TM-38 | Another app starts AZM's exported Health Connect rationale entry to inject data or navigate inside AZM | the activity ignores the intent's data and extras, opens one fixed URL, starts no Flutter route; the Android 14 alias requires `START_VIEW_PERMISSION_USAGE` | merged-manifest assertion; code review; device check with a crafted `adb shell am start` intent carrying extras and data | another app can open AZM's privacy policy |
| TM-39 | Workouts of one AZM account are written into another person's Health Connect store on a shared phone | sign-out turns the switch off and clears the outbox; only this device's own confirmed completions are written | fake-port tests of sign-out and of an outbox from a previous account | a user who signs in on someone else's phone and turns sync on |
| TM-40 | Duplicate or contradictory records after crashes and retries | `clientRecordId` + `clientRecordVersion = 1` upsert; one entry per session; serial drain | JVM test with `FakeHealthConnectClient` replaying the same entry; device test 05 | none known |
| TM-41 | Inaccurate calorie data harms a user who relies on it | estimate only with a user-entered weight; labelled as an estimate in AZM; no default weight; active (not total) record | unit tests of §B.4; copy review | the estimate's inherent error (§B.4 rule 2) |
| TM-42 | AZM's records outlive the user's intent after account deletion | explicit checkbox; revocation; help text with Health Connect's own deletion path | widget tests of SET-12/SET-10/withdrawal; device test 10 | copies other apps already took (§F.1) |

## Alternatives

1. **The `health` plugin (option B in §J).** Less native code and an iOS path, but no idempotent session write,
   total instead of active calories, an alpha Jetpack dependency and a `MainActivity` change. Fallback only.
2. **Google Fit.** Sunsetting ("supported until the end of 2026"). Rejected.
3. **Server-side sync (AZM's server pushes to a Google API).** No such Health Connect API exists (it is an
   on-device store), and it would add a processor and a cross-border transfer. Rejected.
4. **Write on local completion, before server confirmation.** Faster when offline, but a workout the server later
   rejects (or an abandon decided at sync) would already be in Health Connect and need deleting. Rejected; the
   outbox waits for confirmation.
5. **`WorkManager` background drain.** Writes sooner after an offline completion confirmed in the background, but
   adds a dependency, stricter background quotas, and a background-write review question. Rejected for HC1; a
   pending entry drains at the next app open.
6. **Total calories with an estimated BMR.** Would need age, sex and height, which AZM does not collect (no
   birth date, S04-D09). Rejected.
7. **A default weight (for example 70 kg) when none is entered.** Produces a number for everyone, but a false one
   for most. Rejected (§B.4 rule 3).
8. **Always delete AZM's Health Connect records at account deletion.** Simpler promise ("everything is gone"), but
   impossible without the permission and possibly unwanted. Offered as Q-6's alternative default.
9. **Also write weight and height.** Parity with the reference, but outside D-045 and a second declaration. Later
   amendment.

## Rollout, migration and rollback/forward fix

- **Rollout:** accept this RFC; record the decision; then **HC1** (frontend, cloud for code and JVM/widget tests;
  device steps in the next batched device round). S21 files the Play declaration and turns the flag on (§H.3).
- **Migration:** none on the server. The device key is new; nothing to convert.
- **Rollback / forward fix:**
  - turn the feature flag off in the next build: rows hidden, no writes; records already written stay (the
    user's);
  - to remove the integration entirely: one release that calls `revokeAllPermissions()` once at start for users
    with the switch on, then a release without the permissions, the activity and the dependency, and a re-filed
    Health apps declaration;
  - a wrong calorie formula is fixed forward with `clientRecordVersion = 2` for entries still pending; records
    already written are not rewritten (AZM does not read them back).

### HC1 (bounded implementation brief)

- **Objective:** Health Connect workout writes per this RFC on Android, behind the `AZM_HEALTH_CONNECT` flag,
  proven with fakes in CI and on an emulator in the batched device round.
- **Lane / owner:** frontend. Recommended Claude Opus / high. Cloud for code; device steps batched (D-040).
- **Depends on:** RFC-0006 `Accepted`; RP3 and RP5 merged (one writer per screen file); BEP1's weight read
  available, or HC1 ships with "no weight → no calories" for everyone and a test for it.
- **Allowed paths:**
  - `frontend/lib/features/health_connect/**` (new)
  - `frontend/lib/app/state/**` (the confirmed-completion and sign-out listeners, providers)
  - `frontend/lib/app/router/**` (only if a route is added)
  - `frontend/lib/features/profile/presentation/**` (the Settings row and the SET-12/SET-10 checkbox only)
  - `frontend/lib/features/privacy/**` (the withdrawal hook only)
  - `frontend/lib/features/workout/presentation/**` (the result row only)
  - `frontend/lib/core/config/**` (the feature flag)
  - `frontend/lib/app/l10n/app_{en,ar}.arb` (one `healthConnect` block at the end of each) and the generated l10n
  - `frontend/android/app/build.gradle.kts` (`minSdk`, two dependencies, the privacy-URL resource value)
  - `frontend/android/app/src/main/AndroidManifest.xml`
  - `frontend/android/app/src/main/kotlin/com/azm/fit/**`
  - `frontend/android/app/src/test/**` (JVM tests, new)
  - `frontend/test/**`, `frontend/integration_test/**`
  - `docs/architecture/{OVERVIEW,THREAT_MODEL,SECURITY_AND_PRIVACY}.md`, `docs/design/UI_CONTRACT.md`
  - `release/{play-data-safety,privacy-notice-delta}.md` (the §I rows only), `release/web/account-deletion/index.html` (the one line)
  - `docs/runbooks/RELEASE_ANDROID.md` (the declaration and flag step)
  - `docs/handoffs/**`, `docs/STATUS.md`
  - Not: `backend/**`, `contracts/**`, `docs/product/**` (the coordinator records the decision).
- **Non-goals:** reads, weight/height, segments and pause intervals (HC2), backfill, `WorkManager`, iOS, Google
  Fit, any backend change.
- **Acceptance criteria:**
  1. `HealthConnectPort` is a Dart interface with a fake and the method-channel implementation; every Dart test
     uses the fake.
  2. `estimateActiveKcal` is pure and tested: the §B.4 example (82 kcal), no weight → null, < 1 kcal → null, the
     clamp, rounding; the result screen uses the same function.
  3. The outbox (§E.1): versioned key, corrupt → empty and off without overwrite, 50-entry and 30-day limits,
     frozen snapshots, `writtenSessionIds`.
  4. The enqueue rule (§D.2) is tested case by case: complete → entry; zero-set (abandoned) → none; abandon → none;
     closed elsewhere → none; offline completion → entry only at server confirmation; switch off → none;
     exercise permission missing → none.
  5. Drain and failures (§E.2) with the fake: success, `SecurityException`, unavailable, transient ×5 → dropped
     with one notice, calories-revoked → session alone; serial and re-entrant-safe.
  6. Kotlin JVM tests with `FakeHealthConnectClient`: the two records' fields (§B.2: type 13, title, offsets,
     `activelyRecorded`, phone device, client ids, version 1, kcal), a replayed insert leaves one record of each,
     `deleteRecords` by time range removes only AZM's records.
  7. Permission flow (§C.3) incl. partial grant, cancelled twice, revoked at resume, "Disconnect" calls
     `revokeAllPermissions` and clears the outbox.
  8. SET-12, SET-10 and the withdrawal: the unticked checkbox appears only when the switch is on and the permission
     is held; server call first; Health Connect failure never blocks; done copy per §F.2; withdrawal turns the
     switch off.
  9. Sign-out turns the switch off and clears the outbox without revoking (§F.4).
  10. Every state in §G.2 in AR and EN with widget tests and goldens at 100 % and 200 %; semantics labels; the
      row hidden when unavailable; the flag hides everything when false.
  11. **Release manifest:** exactly `WRITE_EXERCISE` and `WRITE_ACTIVE_CALORIES_BURNED` among `android.permission.health.*`;
      the `<queries>` package; the rationale activity and alias as in §C.2; `minSdk 26`; shown by `apkanalyzer
      manifest print` (or `aapt dump`) on a release APK and asserted by a test in the style of
      `release_manifest_test.dart`.
  12. **Device proof (batched round, Android 14+ emulator with Health Connect, plus an Android 13 image with the
      Health Connect app if available):** Health Connect test cases 01, 02-01, 02-02, 02-03, 03, 04-01, 04-02, 05
      and 10 from the official test-case list, with the Health Connect Toolbox app or the Health Connect data
      screens showing the session and calories; a replay after force-stop between write and outbox update leaves
      one record; deletion fails with the permission revoked (§F.1's assumption); a crafted `adb shell am start` of
      the rationale entry with extras opens only the policy URL (TM-38); Arabic menu names in the help copy checked
      on an Arabic-locale image. Recorded with commands and
      screenshots in the handoff; `NOT_RUN` in the cloud with the reason.
  13. `OVERVIEW.md` (dependencies and licences), `THREAT_MODEL.md` (TM-38..TM-42), `SECURITY_AND_PRIVACY.md`,
      `UI_CONTRACT.md`, the §I rows in `release/`, and the RELEASE_ANDROID step are updated.
- **Verification commands** (from `frontend/` unless noted):

```text
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
(cd android && ./gradlew :app:testDebugUnitTest)
flutter build apk --debug --dart-define=AZM_HEALTH_CONNECT=true
AZM_ALLOW_DEBUG_SIGNED_RELEASE=true flutter build apk --release --split-per-abi
apkanalyzer manifest print build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
flutter test integration_test/hc1_health_connect_test.dart -d <emulator-id>   # batched device round
pwsh docs/delivery/verify-governance.ps1                                      # repository root
git diff --check
```

- **Size guard:** this is more than the usual 10–15 files. If the count passes about 25, split at "engine,
  channel, manifest, Settings row" (HC1a) versus "result row, SET-12/SET-10/withdrawal hooks, release docs" (HC1b).

## Test and observability plan

- **Dart unit (fake port):** the estimate, the outbox store, the enqueue rule table, the drain and error table,
  sign-out and deletion cleanup, flag off.
- **Widget:** every §G.2 state, the explanation sheet, the checkbox in three flows, RTL/LTR, 200 % text, semantics;
  goldens in AR and EN, rendered and inspected on Windows by the coordinator (the project's golden policy).
- **Kotlin JVM:** record mapping, upsert replay and scoped deletion, with `connect-testing`. The rationale
  activity is checked by the manifest test and on the device (criterion 12).
- **Static:** the merged release manifest test (criterion 11); an ARB check that no Health Connect string
  interpolates a personal value.
- **Device (batched):** the official Health Connect test cases listed in criterion 12, on Android 14+ and, if an
  image with the Play Store is available, Android 13 with the Health Connect app installed and then removed.
- **iOS:** `NOT_RUN` (HK1).
- **Observability:** none on the network (D-009). A debug-only local log line per drain (counts and exception
  class, no titles or times) is allowed in debug builds and absent from release (S19-F20).

## Open questions and decision

Each has a recommended answer; the owner (or the coordinator under delegation) may accept all with one line.

| # | Question | For | Recommended answer |
|---|---|---|---|
| Q-1 | Own Jetpack channel or the `health` plugin? | frontend owner | **Own channel over `connect-client` 1.1.0** (§J A); `health` 13.3.2 pinned is the fallback. |
| Q-2 | Calorie method: MET 3.8 (Compendium 02022) for every workout, net of 1 MET, only with a user-entered weight, feel rating not used? | owner, privacy reviewer | **Yes.** A per-workout MET waits for a content intensity field. |
| Q-3 | Exercise type for every AZM workout? | owner | **`EXERCISE_TYPE_CALISTHENICS`.** HIIT for challenge days once content marks them. |
| Q-4 | Title: the localized workout title, or a generic "AZM workout"? | owner | **The workout title** (useful to the user; it is AZM's content, not personal text). |
| Q-5 | Backfill earlier workouts when the switch is first turned on? | owner | **No** for HC1 (needs a history read and a large first write); revisit if users ask. |
| Q-6 | At account deletion, reset and withdrawal: offer removal of AZM's records on this phone, unticked? | owner, legal | **Yes, unticked**, with Health Connect's own deletion path in the copy. Alternative: ticked by default. |
| Q-7 | Sign-out: switch off and outbox cleared, permission kept? Account deletion and "Disconnect" revoke? | owner | **Yes.** |
| Q-8 | Raise `minSdk` from 24 to 26? | owner, frontend owner | **Yes.** Required by the SDK; drops only Android 7.x, before any release. |
| Q-9 | Data Safety: treat the write as not "sharing" under Play's user-initiated/prominent-disclosure exemption? | owner (Play Console), legal | **Yes**, confirmed in Console at S21; fallback: declare Fitness info shared, optional, App functionality. |
| Q-10 | Entry points: Settings row and result row (parity `d077`, `d057`); HC1 after RP3 and RP5; guests allowed? | owner | **Yes** to all three. |
| Q-11 | Ship the permissions in the first Play upload (declaration filed with S21), behind the flag? | owner | **Yes.** AZM files the Health apps form anyway; the `tools:node="remove"` overlay is the fallback. |
| Q-12 | Also write weight/height, or read anything? | owner | **No** (D-045 names workouts; minimum scope). A later amendment if wanted. |
| Q-13 | Pause segments for precise active time (HC2: record pause intervals, write `EXERCISE_SEGMENT_TYPE_PAUSE`)? | owner | **Later, as HC2**; HC1 keeps true start/end and uses active time for calories only. |
| Q-14 | Is the switch + explanation + Health Connect grant sufficient explicit consent under the PDPL for this disclosure? | legal | **Yes** in the author's reading, with no server-side record; the legal review may require a consent row by forward fix. |
| Q-15 | iOS mirror? | owner | **HK1 after a Mac/macOS CI exists**, under an amendment of this RFC; re-weigh option B then. |

**Decision:** **Proposed.** Acceptance needs the owner's (or the coordinator's, under delegation) answers to Q-1..Q-15,
with Q-6, Q-9 and Q-14 confirmed by, or explicitly left to, the external legal review, and the frontend owner's
review of §C, §E and §J. On acceptance the coordinator adds the index row in `docs/architecture/rfc/README.md`,
records the next D-number, and opens HC1 (and HC1a/HC1b if split) in `docs/delivery/SESSIONS.md`.

### L. Sources (read 2026-10-23)

- Android Developers, Health Connect: "Get started"
  (https://developer.android.com/health-and-fitness/guides/health-connect/develop/get-started); "Write data"
  (…/develop/write-data); "Delete data" (…/develop/delete-data); "Metadata requirements"
  (https://developer.android.com/health-and-fitness/health-connect/metadata, last updated 2026-10-21); "Plan to
  avoid rate limiting" (…/health-connect/rate-limiting); "Check Health Connect availability"
  (…/health-connect/availability); "Permissions and data access" UI guide (…/health-connect/ui/permissions,
  last updated 2026-10-19); "Workouts" (…/health-connect/experiences/workouts); "Migrate from Android 13 to 14"
  (…/health-connect/migration/android-13-to-14); test cases (…/health-connect/test/test-cases); unit tests
  (…/health-connect/test/unit-tests); "Publish your health app on Google Play"
  (…/health-connect/publish, last updated 2026-03-10).
- Jetpack reference: `ExerciseSessionRecord`, `ActiveCaloriesBurnedRecord`, `ExerciseSegment`,
  `HealthConnectClient` (https://developer.android.com/reference/kotlin/androidx/health/connect/client/…); the
  release page (https://developer.android.com/jetpack/androidx/releases/health-connect: stable 1.1.0, alpha
  1.2.0-alpha06); the 1.1.0 POM on `dl.google.com` (Apache License 2.0).
- Play Console Help: "Permissions and APIs that Access Sensitive Information", section "Health Connect by Android
  Permissions" (https://support.google.com/googleplay/android-developer/answer/9888170); "Android Health
  Permissions: Guidance and FAQs" (…/answer/12991134); "Provide information for Google Play's Data safety section"
  (…/answer/10787469).
- Android Help: "Delete your data from Health Connect" (https://support.google.com/android/answer/12201232); "Find
  your Health Connect data" (…/answer/12201872); "Manage your Health Connect data" (…/answer/12990553).
- pub.dev `health` 13.3.2 (https://pub.dev/packages/health; the package archive's `README.md`, `CHANGELOG.md`,
  `LICENSE`, `android/build.gradle` and `HealthDataWriter.kt` were read, not executed).
- Flutter 3.47.2 `FlutterExtension.kt` (`minSdkVersion = 24`, `compileSdkVersion = 36`).
- 2024 Adult Compendium of Physical Activities: https://pacompendium.com/conditioning-exercise and the PubMed
  record 38242596 (Herrmann et al., J Sport Health Sci 2024;13(1):6–12).
- Apple App Review Guidelines 5.1.3 (https://developer.apple.com/app-store/review/guidelines/).
- Not read: Google's Health Connect brand guidelines (icon use) and any Play page stating a review timeline; HC1 or
  S21 reads them before using the Health Connect mark or planning the release date.
