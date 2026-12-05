# RFC-0002: Local workout reminders

- Status: **Accepted** (coordinator, 2026-10-20, under the owner's standing delegation "take the recommended option"; the owner may reverse any answer with one line)
- Amended: 2026-10-29, D-054 / ONB2-C01: the explanation may also open once after the onboarding plan (amendment note at the end)
- Proposed: 2026-10-20 (DOC1)
- Author/owner: DOC1 docs session; accountable owner is the product owner (decision D-032 was taken by the coordinator under the owner's delegation, reversible by one line)
- Reviewers: technical lead (frontend, Android/iOS platform rules), privacy reviewer (PDPL and Play Data Safety sections), owner (the questions in the last section)
- Deadline: before SR6 starts (wave W14c; SR6 waits for this RFC to be `Accepted`)
- Affected sessions/modules: frontend only — a new `features/reminders` module, the Settings list, the workout summary screen, the Android and iOS runners, `OVERVIEW.md` (one dependency), `UI_CONTRACT.md`, `THREAT_MODEL.md`, `SECURITY_AND_PRIVACY.md`. **No backend, schema, RLS, RPC or contract change.**

## Problem and non-goals

### Evidence

The 2026-10-20 design comparison with the design reference ranked reminders as the largest retention gap:

- **G-18, P0 for retention** (the private design analysis): AZM has nothing today. D-012 left notifications open and D-021 hid the three notification frames (ONB-13, SET-04, STATE-04). The gap row asks for several reminders with weekdays, a 30-minute snooze, a reminder offered after the first workout and an explanation before the permission prompt, plus prayer-time awareness from the 2026-10 audit.
- **Measured reference behaviour** (the private design analysis, described here in AZM's own words; none of its copy is reused):
  - **F4:** a screen explaining the value of reminders comes *before* the operating-system notification prompt. The user decides in context, and the system dialog is the second step.
  - **F16:** right after the first workout, the result flow asks the user to pick a time for the next workout, with an explicit "no reminder" exit.
  - **F24:** settings hold several reminders. Each has a time, the weekdays it repeats on, an on/off switch and a delete action.
  - **BR-12:** a notification offers a 30-minute snooze.
  - **§9 (performance):** the reference arms inexact `RTC_WAKEUP` alarms one at a time, plus a cycle alarm and a job; the report notes a delay window of up to an hour. It re-arms after reboot (`BOOT_COMPLETED`, §11).
  - **§10 (security):** its reminder broadcast receiver is **exported without a permission**, so any app on the device can fire its actions (low risk: nuisance or a fake notification). **AZM must not repeat this.**

### Problem

A user who finishes a first workout has no reason to come back on day two, and AZM cannot reach them. Retention depends on a nudge at a time the user chose, on days they chose, that costs them one tap to silence. D-032 fixes the constraints: local device notifications only, no push server, no third-party notification service, and no personal data leaves the device.

### Non-goals

- No push notifications, no FCM/APNs provider, no server-triggered or marketing messages. A server sends nothing; the backend is untouched.
- No new personal data field. In particular no `profiles` column and no Supabase table (see "Data, contracts and compatibility").
- No location permission and no prayer-time calculation in SR6 (Open question 1 recommends none; the design keeps a door open).
- No exact alarms (`SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`) and no foreground service.
- No streak-protection, "we miss you", or social notifications; the only notification type is "your chosen workout time".
- No notification analytics. Analytics stay undefined under D-009; this RFC adds no event.
- No in-app review prompt (SR5/D-034) and no paywall logic (SP1); this RFC only fixes the order in which they share the post-workout moment.

## User and system impact

- **User:** can add up to five reminders, each with a time and weekdays; gets one local notification per occurrence; can snooze it for 30 minutes or switch the reminder off in one tap; sees honest states when the system permission is denied or later revoked. The first offer arrives only after a completed workout, never during onboarding, never before value has been shown.
- **System:** a new Dart module, one new plugin dependency, a handful of manifest entries on Android and one delegate line on iOS. No network call, no server cost, no migration, no change to published content (ADR-0003 unaffected) or the active-workout recovery document (ADR-0004 unaffected).
- **Behaviour on delay:** Android delivery of inexact alarms can be late by minutes (the reference measured up to an hour). The copy says "around", never "at exactly".

## Proposed design

### 1. Principles (D-032, restated as testable rules)

1. Everything runs on the device. Reminder settings are never written to Supabase, logs or analytics.
2. The notification text is static, localized, and carries no personal data: no name, no streak, no weight, no workout title (lock-screen disclosure). It is never promotional.
3. The system permission prompt follows an in-app explanation, and only a user action can trigger either.
4. AZM schedules **inexact** alarms. A late reminder is acceptable; an extra special permission, an extra Play declaration, and a battery cost are not.
5. A reminder that cannot be delivered (permission off) is shown as such; it is never silently dropped and never nags.

### 2. Storage on the device (no profile field)

One `shared_preferences` key, in the style of `azm.workout_sounds.v1` and the other versioned keys the app owns: `azm.reminders.v1`, a JSON document:

```json
{
  "version": 1,
  "reminders": [
    { "id": "r1", "minuteOfDay": 1080, "weekdays": [6, 1, 3], "enabled": true }
  ],
  "lastTrainedOn": "2026-10-20",
  "offerShown": true,
  "permissionAsked": true
}
```

- `weekdays` are ISO weekdays (1 = Monday … 7 = Sunday); `minuteOfDay` is wall-clock local time, 0–1439. Maximum **5** reminders; maximum **3** occurrences on any one local day (enforced when editing and again by the planner).
- `lastTrainedOn` is a local date written when the summary confirms a **completed** workout (an abandoned workout does not count, consistent with D-033). It lets the planner drop today's remaining occurrences once the user has trained.
- `offerShown` makes the post-workout offer a one-time event per install; `permissionAsked` records that our explanation was shown (the OS state itself is always read from the OS, never inferred from this flag).
- A corrupt or unknown-version document is treated as empty (state reported, no crash, nothing scheduled) and is not overwritten until the user acts.
- **Why no `profiles` column:** the schedule is device state, not account state. A server copy would be personal data in transit and at rest for no benefit, would force an RLS/migration review, and would be wrong on a second device whose OS permission and alarms are separate. The profile already holds `timezone` (default `Asia/Riyadh`) but reminders deliberately ignore it: they follow the device clock (section 4).
- **Sign-out and account deletion** cancel every AZM reminder and remove the key (Open question 3). Reminders are not tied to a user id, so a guest-to-Google upgrade (same uid, ADR-0008) keeps them.

### 3. Scheduling model: a rolling window of concrete occurrences

Instead of one repeating trigger per weekday, the app keeps **a window of one-shot notifications** that a pure function plans:

`planOccurrences(reminders, now, lastTrainedOn, horizonDays = 28, cap = 56) → List<PlannedNotification>`

- Take each enabled reminder, expand its weekdays over the next 28 local days, drop occurrences in the past, drop an occurrence on a date equal to `lastTrainedOn`, enforce the per-day cap of 3, sort by instant and keep the **soonest 56**.
- 56 leaves eight of iOS's 64 pending slots free for the snooze and any later type. With two reminders every day the window is exactly 56; one reminder needs at most 28.
- Notification ids come from a reserved range (10000–10999 scheduled, 11000 snooze). Reconciling removes AZM's own pending ids and re-adds the plan; it never calls a blanket `cancelAll` so a future notification type is not touched.
- **Reconcile** runs on: app start, app resume, any edit of the reminder set, a confirmed completed workout, an in-app language change (SR2 persists the language; notification text is localized at schedule time), sign-out, and a change in permission state. It is idempotent: the same input always yields the same pending set.

Why not one repeating weekly trigger per weekday (`matchDateTimeComponents`)? It is simpler and survives months without opening the app, but it cannot (a) skip today's reminder after the user already trained, (b) cap daily volume, (c) stop after long inactivity, or (d) later express a prayer-relative time that changes every day. The trade-off is that after 28 days without opening the app the reminders end. That fade-out is deliberate: a user who has not opened AZM in four weeks is more likely to disable all notifications (a permanent loss of the channel) than to return because of a fifth reminder. Open question 2 lets the owner choose otherwise; the fallback (repeating triggers) is recorded under "Alternatives".

Snooze: a notification action "Remind me in 30 min" schedules one one-shot notification (id 11000) 30 minutes ahead, without opening the app. Rules: the snoozed notification itself carries no snooze action (one snooze per occurrence); a snooze that would fall between 23:00 and 05:00 local is dropped; the value is fixed (no setting). Android needs a top-level background entry point for the action; SR6 must prove it on a device and, if it cannot, ship without snooze and record the follow-up SR6b rather than faking it (acceptance criterion 9).

Tap: the notification opens the app at its normal launch route (Home, behind the existing session gate). The payload is a single opaque constant that the app compares and otherwise ignores; it never carries a route, URL, user id or workout id, so a forged payload cannot steer navigation.

### 4. Time zones, DST, reboot, update, uninstall

| Event | Behaviour | Source / proof |
|---|---|---|
| Different device time zone (travel) | Occurrences are computed from the device clock at reconcile time. A time zone change while the app is closed leaves already-scheduled instants at the old wall-clock time until the next start or resume (at most the 28-day window); documented limitation. A native `TIMEZONE_CHANGED` receiver is **not** added in SR6 (it would be one more manifest entry to secure) | device check, criterion 11 |
| DST | Each occurrence is built from a local wall-clock date and time using the platform time zone rules for **that date**, so a window spanning a transition keeps 18:00 at 18:00. Saudi Arabia has no DST; the case matters for users abroad. A wall-clock time that does not exist (spring forward) moves to the next valid minute; an ambiguous one (fall back) takes the first | unit tests with two `timezone` locations |
| Device reboot | Android cancels every alarm when the device shuts down (documented). The plugin's boot receiver (needs `RECEIVE_BOOT_COMPLETED`) restores its stored notifications; the app also reconciles on its next start. iOS pending notifications persist across reboot | Android docs; criterion 10 proves the boot path **before the app is opened** |
| App update | The plugin's receiver also handles package replacement; reconcile on the first launch rebuilds the plan from the stored document, so a payload or plan change in a later version cannot leave stale entries | `adb install -r` check |
| App uninstall | Android removes the app's alarms and data; iOS removes its pending notifications. There is no server state to clean | — |
| Force stop / OEM battery killers | A force-stopped app receives no alarms until the user opens it again. Some OEMs (the plugin's own page names Xiaomi and Huawei) stop background apps and can block reminders; AZM cannot fix this and must not request battery-optimisation exemptions. The reminders screen carries one neutral help line | plugin docs; device note |
| Restore from backup to a new device | Preferences may return, scheduled alarms do not: reconcile on first start; the OS permission is asked again | — |

The design needs only an absolute instant for each occurrence. SR6 first tries to schedule from UTC instants (`TZDateTime.from(localDateTime, UTC)`), which avoids a time-zone-detection dependency, and must prove on a device that the notification fires at the expected local wall-clock time. If that proof fails on either platform, add `flutter_timezone` (below) and set the local location; do not guess.

### 5. Platform rules and the sources behind them

Facts below were checked on **2026-10-20**. Where a source could not be read, that is stated; SR6 must re-verify the starred items at implementation time.

**Android 13+ (API 33) notification permission** — [developer.android.com: Notification runtime permission](https://developer.android.com/develop/ui/views/notifications/notification-permission).
- `POST_NOTIFICATIONS` is a runtime permission for apps on Android 13+. For an app that **targets 33+** the app controls when the dialog appears, and the page recommends using that to explain why. (An app targeting 32 or lower would get the system dialog the first time it starts an activity after creating a channel, losing the in-context request.)
- "Don't allow" blocks every channel; swiping the dialog away leaves the state unchanged. The page does not state how many denials make the dialog stop appearing for apps targeting 33+, so AZM treats any denial as possibly final and always offers a settings deep link.
- An install that upgrades to Android 13 is pre-granted if it had a channel and the user had not disabled notifications; an earlier denial carries over. Below Android 13 there is no runtime permission, but the user can still switch notifications off in system settings.
- AZM's `targetSdk` follows `flutter.targetSdkVersion`; SR6 verifies in the release manifest that it is ≥ 33.

**Notification channels (Android 8+)** — [developer.android.com: Channels](https://developer.android.com/develop/ui/views/notifications/channels). Every notification needs a channel; importance and most behaviour **cannot be changed by the app after creation** (name and description can); recreating a channel with identical values is a no-op; the user controls channels in system settings. AZM creates **one** channel, `azm_workout_reminders`, importance default (sound, no heads-up), category reminder. A later change of importance needs a new id (`…_v2`), so choose carefully now. The channel name is localized and re-registered on language change.

**Android exact alarms** — [Schedule alarms](https://developer.android.com/develop/background-work/services/alarms) and [Android 14 change](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms).
- Inexact alarms are the default recommendation ("most apps can schedule tasks and events using inexact alarms"); exact alarms only when "core functionality depends on a precisely-timed alarm", and the page's examples are alarm-clock and calendar apps.
- `SCHEDULE_EXACT_ALARM` is **denied by default** on Android 14+ for new installs targeting 13+, and the exact-alarm APIs throw `SecurityException` without it. `USE_EXACT_ALARM` is granted on install and cannot be revoked, but only calendar and alarm-clock style apps may use it. The Android pages say it is limited by Google Play policy; the Play policy page itself could not be read in this session (the search returned only third-party summaries), so the exact Play wording is **unverified**.
- **Decision: inexact, no exact-alarm permission.** A workout reminder is not an alarm clock; a minutes-late reminder is harmless; avoiding the permission avoids a user-facing special-access toggle, a possible Play declaration and review risk, and the revoked-permission states that Android 14 introduces. The manifest must contain neither permission (criterion 6).
- Alarms are cancelled at shutdown; the documented remedy is `RECEIVE_BOOT_COMPLETED` plus a receiver, which the plugin supplies.

**iOS** — authorisation is requested once through `UNUserNotificationCenter`; after a denial the only route is the Settings app. The limit of **64 pending local notification requests** per app, of which the system keeps the soonest, is stated by the [plugin page](https://pub.dev/packages/flutter_local_notifications) ("iOS keeps only the 64 most recent pending notifications") and by Apple Developer Forums answers ([thread 811171](https://developer.apple.com/forums/thread/811171), [thread 106829](https://developer.apple.com/forums/thread/106829)); **no first-party Apple documentation page stating the number could be fetched** (the developer.apple.com pages did not render), so treat 64 as a forum-corroborated figure and keep the plan at 56. Repeating requests count once (per the same forum answer) but AZM does not use them. The deployment target is iOS 15.0. iOS builds, signing and device tests need macOS/Xcode (`OVERVIEW.md`): iOS verification is `NOT_RUN` on the Windows development machine.

**Flutter packages** (checked on pub.dev, 2026-10-20; pub.dev shows relative dates only):

| Package | Version | Publisher / status | Verdict |
|---|---|---|---|
| `flutter_local_notifications` | **22.3.2**, "published 8 days ago"; 7.35k likes, 150 pub points, 3.32M downloads; prerelease 23.0.0-dev.4 | verified publisher `dexterx.dev`; releases 22.1.0 → 22.3.2 within about three months | **Choose.** Android + iOS; requires Flutter ≥ 3.38.1, AGP ≥ 8.11.1, `compileSdk` ≥ 35, **core library desugaring enabled**, and a target of API 33+ for the permission. AZM has Flutter 3.47.2, AGP 9.1.0, Java 17, so only desugaring is new. 22.3.0 added `openAppNotificationSettings()` (Android, iOS, macOS) for the denied-permission path. Pin exact (like `audioplayers`/`wakelock_plus`), not the 23 prerelease |
| `timezone` | 0.11.2, "published 8 days ago", IANA database 2025c | verified publisher `labs.dart.dev` | Required (`TZDateTime`) and transitive; depend on it directly |
| `flutter_timezone` | 5.1.1, "published 17 days ago" | verified publisher `wolverinebeach.net`; a fork of `flutter_native_timezone` made because that package lacked maintenance | **Fallback only** (section 4). Its page does not state that the returned name is an IANA identifier; verify before use |
| `permission_handler` | 13.0.2, "published 46 days ago" | verified publisher `baseflow.com` | **Not needed.** Its page lists notification among permissions that show no dialog on Android and does not confirm Android 13+ behaviour; the chosen plugin has its own permission and "enabled?" calls, so a second permission plugin is avoidable weight |
| `awesome_notifications` | 0.12.1, "published 3 months ago" | verified publisher `carda.me`; banner "PLUGIN UNDER DEVELOPMENT" | **Reject.** Documented as incompatible with `flutter_local_notifications`, heavier surface, push add-ons built around Firebase |
| `adhan_dart` | 2.0.1, "published 5 months ago", MIT, 160 points | verified publisher `farend.net`; no runtime dependencies, takes coordinates, includes Umm al-Qura | Candidate **only if** Open question 1 chooses option B later |
| `adhan` | 2.0.0+1, "published 3 years ago" | older | Reject (stale) |

SR6 must re-open the plugin's README at the pinned version to confirm the exact API names it uses (the schedule-mode enum, the permission calls, the boot receiver declarations) before writing code; names above were taken from the plugin page's prose, not from its API reference.

Android manifest additions (all in SR6): `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, and the plugin's two receivers, **both `android:exported="false"`**, with no custom `<intent-filter>` actions of AZM's own. Nothing else: no `SCHEDULE_EXACT_ALARM`, no `USE_EXACT_ALARM`, no `WAKE_LOCK` beyond what the plugin's merge adds (SR6 lists the merged manifest in its handoff). iOS: the plugin's `UNUserNotificationCenter` delegate line in `AppDelegate.swift`; no push capability and no background mode.

### 6. Prayer-time awareness (2026-10 audit)

The audit asked whether reminders should respect the five prayers, which in the Saudi market matters daily and during Ramadan (CONTENT_PLAN_V2 §4.9 keeps the Ramadan programme "after iftar" in copy only). Options:

| Option | What the user does | Data and permission | Privacy cost | Engineering |
|---|---|---|---|---|
| **A. None for MVP** | Picks any time (the picker can hold 04:30 or 21:15) | none | none | none |
| **B. City choice, bundled calculation** | Chooses a city from a bundled list (about 15 Saudi/GCC cities, each with fixed coordinates) and may anchor a reminder "30 minutes after Maghrib"; the app calculates times on the device with `adhan_dart` (Umm al-Qura) | no permission; the choice stays on the device | The stored city reveals the user's region and, with a prayer-relative reminder, a religious practice. Religious belief is a sensitive-data category in many regimes, and the Saudi PDPL's sensitive-data definition must be confirmed by legal review (not verified here). It is not transmitted, so it is outside Play's definition of "collected" ("transmitting data … off a user's device"), **but** the shared-preferences file is within Android Auto Backup by default and can reach the user's Google backup; the exclusion rules are per file, so the city could not be excluded without excluding every other preference | per-day computed times fit the rolling window naturally; adds a dependency, a city table, a method choice and an error margin to explain |
| **C. Device location** | Allows location | `ACCESS_COARSE_LOCATION` runtime permission | A new sensitive permission, a second prompt, a Play declaration question, and precise-enough data to place the user | adds the permission plumbing of B plus location |

**Recommendation: A for SR6.** It meets the retention goal without touching a sensitive category, and the schedule model above already accepts a per-occurrence time computed by a function, so B can be added later as an additive field (`anchor`) under a revised RFC with the legal answer in hand. C is rejected: a workout reminder does not justify a location permission. Until then, the Ramadan and prayer need is served by user-chosen times and one optional line of copy on the time picker ("Pick a time that fits around your prayers"); no calculation.

### 7. Localization, accessibility, quiet hours, frequency

- **Strings:** every user-visible string, including the notification title, body, channel name and description, and the snooze action, is an ARB key in `app_ar.arb` and `app_en.arb`; Arabic is written first. Drafts for owner and native-reviewer sign-off (`reminderNotificationTitle`, `reminderNotificationBody`, `reminderSnoozeAction`):

  | Key | Arabic draft | English draft |
  |---|---|---|
  | `reminderNotificationTitle` | موعد تمرينك | Your workout time |
  | `reminderNotificationBody` | حان وقت جلسة اليوم، وبضع دقائق تكفي. | Today's session is ready — a few minutes is enough. |
  | `reminderSnoozeAction` | ذكّرني بعد ٣٠ دقيقة | Remind me in 30 min |
  | `reminderExplainBody` | تذكير في الوقت الذي تختاره، لا أكثر. يبقى على جهازك ولا نرسل عروضًا. | One reminder at the time you pick, nothing more. It stays on your device and we send no promotions. |

- **Gender neutrality:** Arabic copy uses noun phrases and possessives ("تمرينك", "جلسة اليوم"), first-person plural statements about AZM ("لا نرسل"), and an imperative addressed to the app ("ذكّرني"), never a second-person imperative whose form differs for men and women ("ابدأ/ابدئي"). English avoids gendered terms by default. The Arabic digits for the time follow the app's existing numeral policy.
- **Locale at the right time:** notification text is chosen at schedule time from the in-app language (SR2), not the device language, hence the reconcile on language change.
- **Accessibility:** the time picker is Flutter's platform `showTimePicker`; weekday toggles are individually labelled ("Saturday, selected") with 48 dp targets; permission states use text and an icon, never colour alone; every screen is checked at 200 % text scale and TalkBack/VoiceOver reading order in both RTL and LTR. The weekday order follows the locale's first day of the week.
- **Quiet hours:** no configurable quiet-hours setting in v1. The user chooses every time, so a "do not disturb" window would only duplicate that choice and add a screen. The one fixed guard is the snooze rule (nothing 23:00–05:00); the system's own Do Not Disturb and per-channel settings stay in the user's hands. D-021's "quiet-hours UI" is therefore **not** built; SET-04's frame is used for the schedule only.
- **Frequency caps:** at most 5 reminders, at most 3 occurrences per local day, at most one snooze per occurrence, a 28-day rolling horizon, one-tap off. Notification content is never promotional (also keeps AZM clear of marketing-message rules; legal review notes this).

### 8. UI: un-hiding the three frames (D-021)

The frames stay Figma-first (`docs/design/FIGMA_AUDIT.md`): **ONB-13** "Notification Value" `80:162`, **SET-04** "Notification Schedule" `18:179`, **STATE-04** "Notifications Denied" `20:38`. The Figma MCP was unreachable in this session (the Dev Mode server is not enabled), so the frames were **not** inspected; SR6 reads the exact nodes through the MCP and, if it is unavailable, builds from the functional wireframe below (the "approved functional wireframe" route of the definition of ready) and records it.

| Frame | Role after D-032 | Where it appears |
|---|---|---|
| ONB-13 | The **pre-permission explanation** (F4). Its layout is reused; it is **not** placed in onboarding, because onboarding is account-free and one question per step (SF3c) and D-032 fixes the first offer after the first completed workout | Opened from the workout-summary card and from the "Enable" action of SET-04 |
| SET-04 | The **reminders list and editor** | Settings list, a "Reminders" row; deep-linkable route |
| STATE-04 | The **denied / revoked** panel | Inline panel on SET-04 and on the explanation screen |

**Where the prompt appears.** After a workout whose summary confirms `complete`, and only once per install (`offerShown`), the summary shows an inline card (not a modal): the value line, "Pick a time" and "Not now". "Pick a time" opens the explanation screen; its primary action requests the OS permission (Android 13+ and iOS) and then opens the time and weekday editor with defaults. "Not now" ends the offer without nagging; the same function stays one tap away in Settings. On Android ≤ 12 there is no OS dialog, so the explanation leads straight to the editor.

**Default values.** Time 18:00 (Open question 4); weekdays: `training_days_per_week` from the stored profile (3 when unknown) spread as evenly as possible from the locale's first day (a pure, tested function).

**Collision order on the summary** (SA1 save-progress, SR5 review, SP1 soft offer): one post-workout prompt per summary. Order: the guest "save your progress" step (SA1) first, the reminder card second, and the official in-app review (D-034) at the **next** completed-workout summary unless the reminder was declined, so the first summary never stacks three asks (Open question 7).

**States** (each with a widget test and ar/en goldens):

| Screen | Loading | Empty | Error | Success |
|---|---|---|---|---|
| Explanation (ONB-13) | permission state read, buttons disabled | n/a | the OS call failed: message and "try again"; nothing is saved | granted → editor |
| SET-04 list | store and permission read, skeleton rows | no reminders: value card and "Add a reminder" | store unreadable: error view with retry; scheduler failure: row marked "not scheduled" with retry, settings kept | rows with time, weekdays, switch, delete, and "Next: …" line |
| Permission **denied** | — | — | — | STATE-04 panel: explains that reminders are saved but silent, button "Open notification settings" (`openAppNotificationSettings()`); on return the screen re-reads the OS state and reconciles |
| Permission **revoked later** | detected at resume | — | — | same panel plus a badge on the Settings row; reminders are kept and re-armed automatically when permission returns; no Home banner (no nag) |

Resume and offline: the feature is fully local and works offline; every resume re-reads the OS permission and reconciles.

## Data, contracts and compatibility

- **Backend:** none. No migration, RPC, RLS policy, storage bucket, Edge Function or `contracts/` change; ADR-0002 boundaries are not crossed. Account deletion (D-024) needs no server step for reminders.
- **Frontend contracts:** `UI_CONTRACT.md` gains a "Reminders" section and its D-021 row is replaced; `FIGMA_AUDIT.md` statuses for the three frames change from "hidden (D-021)" to the SR6 status. Both are frontend-owned.
- **Shared preferences:** a new versioned key, additive; a downgrade ignores it.
- **Dependencies:** `flutter_local_notifications` (pinned) and a direct `timezone`; recorded in `OVERVIEW.md` "Baseline libraries" by SR6.
- **Android build:** core library desugaring enabled in `frontend/android/app/build.gradle.kts` (the plugin requires it); `minSdk` unchanged; AGP and Flutter versions already satisfy the plugin.
- **Compatibility:** Android 8–12 have no runtime permission (the system and per-channel switches still apply); 13+ prompts on user action; iOS 15+.

## Security, privacy and abuse

- **PDPL:** nothing new leaves the device, so there is no new collection, transfer or processor. The stored values (clock times, weekdays) are low sensitivity. The risk worth review is option B above, deliberately excluded from SR6. The wording of the in-app explanation must not claim stronger privacy than is true: Android Auto Backup is on by default for apps whose manifest does not turn it off (AZM's manifest sets no `allowBackup`; platform default, SR6 confirms in the merged manifest), so the reminder document can be part of the user's own Google backup. State "stays on your device" only with that caveat in the privacy text, or turn backup off for the app (Open question 8, which also covers the active-workout document stored the same way).
- **Play Data Safety:** collected data types are unchanged; reminders are on-device processing that, per Play's definition, need not be disclosed. No SDK in the chosen plugin transmits data (SR6 verifies: no `firebase`, no analytics artifact in `flutter pub deps` or the merged manifest, no new network use). The form still needs an answer for the **permissions** screen if Play lists them; `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED` carry no restricted-permission declaration form to this author's knowledge, and S21 confirms in Play Console. **Not verified here:** the exact current Play wording for exact alarms, which AZM avoids.
- **Apple:** no push entitlement, no `UIBackgroundModes`, no Privacy Manifest data type for reminders; S21 confirms the privacy-nutrition-label answers on macOS.
- **Abuse and nuisance:** the caps in section 7 bound what a bug or a user can schedule. A reminder is never produced by the server, a link, or another app.

Proposed **THREAT_MODEL** entries (SR6 adds them with a new boundary `B6: device-local OS notification services and other installed apps`):

| ID | Threat | Boundary | Mitigations | Verified by | Residual risk |
|---|---|---|---|---|---|
| TM-29 | Another app fires or spoofs AZM's reminder components, or steers navigation with a forged notification payload (the reference's exported receiver, §10) | B6 | every receiver declared by AZM or the plugin is `android:exported="false"`; no custom broadcast actions; the tap payload is an opaque constant that is compared, never parsed; pending intents immutable | release-manifest assertion (criterion 6), unit test that an unknown payload does nothing | OEM-level interference outside the app |
| TM-30 | Lock-screen or notification-shade disclosure of personal or health data | B6 | static localized text only: no name, streak, weight or workout title | widget/unit test over the localized strings and the planner output | the fact that the user has an AZM reminder is visible |
| TM-31 | Over-notification (bug or misconfiguration) harms the user or burns the channel | B6 | 5 reminders, 3 per day, 56 pending, 28-day horizon, one snooze per occurrence, one-tap off, no promotional content | planner unit tests | user-chosen volume within the caps |
| TM-32 | A reminder survives sign-out or account deletion on a shared device and reveals activity | B6 | sign-out and deletion cancel all AZM ids and delete `azm.reminders.v1` | fake-scheduler tests, device check | OS notifications already delivered stay in the shade |

## Alternatives

1. **Server push (FCM/APNs or a third-party service).** Rejected by D-032: a provider receiving device tokens and schedules is a processor, needs infrastructure, an Edge Function, consent and a cross-border review, and adds nothing a local timer cannot do.
2. **Exact alarms.** Rejected (section 5): wrong category, special-access toggle, Play review risk, Android 14 revocation states.
3. **Repeating weekly triggers (`matchDateTimeComponents`) instead of the rolling window.** Simpler and survives long absences, but cannot skip a day already trained, cap daily volume, stop for inactive users, or later express prayer-relative times; also leaves a time-zone change unrepaired until the next open, as the rolling window does. **This is the recorded fallback** if device tests show the one-shot window re-arms unreliably after reboot or update on a supported OEM; switching is local to the scheduler and the pure planner.
4. **Foreground service or WorkManager.** Heavier, battery-costly, and WorkManager's 15-minute minimum flex adds nothing for a user-chosen time.
5. **Reminders stored on the server and synced.** Rejected: see section 2.
6. **`awesome_notifications` or `permission_handler` plus a lower-level alarm plugin.** Rejected (package table).
7. **Place the explanation inside onboarding.** Rejected: it would ask before any value, conflicts with D-029's account-free first workout and with SF3c's one-question-per-step flow, and D-032 sets the offer after the first completed workout.

## Rollout, migration and rollback/forward fix

**Rollout.** Accept this RFC; then one frontend session, **SR6**, in wave W14c after SR2b, SR3 and SR5 (SR6 touches the workout summary file that those sessions also edit, so it runs strictly after them as the only writer). No migration; nothing to deploy server-side.

**Rollback / forward fix.** The feature is additive. To retire it: stop calling reconcile, remove the Settings row and summary card, and call `cancel` on AZM's id range once at startup in the release that removes it; the key can then be deleted. A wrong channel importance is fixed forward with a new channel id. A bad OEM behaviour is fixed forward by switching to alternative 3.

### Session SR6 (bounded implementation brief)

- **Objective:** local reminders end to end per this RFC, Android verified on an emulator (and, if the owner has one, a physical device), iOS code complete and `NOT_RUN` for device proof.
- **Lane / owner:** frontend, Claude Opus 5.5 / high. **Depends on:** RFC-0002 `Accepted`; SR2b, SR3, SR5 merged.
- **Allowed paths:** `frontend/lib/features/reminders/**` (new), `frontend/lib/features/profile/presentation/**` (the Settings row only), `frontend/lib/features/workout/presentation/**` (the summary card hook only, a few lines), `frontend/lib/app/router/**`, `frontend/lib/app/state/**` (providers and the confirmed-completion and sign-out hooks), `frontend/lib/app/l10n/**`, `frontend/pubspec.yaml`, `frontend/pubspec.lock`, `frontend/android/app/build.gradle.kts`, `frontend/android/app/src/main/AndroidManifest.xml`, `frontend/ios/Runner/AppDelegate.swift`, `frontend/test/**`, `frontend/integration_test/**`, `docs/architecture/OVERVIEW.md`, `docs/architecture/THREAT_MODEL.md`, `docs/architecture/SECURITY_AND_PRIVACY.md`, `docs/design/UI_CONTRACT.md`, `docs/design/FIGMA_AUDIT.md`, `docs/handoffs/**`, `docs/STATUS.md`. Not `backend/**`, `contracts/**`, `docs/product/**` (the coordinator updates D-021 and D-032 wording).
- **Non-goals:** prayer times, location, exact alarms, push, analytics, a quiet-hours setting, a Home-screen banner, native time-zone receiver, streak or "we miss you" notifications, any backend change.
- **Acceptance criteria:**
  1. `ReminderScheduler` is an interface with a fake and the plugin implementation; every test except the device ones uses the fake.
  2. `planOccurrences` is pure and tested: weekday expansion, past occurrences dropped, today dropped after `lastTrainedOn`, 28-day horizon, per-day cap 3, global cap 56 keeping the soonest, deterministic ids, DST spring-forward and fall-back in two non-Saudi time zones, and the snooze guard.
  3. Store: versioned key, corrupt or unknown document becomes empty without overwriting, max 5 reminders enforced, sign-out and deletion cancel everything and delete the key.
  4. ONB-13-layout explanation, SET-04 list and editor and the STATE-04 panel, with every state in the table above covered by widget tests and goldens in ar and en at 100 % and 200 %; weekday toggles carry semantics.
  5. The offer card shows once, after a confirmed `complete` summary, never after abandon, never during a workout or onboarding; "Not now" never re-shows it.
  6. **Release manifest:** `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED` present; no `SCHEDULE_EXACT_ALARM`, no `USE_EXACT_ALARM`; every receiver `exported="false"`; no firebase or analytics component; shown by `apkanalyzer manifest print` on a `--release` build and asserted in a script or test.
  7. Permission flow: pre-permission screen → OS request (13+/iOS) → editor; denied and revoked-later states show STATE-04 with a working settings link; Android ≤ 12 skips the OS dialog.
  8. Reconcile runs on start, resume, edit, completion, language change, sign-out and permission change, and is idempotent (fake-scheduler test).
  9. Snooze 30 minutes works from the notification action with the app closed, on the emulator; if it cannot be proven, ship without it and record `SR6b` in the handoff instead of claiming it.
  10. **Device proof (Android emulator `azm_api35`):** a reminder two to ten minutes ahead produces the notification; reboot with no app launch leaves AZM's alarms re-armed (`adb shell dumpsys alarm`); `adb install -r` of the next build keeps them; revoking `POST_NOTIFICATIONS` shows the revoked state; recorded with commands and output in the handoff.
  11. Changing the emulator time zone and reopening the app re-plans to the new wall-clock; the closed-app limitation is written into the handoff.
  12. `OVERVIEW.md` records the dependency and its pin; `THREAT_MODEL.md` carries TM-29..TM-32; `UI_CONTRACT.md`/`FIGMA_AUDIT.md` updated; `SECURITY_AND_PRIVACY.md` states the on-device scope and the backup caveat.
- **Verification commands (run from `frontend/` unless noted):**

```text
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
flutter test integration_test/sr6_reminders_test.dart -d <emulator-id>
flutter build apk --release
apkanalyzer manifest print build/app/outputs/flutter-apk/app-release.apk
pwsh docs/delivery/verify-governance.ps1        # from the repository root
git diff --check
```

  iOS: `flutter build ios --no-codesign` and a device run are `NOT_RUN` without macOS; the handoff records that, and S21 carries it.
- **Size guard:** a normal session is 10–15 touched files; this one will exceed that. If the touched-file count passes about 25, or snooze needs native code, split at "list, editor, scheduler, permission" (SR6) versus "summary offer and snooze action" (SR6b).

## Test and observability plan

- **Unit (fake scheduler):** the planner, the store, the reconcile triggers, permission state mapping, the weekday-default function, sign-out cleanup, language-change rescheduling, snooze rules.
- **Widget:** each state in section 8, add/edit/delete, the 5-reminder and 3-per-day limits, the offer card rules, RTL/LTR, 200 % text scale, semantics; golden images in ar and en for the three principal states.
- **Static:** a test or script over the merged release manifest (criterion 6) and over the ARB strings (no interpolated personal data in the notification keys).
- **Device (Android emulator, then a physical device if available):** fire, reboot re-arm without opening the app, update, permission revoke and re-grant, time-zone change, force-stop (expected: nothing fires until reopen, recorded as behaviour, not a defect). Android API 35 emulator matches the current baseline (`SDV`/`SR1`).
- **iOS:** `NOT_RUN` (no macOS in this environment); required before the iOS beta in S21: permission prompt once, denied-state deep link, a pending-count check below 64, and a fire test.
- **Observability:** none on the network. A debug-only, local log line per reconcile (counts only, no times) is allowed in debug builds and absent from release.

## Open questions and decision

Each has a recommended answer; the owner may accept all with one line.

1. **Prayer-time awareness.** A none (recommended), B city + bundled calculation, C location. *Recommend A.* Revisit B with a legal answer on sensitive-data treatment and a backup decision (question 8).
2. **What happens to reminders after 28 days without opening the app?** *Recommend: they stop* (fade-out protects the notification channel). Alternative: repeat forever (alternative 3 in "Alternatives").
3. **Do sign-out and account deletion clear the reminders?** *Recommend yes.* Alternative: keep them as a device preference until the app is uninstalled.
4. **Default time and days.** *Recommend 18:00 and `training_days_per_week` spread from the locale's first day (3 if unknown).* Alternative: no preselection.
5. **Arabic copy.** *Recommend:* owner or a native reviewer signs the four draft strings before SR6 merges; keep them neutral as drafted.
6. **Snooze.** *Recommend a fixed 30 minutes, one per occurrence, no setting.*
7. **Order of post-workout asks.** *Recommend:* guest save-progress (SA1), then the reminder card, then the official review (D-034) on the next completed workout; the paywall stays out of the first summary (ADR-0009/SP1 rule).
8. **Android Auto Backup.** The manifest sets no `allowBackup`, so shared preferences, including the reminder document and the active-workout document, can be restored from the user's Google backup. *Recommend:* leave it for reminders (low sensitivity) and have the S19 security review decide the app-wide policy before the Data Safety form is filed; do not claim "never leaves your device" in copy until it is decided.
9. **iOS proof.** *Recommend:* accept SR6 on Android proof with iOS `NOT_RUN`, and make the iOS device check a gate of S21 on a macOS runner.
10. **Tap target.** *Recommend:* open Home (the normal launch route), not a deep link into today's workout, to keep the payload inert (TM-29).

**Decision (2026-10-20):** Accepted by the coordinator under the owner's delegation, with the **recommended answer to every question 1–10**: (1) no prayer-time awareness in the MVP; (2) reminders stop after 28 days without opening the app; (3) sign-out and account deletion clear them; (4) default 18:00 on `training_days_per_week` days spread from the locale's first day, 3 if unknown; (5) a native Arabic reviewer signs the four strings before SR6 merges (the coordinator reviews them at SR6's gate if no other reviewer is named); (6) a fixed 30-minute snooze, once per occurrence; (7) order: guest save-progress, then the reminder card, then the review on the next completed workout; (8) Auto Backup left to the S19 review, and no "never leaves your device" claim in copy until then; (9) SR6 is accepted on Android proof with iOS `NOT_RUN`, iOS gated at S21; (10) a tap opens Home. D-021 is superseded for the three frames and D-032 is implemented by SR6, which may start from this merge commit.

**Clarification (coordinator, 2026-10-22, RV1-F12):** the order of post-workout surfaces implemented by SR5/SR6b/SP1b, and accepted at their merge gates (SR6-D02, SP1b-D01), is one surface per summary: store review > reminder offer > paywall offer. The reminder offer appears from the second confirmed completed workout. This supersedes answer 7's ordering for the first summary.

**Amendment note (DOC9, 2026-10-29, ONB2-C01; the decision is D-054):** the explanation (ONB-13) may now also open **during onboarding**, once, as a sheet after the suggested plan's START NOW. This follows the reference's 1.3.2 `d020`/`d021`, which show the notification explanation and then the OS dialog after the plan, so D-054 (parity) applies. The ONB2 row of the private design captures places it there. The ONB2 handoff records the conflict as ONB2-C01 (implementation `46656a6`, branch `codex/onb2-onboarding-parity`, unmerged at this note's commit). Under the source order, accepted product scope (D-054) wins over this RFC, so the following are amended:

- "never during onboarding" in "User and system impact";
- the ONB-13 row of §8;
- alternative 7;
- criterion 5 of the SR6 brief.

These still hold:

- Principle 3: AZM's explanation always comes before the OS prompt, and "Allow" is the only path to the OS dialog.
- The sheet shows only while the OS was never asked and the reminder store can be read. A store that fails, or takes more than 2 s, skips the sheet (ONB2-D05).
- "Go to homepage" never shows the sheet.
- Granting the permission creates no reminder (ONB2-F04 waits on the REA3 capture).
- The post-workout offer (SR6b) and its order of surfaces are unchanged.
