# RFC-0006 Amendment A1: Health Connect weight and height, and partial sessions

- Status: **Accepted** 2026-10-29 by the coordinator under the owner's delegation (D-057), recommended answers; coach, physiotherapist and legal answers stay provisional until their reviews
  Amends [RFC-0006](RFC-0006-health-connect.md) (**Accepted** 2026-10-23, D-047). Where this amendment and RFC-0006
  disagree, this amendment wins; every section it does not name stays as accepted.
- Author/owner: DOC8 docs session. The product owner is accountable; the coordinator decides under the
  owner's delegation (D-040).
- Reviewers: frontend owner (§C, §E, the HC2 brief); privacy reviewer and the external legal review (PDPL)
  (§F, §I, Q-A4, Q-A6, Q-A8); release owner (S21) (§H); the owner accepts.
- Deadline: before HC2 starts, and before the Health apps declaration is filed at S21 (§H), so the
  declaration names all six permissions at once.
- Affected sessions/modules: frontend only (HC2): `features/health_connect`, the Kotlin channel, the
  manifest, `features/progress/application/body_metrics.dart`; release docs at implementation. **No backend,
  schema, RLS, RPC or `contracts/` change** (imports use RFC-0007 §C.1's existing upsert).
- Sources: D-045, D-047, D-054 (nothing missing), D-055, REA4 TECHNICAL-1.8.2 §B.9 and Part C row C38,
  [RFC-0007](RFC-0007-parity-server-support.md) §C.1 and §E, [RFC-0010](RFC-0010-progress-rules-parity.md)
  §C and §G.

The Health Connect facts below that RFC-0006 §L did not read (the read and Changes APIs, the default read
window, token expiry, data origins) are the author's knowledge, **not re-read in this session** (no page
was fetched); HC2 reads the official pages first and corrects this amendment in its handoff if a fact
differs.

## Problem and non-goals

### A. Problem

RFC-0006 Q-12 answered "no weight or height, no reads" because D-045 named workouts only. D-054 now
requires parity with 1.8.x, and REA4 decoded the reference's Health Connect service (B.9): it **reads and
writes weight and height**, imports what other apps write through the Changes API with a stored token,
excludes its own records, and writes a weight in kg with two decimals, timestamped at the entry time when the
entry is for today and at 23:59:59 of the day otherwise. REA4 row C38 marks this MISSING and names an RFC-0006
amendment, then HC2.

RFC-0010 also adds **partial sessions** (counted, resumable). RFC-0006 §D.2 writes only completed sessions.

### Non-goals (unchanged from RFC-0006 unless listed)

- No other reads: no steps, heart rate, sleep, workouts of other apps, body fat, BMR or nutrition.
- No `READ_HEALTH_DATA_IN_BACKGROUND` and no `READ_HEALTH_DATA_HISTORY`: AZM reads only while open and only
  within Health Connect's default window (§C.3).
- No body-fat record (`BodyFatRecord`) even though RFC-0010 adds a picker: the reference does not sync it and a
  visual estimate is not a measurement worth writing to a shared store (Q-A9).
- No `WorkManager`, no iOS (HK1), no Google Fit, no server-to-server sync.
- Pause segments stay a follow-up, now named **HC3** (RFC-0006 called it HC2; the SESSIONS row HC2 is this
  amendment's weight and height work). Recorded as source conflict SC-A1.

## User and system impact

- The "Sync to Health Connect" switch now also keeps AZM's weight and height in step with Health Connect: a
  weight or height saved in AZM is written there, and one logged by a scale app or another fitness app appears
  in AZM's weight log and BMI.
- The explanation sheet and the privacy notice no longer say "AZM reads nothing"; they say exactly what is
  read (§G).
- Partial sessions that the server records (RFC-0010 §C) are written like completed ones.
- System: four more health permissions, a Changes-token store in the existing `azm.health_connect.v1` key,
  a few more channel methods; no server work.

## Proposed design

### B. Records (amends RFC-0006 §B.1–§B.3)

| Record | Permission | Direction | Fields AZM sets or reads |
|---|---|---|---|
| `ExerciseSessionRecord`, `ActiveCaloriesBurnedRecord` | as RFC-0006 | write | unchanged; plus partial sessions (§D) |
| `WeightRecord` | `android.permission.health.WRITE_WEIGHT`, `READ_WEIGHT` | write and read | `time`, `zoneOffset`, `weight` (`Mass.kilograms`), `metadata` |
| `HeightRecord` | `android.permission.health.WRITE_HEIGHT`, `READ_HEIGHT` | write and read | `time`, `zoneOffset`, `height` (`Length.meters`), `metadata` |

RFC-0006 §B.3's first bullet ("no body weight, height or BMI") and §A.3's "No reads" and "Workouts only" are
replaced by this table. BMI is never written (Health Connect has no BMI record; it is derived).

### C. Permissions and the read model

#### C.1 Manifest (amends §C.2)

Six health permissions, exactly: `WRITE_EXERCISE`, `WRITE_ACTIVE_CALORIES_BURNED`, `READ_WEIGHT`,
`WRITE_WEIGHT`, `READ_HEIGHT`, `WRITE_HEIGHT`. HC1's merged-manifest test (criterion 11) asserts the six and
still asserts the absence of every other `android.permission.health.*`, `READ_HEALTH_DATA_IN_BACKGROUND` and
`READ_HEALTH_DATA_HISTORY`. The rationale activity and alias are unchanged.

#### C.2 Permission flow (amends §C.3)

- The switch requests all six in one Health Connect screen after AZM's updated explanation (§G).
- **Partial grants are honoured per type:** exercise granted is the switch's only requirement (as today);
  weight read/write and height read/write each enable only their direction. The row's state line says what is
  shared ("Workouts and weight", "Workouts only", …). Calories denied keeps RFC-0006's rule.
- **Existing HC1 users** (switch already on, two permissions): on the first app start with HC2, AZM shows the
  updated explanation once as a card in Settings, never a system prompt by itself; "Allow weight and height"
  launches the request for the four new permissions; "Not now" keeps workouts-only and never asks again unless
  the user taps the row (no nagging, RFC-0006 §C.3 step 6).
- The two-cancel rule and "Open Health Connect" are unchanged.

#### C.3 Reads with change tokens

- **First read (after a read permission is granted):** `readRecords` for the granted type over the window
  Health Connect allows by default (records from up to **30 days before the first grant**; HC2 verifies the
  figure), paged, then `getChangesToken(ChangesTokenRequest(setOf(WeightRecord::class)))` (and one token for
  height), stored per type in `azm.health_connect.v1` (`changeTokens.weight`, `changeTokens.height`).
- **Later reads:** `getChanges(token)` until `hasMore` is false, storing `nextChangesToken` after each page
  **only after** the page's values were applied (so a crash re-applies a page, which is idempotent, §E).
- **Token expiry:** a token unused for about 30 days expires (`changesTokenExpired`); AZM then re-runs the first
  read over the default window and takes a new token. Nothing is lost that the window still holds.
- **When:** app start, app resume, opening Report, and right after a grant. Foreground only (RFC-0006 §D.3).
  Each read re-checks `getSdkStatus` and `getGrantedPermissions`.

#### C.4 The origin filter

- Every read **drops records whose `metadata.dataOrigin.packageName` is AZM's own application id** (the
  reference does the same, B.9). AZM's own writes therefore never come back as imports, and a write-read loop
  cannot happen.
- No include list: AZM accepts every other origin the user allowed in Health Connect (a scale app, a watch,
  manual entries in Health Connect itself). Health Connect, not AZM, decides which apps may write there.
- Deletion changes (`DeletionChange`) carry only a record id: AZM acts on one only if that id is the source of
  a value it imported (§E.2).

### D. Writes (amends §D)

#### D.1 Weight and height on save

- Written when the user **saves** a weight or height in AZM (the Report weight sheet, the result screen, the
  onboarding rulers, the BMI sheet) and the matching write permission is granted. Not written for values
  that arrived by import (§C.4 already prevents the echo; this rule prevents a copy under AZM's name).
- **Time:** the entry instant when the entry is for today; otherwise 23:59:59 local of the chosen day (B.9). The
  zone offset is the device's for that instant.
- **Value:** kg with two decimals, half-up, from AZM's canonical kg (AGENTS.md); height in metres from AZM's
  `height_m`. The display unit never changes what is written.
- **Metadata:** `Metadata.manualEntry(clientRecordId, clientRecordVersion)` — a person typed the value
  (RFC-0006 uses `activelyRecorded` for sessions; a typed weight is a manual entry). HC2 confirms the factory
  name in `connect-client` 1.1.0.
- **Idempotency key:** `clientRecordId = azm-weight-<local_date>` / `azm-height-<local_date>` (AZM keeps one
  value per local day, RFC-0007 §C.1), `clientRecordVersion` = the save's epoch milliseconds, so a later edit
  of the same day overwrites and a replayed older write is ignored (upsert only when the version is higher).
- **Removal in AZM:** clearing or deleting a day's value deletes AZM's record for that day by client record id
  (only AZM's own record; RFC-0006 §F.1).
- **Outbox:** body writes use the same serial outbox (RFC-0006 §E.1) with a `kind` field (`session`,
  `weight`, `height`, `delete`), the same 50-entry and 30-day limits, and the same drain triggers. The key's
  `version` becomes 2; a version-1 document is migrated by adding `kind: session` to each entry.
- **No server dependency:** a guest's device value is written too (RFC-0006 Q-10's guest rule).

#### D.2 Partial sessions (amends the §D.2 table)

| Case | Written? | Why |
|---|---|---|
| Ended early with at least one completed set, and the server's `abandon_workout` answered `status: partial` (RFC-0010 §C.3) | **yes, at that answer** | it counts as training everywhere (RFC-0010 §C.6); the reference writes at exit too (B.9 command 6) |
| Ended with zero completed sets (`abandoned`) | no | unchanged |
| A resumption that completes | yes, as its own session | each server session is one Health Connect session (its own `client_session_id`), so the two parts appear as two sessions with their true times |

Fields as RFC-0006 §B.2; calories from RFC-0006 §B.4 with the partial's active seconds.

### E. Imports into AZM

#### E.1 Where an imported value goes

- **Permanent user with an in-force health notice:** into `body_measurements` through RFC-0007 §C.1's upsert
  on `(user_id, local_date)`, exactly like a typed value (`measured_at` = the record's time; the server derives
  the local day). No new column, RPC or contract.
- **Guest:** into the device store `azm.body_metrics.v1` (ADR-0008 §2).
- **Permanent user without an in-force notice** (withdrawn): nothing is read; the switch is already off
  (RFC-0006 §F.3).
- Out-of-range values (outside AZM's 20–300 kg or 0.5–2.8 m server bounds, and the ruler's 100–250 cm for
  display) are skipped and counted in the debug log only.

#### E.2 Which value wins on a day

- **Per local day, AZM's own typed value wins over imports.** `azm.health_connect.v1` keeps `importedDays`
  (`{ "<local_date>": { "weight": "<recordId>", "height": "<recordId>" } }`, last 400 days). An import writes a day
  only when the day has no AZM value, or its value is still the one imported earlier (the day is in
  `importedDays` for that type).
- Several imported records on one day → the latest by record time.
- A typed save in AZM removes that day's entry from `importedDays` (the user's value now rules).
- **A deletion change** for a record id held in `importedDays`: AZM clears that day's imported value (server row
  field set to null, or the row deleted if empty, per RFC-0007 §C.1; device value removed) and drops the entry,
  so a value the user deleted in their scale app does not linger in AZM (Q-A5).
- Multi-device: `importedDays` is per phone. A second phone with sync on imports the same records into the same
  day rows; the upsert merges them, so the server holds one value per day either way.
- **Idempotency:** applying a page twice writes the same day values (upsert), so a crash between applying a page
  and saving the token is harmless.

#### E.3 What the user sees

Imported values appear in the weight chart, the heaviest/lightest figures, BMI, the calorie estimate's
weight input (RFC-0006 §B.4 "a weight the user entered" now reads "entered in AZM **or imported from Health
Connect with the user's permission**"; Q-A7) and the export. The weight sheet marks an imported day with a
small "From Health Connect" line; editing it makes it AZM's.

### F. Deletion and lifecycle (amends §F)

- **Account deletion (SET-12):** the unticked checkbox becomes "Also remove the workouts, weight and height AZM
  saved to Health Connect on this phone"; ticked, it deletes AZM's own `ExerciseSessionRecord`,
  `ActiveCaloriesBurnedRecord`, `WeightRecord` and `HeightRecord` (each filtered to AZM by Health Connect),
  then revokes. Records of other apps that AZM imported are **never** deleted from Health Connect.
- **`delete_training_history` and health-notice withdrawal (RFC-0005):** the same four-type checkbox, since both
  destroy AZM's body data too.
- **Restart progress (`reset_progress`, RFC-0010 §F):** the checkbox covers **workouts only** (sessions and
  calories); weight and height stay in AZM and in Health Connect, matching what the reset keeps.
- **Sign-out:** as §F.4, and also clears `changeTokens` and `importedDays`, so a second account on the phone
  starts a fresh first read and never inherits the first account's import map.
- **Disconnect:** clears the tokens and the map as well as the outbox.

### G. UI and strings (amends §G)

- States gain "On · workouts only", "On · workouts and weight", "On · workouts, weight and height" and the
  one-time "Allow weight and height" card (§C.2). Loading, unavailable, revoked and error states are unchanged.
- **Explanation sheet copy (replaces `healthConnectExplainBody`; drafts for the L10N review, new keys in an
  `hc2` block at the end of each ARB file, the old key kept until HC2 removes its last use):**

| Key | Arabic draft | English draft |
|---|---|---|
| `hc2ExplainBody` | عند إكمال تمرين أو إنهائه بعد أداء جزء منه، يضيفه عزم إلى Health Connect على هذا الهاتف: اسم التمرين، ووقت بدئه وانتهائه، وتقدير للسعرات إن كان وزنك مسجّلًا. ويحفظ عزم فيه الوزن والطول اللذين تسجّلهما في عزم، ويقرأ منه الوزن والطول اللذين تسجّلهما تطبيقات أخرى ليضيفهما إلى سجل وزنك في عزم. لا يقرأ عزم أي بيانات أخرى من Health Connect، ويمكن إيقاف المزامنة في أي وقت من الإعدادات. | When you finish a workout, or end one after doing part of it, AZM adds it to Health Connect on this phone: the workout name, its start and end time and, if your weight is recorded, a calorie estimate. AZM also saves the weight and height you enter in AZM there, and reads the weight and height other apps save there to add them to your AZM weight log. AZM reads nothing else from Health Connect, and you can stop syncing at any time in Settings. |
| `hc2ExplainServerNote` | لأصحاب الحسابات: يُحفظ سجل الوزن في عزم على خوادم عزم ضمن بيانات التمرين والجسم، ويُحذف بحذف سجل التمارين أو بسحب الموافقة. | With an account, your AZM weight log is stored on AZM's servers with your training and body data, and is deleted when you delete your training history or withdraw consent. |
| `hc2StateWorkoutsOnly` / `…Weight` / `…WeightHeight` | يعمل · التمارين فقط / يعمل · التمارين والوزن / يعمل · التمارين والوزن والطول | On · workouts only / On · workouts and weight / On · workouts, weight and height |
| `hc2AllowBodyCardTitle` / `…Body` / `…Allow` / `…NotNow` | مزامنة الوزن والطول؟ / يمكن لعزم حفظ وزنك وطولك في Health Connect وقراءة ما تسجّله تطبيقات أخرى. / السماح بالوزن والطول / ليس الآن | Sync weight and height too? / AZM can save your weight and height to Health Connect and read what other apps record. / Allow weight and height / Not now |
| `hc2FromHealthConnect` | من Health Connect | From Health Connect |
| `hc2RemoveCheckboxAll` | إزالة التمارين والوزن والطول التي حفظها عزم في Health Connect على هذا الهاتف أيضًا | Also remove the workouts, weight and height AZM saved to Health Connect on this phone |

Gender-neutral Arabic per RFC-0006 §G.3; "Health Connect" in Latin script.

### H. Google Play (amends §H)

- **Health apps declaration:** re-filed with all six permissions (Play: a new data type requires a new filing).
  Draft justifications:
  - **Weight / height (read):** "When the user turns on 'Sync to Health Connect', AZM reads the body weight and
    height that other apps or devices (for example a smart scale) saved to Health Connect, and adds them to the
    user's weight log and BMI in AZM. AZM reads only weight and height, only while the app is open, and uses
    them only for the weight log, BMI and the workout calorie estimate shown to the user."
  - **Weight / height (write):** "When the user records their weight or height in AZM, AZM saves it to Health
    Connect so the user's other health and fitness apps can use it."
- **Limited use:** imported values are used only for features visible in AZM (weight log, BMI, calorie
  estimate); never for ads (D-044), analytics (D-009), or any transfer except the user's own account storage.
- HC1's release gating (the flag and the S21 step) is unchanged; HC2's permissions ship in the same filing.

### I. Privacy notice and Data Safety deltas (amends §I)

- **Notice row 17 (replaced):** Health Connect (Android, optional): AZM saves completed **and partially done**
  workouts (title, times, an estimated calorie value with a weight) and the weight and height the user enters
  in AZM; it **reads weight and height** that other apps saved, adds them to the AZM weight log (stored on AZM's
  servers for account holders who gave the health notice, on the phone for guests), and reads nothing else. The
  deletion text adds weight and height to what the removal option covers, and says imported values are deleted
  from AZM with the training and body data but never from the other app or Health Connect.
- **Data Safety:**

| Question | Proposed answer | Reason |
|---|---|---|
| Collected data types | Body weight and height under **Health and fitness**, already declared for the RFC-0007 weight log (if `play-data-safety.md` does not yet list them, BEP1's server log requires the row anyway); **source** gains "from Health Connect"; optional; purpose App functionality | Play: "collect" means sent off the device; an imported value reaches AZM's server for account holders |
| Shared | unchanged answer for writes (RFC-0006 Q-9) | the user-initiated / prominent-disclosure exemption covers the added write types |
| Health Connect reads | declared in the Health apps form (§H) | Play requires each read permission justified |
| Re-file triggers | add: any further read type | |

`SECURITY_AND_PRIVACY.md`'s Health Connect section gains the read scope, the origin filter and the import map.

## Data, contracts and compatibility

- **Backend and contracts:** none. Imports use data-access 1.5.0's `body_measurements` upsert as typed values
  do; the history and export already carry the rows.
- **Device storage:** `azm.health_connect.v1` document `version` 1 → 2: `outbox[].kind`, `changeTokens`,
  `importedDays`; a corrupt or unknown version is handled by RFC-0006 §E.1's rule.
- **Other rows:** HC2 touches `body_metrics.dart` (the save hook); BOD1a/BOD1b and PF5 own the weight sheet UI.
  HC2 adds the "From Health Connect" line through a small additive parameter on the sheet, recorded.

## Security, privacy and abuse

- **Minimum scope:** two read types, foreground only, default window, own records filtered.
- **No echo or amplification:** origin filter; one value per day; serial drain.
- **Shared phones:** sign-out clears tokens and the import map (TM-39 extended).
- **Untrusted input:** an imported value is a number in range or it is skipped; no free text is read.
- **Threat rows (HC2 adds):** TM-47 a malicious or buggy app floods Health Connect with weights (one value per
  day, range checks, AZM's typed value wins); TM-48 imported values outlive their deletion in the source app
  (deletion changes clear imported days, §E.2).

## Alternatives

1. **Keep RFC-0006 Q-12 (no body sync).** Fails D-054. Rejected.
2. **Write only, no reads.** Half the reference's behaviour; a scale user would still type every weight.
   Rejected.
3. **Imports stay on the device, never uploaded.** Avoids "collection", but the device and server logs then
   disagree for account holders and a new phone loses them. Rejected; the explanation and notice disclose the
   upload.
4. **Last-modified wins between AZM and imports.** Simpler, but a scale reading taken later the same day would
   overwrite the user's typed correction. Rejected for "AZM's typed value wins".
5. **`READ_HEALTH_DATA_HISTORY` for a full backfill.** More data, one more sensitive permission and review
   question, no user need shown. Rejected.

## Rollout, migration and rollback/forward fix

- Rollout: accept this amendment; HC2 after HC1 (merged), BOD1a's sheet surfaces if it lands first (no
  dependency on BEP2); S21 files the declaration with six permissions.
- Migration: the device document 1 → 2 (§Data).
- Rollback: the flag hides everything; a release without the four permissions plus a re-filed declaration
  removes the reads and writes; written records stay the user's.

## Test and observability plan

- **Dart (fake port):** first read and token storage; changes paging with the token saved after apply; expired
  token → re-read; origin filter; day rule (typed wins, imported replaceable, latest of a day); deletion change
  of an imported id; out-of-range skip; guest vs permanent+notice vs withdrawn routing; write on save with the
  23:59:59 rule and version; removal deletes by client record id; outbox v1 → v2 migration; partial-session
  enqueue; sign-out and Disconnect clearing; the checkbox per flow (four types vs workouts only).
- **Kotlin JVM (`connect-testing`):** weight/height record mapping and metadata; upsert by client id and version
  (older version ignored); `getChanges` paging; filtering by `dataOrigin`.
- **Widget and goldens:** the new states, the one-time card, the updated explanation sheet, the "From Health
  Connect" line; AR/EN, RTL, 200 %; goldens listed for the Windows render.
- **Static:** the six-permission manifest assertion.
- **Device (batched DV3, awaiting device):** grant all six and a partial set; a value entered in the Health
  Connect app appears in AZM after resume; AZM's own write does not re-import; deleting it in Health Connect
  clears the AZM day; Disconnect and SET-12 removal with weight/height.

## Open questions and decision

| # | Question | For | Recommended answer |
|---|---|---|---|
| Q-A1 | Read and write weight and height (four permissions), replacing RFC-0006 Q-12? | owner | **Yes** (D-054, C38). |
| Q-A2 | One switch for everything, with per-type partial grants? | owner | **Yes**; no second switch, the state line says what is shared. |
| Q-A3 | Existing HC1 users: a one-time Settings card, never an unprompted system dialog? | owner | **Yes.** |
| Q-A4 | Upload imported values to the server for account holders with the health notice? | owner, legal | **Yes**, disclosed in the explanation and the notice; Data Safety "collected, optional". |
| Q-A5 | A deletion in Health Connect clears the imported day in AZM? | owner | **Yes**, only for values AZM imported and the user has not edited. |
| Q-A6 | No history and no background read permission? | owner, legal | **Yes** (minimum scope). |
| Q-A7 | Imported weights feed the calorie estimate (amends RFC-0006 §B.4 "entered in AZM")? | owner, privacy | **Yes**: the user chose to share them with AZM; the estimate still never uses a default weight. |
| Q-A8 | Partial sessions written to Health Connect? | owner | **Yes** (RFC-0010 Q-14). |
| Q-A9 | Body fat, BMR or BMI to Health Connect? | owner | **No.** |
| Q-A10 | The pause-segment follow-up renamed HC3? | coordinator | **Yes** (SC-A1). |

**Decision:** **Proposed.** Acceptance needs Q-A1..Q-A10 answered (Q-A4, Q-A6 and Q-A7 confirmed by, or left
to, the legal review) and the frontend owner's review of §C–§E. On acceptance the coordinator records the next
D-number, marks RFC-0006 "amended by A1" in the README index and opens HC2.

## M. HC2 (bounded implementation brief)

- **Objective:** Health Connect weight and height write and read per this amendment, plus partial-session
  writes, behind the existing `AZM_HEALTH_CONNECT` flag; proven with fakes, device steps awaiting DV3.
- **Lane / owner:** frontend, cloud for code and JVM/widget tests (D-040); device steps batched.
- **Depends on:** this amendment `Accepted`; HC1 merged (it is, b8); for partial sessions, PRG1 merged (or HC2
  ships the session part dormant behind the server's `partial` answer, with its test); BOD1a's sheet if it
  merged first (call site only).
- **Allowed paths:**
  - `frontend/lib/features/health_connect/**`
  - `frontend/lib/features/progress/application/body_metrics.dart` (the save and import hooks only)
  - `frontend/lib/features/progress/presentation/body_metric_sheets.dart` (the "From Health Connect" line only)
  - `frontend/lib/features/profile/presentation/**` and `frontend/lib/features/privacy/**` (the checkbox copy
    and the one-time card only)
  - `frontend/lib/app/state/**` (the partial-session listener beside HC1's completion listener)
  - `frontend/lib/app/l10n/app_{en,ar}.arb` (one `hc2` block at the end of each) and the generated l10n
  - `frontend/android/app/src/main/**` (manifest permissions, the Kotlin channel), `frontend/android/app/src/test/**`
  - `frontend/test/**`, `frontend/integration_test/**` (awaiting device)
  - `docs/architecture/{THREAT_MODEL,SECURITY_AND_PRIVACY}.md`, `docs/design/UI_CONTRACT.md`,
    `release/{play-data-safety,privacy-notice-delta}.md` (the §I rows only), `docs/runbooks/RELEASE_ANDROID.md`
    (the six-permission declaration step), `docs/handoffs/**`, `docs/STATUS.md`
  - Not: `backend/**`, `contracts/**`, `docs/product/**`.
- **Non-goals:** body fat, BMR, pause segments (HC3), history or background reads, iOS.
- **Acceptance criteria:**
  1. The port gains `readWeights/readHeights(window)`, `getChangesToken`, `getChanges`, `insertBody`,
     `deleteBodyByClientId`; the fake implements them; every Dart test uses the fake.
  2. §C.3 reads: first read, token per type, paging with the token saved after apply, expiry → re-read.
  3. §C.4 origin filter and §E.2's day rule, each case tested.
  4. §E.1 routing for guest, permanent with notice, and withdrawn.
  5. §D.1 writes on save: time rule, two-decimal kg, metres, `manualEntry` metadata, client id per day, version
     from the save instant; removal by client id; no write for imported values.
  6. §D.2 partial-session enqueue on the server's `partial` answer; abandoned not written.
  7. The outbox document 1 → 2 migration and the four `kind` values.
  8. §C.2 partial grants, the state line, the one-time card for HC1 users with no unprompted request.
  9. §F flows: SET-12, delete-history and withdrawal remove four types when ticked; reset removes workouts only;
     sign-out and Disconnect clear tokens and the import map.
  10. Kotlin JVM tests for the body records, versioned upsert, changes paging and origin filtering.
  11. The release manifest test asserts exactly the six permissions and the absence of background/history read.
  12. §G strings in AR/EN; widget tests and goldens (listed, not committed) for every new state at 100 % and
      200 %; TalkBack order.
  13. Device proof listed as awaiting DV3 with the steps of the test plan.
  14. The docs and release rows of the allowed paths updated.
- **Verification commands** (from `frontend/` unless noted):

```text
flutter pub get && flutter gen-l10n
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
(cd android && ./gradlew :app:testDebugUnitTest)
flutter build apk --debug --dart-define=AZM_HEALTH_CONNECT=true
AZM_ALLOW_DEBUG_SIGNED_RELEASE=true flutter build apk --release --split-per-abi
apkanalyzer manifest print build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
flutter test integration_test/hc2_health_connect_body_test.dart -d <device-id>   # DV3, 425 dp test phone
pwsh docs/delivery/verify-governance.ps1                                         # repository root
git diff --check
```

- **Size guard:** about 15 files; split HC2a (channel, reads, imports) and HC2b (writes, flows, UI, docs) if it
  passes about 25.
