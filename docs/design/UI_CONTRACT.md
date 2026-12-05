# AZM UI contract v1

Status: accepted code-first functional wireframe contract, reconciled with the Figma screens on 2026-09-06 (SD1). Every screen now names its Figma node per D-007; visual fidelity is claimed only for screens restyled from a named node by a later frontend session.

هذا العقد يسمح ببناء Flutter تفاعلي دون الادعاء أن الشاشات مستخرجة من Figma. منذ SD1 صار لكل شاشة عقدة Figma محددة (أو تصريح صريح بعدم وجودها). أي اختلاف بصري لاحق يُعالج في جلسة design reconciliation، بينما لا تتغير قواعد العمل إلا عبر مواصفات المنتج/العقود.

Figma file: `W4q6KvsLzbZAJ0B3j0Jaik`. Node URL: `https://www.figma.com/design/W4q6KvsLzbZAJ0B3j0Jaik/AZM?node-id=<id>` with `:` written as `-`. The full inventory, including every deferred frame, is in `FIGMA_AUDIT.md`; the values are in `TOKENS.md`.

## Navigation map

```text
Launch (SYS-01)
  ├─ Signed out → Auth (no frame) → Onboarding (ONB-03/05/07/08/09 + code-first steps) → Home
  └─ Signed in  → Resume active workout? (WKO-19) → Workout player | Home

Bottom navigation (Navigation/Bottom 6:31), four tabs in this RTL order:
  تدريبي  Home / Today (TRN-01)        → Program catalog (TRN-03) → Program detail + schedule (TRN-04)
  اكتشف   Exercise catalog (DSC-01/02/03) → Exercise detail (WKO-05)
  تقارير   Progress (RPT-01) → History (RPT-02) → Session detail (RPT-04) → Body measurements (RPT-05/07/08)
  الإعدادات Profile/settings (SET-01/03/05/07/08/11/12/13)

Home → Today's workout → Workout preview (WKO-01/02) → Player (WKO-11..16, 18) → Completion (WKO-20)
```

**SD1-D01 (navigation):** the shell adopts the four design tabs. The S05 five-branch shell (home, exercises, programs, progress, profile) keeps its routes; `/programs` leaves the bar and is reached from Home ("challenges" row and "view all") and from the program cards in Discover. Route paths do not change; only `AzmRoutes.shellBranches` and the labels change. Tab labels: `تدريبي`/`Train`, `اكتشف`/`Discover`, `تقارير`/`Reports`, `الإعدادات`/`Settings` (English strings are not in Figma; D-020 requires them). Coordinator confirmation: SD1-D01 accepted on 2026-09-06; SD2 applies the four-tab shell.

## Required screens

| ID | Screen | Figma node(s) | Key states/actions |
|---|---|---|---|
| UI-01 | Launch/session restore | SYS-01 `86:268`; resume prompt WKO-19 `83:18` | loading, signed-out, signed-in, active-workout restore and its failure |
| UI-02 | Email/password auth | **no frame** (see below) | sign-up, sign-in, confirmation pending/link, forgot/reset password, expired link, validation/submitting/error |
| UI-03 | Onboarding | ONB-03 `7:16` goal, ONB-05 `80:43` level, ONB-07 `7:30` session duration, ONB-08 `80:74` days per week (count only), ONB-09 `7:46` equipment; **no frame** for 16+ attestation, locale/units, consents | one question per step in the ONB layout; the code-first steps reuse the ONB option card; the `age_eligibility` refusal panel stays |
| UI-04 | Home / Today | TRN-01 `8:2` (weekly goal `65:16`, challenges row `65:38`, workout rows `65:71`) | no enrollment (programs row + empty today), rest day, scheduled workout, active workout (resume card); with no enrollment, under the suggested-programme / no-program / completed card, a secondary "Or try a free workout / أو جرّب تمرينًا جاهزًا" link to UI-18's list (RFC-0003 §3.4, UX1; `home-try-free-workout`; absent while the section loads and with an active enrollment) |
| UI-05 | Exercise catalog | DSC-01 `16:2`, DSC-02 `16:61`, DSC-03 `16:107`, DSC-05 `16:147` (muscle filter), STATE-01 `20:2`, STATE-05 `86:275` | loading, empty, search, filters (difficulty, muscle, equipment), pagination/error, offline (STATE-02 `20:14`) |
| UI-06 | Exercise detail | WKO-05 `12:178`; media failure STATE-03 `20:26` | localized instructions and cues, bundled placeholder/media unavailable, equipment/muscles, alternatives count |
| UI-07 | Program catalog | TRN-03 `86:43`; goal chips from TRN-10 `86:220` | loading, empty, goal tabs (CL1b, `p016`: All, muscle building, weight loss, full body; a tab shows when a family matches; one card per family; the "Customised for you"/"For you" card first), unavailable content, entitlement-locked card (access chip from DSC-03 `16:136`) |
| UI-08 | Program detail | TRN-04 `12:2` hero `12:7` | release summary, enroll (Button/Primary, no frame) / continue `12:55`, locked state |
| UI-09 | Program schedule | TRN-04 `12:2` week strip `12:20`, plan days `12:36` | week/day, completed/current/upcoming, rest day rows |
| UI-10 | Workout preview | WKO-01 `82:2`, WKO-02 `12:57`; substitution WKO-04 `82:29` | blocks, duration/equipment, substitutions, start; no calories, no editing |
| UI-11 | Workout player | WKO-11 `9:2` preparing, WKO-12 `9:14` timed, WKO-13 `14:2` reps, WKO-14 `14:23` paused, WKO-16 `9:30` rest (+20 s from WKO-17 `82:173`), WKO-15 `83:2` instructions, WKO-18 `15:2` exit | work/rest/countdown, sets, pause, skip, resume, offline indicator (no frame; reuse the STATE-02 glyph inline) |
| UI-12 | Workout completion | WKO-20 `14:42` | summary (duration, exercises done, plan progress, next workout), sync pending/success/error with retry (no frame; contract rows); the plan-progress title and week/day label wrap at 200 % text, never truncate (UX1; `summary-plan-progress-title`, `summary-plan-progress-day`) |
| UI-13 | History | RPT-02 `17:65` | empty, month calendar, grouped sessions, failed/incomplete sessions |
| UI-14 | Progress | RPT-01 `17:2` | workouts, minutes, streak, week activity, time range, insufficient data; weight/BMI cards only under D-011 |
| UI-15 | Profile/settings | SET-01 `18:2`, SET-03 `18:118`, SET-05 `85:2`, SET-07 `85:59`, SET-08 `85:75` (email card), SET-11 `85:124`, SET-12 `85:144`, SET-13 `85:163`; weekly goal edit TRN-02 `86:2` | email account card, locale (ar/en), units (one toggle), theme, training days per week, equipment, consents and legal documents, about, sign out, account deletion (SET-12 `85:144`, SB2 / ADR-0010: the danger card "permanent deletion, cannot be undone", what is deleted, an explicit confirmation checkbox gating "Delete my account", Cancel, and the support email as a secondary help line; states checking (reachability probe), offline (the form stays; "Delete my account" is disabled and reads "connect to delete", with the reason and a retry; nothing queued — ADR-0010 §4, UX2/QA2-F30), ready, deleting (button spinner, back disabled), failed (error with retry), deleted ("Continue" to the first-launch screen); the frame's "wipe this device only" card is not built because a deletion is always full; permanent users and guests see the same path) |
| UI-15a | Privacy & your data (SB3b, RFC-0005 §E, D-042) | SET-11 `85:124` as the closest node, SET-10 `85:108` (reset confirmation, un-deferred by D-042 Q-6); RFC-0005 §E is the approved functional wireframe (Q-10) | route `/profile/privacy` (Settings row "Privacy & your data"). Three groups: **Documents** (terms, privacy, health notice, age confirmation, each with "Accepted <date>" / "Withdrawn <date>" / "Not accepted" from the consent status read, opening its summary sheet; the health notice sheet offers stop/resume recording, the other three explain withdrawal means deletion with "Go to delete account" → SET-12); **Your data** ("Download my data": an explanation sheet (included, not included, two files, "anyone you share these files with can read them") → "Preparing your file…" (cancellable) → system share sheet → "Data shared", or "Your file is ready" with Share/Done if dismissed; `RATE_LIMITED` "in N hours"; `PAYLOAD_TOO_LARGE` support email; a server error or `57014` timeout "took too long, nothing was lost, try again" with the same request id; "Delete my training history" → SET-10 sheet with an explicit checkbox, destructive button, success); **Your consents** ("Stop recording my training" → explanation (what stops, what is destroyed, what stays, "Download my data first") + checkbox + destructive "Stop recording and delete" → "Recording stopped. Your training history was deleted."; when withdrawn "Resume recording" → the re-consent sheet (health notice summary, unticked checkbox, "Accept and continue"); "Withdraw the terms, privacy notice or age confirmation" → sheet → SET-12). States: loading (skeleton status lines), failed read ("Couldn't load" + retry), offline (cached statuses, offline note with retry, every action disabled with a "connect" line, nothing queued — RFC-0005 §E.3), `CONSENT_STATE_INVALID` (status re-read, "changed on another device"), `RATE_LIMITED` (hours), success. Local training wipe (§E.4) only after the server confirmed. A start/enrol refused with `ONBOARDING_INCOMPLETE ["consents"]` shows "Resume it in Profile → Privacy & your data" (the in-place re-consent on start is a follow-up; SB3b-D03) |
| UI-16 | Session detail (new) | RPT-04 `84:2` | session header, per-exercise rows with completed/skipped state from `set_logs`, empty for an abandoned session |
| UI-17 | Body measurements (new, MVP-conditional on D-011) | RPT-05 `17:178`, RPT-05A `84:34`, RPT-07 `17:212`, RPT-08 `84:58` | current weight, history chart, add measurement (idempotent), height/weight entry, derived BMI with the "general indicator, not a diagnosis" note |
| UI-18 | Free workouts (new, RFC-0003 / D-036) | DSC-05 `16:147` (level selector over workout rows "title / N min · level"); TRN-06 `86:73` reference for a card naming equipment (not built: the listing read carries no equipment); TRN-07 `86:112`/TRN-08 `86:151` reserved for collections | Discover entry row above the exercises; list with focus chips (full body, upper body, lower body, core, conditioning) and a level selector (all + three levels); loading (skeleton), empty, empty cell offering the nearest level, error with retry, offline (shared state view), success; Premium row shows a lock and a "Premium" pill and opens the paywall (PAY-01, SP1) with its workout copy (UX1), never "Start"; a caller whose Premium is effective opens the preview instead; a free row opens `/workout?release=<id>`, the UI-10 preview read by release id (loading, not found with "More workouts", error with retry) whose "Start" starts a free session with no enrolment (FW2a); the UI-12 summary of a free session hides "Plan progress" and offers "More workouts / تمارين أخرى"; Home's resume card names the free workout; history labels a free session by its workout title and a "Free workout / تمرين حر" chip |

### UI-02 has no Figma frame

The design assumes a guest mode with Google and Apple sign-in (SET-08). D-001 keeps email/password as the account-holding method, so the S07 auth screens stay code-first: `TOKENS.md` colors and type, the ONB option card for mode switching and Button/Primary for submit. A UI-02 frame set (sign-in, sign-up, confirmation pending, forgot/reset, expired link) is the first request to the designer. The same applies to the onboarding attestation, locale/units and consent steps.

**Superseded by D-029/ADR-0008 (SA1, 2026-10-21):** the Figma frame's guest-with-Google half is no longer rejected design, it is shipped. A code-first `/welcome` screen (no frame, same disposition as the rest of UI-02) offers "before you start" with four separate consents, then `signInAnonymously()`; Google sign-in/linking is built behind configuration (hidden without a client id); Apple sign-in is not built. D-015 narrows to "no session at all" (the `anon` role stays denied everywhere); a guest has a session and the catalog, onboarding and the player all work for it. See `contracts/backend/auth-guest.v1.md` and `docs/runbooks/GUEST_ACCOUNTS.md`.

## Screens introduced by the design and their disposition

| Disposition | Frames | Rule |
|---|---|---|
| Accepted into MVP as new screens | RPT-04 (UI-16); RPT-05, RPT-05A, RPT-07, RPT-08 (UI-17, D-011) | they read tables that exist and are granted |
| Accepted by D-030/ADR-0009 (SP1) | PAY-01 paywall (`19:2`) and PAY-05 restore purchases (`86:251`), on a mock billing interface; see "Paywall" below | read-only entitlement state; no purchase until the billing session |
| Accepted as states of existing screens | WKO-04 substitution, WKO-17 rest extension, WKO-19 resume, STATE-01/02/03/05, SYS-01, SET-05/07/08/11/12/13, TRN-02 (count only), TRN-10 (goal filter) | no new data |
| Accepted for session feedback (D-035, RFC-0004 §D.1, FB2a; supersedes D-022 for this frame) | WKO-21 `14:72` "how did it feel", as an inline block of UI-12 below the totals, not a separate screen: the frame's card style (icon tile, selected card outlined and filled in the brand orange) with the RFC's three answers «سهل جداً / مناسب / صعب جداً» "Too easy / Just right / Too hard" instead of the frame's four and their promises (FB2a-D02) | `session_feedback.feel`; see "Session feedback" below |
| Accepted for plan adjustment (D-035, RFC-0004 §D.3, FB2b; **frame pending**) | No Figma frame exists. Per D-038 the RFC-0004 §D.3 text is the approved functional wireframe (entry row, sheet options and disabled state, preview columns, fixed notes, count line, buttons, states, accessibility sentence), built from `core/ui` and the tokens: an "Adjust plan difficulty" row on UI-09 with the current level, a bottom sheet, and a pushed full-screen before/after preview | `program_enrollment_adjustments`, `adjust_program_difficulty`; see "Plan adjustment" below |
| Accepted for local reminders (D-032, RFC-0002, SR6; supersedes D-021 for these three frames) | ONB-13 (pre-permission explanation), SET-04 (reminders list and editor), STATE-04 (denied/revoked panel) | device-local only; see "Local reminders" below |
| Deferred, no backend today | ONB-01, ONB-02, ONB-04, ONB-06, ONB-10, ONB-12, TRN-06, TRN-07, TRN-08, TRN-09, DSC-06, DSC-07, WKO-06, WKO-07, WKO-08, WKO-09, WKO-22, SET-02, SET-06, SET-09, PAY-02..PAY-04 (purchase processing/success/failure: the billing session, ADR-0009 §4) | each needs a data or RFC decision before any session builds it; the gap register in the SD1 handoff names the lane |
| Rejected | ONB-11 (auto-generated plan), WKO-03 (edit prescriptions), WKO-10 (choose time vs reps), calories on WKO-02/WKO-20/RPT-01, downloads on SET-03, "saved content" on STATE-02, "English coming later" on SET-07, Apple/other social sign-in on SET-08 (**guest + Google accepted, D-029/ADR-0008, SA1**) | contradict MVP_SCOPE, ADR-0003, D-001/D-020/D-006 or (Apple/other social) D-029 |

## Global state contract

كل شاشة بيانات تعرض صراحة:

- initial/loading skeleton (STATE-05 `86:275` layout);
- empty state مفيد مع فعل تالٍ (STATE-01 `20:2` layout);
- recoverable error مع retry (STATE-03 `20:26` layout);
- permission/auth expired;
- offline أو stale data عندما يهم (STATE-02 `20:14`);
- success content;
- RTL وLTR وtext scaling.

Email/password is the accepted account-holding authentication method (D-001). **Superseded in part by D-029/ADR-0008 (SA1, 2026-10-21):** a guest may start training with no account at all (`signInAnonymously()` behind a "before you start" consent screen), and may later link Google (behind configuration) or an email/password to the same identity; OTP, magic-link/passwordless, phone and every other social provider stay excluded. Deep-link handling remains required for email confirmation and password-reset links. D-015 ("signed-out users cannot browse the catalog") narrows to *no session at all*: the `anon` role stays denied everywhere, but a guest's anonymous session can browse it. Development placeholder media is bundled locally and must never be treated as a production Storage asset. Both locales are available from launch (D-020).

## Workout runtime state machine

```text
idle → preparing (WKO-11) → active_work (WKO-12 | WKO-13)
preparing → active_work            (countdown reaches 0: "go" cue | "Start now": set-start cue)
preparing ↔ paused (WKO-14)        (resume runs the countdown again)
paused (restored after a restart) → preparing → active_work   (current step is a set)
paused (restored after a restart) → active_rest               (current step is a rest)
active_work ↔ paused (WKO-14)
active_work → active_rest (WKO-16) → active_work
active_work|paused (on a set) → active_work        ("Skip exercise", SR4: the next exercise's first set)
active_work|active_rest → active_work              ("Previous": the set before, across blocks since SR4)
active_work|active_rest → completing → completed (WKO-20)
any active state → persisted_locally → sync_pending → synced
sync_pending → sync_failed → sync_pending
exit (WKO-18): continue | save and exit (persisted_locally) | finish without completing → quit-reason sheet (FB2a) → abandon_workout
```

- retry يستخدم `client_session_id` نفسه.
- back/close أثناء جلسة نشطة يطلب confirmation (WKO-18) ويحفظ الحالة أولاً.
- timer يعتمد وقتاً monotonic أثناء الجلسة، ولا يثق بالعد التنازلي المرئي وحده.
- إكمال الجلسة لا يُعرض `synced` قبل تأكيد الخادم.
- Rest extension (WKO-17/WKO-16 "+20 s") changes the current rest only; it never writes a preference.
- Preparing (WKO-11, SR1): a 10-second "get ready" countdown before the first set and before the current set of a workout restored after a restart. It names the coming exercise with its target and image, plays the 3-2-1 cue, and offers "Start now". It counts no active time, cannot log or skip a set, and is not persisted: the stored document is the one of the set it leads into, so a kill during it restores that set paused. A `start_workout` answer arriving during it does not end it. The length is a provider (`getReadySecondsProvider`, 0 = off), ready for a later WKO-08 setting. Behaviour reference: the private design analysis BR-01 (untracked).
- Exercise navigation (SR4, gap G-02): "Skip exercise" on the work card records every remaining set of the current exercise visit as `skipped` and starts the next exercise's first set; after the last exercise the workout completes. A visit is the exercise's sets in one round: all of them in a straight block, this round's in a circuit. A set already logged (completed or skipped) is kept, never overwritten or deleted; new skipped sets get new `client_set_id`s by the same rule as "Skip set" and are queued in set order. It asks first only when sets of that exercise are logged as completed, and says they are kept. Not offered during "get ready" or on a rest; works paused like "Skip set". "Previous" goes back one set, into the previous exercise and across block boundaries (SF3 stopped at the block); re-logging reuses the set's `client_set_id`. Unlike the reference (BR-04) no rest is inserted after Skip or Previous: AZM's rests are prescribed recovery after performed sets. No change to the stored session document or the runtime RPCs.
- **D-033 (SR3, closes QA-25/G-17): a workout that reaches `completing` with zero sets logged `completed` is recorded as `abandoned`, never `completed`**, on every path that can reach a natural end with nothing logged: skipping every set one by one, and SR4's "Skip exercise" run to the last exercise. An explicit "End workout" (WKO-18 "finish without completing") already calls `abandon_workout` directly and is unaffected. A workout with at least one completed set completes normally, however many sets were skipped.
- **Session feedback (RFC-0004 §D.1/§D.2, D-035, FB2a).**
  - *How did it feel* (WKO-21 inside UI-12): asked at once below the totals of a completion the user just made, with no wait for the sync; never on an abandoned session, one the server closed (`summary-closed-elsewhere`) or one closed at the 24-hour cap. Three option cards with radio semantics, the same order in both directions (the row mirrors in RTL), and a quiet "Skip". States: unanswered; answered (selected, changeable while the screen is open, the thanks line); pending on the device (silent: no sync badge, a write error is never shown); skipped (the block collapses). The answer is stored in the workout document as `pending_feedback` and upserted after the closing call (replay step 4); `FEEDBACK_INVALID` drops it silently.
  - *Quit reason* (WKO-18 extension): after "End workout" is confirmed and before `abandon_workout` is queued, an optional sheet "Why are you stopping? / لماذا توقفت؟": just looking, too hard, don't know how, no time, pain or discomfort, something else, Skip. Dismissing equals Skip; the closing call is never delayed beyond the tap; offline, the abandon proceeds and the reason waits. *Pain* is never stored or sent: the sheet shows the safety copy in place (pending physiotherapist and legal review) and the workout ends. *Don't know how* shows a hint pointing at "Instructions" on the summary. A zero-set end (D-033) opens the same sheet once on the summary. **Follow-ups (FB2c, closes FB2b-D07):** after *too hard*, the summary shows one card «هل تريد جعل الخطة أسهل؟» / "Make the plan easier?" with «عرض التغيير» / "Preview change" and «ليس الآن» / "Not now"; after *pain*, the same question sits below the safety copy with «إنهاء وعرض خطة أسهل» / "End and preview an easier plan" beside "End workout" — it closes the sheet like "End workout", the closing call is queued, then the summary opens the preview (the choice lives in memory only; nothing about *pain* is stored or sent). Both open the plan-adjustment preview at the current level −1 with `p_source = user_choice`. Neither offer shows for a free workout, with the build flag off, after `ADJUSTMENT_UNAVAILABLE`, when the enrolment is not the active one (or not yet known to be), or at level −2. Neither ever delays the closing call.
  - *Suggestion* (RFC-0004 §D.4): two consecutive completed sessions of one enrolment rated the same non-neutral way; one per enrolment per 7 days; no *harder* in the first week; never a free workout. Shown since FB2b (FB2a-D01 lifted); hidden while adjusting is unavailable. "Preview change" opens the plan-adjustment preview at the current level ±1 with `p_source = suggestion`. A level change "applies from your next workout" (FB1-D12).
- **Plan adjustment (RFC-0004 §D.3, D-035, FB2b; frame pending, functional wireframe per D-038).**
  - *Entry* (UI-09): «تعديل صعوبة الخطة» / "Adjust plan difficulty" with «الصعوبة الحالية: …» / "Current: …" (the newest `program_enrollment_adjustments` row; none = "As designed"). Hidden when the build flag is off, once the server answers `ADJUSTMENT_UNAVAILABLE`, and when every day is completed. While the newest row is a change (not an undo), a persistent «التراجع عن آخر تعديل» / "Undo last change" row sends that row's `previous_level` with `p_source = undo` (Q-9: the last change only).
  - *Sheet*: "Much easier", "A little easier", "A little harder", "Much harder" move the level by −2, −1, +1, +2; a step leaving [−2, +2] is disabled with "This is the largest change available"; away from level 0, "Back to the original plan" sets 0.
  - *Preview* (pushed screen): grouped by remaining workout in schedule order (completed days excluded; a warm-up-only workout has no rows), each group with its remaining-day count; columns exercise | "Now" (the current level) | "After" (the new level), work items of `straight`/`circuit` blocks only, the changed value emphasised; at large text each row stacks "Now: …" / "After: …" instead of three columns. Fixed notes "Warm-up and cool-down stay the same." and "Workouts you've completed don't change."; "Applies to your N remaining training days". Each row is one semantics node ("Push-up, now 8–12 reps × 2, after 10–14 reps × 2"). Computed on the device from the schedule's workout releases with the contracted rule (`prescription-adjustment-vectors.v1.json`), equal to the server snapshot (S18).
  - *States*: loading (skeleton); offline (on load: the offline panel with retry; on Apply: "Connect to the internet to change your plan", Apply disabled until retry; never queued); a workout in progress: "Applies from your next workout"; error with retry (Apply becomes "Try again", same client id); `ENROLLMENT_NOT_ACTIVE`: the preview closes, the schedule re-reads and a snackbar says why; `ADJUSTMENT_UNAVAILABLE`: the preview closes and the entry disappears; success: «تم تعديل خطتك» / "Your plan was updated" snackbar with «تراجع» / "Undo".
  - *Labels*: the player (under the progress header) and the history rows show «معدّلة: …» / "Adjusted: …" from the snapshot's `adjustment.level`.
- **QA-23 (SR3): the current step's clock pauses while the instructions sheet (WKO-15) is open and resumes the moment it closes**, using the same pause/resume the player's own pause button drives. Opening instructions while the user had already paused leaves the workout paused after closing it.

## Units and rounding (SR2/SR2b, G-23)

A profile's `unit_system` (metric/imperial) is a **display** choice only: storage, `record_set_logs`
and the metrics views stay canonical kilograms (AGENTS.md); every screen that shows a load converts
at render time. The rule lived only in `UnitConversion`'s own documentation (`frontend/lib/app/state/
unit_system.dart`) until this entry; it is not duplicated there, only cited here so a reader of this
contract does not have to go looking for it.

- **Display (a load or volume shown on screen):** convert kg ⇄ lb, then round half away from zero to
  one decimal, and drop a trailing `.0`: `60` kg shows `60`; `12.34` kg shows `12.3`; `60` kg shown in
  pounds is `132.3`. Both unit systems follow the same rule, so switching units never changes how
  precise a number looks. Digits stay Latin in both locales, as everywhere else in the app.
- **Stored (a load typed in the user's unit):** convert to kg and round half away from zero to two
  decimals — the scale of the `numeric(8,2)` `record_set_logs.load_kg` column.
- **Player load stepper (SR2b, WKO-12/13):** counts in the user's unit, step of 1 (1 kg or 1 lb), from
  0 up to the largest whole number still a valid `load_kg` (1000 kg metric, 2204 lb imperial). It
  starts from the stored kg converted to the display rule and stores back through the stored rule.
  Every value the stepper can show has at most one decimal, so a round trip lb → kg (2 decimals) → lb
  (1 decimal) always returns the same number: the 0.005 kg stored-rounding error is 0.011 lb, well
  under the 0.05 lb the display keeps. A load already logged and left untouched (for example only its
  reps corrected through "Previous") is sent back exactly as it was, never re-derived from its
  converted display value.

## Paywall (SP1, D-030 / ADR-0009 §5)

D-030 replaced D-018's launch model; the global state contract's old D-018 "no paywall, price or
upgrade prompt" sentence was deleted in SP1b. While a global free-access promotion is active
(`public.free_access_state`, `now < free_access_until`) no paywall surface shows, mirroring the
server's access rule; the Premium badges stay as content labels.

| Row | Surface | Rule | Keys |
|---|---|---|---|
| PAY-01 | Paywall sheet over the shell (root navigator), always closable | benefits from ADR-0009 §3; plans and prices **only** from `BillingStore` (the store's own string, never formatted or hard-coded); annual trial and monthly/annual renewal terms in plain Arabic and English; an origin picks the subtitle and benefits (UX1): programme copy by default, workout copy when opened from a Premium free workout (UI-18); purchase button disabled, reading "coming soon", until the billing session (rule 7); loading, store-error (retry) and no-plans states | `paywall`, `paywall-close`, `paywall-subtitle`, `paywall-plan-<product>`, `paywall-terms`, `paywall-purchase`, `paywall-plans-loading`/`-error`/`-empty` |
| PAY-01 (guest) | Same sheet for a guest | "save your progress first" replaces the purchase button and opens the SA1f save-progress sheet (ADR-0008: a purchase needs a permanent account); prices stay visible | `paywall-guest-step`, `paywall-save-progress` |
| PAY-05 | "Restore purchases" in every paywall | asks the store, then re-reads the grants; a guest is sent to save progress first | `paywall-restore`, `paywall-restore-result` |
| — | Programme detail of a Premium release | rule 2: the detail stays browsable; the Premium pill sits in the hero and "Unlock with Premium" replaces Enrol unless the caller holds Premium; an `ENTITLEMENT_REQUIRED` answer to Enrol opens the paywall and re-reads the state | `program-premium-badge`, `program-paywall`, `program-premium-badge-<id>` (catalog card) |
| — | Soft offer after the third completed workout (SP1b) | rule 3: an inline card on the summary of a server-confirmed `complete` workout once the account has 3 completed sessions; at most once per account (persisted when shown), never while Premium access holds; one post-workout surface per summary, review > reminder offer > this offer, a deferred offer waits for the next confirmed summary (SP1b-D01); "See Premium plans" opens PAY-01, "Not now" closes it; no price on the card | `paywall-offer-afterThirdWorkout`, `paywall-offer-see-plans`, `paywall-offer-dismiss` |
| — | Soft offer at the end of onboarding (SP1b) | rule 4: the same card on Home right after onboarding is submitted, only for a returning user (at least one completed session), never for a first-time guest; at most once per account, never while Premium access holds | `paywall-offer-onboardingEnd`, `paywall-offer-see-plans`, `paywall-offer-dismiss` |
| — | Player: `start_workout` answers `ENTITLEMENT_REQUIRED` (SP1b) | the paywall opens by itself once, instead of the generic refusal; the player's notice says the workout is part of Premium and offers "See Premium plans" and "Discard this workout" | `player-start-entitlement`, `notice-secondary-action` |
| — | Founders' card on Settings | rule 5: while a founders' grant is effective no paywall opens; the card shows the end date, and in the last 7 days it becomes the pre-expiry notice (text only, no push, no paywall button) | `founders-card`, `founders-ending-notice` |

Rule 1 (never before the first completed free workout) holds because nothing above appears on the
guest path to the end of workout 1; a widget test pins it. Rules 3 and 4 are the soft offers above
(SP1b), code-first: Figma has no node for them, so they reuse the founders' card language. Visual reference: PAY-01 `19:2` adapted
to ADR-0009 (no hard-coded price, no trial toggle, no ad claim); PAY-02..04 stay with the billing
session.

## Local reminders (SR6, RFC-0002)

- **Routes.** `/profile/reminders` (SET-04 list, from the Settings row "Workout reminders"), `/profile/reminders/explain` (ONB-13), `/profile/reminders/edit[?id=]` (SET-04 editor).
- **ONB-13 `80:162`** is the explanation shown before the OS prompt. ONB2 (D-054, 1.3.2 d020/d021) also opens it as a sheet after the onboarding plan's START NOW, only while the OS was never asked; this departs from RFC-0002's "never during onboarding" (ONB2-C01). Primary "Turn on reminders" asks the OS (Android 13+, iOS) and opens the editor when granted; when notifications are already allowed (Android 12 and lower, or granted earlier) it opens the editor with no dialog. "Not now" returns to the list. States: reading (buttons disabled), OS-call error (message and retry, nothing saved), denied (STATE-04 panel). The frame's notification preview card is kept; its title copy is reworded gender-neutrally.
- **Primer interaction ownership (RM37, issue 37):** Allow and Retry acquire one pending action before awaiting the OS port; failure releases it for retry. Later/close complete once and cannot interrupt a pending Allow. Back may dismiss the route. A reply only completes the still-current primer route; a route exiting, disposed or covered by another destination cannot navigate that destination. This applies to both the sheet and standalone page in AR/EN, without changing OS permission or reminder scheduling policy.
- **SET-04 `18:179`** becomes a list (reference F24) plus an editor. List states: loading skeleton, store error with retry, empty value card, rows (time, weekdays, switch, delete, "Next: …"), scheduler failure ("Not scheduled" with retry), a corrupt-document notice, the five-reminder limit, an honest "around the chosen time" line and the OEM battery help line. Editor: single-letter weekday circles in the locale's week order (48 dp, labelled "Saturday, selected"), a time card opening the platform time picker, a prayer-time hint line, save and delete. The frame's quiet-hours and "after a break" rows are **not built** (RFC-0002 §7 and non-goals); the enable switch lives on each list row.
- **STATE-04 `20:38`** is an inline panel on the list and the explanation: icon and text (never colour alone), "Open notification settings". Revoked later: same panel, reminders kept, the Settings row value reads "Notifications off"; resume re-reads the OS state and re-arms. No Home banner.
- **Post-workout offer (SR6b, RFC-0002 §8 and criterion 5).** An inline card on the summary of a server-confirmed `complete` workout (`reminder-offer`): bell icon, "A reminder for your next workout", one value line, "Pick a time" (`reminder-offer-pick-time`: closes the confirmed workout like "Done" and opens ONB-13; the OS is never asked from the card) and "Not now" (`reminder-offer-dismiss`). It shows from the second confirmed completed workout (SR6-D02, counted once per `clientSessionId`), once per install, persisted the moment it appears; never after an abandon, never during a workout or onboarding, never once a reminder exists, and never when the reminder document is unreadable or the "shown" flag cannot be saved. One post-workout surface per summary: review > this card > the paywall soft offer (SP1b-D01). Code-first: Figma has no node; it reuses the soft-offer card language (accent border, one icon, no modal).
- **Snooze (SR6b, criterion 9).** Android reminder notifications carry one action, "Remind me in 30 min" (`reminderSnoozeAction`), handled in the background without opening the app: one notification (id 11000) 30 minutes later with no action of its own, dropped when it would land 23:00–05:00 local. iOS shows no action until the S21 iOS pass (the AppDelegate registrant callback is outside SR6b).
- **Status-bar icon (SR6b).** `@drawable/ic_stat_azm`: the monogram (Z and slash) in white on transparent.
- Goldens: `test/golden/sr6_reminders_golden_test.dart`, seven states × ar/en × 100/200 %; `test/golden/sr6b_reminder_offer_golden_test.dart`, the offer card on the summary × ar/en × 100/200 %.

## Health Connect (HC1, RFC-0006 §G, D-047)

No Figma node: RFC-0006 §G is the functional wireframe, matched to 1.8.0 `p117` (Settings) and 1.3.2 `d057`
(result). Code: `frontend/lib/features/health_connect/presentation/health_connect_widgets.dart`.

| Element | Geometry and behaviour | Reference |
|---|---|---|
| Settings row (`health-connect-row`) | The last row of the first Settings group, after Language (Language gains its divider). 63 dp minimum, 16 dp sides; the 32 dp **white** tile (radius 8, 1 dp edge `#EEEFF2`) with AZM's heart-monitor glyph in `#567ED8` (Health Connect's own mark is a third-party mark and is not copied, RFC-0006 §G.1); title "Sync to Health Connect" `bodyLarge`; the state line `bodySmall` grey under it (AZM addition: every §G.2 state in words); then the switch and p117's chevron (decorative, the row is one control: a tap anywhere toggles). | p117 row y1605–1700 px, `iv_icon` x1112–1207 (95 px, 32 dp), `item_radio` switch x93–231 (46 × 27 dp), chevron x51–93; tile sampled: fill `#FCFCFC`–`#FFFFFF`, edge `#EFF0F3`–`#EEEEEE`, mark blue median `#567ED8`, mark navy `#0F2133` |
| Result card (`summary-health-connect`) | The same row in an `AzmCard` under weight and BMI on the workout result | d057 (1.3.2 "Sync to Google Fit" under weight/BMI) |
| States (§G.2) | loading (switch disabled, no line) · unavailable (**row hidden**, and the result card) · install/update ("Install or update Health Connect" + action → Play Store) · off ("Save finished workouts to Health Connect"; "Manage in Health Connect" while Health Connect still reports a grant) · on (HC2: what is shared — "On · workouts only", "On · workouts and weight", "On · workouts and height", "On · workouts, weight and height"; replaces HC1's "On · last saved {time}") · on without calories (+ "Manage in Health Connect") · pending ("{n} workouts waiting to be saved") · revoked (switch off, "Health Connect access was turned off", "Open Health Connect"; no badge, no Home banner) · cancelled twice (insufficient-access panel, "Open Health Connect"; never a third request) · write failed (once, "Dismiss") | RFC-0006 §G.2 |
| Explanation sheet (`health-connect-explanation`) | Theme bottom sheet before any system screen: title, body (HC2 `hc2ExplainBody`: completed and partial workouts written, weight and height written and read, nothing else read, how to stop), for an account holder the server note (`health-connect-server-note`), the estimate line, the keep note; "Continue" (filled, 48 dp) → Health Connect's permission screen; "Not now" (outlined) leaves the switch off | RFC-0006 §C.3 step 2, §G.3 |
| One-time body card (`health-connect-body-card`, HC2) | Under the Settings row only (never the result card), while the switch is on, no body permission is granted and the card was never answered: heading "Sync weight and height too?", one line, then "Allow weight and height" (Health Connect's screen for the four body permissions) and "Not now" (text buttons, 48 dp); either answer hides it for good. Indented like the insufficient-access panel; 200 % wraps; heading semantics | RFC-0006 A1 §C.2, §G; no reference (1.8.x syncs silently, B.9) |
| Weight sheet line (`weight-log-from-health-connect`, HC2) | On the Report weight sheet, under the big figure, centred `bodySmall` grey "From Health Connect" when the chosen day's weight was imported; saving makes the day AZM's | A1 §E.3 |
| Disconnect sheet (`health-connect-disconnect`) | Turning the switch off while connected: body, the **unticked** removal checkbox with the keep note, "Stop syncing", "Cancel" | §C.3 step 7, §F.2 |
| Removal checkbox (`health-connect-remove`) | In SET-12, SET-10 and the health-notice withdrawal (HC2: "Also remove the workouts, weight and height AZM saved…"; Restart progress keeps the workouts-only copy), under the confirmation, only while sync is on and the exercise permission is held; unticked; the keep note under it. The done copy adds "removed", the keep note, or "couldn't remove" + the keep note | §F.2, §F.3 |

- **Flag.** `AZM_HEALTH_CONNECT` off hides every row, sheet and checkbox (and the result card); a release build also
  needs `AZM_PRIVACY_POLICY_URL` (https).
- **Accessibility and RTL.** The row merges title, switch state and state line into one control read in that order;
  nothing is conveyed by colour alone; 200 % text wraps the title and line without overflow; the row mirrors in
  Arabic. "Health Connect" stays in Latin script in Arabic copy.
- Goldens: `test/golden/hc1_health_connect_golden_test.dart`, nine row states × 100/200 % × ar/en, the Settings tab,
  the explanation and the Disconnect sheet × ar/en; `test/golden/hc2_health_connect_golden_test.dart`, the body card
  × 100/200 %, "On · workouts and weight" and the weight sheet's line × ar/en (rendered on Windows by the coordinator).

## Reference-parity tokens and components (RP1, D-043)

D-043 (owner, 2026-10-23) makes the design reference the visual source for colour, type scale, spacing and component geometry; for visual design it supersedes D-025/D-031 and the TOKENS.md values, which stay in the code as the alternate palette. RP1 measured everything below from the 29 key screens (540 × 1200 JPG of a 1080 × 2400, 420 dpi emulator: **1 px = 0.762 dp**, density confirmed by the 24 dp gesture bar). Colours are the median of a flat area, or the darkest pixels of a glyph; type sizes fit the ink width of whole strings re-rendered in the bundled fonts (cross-checked with cap heights, ±0.5 sp); radii are circle fits to anti-aliased corners. No brand asset was copied: illustrations, photos, logo, name, watermark and icon files stay out of AZM. The page rebuilds (RP2–RP5) use these values and must not invent new ones; a missing value is measured the same way and added here.

**1.8.0 palette (RP1b, D-048).** D-048 moves the parity target to the design reference 1.8.0 with Premium as on the 425 dp test phone (the private design captures, REA2). RP1b moved the colours below to that pack's samples (README "Sampled palette"; key screens are 600 px wide of a 1264 × 2736 px, density 476 device: **dp = px × 160 / 476**). Ids `pNNN` are 1.8.0 captures, `dNNN` the 1.3.2 ones for values 1.8.0 did not change. Where a 1.8.0 sample fails WCAG AA with the text or glyph drawn on it, AZM moves it just far enough to pass; each case is in "1.8.0 palette deviations (RP1b)" below. Type, spacing and component geometry are unchanged by RP1b.

**The switch.** `frontend/lib/app/theme/azm_palette.dart`: `const AzmPaletteId azmActivePalette = AzmPaletteId.reference;`. Every colour (`AzmTokens`, the light and dark `ThemeData`, `AzmSurfaces`, `core/ui`) resolves through it; `AzmPaletteId.ds1` brings back D-031's navy/orange/cream. Changing the reference colours later is a value edit in `AzmReferencePalette`, nothing else. Only colours switch: type, radii and sizes are the reference's in both palettes.

### Palette (light)

| Token (`AzmTokens` / `AzmReferencePalette`) | Value | Source | Use |
|---|---|---|---|
| `action` / `primary` | `#1D49F5` | p002 nav, p033 «تم», p100 paused fill, p113 done day, p107 KG | Solid controls, selected day, tab, KG toggle, "Done" pills, selected nav item, blue figures and links. |
| `primaryGradientStart` → `primaryGradientMid` → `primaryGradientEnd` | `#389AEB` → `#3A97F7` → `#1F4CF5` | p022 «البداية» (`#62D2FA` → `#489EF8` → `#1F4CF5`; start and mid AA-adjusted, RP1b-D01; start moved towards the blue by DR1, D-060 Q3) | Pill buttons and selected options, left to right in both directions (not mirrored). |
| `restGradientTop` → `restGradientBottom` (`primaryScreenGradient`) | `#275CF6` → `#1F4EF5` | p098 | The rest screen, top to bottom; the blue quit-reasons step (p103). |
| `quitOverlay` / `quitRestartFill` | `#F0F3FE` / `#E2E6F1` | p102 | The light quit choice over the player (drawn opaque: the sample is translucent white over the white player) and its "restart" pill. |
| `searchFill` / `searchText` | `#EFF0F2` / `#6D6D6D` | p002 search field, p065 unselected area tab; hint `#898A8C`, tab label `#7E7F81` (AA-adjusted, RP1b-D03) | Search field and unselected area tab; their hint and label. |
| `tabSelectedFill` | `#EAEDF7` | p065 | Selected area tab: this fill inside a `primary` edge, `primary` label. |
| `surface` / `onPrimary`, `onInk` | `#FFFFFF` | d035, d120 | Labels on blue and on the dark heroes. |
| `page` | `#F8F8F8` | d063, d096, d097 sheet | Page behind cards. Player, preview and settings detail pages are white (d120, d023, d079). |
| `card` | `#FFFFFF` | d063, d056 | Cards, rows, sheets, dialogs, the bottom bar. |
| `surfaceVariant` | `#F4F4F4` | d013 kg/lb track | Quiet fill: toggle track, tiles, skeletons. |
| `chipFill` / `chipText` | `#E9E8ED` / `#5E6776` | d097 day circles, week-2 label | Plan day circles. |
| `bubble` | `#F0F0F0` | d096 coach message | Message bubble on a card. |
| `mediaWell` | `#FAFAFA` | d120 | Illustration well above the player. |
| `primaryTint` | `#C6D6FF` | README (weekly goal); d097 current-day ring samples `#D4DAF4` | Light tint, the current plan day's 2 dp ring. |
| `onPrimaryWash` | `#33FFFFFF` (white 20 %) | d035 "+20s" (`#3372FF` over `#004BFF`), d127 choices (`#3D7EFE`) | Secondary pill and choices on blue. |
| `charcoal` / `textPrimary` | `#000000` | d063, d120, d077 | Titles, timers, body, row titles. |
| `muted` / `textSecondary` | `#6E6E6E` | d063 "Workout", d120 "Skip", d067 meta (AA-darkest of `#6E6E6E`–`#797979`) | Secondary copy. |
| `textTertiary` | `#8A8A8A` | d063 weekday letters, d096 days to come | Never essential copy (3.45:1). |
| `textDisabled` | `#AFAFAF` | d120 "Previous" on the first exercise | Disabled text action. |
| `border` / `divider` | `#EEEEEE` | d023, d067, d077 | Row and section dividers, 1 dp. |
| `outline` | `#E1E1E1` | d094 outlined pill | Outlined pill edge, 1 dp. |
| `track` | `#ECECEC` | d002 stepper | Progress tracks. |
| `chevron` | `#C5C5C5` | d077, d023 drag handle | Chevrons, handles. |
| `disabled` / `disabledFill` | `#CCCCCC` | d002 "NEXT" before a choice | Disabled pill (white label). |
| `hairline` | `#EAEAEA` | d063 bar top | Bottom bar's top line. |
| `navInactive` / `navInactiveLabel` | `#888888` / `#767676` | p002 (glyph and label both `#888888`; label AA-adjusted, RP1b-D02) | Unselected bottom-bar glyph / label. |
| `rowIcon` | `#7A7A7A` | d079 | Settings-row glyph. |
| `scrim` | 60 % black | d094 (`#F8F8F8` → `#636363`) | Dialog and sheet barrier. |
| `brandOrange` / `graphic` | `#3A97F7` | the gradient's middle stop (RP1b-D04) | Graphics only: rings and fills on `ink` and `inkControl`, selected edges on white. |
| `warning` / `rating` / `success` | `#EC5B5F` / `#F7CD45` / `#65CFD7` | p002 flame, p107 face, d064 healthy BMI | Graphics only. |
| `AzmSettingsTileColors` | workout `#67AD5B`, general `#4995ED`, voice `#F2A33A`, suggest `#58C0D6`, language `#613CB0`, others `#667C89` | p117 tile medians, white glyph excluded (README `#67AD5B`) | Settings row tiles (category colours, both palettes; decorative white glyphs). |
| `HealthConnectTileColors` (HC1) | fill `#FFFFFF`, edge `#EEEFF2` (1 dp), glyph `#567ED8` | p117 Health Connect tile, measured by HC1 (RP1b left it unsampled: the tile is white with a hairline edge, not coloured) | The Health Connect row's tile; AZM glyph in the mark's blue, both themes. Lives in `features/health_connect` (HC1-D04). |
| `bmiScale` | `#3D58D6` `#5A8DF9` `#65CFD7` `#F8D968` `#F4B261` `#EB5563` | d064 | The six BMI bands (both palettes). |
| `danger` / `dangerTint` | `#D32F2F` / `#FEF3F2` | derived: the reference draws no error state | Error text, destructive fill and tile. |

### Palette (dark, derived)

The reference has no dark mode. The dark theme keeps the reference hues on its hero near-black: page `ink` `#0A0A0C` (d023/d097/d132 heroes), cards `inkElevated` `#1C1C1E`, controls and edges `inkControl` `#3E3E3E` (d023 "Adjust" pill), text `#FFFFFF`, secondary `mutedOnDark` `#B3B3B3`, accent `actionOnDark` `#8AB0FF`, error `dangerOnDark` `#FF8A80`. Filled pills keep the blue with white.

### Reference contrast pairs

Checked by `frontend/test/app/theme/azm_contrast_test.dart` against `AzmReferencePalette` (the DS1 pairs stay in TOKENS.md). Minimum 4.5 for text, 3 for large text (≥ 18.66 dp bold) and graphics.

| Foreground | Background | Min | Ratio | Use |
|---|---|---|---|---|
| `ref.textPrimary` | `ref.page` | 4.5 | 19.77 | Titles and body on the page |
| `ref.textPrimary` | `ref.card` | 4.5 | 21.00 | Titles and body on cards |
| `ref.textSecondary` | `ref.page` | 4.5 | 4.80 | Secondary copy on the page |
| `ref.textSecondary` | `ref.card` | 4.5 | 5.10 | Secondary copy on cards |
| `ref.textSecondary` | `ref.surfaceVariant` | 4.5 | 4.64 | Secondary copy in the quiet fill |
| `ref.primary` | `ref.page` | 4.5 | 5.95 | Blue text and links on the page |
| `ref.primary` | `ref.card` | 4.5 | 6.32 | Blue text, figures and links on cards |
| `ref.primary` | `ref.surfaceVariant` | 4.5 | 5.74 | Blue glyph in a quiet tile |
| `ref.onPrimary` | `ref.primary` | 4.5 | 6.32 | Labels on the solid blue |
| `ref.onPrimary` | `ref.primaryGradientStart` | 3.0 | 3.00 | Pill labels (21 bold: large text) on the gradient’s light end (DR1 `#389AEB`) |
| `ref.primary` | `ref.onPrimary` | 4.5 | 6.32 | Blue label on the white pill (SKIP, ابدأ) |
| `ref.primary` | `ref.track` | 3.0 | 5.35 | Progress fill on its track |
| `ref.graphic` | `ref.card` | 3.0 | 3.02 | Selected edge on a card |
| `ref.graphic` | `ref.ink` | 3.0 | 6.55 | Rings and fills on the dark heroes |
| `ref.onInk` | `ref.graphic` | 3.0 | 3.02 | White check on the bright blue |
| `ref.chipText` | `ref.chipFill` | 4.5 | 4.69 | Plan day number in its circle |
| `ref.primary` | `ref.primaryTint` | 3.0 | 4.35 | Current-day number beside its ring (large figures) |
| `ref.textPrimary` | `ref.bubble` | 4.5 | 18.43 | Coach message |
| `ref.navInactiveLabel` | `ref.card` | 4.5 | 4.54 | Unselected bottom-bar label |
| `ref.navInactive` | `ref.card` | 3.0 | 3.54 | Unselected bottom-bar glyph (a graphic; its label is `navInactiveLabel`) |
| `ref.rowIcon` | `ref.card` | 3.0 | 4.29 | Settings row glyph |
| `ref.danger` | `ref.card` | 4.5 | 4.98 | Error text on cards |
| `ref.danger` | `ref.page` | 4.5 | 4.69 | Error text on the page |
| `ref.card` | `ref.danger` | 4.5 | 4.98 | White label on a destructive fill |
| `ref.danger` | `ref.dangerTint` | 4.5 | 4.58 | Error glyph in its tile |
| `ref.onInk` | `ref.ink` | 4.5 | 19.78 | White on the dark heroes and the dark page |
| `ref.onInk` | `ref.inkElevated` | 4.5 | 17.01 | White on dark cards |
| `ref.mutedOnDark` | `ref.ink` | 4.5 | 9.43 | Secondary copy on the dark page |
| `ref.mutedOnDark` | `ref.inkElevated` | 4.5 | 8.11 | Secondary copy on dark cards |
| `ref.mutedOnDark` | `ref.inkControl` | 4.5 | 5.10 | Secondary copy on dark controls |
| `ref.accentOnDark` | `ref.ink` | 4.5 | 9.17 | Accent text on the dark page |
| `ref.accentOnDark` | `ref.inkElevated` | 4.5 | 7.89 | Accent text on dark cards |
| `ref.accentOnDark` | `ref.inkControl` | 4.5 | 4.96 | Accent text on dark controls |
| `ref.dangerOnDark` | `ref.ink` | 4.5 | 8.67 | Error text on the dark page |
| `ref.dangerOnDark` | `ref.inkElevated` | 4.5 | 7.45 | Error text on dark cards |
| `ref.ink` | `ref.accentOnDark` | 4.5 | 9.17 | Dark label on the dark-mode primary |
| `ref.textTertiary` | `ref.card` | 3.0 | 3.45 | Weekday letters, days to come (large figures only; below AA for body copy, as in the reference) |
| `ref.onPrimary` | `ref.primaryGradientMid` | 3.0 | 3.02 | Pill labels over the gradient's middle |
| `ref.onPrimary` | `ref.primaryGradientEnd` | 4.5 | 6.16 | Pill labels over the gradient's blue end |
| `ref.onPrimary` | `ref.restGradientTop` | 4.5 | 5.32 | Rest screen text, top |
| `ref.onPrimary` | `ref.restGradientBottom` | 4.5 | 6.06 | Rest screen text, bottom |
| `ref.graphic` | `ref.inkControl` | 3.0 | 3.54 | Progress fill on a dark track (launch) |
| `ref.searchText` | `ref.searchFill` | 4.5 | 4.54 | Search hint, unselected area-tab label |
| `ref.textPrimary` | `ref.searchFill` | 4.5 | 18.42 | Typed search text |
| `ref.primary` | `ref.searchFill` | 3.0 | 5.54 | Search glyph |
| `ref.primary` | `ref.tabSelectedFill` | 4.5 | 5.40 | Selected area-tab label and edge |
| `ref.chipText` | `ref.searchFill` | 4.5 | 5.01 | Unselected select-pill label (DR1 `AzmSelectPill`, chip theme) |
| `ref.textPrimary` | `ref.quitOverlay` | 4.5 | 18.96 | Quit choice title |
| `ref.primary` | `ref.quitOverlay` | 4.5 | 5.70 | Blue text action on the quit choice |
| `ref.textSecondary` | `ref.quitOverlay` | 4.5 | 4.60 | Secondary copy on the quit choice |
| `ref.textPrimary` | `ref.quitRestartFill` | 4.5 | 16.82 | "Restart" pill label |
| `ref.primary` | `ref.quitRestartFill` | 4.5 | 5.06 | Blue label on the "restart" pill |
| `ref.warning` | `ref.card` | 3.0 | 3.37 | Streak flame on a card (graphic) |
| `ref.warning` | `ref.page` | 3.0 | 3.17 | Streak flame on the page (graphic) |

### 1.8.0 palette deviations (RP1b)

Each row is a 1.8.0 sample AZM does not draw as sampled, because AGENTS.md's WCAG AA floor (4.5:1 text, 3:1 large text ≥ 18.66 dp bold or 24 dp and graphics) wins over a reference value. Each AZM value keeps the sampled hue and moves only as far as the floor needs. The handoff `docs/handoffs/RP1b-palette-180.md` records them as RP1b-D01…D05.

| Id | Role | 1.8.0 sample | AZM value | Contrast (sample → AZM) | Reason |
|---|---|---|---|---|---|
| RP1b-D01 | `primaryGradientStart`, `primaryGradientMid` (pill gradient) | `#62D2FA`, `#489EF8` (p022) | `#079FD6`, `#3A97F7` | white label 1.73 → 3.03; 2.79 → 3.02 (`#1F4CF5` end unchanged, 6.16) | The white pill label (21 bold, large text) can sit over any stop: centred on a wide pill, at the start of a selected option in either reading direction. Same HSL hue and saturation, lightness lowered to 3:1. Between two passing stops an sRGB blend is never lighter than the lighter stop, so the whole pill passes. The pill still reads cyan → blue. **Superseded for the start by DR1 (D-060 Q3): `#389AEB`, see "DR1: scale and type foundation".** |
| RP1b-D02 | `navInactiveLabel` (unselected bottom-bar label) | `#888888` (p002, glyph and label) | `#767676` | 3.54 → 4.54 on white | 13 sp label text needs 4.5. The glyph keeps `#888888` as `navInactive` (3.54, a graphic). |
| RP1b-D03 | `searchText` (search hint, unselected area-tab label) | hint `#898A8C` (p002), tab label `#7E7F81` (p065) | `#6D6D6D` | 3.03 and 3.51 → 4.54 on `#EFF0F2` | Text. `textSecondary` `#6E6E6E` is 4.47 on this fill, so the lightest passing grey is a new role. |
| RP1b-D04 | `graphic` (rings, dark-track fills, selected edges) | no 1.8.0 sample (RP1 used the 1.3.2 gradient's bright end `#0074FF`; the 1.8.0 bright end is `#62D2FA`) | `#3A97F7` | `#62D2FA` would be 1.73 on white; AZM 3.02 on white, 6.55 on `ink` | Keeps the role "the gradient's bright blue" in the 1.8.0 hue at the 3:1 graphic floor. |
| RP1b-D05 | `quitOverlay` | `#F0F3FE` translucent white over the player (p102) | `#F0F3FE` opaque | text on it as listed above | The dump gives no alpha, and a translucent fill would make the contrast of the quit choice's text depend on the frame behind it. AZM draws the sampled composite opaque, which is what the reference shows over its white player page. |

Unchanged from RP1 where 1.8.0 matches within sample noise: `page`, `card`, `chipFill` (p040 `#E7E9EE`), `bubble`, `surfaceVariant` (p097 `#F4F4F4`), `track` (p100 `#EEEEEE`), `textPrimary`. Kept as RP1 because 1.8.0 gives no new sample: `primaryTint` (`#C6D6FF`, now 4.35 under the `primary` figure), `onPrimaryWash` (white 20 %; README "same rule"), the derived dark set. The 1.8.0 Discover area tiles (`#3F4760`) and the quit-reasons blues (`#3163F2`, `#5590F7`) belong to RP4b and RP3b: they use `ink`-family and `primaryScreenGradient` tokens until a session measures them as a new role.

### Type

Latin: **Outfit** (the reference's own face; Smartsheet Inc / Rodrigo Fuenzalida, SIL OFL 1.1, no Reserved Font Name; google/fonts `ofl/outfit`, variable `wght` 100–900). Arabic: **Noto Naskh Arabic** (Noto Project, SIL OFL 1.1, no Reserved Font Name, google/fonts `ofl/notonaskharabic`, variable `wght` 400–700), the face Android draws the reference's Arabic in because Outfit has none. Outfit ships unmodified; Naskh ships subset without its Latin letters, digits and ASCII punctuation, so Arabic screens draw those through an `Outfit` fallback exactly as the reference does ("TTS", "1/2", "20 دقائق"); Arabic glyphs are never drawn through a fallback. Provenance, hashes and the subset recipe: `frontend/assets/fonts/FONTS.md`. They replace Tajawal and Inter. Figures (`display*`) are Outfit with tabular digits in both scripts. Arabic roles get +0.1 line height. Sizes in sp:

| Role | Size / weight | Reference |
|---|---|---|
| `displayLarge` | 56 / 700, tabular | `00:11` (d120), `00:22` (d035), `×20` (d034) |
| `displayMedium` | 44 / 700 | `165.0` (d013) |
| `displaySmall` | 28 / 700 | `76.3 kg`, streak `1` (d063); `AzmStatTile` uses it at 24 (d056 `12`) |
| `headlineLarge` | 30 / 700 | "What's your gender?" (d002), «خروج» (d127) |
| `headlineMedium` | 28 / 700 | "Nice, you've completed exercise!" (d056) |
| `headlineSmall` | 24 / 700 | «التمارين المنزلية», hero "Day 1", REST, the workout-settings sheet title (p036 23.2) |
| `tabTitle` (`AzmTextRoles`, DR1) | 21 / 700 | REPORT / DISCOVER / SETTINGS / «الإعدادات» (p132–p134 20.96, p117 21.2; was 28 in `AzmTabPageHeader`) |
| `sheetTitle` (`AzmTextRoles`, DR1) | 21 / 700 | theme sheet title «الوزن» (p116 21.3; was `titleLarge` 19) |
| `exerciseName` (`AzmTextRoles`) | 22 / 700, Latin in capitals | "JUMPING JACKS" (d120), "ABDOMINAL CRUNCHES" (d121) |
| `pillLabel` (`AzmTextRoles`), dialog title | 21 / 700 | "Start", "DONE", "NEXT", «تحميل», «حزمة الصوت البشري مطلوبة» |
| `titleLarge` | 19 / 700 | "History", "Picks for you", app bar "Workout Settings", tabs «مبتدئ» |
| `titleMedium` | 17 / 700 | preview "JUMPING JACKS", "7 mins • 11 Workouts", option "Full body" |
| `titleSmall`, `labelLarge` | 16 / 700 | "Belly fat burner HIIT" (d067); generic control label |
| `bodyLarge` | 17 / 400 | settings rows, onboarding subtitle, dialog body |
| `bodyMedium` | 15 / 400 | "00:20", "25 secs", "Sign in and synchronize your data" |
| `bodySmall` | 14 / 400 | "14 min • Beginner", "Workout", "Too hard" |
| `labelMedium` | 14 / 700 | small pill "Log" / "Edit" |
| `labelSmall` | 13 / 500 | bottom-bar label (12.6, raised to the 13 floor), "Default" |

### Components (`frontend/lib/core/ui/`)

| Component | Measured geometry | Reference |
|---|---|---|
| `AzmPrimaryButton` | Stadium, gradient, white `pillLabel`; 55 dp (player, dialog) or `azmProminentButtonHeight` 60 dp (bottom CTA, 13 dp from the screen edge on the preview, 27 dp in onboarding); disabled `#CCCCCC` with a white label | d120, d034, d023, d002, d013 |
| `AzmSecondaryButton` | Stadium, 1 dp `outline` edge, text colour, `pillLabel` at 500, 55 dp | d094 |
| `AzmInversePillButton` | On blue: `solid` white pill with blue label, `wash` white 20 % with white label; 51 dp, 305 dp wide on the rest screen | d035, d096 «ابدأ» |
| `AzmSmallPillButton` | Solid blue stadium, `labelMedium`, 78 × 38 dp drawn (48 dp target) | d063 "Log", d064 "Edit" |
| `AzmTextAction` | `bodyLarge`, leading glyph, secondary grey, `textDisabled` when off | d034 "Previous" / "Skip" |
| `AzmCard` | Flat white, radius 12, no shadow, invisible 1 px edge, 16 dp padding, 16 dp from the screen edge | d063, d056, d097 |
| Large card radius | 18 (7×4 challenge card 261 dp tall, sheet tops); Discover banner/tile 16 | d096, d097, d044; d067, d068 |
| `AzmListRow` | Flat 63 dp row, 16 dp side margins, 1 dp `divider` at the bottom, grey 24 dp glyph or a 32 dp coloured tile (radius 8, white glyph), `bodyLarge` title, accent value, `#C5C5C5` chevron | d077, d079 |
| `AzmBottomNavBar` (+ theme) | 64 dp on white under a 1 px `#EAEAEA` hairline, 24 dp glyph, 13 dp label, no pill; selected glyph and label blue, others `#767676` | d063, d067, d077 |
| `AzmTopTabs` (+ theme) | Scrollable, start-aligned, 24 dp apart, `titleLarge`; selected in the text colour, others secondary; indicator 27 × 4 dp rounded blue bar under the label's start; no divider | d096 |
| `AzmDayChip` | 38 dp circle, bold figures 17; today solid blue + white number (optional 12 × 7 pointer); done blue + white check; past black; upcoming tertiary | d063, d096 |
| `AzmPlanDayChip` | 35 dp circle; locked `chipFill` + `chipText`; current white with a 2 dp `primaryTint` ring and blue number; done blue + check | d097 |
| `AzmSegmentedProgressBar` | 3 dp, blue, rounded end, full width, no visible track or gaps (both optional) | d120, d121, d043 |
| `AzmStepProgress` | 167 × 4 dp pill, blue on `#ECECEC` | d002, d005, d013 |
| `showAzmBottomSheet` | White, top radius 18, no drag handle, 16 dp padding, `sheetTitle` (21) title (DR1); `onPrimary` = full-height blue gradient with `AzmChoiceTile` choices (75 dp, radius 8, white 20 %) and a 30 sp white title | d044, d127 |
| `AzmDialog` / `showAzmDialog` | White, radius 19, 25 dp from the screen edges, padding 32/18, centred 21 bold title, centred `bodyLarge` body, gradient pill then outlined pill 13 dp apart | d094 |
| Theme dialogs, chips, switches, sliders, fields | `AlertDialog` radius 19; `SegmentedButton` stadium, selected = solid blue + white (d013); chips (DR1) = the select pill below, no check mark; switch colours (DR1) on = blue thumb over the blue at 50 %, off = light thumb over `#B1B1B1`; slider (DR1) 2 dp track, 5 dp-radius thumb, blue over `track`; fields underlined (d056) | p028, p036, p120, d077 |
| `AzmSelectPill` (DR1, `azm_controls.dart`) | Stadium drawn 32 dp tall (p065: 31) in a 48 dp hit area, 17 dp label padding, 12 dp apart; unselected `searchFill` + `chipText`; selected `tabSelectedFill` inside a 1 dp blue edge, bold blue label; `bodyLarge` 17 (p065 16.9 / 16.7 bold), `dense` 15 (p057) | p065, p084, p057, p028 |
| `AzmSwitch` (DR1, `azm_controls.dart`) | The compact switch: 14 dp track, 20 dp thumb (Material 2 geometry; p036 ≈ 36 × 14 track, 20 thumb), 48 dp hit area, theme colours | p036, p120, p134 |
| `AzmPrimaryButton(solid: true)` (DR1) | The sheet confirm: solid `action` `#1D49F5`, white label 6.32:1 (D-060 Q3) | p036, p120, p095 |

### Deliberate deviations (recorded, not drift)

- Figures use tabular digits; the reference's are proportional, so its running timer changes width. Only the "1" looks wider.
- AZM mirrors Arabic layouts (tab indicator at the label's start, progress filling from the start); the reference leaves its Arabic layout unmirrored (ANALYSIS.md §8).
- A line that mixes Arabic with digits or Latin takes the taller of the two fonts' metrics, so it can be slightly taller than an Arabic-only line (Android's fallback line spacing does the same in the reference).
- `AzmSwitch` draws the reference's compact switch (DR1); a bare `Switch` not yet moved to it keeps Material 3's size with the same colours.
- Text sizes keep the 13 sp floor (the reference's 12.6 bottom-bar label and "Default" helper).
- Disabled pill labels are white on `#CCCCCC` as in the reference (disabled controls are exempt from WCAG contrast).

## DR1: scale and type foundation (D-060 Q2, Q3; PAR2 X2, X3, X5, X7)

**The width rule (D-060 Q2).** The 1.8.0 pack was captured on a **425 dp** wide phone (1264 px at density 476), the owner's own. Reference dp values apply **unscaled at 425 dp and wider**; on a narrower screen they shrink by `width / 425`; **nothing scales above 1**. A flat × 360/425 is not used. The helper is `AzmScale` (`frontend/lib/app/theme/azm_scale.dart`): `AzmScale.of(context).dp(91)` or `context.azmDp(91)`, with an optional `floor`.

- Apply it to fixed geometry copied from a capture: thumbnails, media slots, card, banner and tile widths, heroes, the wheel band.
- Do not apply it to type (sp stays the reference's, as the design reference itself does on a narrow phone; the 13 sp floor holds), to hit areas (never below 48 dp: pass `floor: AzmScale.minTapTarget`), or to the 4 dp spacing scale and hairlines.
- "Widths below are shares" in older sections means the same thing: the share of a 425 dp screen.
- Goldens: `AzmGoldenWidth.capture` (`test/support/golden_harness.dart`) renders 1264 × 2736 px at 2.975, the capture itself; `dr1_capture_width_golden_test.dart` renders Home, Discover, the preview, the rest sheet, the player and Settings there. The 360 dp goldens stay as the narrow-phone check.

**Gradient start (D-060 Q3).** The owner asked for a start closer to the reference's blue with bold white text. The pill label is 21 sp bold, so AA is 3:1 (large text). Candidates (OKLCh hue, contrast under white, distance to the sample `#62D2FA` in OKLab):

| Start | Hue | White on it | ΔOKLab to `#62D2FA` | Note |
|---|---|---|---|---|
| `#62D2FA` (sample) | 224.5° | 1.73 | 0 | fails AA |
| `#079FD6` (RP1b) | 232.3° | 3.03 | 0.156 | reads teal (PAR2 X7) |
| **`#389AEB` (DR1)** | **247.6°** | **3.00** | **0.159** | the closest colour at ≥ 3.0:1 once the hue is moved to the reference's blue band (≥ 248°, next to the middle stop's 252°) |
| `#3A97F7` (middle stop) | 252.4° | 3.02 | 0.168 | a start this blue makes the first half flat |
| `#1D49F5` (solid) | 265.4° | 6.32 | 0.358 | the sheet confirm |

The middle `#3A97F7` and end `#1F4CF5` stay. **Sheet confirms are solid blue** (`AzmPrimaryButton(solid: true)`, 6.32:1): the workout-settings sheets (p033–p037, p095), the mode sheet and `AzmWheelChoiceSheet`; page CTAs keep the gradient. The reference's own sheet confirm (p036) is a near-solid `#3072FC` → `#1E48F6`.

**Re-measured at 425 dp.** PAR2 measured several sizes on the 360 px `screens/` images against 360 dp goldens. Measured again on the 600 px `key/` images and the `ui/` dumps (ink or advance widths of whole strings in the bundled Outfit and Naskh):

| PAR2 finding | At 425 dp | Verdict | DR1 change |
|---|---|---|---|
| Tab page title "about 20", AZM 28 | 20.96 (Outfit), 21.2 (Naskh), bold | **real** | `tabTitle` 21 |
| App-bar title "18", AZM 19 | 18.7–19.1 bold (p135, p136, p118) | **artefact** (AZM 19 matches) | none |
| Sheet titles "17–20", AZM 22–32 | 21.3 (p116), 23.2 (p036, p120) bold | **mostly artefact**: theme sheets were 19 (smaller than the reference); workout sheets 24 match 23 | `sheetTitle` 21; workout sheets keep 24 |
| Wheel digits "about 18", AZM 26 (24 in code) | 25.1 bold (p036 "25s") | **artefact** | none (24) |
| Wheel band | 319 × 62, radius 18, 53 dp inset (AZM 318 × 43, radius 12, full width at 360) | **real** (height, radius) and **artefact** (width at 360) | band one item tall, radius 18, width via `AzmScale` |
| Area, goal and filter pills 40–48 vs 29–36 | 31 dp drawn (p065, p084), label 16.7–17.7 | **real** | `AzmSelectPill` 32 in 48; chip theme |
| Selected pill: tint + 2 dp edge vs hairline | 1 device px edge (0.34 dp) | **real** (AZM `_AreaTab` 1.5) | 1 dp edge |
| Switch 52 × 32 vs 47 × 27 | `ui` node 46 × 27 (with padding); drawn track ≈ 36 × 14, thumb 20 | **real** | `AzmSwitch` |
| Slider "thick" vs 2 dp | 2–3 dp track, ≈ 9 dp thumb (p120) | **real** | theme 2 dp / r5 |
| Settings and row names 17 regular | 16.6–17.1 regular (p117, p134) | match | none |
| Row and exercise names bold | 16.75–17.5 bold (p065, p087) | AZM `titleMedium` 17/700 already; Naskh bold reads lighter than Outfit bold | none in the theme |
| Section titles | 19.0–19.6 bold | match (`titleLarge` 19) | none |
| Bottom-bar label | 12.1–12.6 | match within the 13 sp floor | none |
| Segmented Default/Custom 43 dp | 43 | **floor**: AZM keeps 48 (tap target) + 6 | none (recorded) |

**DR1 deviations (recorded):** type is not scaled by the width rule; the 48 dp hit area wins over the reference's 43 dp segmented control and 31 dp pill (the pill is drawn 32 inside 48); unselected wheel digits keep `tertiaryText`, darker than the reference's grey.

## Home, programme plan and adjust plan (RP2, D-043)

Measured from the `ui/` hierarchy dumps (1080 × 2400, 420 dpi: dp = px × 160 / 420), not by eye. Colours, type and components are RP1's; no new colour was added. Reference ids: `d096`/`d094` (Home), `d097`/`d098`/`d102`/`d110` (plan, locked day, menu), `d103` (adjust question), `d104` (coach working), `d107`/`d109` (before/after). `key/d063-home.jpg` is the Report tab (RP4), not Home; only its bottom bar is relevant.

| Surface | Geometry (dp) | Reference |
|---|---|---|
| Home header | Title `headlineSmall` in a 56 dp header, 16 dp in; no `PRO` pill (D-044) | d096 `tv_toolbar_title` |
| Weekly-goal card | 379 wide, 12 below the header, padding 16 (15 top), `AzmCard`; title `titleLarge`; counter `done` in `headlineSmall` accent + `/total` `titleMedium`, 16 dp pencil (opens the weekly-goal setting); 7 `AzmDayChip`s in equal cells (ISO week, day of month: done check, today blue, past black, upcoming grey); coach bubble 72 dp tall with a 13 × 7 notch under today | d096 `ly_edit`, `calendarView`, `iv_arrow`, `ly_coach` |
| Coach bubble | `bubble` fill, radius 12, 72 dp avatar circle at the start (AZM glyph, not the photo), `bodyMedium` message | d096, d097 `ly_edit` |
| Challenge carousel | Section title `titleLarge` 17 under the card; horizontal list 16 in, cards 8 apart, card = screen width − 80 (331 at 411), 266 tall (+280 × (scale − 1) for 200 %), radius 18, `primaryGradient`; title 2 lines `headlineSmall` 30 from the top, 15 in; weeks · level; description clipped above the pill; `AzmInversePillButton` 48 dp, 28 from the card sides, 17 from the bottom; AZM glyph in the photo slot | d096 `rvList`, `title`, `tvDes`, `btnStart` |
| Level tabs | `AzmTopTabs` (Beginner / Intermediate / Advanced) 13 above the cards | d096 `tabLayout` |
| Level card | Full width × min 121, radius 12, dark `ink → inkControl` gradient with an area glyph (AZM's own; no photo), 1–3 bolts 17 in from the top start, title `titleLarge` white, "N min" `bodyMedium` white, 12 apart; tap opens the free-workout preview | d096 `card`, `iv_level`, `title`, `description` |
| Plan hero | 275 (226 under the status bar; grows at 200 %), `ink`, title `headlineSmall` 15 under the toolbar, 19 in; "N days left" + percent `bodyMedium` white; 8 dp bar (`action` on `inkControl`); 39 above the bottom; ⋮ menu at the end | d097 `image_workout`, `tv_title_center`, `tv_day_left`, `progress` |
| Plan sheet | Page colour, 20 dp rounded top over the hero; coach bubble 16 in | d097 `round_view` |
| Week block | 21 dp badge (bolt, blue when reached, `chipFill` otherwise), label `titleSmall` 11 after it, counter in the current week only: one-based numbered frontier slot in blue `titleLarge` + `/7` (p040). Completed workout days still drive the progress ring and trophy; 2 dp timeline under the badge (solid blue reached, dashed `chevron` later); card 15 after the timeline, radius 18, padding 17/12, 6 below the header, 12 below the card | d097 `week_icon`, `current_week_text`, `week_progress_text`, `week_progress_line`, `days_layout` |
| Day grid | 4 + 3 `AzmPlanDayChip`s (48 dp targets, 35 dp circles) with 24 dp chevrons between (flexible), the trophy (38 dp, `rating` gold when the week is done, `chevron` grey otherwise, week number on the cup) in the 8th place; slots without a programme day are rest circles (2 dp `chipFill` ring, bed glyph) | d097 `day_unfinished_text`, chevrons, trophy |
| Plan footer | 60 dp `AzmPrimaryButton` "Go", 20 from the sides, 14 top, 22 bottom, page colour with the theme's 1 dp top edge (QA2-F07) | d097 `flBottom`, `card_start` |
| Adjust question | White page; 75 dp coach; "Tell your coach…" `bodyMedium` grey 13 below; question `headlineSmall` centred; current level `bodySmall`; option tiles 21 from the sides, min 66 tall, 16 apart, radius 18, 1 dp `outline` (selected: `primaryGradient`, white label), `bodyLarge`; Done (55, disabled until a choice) and Cancel (55, outlined) 15 apart, 13 from the bottom | d103 `iv_coach`, `tv_tell_coach`, `tv_how_to`, `tv_*_easier/harder`, `tv_done`, `tv_cancel` |
| Coach working | 75 dp coach 37 under the app bar, title `headlineSmall`, 200 dp ring (22 dp stroke, fills to 90 % once, no number), line `bodyMedium`, disabled 60 dp "Wait a moment…" pill | d104 `iv_coach`, `tv_title`, `lottie_view`, `tv_gen_plan`, `tv_try_later` |
| Before/after | 75 dp coach, headline, count and notes centred; per workout "Preview · <name in accent>" `titleMedium`; 38 dp header (`charcoal` "Before", `action` "After", 14 dp arrow); two shaded columns (`divider` / `surfaceMuted`), rows padding 11/7, name `bodySmall` 500, count `bodySmall` bold (changed after = accent); 60 dp Apply 16 from the sides; "No, keep my current plan" `bodySmall` grey link under it | d107 `tv_preview`, `view_list_header_*`, `list_bg_*`, `tv_done` |

Behaviour (ANALYSIS.md F6–F8, BR-07, BR-08):

- Home: weekly goal (DEF-15 read), the challenge cards ("Start today" enrols and opens day 1, or opens today's day; "Details" while another programme is active), the level tabs (CNT1's level × area listings plus the launch rows, by area; a Premium row is left out while Premium surfaces show). AZM's own state cards (resume, pending sync, today, rest, catch-up, programme updated/completed, suggestion, error) sit between the goal and the challenges as flat cards with the small pill.
- Plan: before enrolling, day 1 is current and the rest locked; "Go" enrols and opens day 1. Enrolled: done = check; current = today (not done) and every missed day, or the next day when neither exists; later days are locked and a tap shows a 2 s toast "Finish the days before this one first" (d098). "Go" opens the running workout, else today, else the first missed, else the next day; after the last day it becomes "Choose your next program". For the enrolled weekly map only, D-063 below supersedes the historical ⋮ placement of difficulty/current value, eligible undo and leave; their existing behavior remains.
- Adjust: choose a tile → Done → coach working (preview read) → before/after → Apply (snackbar with Undo) or "No, keep my current plan" (closes; nothing was applied, so the reference's restore dialog d108 is not needed).

Deviations (recorded): no reference photos (AZM glyphs in the same slots, D-043/D-046); the plan circles print no workout names (as the reference) but each circle's spoken name carries slot, workout, duration, count, date and state (DEF-13); AZM mirrors the plan in Arabic (the reference does not); the weekly goal is Monday-first (the ISO week the metric counts) rather than the reference's first-day setting; no "Last time" label, exercise count or strength/cardio arrows (no data, BEP1); the historical absence of per-plan Restart is superseded by RFC-0011 §F and D-063 for the enrolled weekly map; the trophy's week number is an 11 sp decorative figure below the 13 sp floor, excluded from semantics (the trophy's label names the week).

### B61 / D-063: enrolled weekly-map action placement (approved functional wireframe)

[FW-B61-1, source hierarchy and complete action/reachability matrix](../delivery/briefs/B61-p042-placement-decision.md)
supersede only the enrolled weekly-map placement paragraphs in RP2/RP2b and the PRG2 temporary
programme-menu duplicate. B62 implements this placement in draft [PR63](https://github.com/gjt21123/azm/pull/63);
coordinator Windows/Android acceptance remains the platform gate. The actual archived p042 observation establishes one restart row,
not alternate-action placement or absolute screen y at different scroll offsets.

- ⋮ exposes exactly one **Restart plan / إعادة الخطة** row when eligible, opening the existing
  per-plan confirmation (`showRestartPlanSheet`, RFC-0011 §F). Compact dark popup, ≥162 dp wide,
  ≥48 dp target, safe mirrored anchor before/after scroll; width/height grow for localized 200% text.
- A separate pinned **Plan controls / إدارة الخطة** labeled entry below the safe toolbar opens
  the schedule-owned controls sheet, in reserved space above the scrolling weeks. It remains
  visible after collapse; ≥48 dp tall, 16 dp side insets, intrinsic wrapped height at 200%.
- That sheet owns the RFC-0004 schedule difficulty row **with its current value**, conditional
  persistent last-change undo, and Leave program with the existing confirmation. Preserve flags,
  availability, busy states, relative picker/preview/Apply, snackbar undo, network and retry behavior.
  The existing absolute programme-level pencil and family-switch behavior stay separate.
- The sheet also shortcuts to the existing Workout settings page; that page retains global
  **Restart progress / إعادة ضبط التقدّم** (`showRestartProgressSheet`, RFC-0010 §F.4), its deleted/
  kept list and unticked Health Connect option. No global reset row remains in this map overflow.
- FW-B61-1 specifies safe scrollable sheet, localized labels, semantics/focus order, return focus,
  exact cancel/Back/offset preservation and success destinations, plus the real 425 × 944 AR/EN
  100/200% verification matrix. Do not remove old entries until their approved alternatives work.
  This decision does not generalize shared-scaffold behavior to detail/unenrolled/day-list surfaces.

### RP2b: 1.8.0 deltas for Home and programmes (D-048, measured)

Measured from the 1.8.0 `ui/` dumps (1264 × 2736 px at density 476: dp = px × 160 / 476; y includes the 46 dp status bar). Reference ids: `p002`/`p113` (Home top), `p009`/`p010` (weekly-goal editor, first-day sheet), `p011` (streak), `p012`–`p015` (search), `p016` (challenge list), `p040` (week-grid map), `p065`–`p071` (body focus), `p141` (level picker). Where a row above disagrees, this subsection wins.

| Surface | Geometry (dp) | Reference |
|---|---|---|
| Home header | Title `headlineSmall` at the start; streak flame (36 dp source glyph, `warning` at zero; white bold count on a solid `danger` red interior when positive) in a 48 dp button at the end; opens the streak screen | `p002` title y59–95, flame; `p113` "1" |
| Search entry | 48 tall, pill radius, `surfaceMuted` fill, search glyph 14 in, hint `bodyLarge` `mutedText`; 16 below the header row | `p002` field y124–153 |
| Weekly-goal card | As RP2 without the coach bubble; 7 `AzmDayChip`s with `ringToday` (today: accent figure in the 2 dp `primaryTint` ring); the week starts on the editor's first day (else Monday); pencil 18 dp → editor | `p002` y200–277, `p113` |
| Challenge section | Title `titleLarge` + "More ›" `TextButton` at the end (→ list); cards as RP2 (screen − 80, 266 + 360 × (scale − 1)); card: "suits you" tag in the top-end corner (white, radius 18/12), "N days" bold, title 2 lines + 24 dp round arrow in a 48 dp target, level · sessions a week, description, 48 dp "Start day N" pill | `p002` y327–626, `p016` |
| Body focus | Title `titleLarge`; area tabs 48 tall, pill radius, 9 apart (selected: 1.5 dp accent outline on the accent 10 % tint, label accent bold; others `chipFill`, `mutedText`); rows min 133: 96 dp image well (radius 12, `ink → inkControl`, AZM glyph), 16 gap, title `titleMedium`, "N min" `bodyMedium` grey, three 18 dp bolts (accent / `chipFill`), "Last time: MMM d" `bodySmall` on a `surfaceMuted` tag; hairline between rows indented 112 | `p065` tabs y209–238, rows y245–589 |
| Streak screen | White page, back arrow; flame 190 dp with the count `displayMedium` white; "Day streak" `headlineMedium` centred; "Best: N days" `bodyMedium` grey; week card 30 from the sides (radius 18, `cardEdge`), weekday initials `bodySmall` (today accent bold) over `AzmDayChip`s; line `bodyMedium` grey; 60 dp "Start workout" 18 from the sides, 21 from the bottom | `p011` |
| Weekly-goal editor | White page; title `headlineSmall` centred 27 in; hint `bodyMedium` grey; "Weekly training days" with a glyph; 4 + 3 tiles 57 tall, 11 apart, rows 18 apart (selected `primaryGradient` white figure; others white with `cardEdge`); divider; "First day of the week"; 57 dp drop-down (radius 12, day `titleMedium` centred, ▾ at the end); 60 dp Save 27 from the sides | `p009` `tv_day1`…`tv_day7` 85 × 57, `bg_day_select` 372 × 57, `btnSave` |
| Wheel sheets | `AzmWheelChoiceSheet` (core/ui, additive): 18 dp top radius, title `headlineSmall` at the start 21 in, every choice in a 60 dp row (selected: 1.5 dp accent outline on the tint, accent bold); first day: Cancel + Save 60 dp, 17 apart; level: one Done | `p010` picker 273 × 145, `btnCancel`/`btnSave` 183 × 60; `p141` |
| Search | Field 48 + "Cancel" text button; sections `titleLarge` 30 above / 14 below: body-focus wells 82 dp circles + label (only CNT1 areas with content), workout-type tiles 170 × 75 in a two-row horizontal grid, level chips 48 tall radius 8 (accent on its tint), duration tiles 60 tall radius 12; results/filtered rows: `surfaceMuted` card radius 12, min 94, 54 dp ink image well, title `bodyLarge`, "N min · level" grey | `p012` y141–768, `p014` rows 103 apart |
| No results | 120 dp soft circle with the search glyph, title `titleLarge`, hint `bodyMedium` grey, centred, 48 in | `p015` |
| Challenge list | App bar "Challenges"; filter tabs 48 tall, radius 10 (selected solid `action`, white; others `chipFill`); the challenge card, ≤ 331 wide, 18 apart | `p016` tabs y129–156, cards |
| Plan hero level | Level name `bodyMedium` white + 18 dp pencil in a 48 dp target under the title (hero +48 dp); opens the level picker. CL1b (PAR1-Q4): the programme's **absolute** level from its `program_listings` family; a one-level family shows the name alone (no pencil) | `p141` "مبتدئ ✎" |

DR18 header scrolling (PAR3 p002/p003/p004/p005/p130/p131): title and flame remain pinned inside the Home safe area while the body scrolls below. R1 uses the dumps' sibling strip/body boundaries (y138/y322) to measure a **61.8487 dp** normal header at 425 dp, with **5.3782 dp** vertical padding around a **51.0924 dp** square flame target. Title/target share the centered row; reading-start/title inset **16.1345 dp**, reading-end/target inset **9.7479 dp**, intervening gap **14.7899 dp**. Existing width scaling applies, targets floor at 48 × 48 logical dp, and text can wrap/grow naturally. SafeArea supplies the actual device inset; these dimensions never encode an OS inset. Refreshable body starts below the header with no overlap; localized title/tooltip/count states and B39 More/Back behavior remain unchanged. Static clipped dumps do not establish a collapse/status-bar transition. [Measured before/after evidence and remaining text differences](the private design captures); [bounded ready scope](../delivery/ready/DR18-home-pinned-header.md).

At the reference density of 2.975 physical pixels per dp, the colored Home streak flame occupies 68 × 91 pixels within the 152 px target. Its painted center is 76 px from the target left and 76.5 px from the top in p002/p005/p130. AZM applies these paint bounds to its Material flame independently of the count and localized action. A positive count uses the existing darker red for the flame and its continuous numeral background so white labelSmall text meets 4.5:1. The background expands for two digits and larger text inside the same action; the tooltip announces the full count.

Behaviour (`ANALYSIS-1.8.0.md` §1.1–§1.2, §4 RP2):

- Streak: `metrics_current_streak()`; best = the longest run in the history (RP4's `bestStreakDays`); "Start workout" opens the running workout, else the day "Go" would open, else the free-workout list.
- Search: browse tiles only where workouts exist; a tile opens its filtered list; typing matches programme titles/descriptions and free-workout titles (case, Arabic diacritics, tatweel and alef/ta-marbuta/ya forms folded); no match → the no-results state; listing error → offline/error with retry. Premium rows are left out while Premium surfaces show (D-044).
- Weekly-goal editor: Save writes `training_days_per_week` (idempotent upsert) only when it changed and keeps the first day on the device (RP5's device profile); an offline or server failure keeps the editor with the reason.
- Body focus: tabs are the CNT1 areas with content (slug `<area>-<level>`, RP4-D08), else the focus values; rows by level then `sort_order`; "Last time" from the whole-history read's `workout_release`.
- Challenge card: body → today's day when enrolled here (the running workout first), else the map; round arrow → the map (schedule when enrolled); pill: "Start day 1" enrols and opens day 1; "Start day N" opens the "Go" day; "Details" (→ map) while another programme is active, the programme is locked, or it is finished.
- Plan map: unchanged from RP2 (week grid, timeline, coach bubble, trophies, pinned "Go"); future days never navigate (the 2 s toast stays). CL1b (PAR1-Q4, RFC-0009 §C.3.3) replaces this: the level under the title is the programme's absolute level and opens the picker on its family's levels (easiest first, current selected). Before enrolment Done opens the sibling's map; on the enrolled plan Done switches the enrolment (`leave_program` then `enroll_in_program`): at once with nothing done, after the "starts at day 1, history kept" sheet otherwise; offline nothing changes and a snack bar says so; a failure after the leave offers Retry with the same enrolment id. While a sibling level is followed, its map's button reads "Switch level". For the enrolled weekly map only, D-063 supersedes this historical four-action overflow: the sole row is per-plan Restart plan; relative difficulty/current value, eligible persistent undo and confirmed leave are in its schedule-owned Plan controls sheet. Global reset stays in Workout settings. The absolute family-level picker above is unchanged.

Deviations (recorded, RP2b-D01..D10 in `docs/handoffs/RP2b-home-plan-180.md`): no reference photos; the flame uses the `warning` token until RP1b names a flame token; the wheel sheets list every row instead of scrolling a wheel (screen readers and taps reach every choice); hint, wheel and unselected-tab greys use `mutedText` (the reference's lighter greys fail WCAG AA); one accent pair for the three level chips (the reference's three hues); no "Tell us what you want" footer (no channel); the challenge filters are levels (no goal field, BEP1); exercise counts are absent (no listing field, BEP1); the filter chips, custom workout, recommended, stretch and popular-goals sections of `p003`–`p008` are not in this row.
## Reference-parity workout flow (RP3, D-043)

RP3 rebuilds UI-10 (preview), UI-11 (player: get ready, exercise, rest, instructions, quit) and UI-12 (result) on the reference (the private design captures), with RP1's tokens and `core/ui` components only. Geometry is taken from the `ui/` hierarchy dumps (1080 × 2400 px at 420 dpi: dp = px × 160 / 420); colours were sampled from `key/` with PIL where the dumps carry none. AZM's own media fill the reference's media slots (`WorkoutExerciseMedia`, contained on `AzmTokens.mediaWell`); no reference illustration, photo, logo, name or watermark is used.

### Measured layout

| Screen (reference) | AZM values |
|---|---|
| Preview (d023, d024, d132) | Hero 154 dp under the status bar on `ink` (AZM has no workout photo), title 28 bold white at 21 dp, the programme day under it (17); collapses into a 56 dp white bar with the 19 bold title beside Back. Header row 54 dp: 3 × 16 dp accent mark, "About N min • N exercises" (17 bold), divider. Rows ≥ 106 dp: 56 dp handle column (`drag_handle`, `chevron` grey), 98 × 86 dp media, 16 dp gap, name 17 bold in capitals, target 15 grey (`×8–12 · 2 sets`, `01:00`), divider from the media's start to 14 dp from the end. Start: `AzmPrimaryButton` 60 dp, 13 dp from the edges, on a white footer with the `cardBorder` hairline. Running workout: the same pill as "Resume workout" over "N% done" (d129). AZM block captions (warm-up, circuit with rounds) sit above each block's rows. |
| Get ready (d031, d032) | Media area as the exercise screen; "READY TO GO!" 30 bold in the accent colour; the name 22 bold with "?"; a 120 dp ring (8 dp stroke, accent on `track`) with the seconds (44 bold); the skip arrow (56 dp target) 124 dp from the ring's centre on the end side. |
| Exercise (d034, d120, d121) | Media 47.4 % of the height, at most 433 dp; round controls 40 dp discs `#E1E1E1` (`outline`, sampled) in 48 dp targets, 8 dp in: Back at the top start, sound at the top end, thumbs at the bottom end (selected = accent with a white glyph); the 3 dp `AzmSegmentedProgressBar` on the media's lower edge. Name 22 bold in capitals, centred, 19 dp side margins, with a "?" (`help_outline`). Set / round line 15 bold grey. Count: "×" + value 56 bold between 44 dp −/+ discs (`surfaceMuted`); a loaded move adds the compact load stepper (19 bold value, 40 dp discs, label 14 grey). Timer `mm:ss` 56 bold; the last three seconds one large accent digit. Pill 276 dp wide max, 55 dp (`AzmPrimaryButton`): DONE (reps), PAUSE (timed), RESUME (paused). Previous \| Skip (`AzmTextAction`) in a 43 dp row with a 1 × 22 dp hairline, 6 dp from the edges. |
| Rest (d035, d037) | `primaryScreenGradient` full screen; the next exercise's media on a white card with an 18 dp lower radius, 39.9 % of the height, at most 364 dp. "NEXT n/N" 16 bold white (n/N counts exercise visits), the name 22 bold white with "?", the target 17 bold white at the end; "REST" 24 bold white; timer 56 bold white (the final digits on a white disc). "+20s" `AzmInversePillButton.wash` and SKIP `.solid`, 51 dp, 16 dp apart, 53 dp from the edges. |
| Instructions (d043, d044, d130) | Modal sheet, top radius 18, up to 92 % of the height: name 22 bold, media well 196 dp radius 12, "Repeat"/"Duration" row (17 bold accent title, target at the end), "Instructions" numbered (24 dp `primaryTint` circles, 14 bold accent figures), "Tips" bulleted (6.5 dp dots), "Focus area" primary muscles as stadium chips with an 8 dp accent dot. Bottom bar over a hairline: from the preview "‹ n/N ›" then CLOSE; from the player CLOSE alone (55 dp gradient pill). |
| Quit (d127) | `showAzmBottomSheet(onPrimary: true)` at full height: Back arrow (48 dp) at the top start, "Quit" 30 bold white, "Why are you stopping?" 17 bold white, the FB2 subtitle, one `AzmChoiceTile` (75 dp, radius 8, white 20 %) per reason, then "Quit ›" and "Leave for now ›" links at the end. |
| Result (d052, d056, d057, d058, d059) | Hero `ink` at least 313 dp under the status bar (grows at large text), title 28 bold white at 21 dp, 57 dp from the top, 60 % wide; the workout's name 17 white under it. Stats `AzmCard` 13 dp from the edges over the hero's last 48 dp, 21 dp vertical padding: Exercises / Calories / Time, titles 15 grey, values 24 bold accent, 1 × 48 dp hairlines. Feel card: title 19 bold, three 60 dp faces (`#F0F0F0` = `bubble`, chosen `rating` `#FFC900`; sampled `#F0F0F0`/`#FBCC00`), labels 14 (bold when chosen), order too hard · just right · too easy. Weight card: "Weight" 17 bold, the value on an underline, KG \| LB halves 49 × 32 dp drawn in 48 dp targets (1 dp accent frame, selected solid accent), divider, "BMI (kg/m²)" 17 bold with pencil and arrow (48 dp), the scale: 44 × 22 dp value bubble (`textSecondary`), six 9 dp bands in `bmiScale` with 3 dp gaps, ticks 15–40 (14 grey), the band's 14 dp dot and name. Next: `AzmPrimaryButton` 55 dp, 21 dp from the edges, pinned. |
| Workout settings (d079–d082) | White page, app bar title 19 bold over a hairline, `AzmListRow` rows (63 dp, grey glyphs, blue values "25 secs"): Training rest, Countdown time, Sound options, Keep screen on. Duration dialog (`AzmDialog`): "Set duration (min ~ max secs)", the number 56 bold between ‹ › (48 dp targets, hold repeats), "secs" 15 grey, SET (gradient) and Cancel (outlined). Sound options dialog: Voice guide and Sound effects switches, OK. |

### Behaviour (D-043 parity, recorded deviations)

- **Get ready** lasts the workout settings' "Countdown time", 10–15 s, 15 s by default (BR-01); this replaces the 10 s of SR1/DS4 in "Workout runtime state machine" above. It has no pause control (the reference has none); Back pauses it and continuing runs it again.
- **Training rest** (5–180 s, 25 s by default, BR-02) sets the length of every rest **between two different exercises** (`WorkoutPlan.isTransitionRest`). Rests between sets of one exercise and between circuit rounds keep the programme's own length, and no rest is inserted where the programme has none (RP3-D01).
- **Exercise**: DONE logs the count shown (the target, corrected with −/+, and the load); a timed set logs itself at zero and its pill pauses it; a reps set has no pause (BR-03, the reference). "Skip" is SR4's "Skip exercise"; the separate "Skip set" control is gone. "Previous" is under the pill, not on the rest screen (the reference's rest has none).
- **Quit**: Back (system or the media's arrow) pauses and opens the blue overlay, which replaces WKO-18's confirmation dialog: its arrow or a dismiss resumes, "Leave for now" keeps the workout paused for later (save and exit), and a reason, *pain* or "Quit ›" ends it with `abandon_workout` (FB2's reason rules unchanged; *pain* still never stored or sent). On the result page of a zero-set end (D-033) the same overlay is the quit sheet, and a dismiss is *skip*.
- **Voice coach** (F5): device TTS, on by default ("Voice guide"), Arabic or English with the app: "Ready to go! Start with …", "3, 2, 1", "Go!", "… N times / N seconds" when an exercise starts, "Rest for N seconds. Next: …" when a rest starts, "Well done! Workout complete." Nothing on an abandon; a pause stops it.
- **Like/dislike** per catalog exercise (F29): two thumbs on the media, one choice per exercise, a second tap clears it; device-local (`azm.exercise_reactions.v1`), dropped at sign-out.
- **Result**: Exercises = exercises with at least one completed set; Time = active time `mm:ss`; Calories = RFC-0006 §B.4 (`CalorieEstimate`, MET 3.8 net of 1 MET, whole kcal) shown as "≈ N" only when the user entered a weight, "—" and a prompt otherwise, with the estimate note (honesty rule 1). AZM's totals (sets, skipped, reps, volume), sync state, plan progress, offers and actions follow below; the quit follow-ups sit right under the sync line.
- **Weight and BMI**: entered on the result page (kg or lb; height in cm), 20–300 kg and 100–250 cm, kept on this phone only (`azm.body_metrics.v1`, the card says so) and dropped at sign-out; no `body_measurements` client path exists yet (BEP1). BMI = kg/m² with BR-10's bands.
- **Accessibility deviations**: the media controls' glyph is `textSecondary` on the light disc (the reference's white glyph is 1.3:1); every control keeps a 48 dp target; RTL mirrors the layout and the Previous/Skip glyphs (the reference does not).

DR19 media-edge progress clarification (p097/p100; [scope and evidence](../ready/DR19-player-media-progress.md)): the existing 3 dp bar paints passed work slots plus the current timed work slot's truncated elapsed percentage. The fraction freezes while paused; preparing, rests and untimed reps/distance add no fraction. It is presentation only: completed counts, logging, active time, calories and saved progress keep their existing definitions. AZM retains one slot per set/round, so multi-set/circuit plans explicitly differ from the reference's flat item count. RTL keeps the approved start-side mirroring. Whole-step accessibility counts remain unchanged.

### RP3b: the 1.8.0 deltas (D-048, measured)

RP3b moves the workout flow to 1.8.0 (the private design captures, dp = px × 160 / 476, measured from `ui/` dumps). Where this table or the list under it differs from the RP3 tables above, it supersedes them; everything else above still holds.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p093`, `p022` | Preview | Hero 183 dp under the status bar (`ink`, no photo) ending in the white sheet's 18 dp rounded top; title 28 bold at 19 dp with the settings icon (48 dp, `tune`) at the end; stats 17 bold grey with 20 dp glyphs (flame + "N exercises", timer + "N min"); "Introduction" 17 bold over the notes 15 grey; "Exercises" 17 bold with "Edit ›" (accent). Sections "Warm-up", "Training", "Cool-down" (17 bold, 46 dp rows) from the block kinds (warm-up, straight/circuit, cool-down); a workout with training blocks only has no section titles. Rows 101 dp: 54 dp handle, media 91 × 79, 13 dp gap, name, target (accent with "· Edited" when changed), ⇄ 48 dp. Start pinned at the bottom (1.8.0 pins it once scrolled). |
| `p104` | Preview, workout left for later | "Restart" (`charcoal` stadium) and "Continue" over "N% done" (gradient), side by side, 60 dp. |
| `p026` | Edit workout (pushed page) | Note (15 grey) then the preview's sections; rows 101 dp: media 91 × 79, name, − value + (48 dp targets; reps ±1 in 1–100, seconds ±5 in 5–600). "Reset" in the app bar. No save button: each change is kept at once. |
| `p033`, `p095` | Workout settings sheet | Page grey sheet, 18 dp top radius: title 21 bold at 21 dp, close disc 32 dp (48 dp target); white cards radius 18, ≥ 80 dp, 10 dp apart: Sound options ›, Rest timer "25 secs" ›, Get-ready timer "15 secs" ›; Done (`AzmPrimaryButton`) 21 dp from the edges. From the player the set pauses while it is open. |
| `p036`, `p099` | Rest timer sheet | Title; Default \| Custom tabs on a `chipFill` stadium (selected half white, bold); "Enable rest" switch; Custom: the wheel (5–180 s in 5 s, 62 dp rows, chosen value 24 bold accent on a `surfaceMuted` band); Default: "25 seconds between exercises"; AZM's scope note (RP3-D01); Done saves, a dismiss changes nothing. |
| `p037` | Get-ready sheet | The same wheel, 10–15 s. |
| `p094` | Get ready | The ring fills with the seconds gone (mirrored in RTL); the skip control is a plain "›" (40 dp glyph, 56 dp target), 126 dp from the ring's centre. The gear replaces the sound disc at the top end. |
| `p097`, `p100`, `p139` | Exercise | Control bar 23 dp from the edges and 13 dp from the bottom: Previous and Skip 74 dp `surfaceMuted` squares (radius 18), the pill between them (74 dp, radius 18, 13 dp gaps). Counted set: solid `action` with ✓ (DONE). Timed set: `track` with the `action` fill growing with the seconds gone from the start side, ⏸; paused ▶ over the same fill; the glyph is white once the fill passes the middle. |
| `p139`, `p140` | Mode chip and "Choose mode" | Chip under the count (or the timer): `surfaceMuted` stadium with a `divider` edge, ⇄ + "Reps"/"Time" 15 grey, ≥ 48 × 112 dp. Sheet: title, subtitle, two 97 dp option cards radius 18 (chosen: `action` fill, white text, check at the end; other: white with a `divider` edge), the note, Confirm. |
| `p098` | Rest | "Edit rest time": wash stadium (48 dp) under the timer, opening the rest sheet with the rest paused; "+20s" (wash) and SKIP (white) side by side at the bottom, 16 dp apart. |
| `p102` | Quit, step 1 | Light wash over the paused player (`card` lerped 25 % to `primaryTint`, 94 %; sampled `#F0F3FE`); 92 dp white disc with a 6 dp `divider` ring and AZM's glyph; "N exercises done!" 17 bold accent; "You're doing great! Keep going!" 30 bold centred; "Continue workout" (gradient, 64 dp), "Restart this exercise" (PF2-F04; `card` lerped 50 % to `primaryTint`, 64 dp), "Do it later" underlined; 26 dp side margins. |
| `p103` | Quit, step 2 | The blue screen as RP3 (d127) with FB2's reasons and "Quit ›"; RP3's "Leave for now" link is gone (a reason is the leave-for-later path). |
| `p106` | Next workout time | White sheet: title 21 bold; hour, minute and AM/PM wheels (24-hour wheels when the phone uses them), 9:00 PM to start; AZM's note; Done; "Don't remind me" underlined. |
| `p107`, `p111` | Result | Hero 327 dp under the status bar; title 70 dp from the top; toolbar: back at the start, "Reminder" (alarm glyph) at the end; no share. Feel: "Just right" shown chosen until another face is picked. BMI: without a height, "Tap here to enter your height" (`surfaceMuted` stadium, 53 dp) under the collapsible title. |
| `p118`, `p119` | Workout settings page | Rows: Gender ›, Rest timer, Get-ready timer, Sound options, Keep screen on. Gender opens a page with Gender and Birth year (device profile, D-041 range). |

Behaviour:

- **Edit** (`p026`) keeps one target per workout item on the device (`azm.workout_edits.v1`, scope `<enrolment or free>:<workout release>`), dropped at sign-out. It is applied on top of the prescription when the workout starts (`PlannedExercise.targetOverride`); the published release and the server snapshot never change, and the set logs record what was done.
- **Time mode** (`p140`) is a workout setting ("applies to all exercises that support both modes"): an unloaded `reps` item plays as a timed set of reps × the tempo's seconds per rep (3 s without a tempo), rounded up to 5 s, 10–300 s, and logs `duration_seconds`. A change applies to the running workout at once (only targets change; steps and logged sets keep their indexes).
- **Rest timer**: Default = 25 s, Custom = the wheel's value, both for rests between two different exercises (RP3-D01); "Enable rest" off skips those rests. Rests between sets and rounds keep the programme's length.
- **Quit**: step 1 Continue resumes, Restart plays the same session from its first set (logged sets stay; logging a slot again updates it), "Do it later" opens step 2. A reason pauses the workout, holds the reason on the device and opens the preview (`p104`); Continue drops the reason, Restart drops it too; "Quit ›" (now or later) ends the workout with `abandon_workout` and the held reason (FB2, RFC-0004 §D.2; D-033 unchanged); *pain* keeps FB2's safety view.
- **Result**: Next (and the hero's back) records "Just right" when no face was picked and the question was not skipped. After the first confirmed completed workout (SR6's completed count is one, with no reminder set) the next-workout sheet opens once; it is part of the result page, not an SP1b-D01 offer slot, so the store review, SR6b's reminder card (from the second workout) and the paywall offer keep their order. The hero's "Reminder" opens the same sheet. Done saves one daily reminder; without permission the app opens the Reminders page, whose panel explains and asks. Nothing opens the system settings by itself.

### RX1: replace exercise (D-048, measured)

RX1 adds 1.8.0's replace exercise (`p026`–`p028`, Premium in the reference, free under D-044) to the RP3b edit page. Measured from `ui/p027` and `ui/p028` (dp = px × 160 / 476).

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p026` | Edit row | The RP3b row with ⇄ (48 dp, grey; accent when replaced) at the end. A replaced item shows the replacement's name and "Replaced · instead of NAME" (accent, 13) under it. "Reset" restores the targets and the exercises. |
| `p027` | Replace sheet (full height, 18 dp top radius) | Current media 91 dp, 15 dp from the start and 32 dp from the top; "Current: NAME" (15 grey) over "Replace with…" (24 bold), 16 dp after the media; close disc 51 dp (48 dp target), 5 dp from the top and end. Filter pill: accent stadium, ≥ 120 × 48 dp, filter glyph and "Filter" or "Filtered (N)", 18 dp below the media; "Clear" text at the other end. Active filter chips: `surfaceMuted` stadium with the name and a 48 dp ⊗. Search: `surfaceMuted` pill field, 47 dp, 15 dp side margins. "Recommended" and "All": 17 accent, 16 dp from the start. Rows ≥ 89 dp: media 75 dp, 16 dp from the start, 16 dp gap, name in capitals (17 bold), the grey label ("Similar", "Harder", "Planned") 6 dp under it, the 22 dp `track` circle in a 72 dp column at the end. A tap chooses and closes. |
| `p028` | Filter sheet | "Filter" (21 bold) with the bin, the matching count in the accent at the end (fixed above the list); Localized removable draft chips below the title, wrapping in a height-bounded scroll region for large text; removing one immediately updates the draft count and selected controls. Save alone applies; Cancel/system Back discard. One value per category, with categories combined (RX1). "Focus area": two columns of 65 dp tiles, radius 12, `surfaceMuted`; chosen: 1.5 dp accent edge on an 8 % accent tint (no body figure, D-043); "Difficulty": Easy, Medium, Hard chips; "Equipment" (replaces 1.8.0's "Type", RX1-D03): No equipment, then each catalog equipment with a label; Cancel (outlined) and Save (gradient) side by side. Nothing applies before Save. |

Behaviour:

- **Catalog:** the whole published catalog, read page by page (50 a page, at most 20 pages), filtered on the device. Loading shows a spinner; a failed read shows the message with "Try again"; no match shows "No exercise matches…".
- **Recommended (RX1-D01, RX2 / REA4 C39):** a derived rule, because RFC-0001's typed relations are not on the client yet. Movement pattern = the primary muscle groups; area = 1.8.0's areas from those groups (core → abs; biceps, triceps → arm; quadriceps, hamstrings, calves → legs; chest, back, glutes, shoulders as named; full body is AZM's eighth area). From the exercises sharing a primary muscle group (else the same area): up to two at the same level ("Similar"), up to two easier ("Easier"), then one harder ("Harder") while fewer than five are picked. Order within each: the user's most-used past choice for this slot, then the nearest level, the slot's named alternatives, no new required equipment, the catalog order (1.8.0 shuffles; AZM stays stable, RX2-D02). Hidden while searching.
- **Your past choices (RX2 / C39):** the exercises the user chose for this planned exercise before, not already recommended and not the one in the slot, most used first (then most recent), at most five, each with "Chosen once" / "Chosen N times". Kept on the device only (`azm.replace_history.v1`: per planned `exercise_id`, the chosen ids with count and last use), never sent; cleared when the session signs out. Choosing the planned exercise back is not counted.
- **Filter:** opens on the current exercise's first area (as `p027` opens on "Shoulder"). Area, level and equipment combine; "No equipment" means no `required` equipment.
- **Search:** over the name, the summary and the slug, folding case, Arabic diacritics and letter forms (`normalizeSearchText`).
- **The choice** is kept on the device per enrolment (or free) and workout release (`azm.workout_replacements.v1`, the release summary kept whole for offline use) and dropped at sign-out. It plays from the next start: the player shows and voices the replacement and uses its load rule; the local session document records it (`PlannedExercise.replacement`). Nothing is sent: `start_workout` snapshots the planned exercise and the set logs carry the reps, seconds and load done under that item's `session_exercise_id` (RFC-0007 P-09/P-10). A replaced item clears its SF2c substitution and the reverse, so each item has one choice. A replaced item offers "Planned" first to restore it.

### CW1b: custom workouts (D-048, D-052; 1.8.0 `p077`–`p080` measured, the rest [WIREFRAME])

CW1b-1 adds RFC-0008's user-built custom workouts (Premium in 1.8.0, free under D-044): the Home entry, the list, the add and filter sheets and the builder. Measured from `ui/p077`, `ui/p079` and `ui/p080` (dp = px × 160 / 476); the builder, edit and delete were never captured and follow RFC-0008 §D on `core/ui` components and RP1b's tokens (no new token).

| 1.8.0 id | AZM | Values |
|---|---|---|
| (entry, §D.1) | Home card «أنشئ خطتك الخاصة» / "Create your own plan" | `_HomeCard` after "Body focus": glyph tile, title, body, the small "Create" pill → `/custom-workouts`. Behind the const `customWorkoutsEnabled` (RFC-0008 rollback). |
| `p080` | Custom workouts, empty (`/custom-workouts`) | App bar with back and «تدريب مخصص»; centred 118 dp `surfaceMuted` illustration slot (AZM glyph, never the reference photo, D-043); the 17 muted line; the 55 dp gradient «إنشاء» pill with "+" 32 dp from the sides. |
| [WIREFRAME] §D.2 | List with workouts | `AzmCard` per definition, newest first: name (`titleMedium`, plain text), "N exercises · ~M min" (muted), overflow (Edit, Delete); the create pill under the list, disabled at 50 with "You can keep up to 50 custom workouts." Offline: a `surfaceMuted` banner with wifi-off "Connect to the internet to change your workouts.", the device copy, create/edit/delete disabled. Loading spinner; error and offline-without-copy states use `AzmStateView` with "Try again". A card opens the custom preview (CW1b-2), offline too; "Last time: date" (muted) once a run of it completed, matched by `custom_workout_id`. |
| `p077`/`p079` | Add exercises sheet (full height, 18 dp radius) | «أضف تمرينات» 24 bold 16 dp in, 48 dp `surfaceMuted` close disc at the other end; filter pill (`surfaceMuted` stadium ≥ 120 × 48 dp) «كل المناطق (N)» or "Filtered (N)"; 47 dp pill search; «مستحسن» (ranked entries) then «الكل» (all, by name), 17 accent; rows ≥ 91 dp: 75 dp figure, name in capitals (17 bold), the default target `×10` / `00:20` (Latin, LTR) muted, a 24 dp `track` circle in a 72 dp square at the end (accent with ✓ once chosen). The row body opens the exercise sheet; the circle toggles. Bottom 55 dp gradient pill «إغلاق» or the ICU plural «أضف تمرينًا واحدًا» / «أضف N تمارين» (AZM pluralises; the reference does not). |
| `p078` | Filter sheet | «جميع التمرينات» with the bin and the live count (accent) at the end; "Focus area" two columns of 65 dp tiles (only areas with entries), "Difficulty" Easy/Medium/Hard, "Type" (only types with entries: warm-up, training in content 1.0.0), "Equipment" (No equipment + each code used); several choices in a section match any, sections combine (and); Cancel / Save. |
| [WIREFRAME] §D.6 | Builder (`/custom-workouts/edit[?id=]`) | App bar: back, the name, a pencil (rename dialog, 50-character field). Summary line. Rows: 48 dp drag handle, 56 dp figure, name (unavailable: "No longer available" in `error`), the target chip under the name (opens the −/+ sheet: reps 1–100 by 1, seconds 5–600 by 5, reps/seconds switch), the 48 dp trash (undo snackbar); TalkBack "Move up"/"Move down" custom actions. "+ Add exercises" outlined pill; "Rest between exercises" row (0–180 s by 5, default 20). Soft hints in `surfaceMuted` boxes ("Start with a warm-up exercise.", the 45-minute note). Save: 55 dp gradient pill in the bottom bar (snackbars rise above it), spinner while saving, disabled with no item, a bad name, an unavailable row or offline. |

Behaviour:

- **Create** opens the builder named "Custom workout N" / «تمرين مخصص N» (lowest free N, REA4 C42; CW1b-2 replaced RFC-0008's «تمريني N») and opens the add sheet at once; chosen exercises are appended in selection order with their default targets.
- **Rename length** (#45): count Unicode scalars after the same trimming used by `CustomWorkoutLimits.normalizedName`, up to 50. Save and keyboard Done share validation; an invalid value stays editable in the dialog with the existing localized name warning. Do not truncate grapheme clusters or rewrite active composition. The 20-character reference cap is not adopted.
- **Duplicate name** (REA4 C42, CW1b-2): a rename or a save whose name (trimmed, spaces collapsed, case-insensitive) is another definition's is refused with "You already have a workout named “…”. Choose another name." / «لديك تمرين باسم «…» بالفعل. اختر اسمًا آخر.»; nothing is sent. The server's limits stay (1–50 characters, 30 items, 50 workouts).
- **Save** (rpc-custom-workout 1.0.0): the first save on this phone for the account shows the one-time safety sheet (RFC-0008 §B.5 copy, "Got it"). Success → back to the list (create) or to the preview (edit); after "Save as new" the new definition's preview. `CUSTOM_WORKOUT_CONFLICT` → "This workout changed on another device" (Keep mine re-sends on `current_revision`; Load latest reloads). `CUSTOM_WORKOUT_NOT_FOUND` → "This workout was deleted on another device" (Save as new: new id, base null). `CUSTOM_EXERCISE_UNAVAILABLE` → the row at `index` is marked and must be removed. `CUSTOM_WORKOUT_LIMIT_REACHED` → the limit message. A network failure stays in the builder with "Try again" (same id and base). A new message replaces the previous one.
- **Back** with unsaved changes → "Discard changes?" (Keep editing / Discard).
- **Delete** → "Delete this workout?" / "Your history stays." → `DELETE`; "Workout deleted".
- **Device copy:** the list and the library per locale (`azm.custom_workouts.v1`, `azm.custom_library.v1.<locale>`) and the safety acknowledgement (`azm.custom_safety_ack.v1`), dropped at sign-out.

### CW1b-2: custom run, history (RFC-0008 §D.10, §B.3, §C.6; [WIREFRAME] on RP3b's preview)

| 1.8.0 id | AZM | Values |
|---|---|---|
| (`p093`/`p022` layout) [WIREFRAME] §D.10 | Custom preview (`/custom-workouts/preview?id=`) | RP3b's preview: the 183 dp ink hero collapsing to the 56 dp bar (`WorkoutPreviewHeroDelegate`, shared), the white sheet with the name (28 bold, plain text) and the workout-settings icon; the permanent line "Built by you · not reviewed by a coach" / «من تصميمك · لم يراجعه مدرب» (info glyph, muted 15); the stats line (flame + exercises, timer + minutes from the builder's estimate); "Exercises" with "Edit ›" (opens the builder; hidden offline); one «التمرين» / "Training" section; rows ≥ 101 dp with the 91 × 79 media, the name in capitals and the target `×12` / `00:30` (Latin, LTR isolate), no handle and no ⇄ (order and exercises are the definition's). A row opens the exercise info sheet. An exercise not in the library reads "No longer available" in `error`, opens nothing, and the footer shows "Remove the exercises marked “No longer available” to start." over a disabled Start. Start: `WorkoutPreviewFooterAction` (Start; Continue + Restart for this run in flight; the summary link for an unsynced one), inline under the stats and pinned at the bottom once scrolled, and ⋮ "Edit plan" opening the builder like "Edit ›" (PF1, `WorkoutPreviewLayout`). States: loading, error with "Try again", missing ("This workout was deleted."), offline from the device copy (Start enabled). |
| (`p112` row) | History row of a custom run | The row's title is `custom_title`; a «مخصص» / "Custom" `AzmPill` under it (the free chip is not shown); the image well shows the note glyph. Tap opens the definition's preview, or a snackbar "This workout was deleted." when `custom_workout_id` is null. |

Behaviour:

- **Start** plays the definition with the cached library's published releases (offline too) through the unchanged player; the stored session keeps `custom_workout_id`, `custom_title`, `custom_rest_seconds`, `custom_items`, and every replay sends those items through `start_custom_workout`. The reps ⇄ time choice is a play choice and is never sent.
- **Refused for good:** `CUSTOM_EXERCISE_UNAVAILABLE` during a replay shows "An exercise in this custom workout is no longer available, so this session can't be saved. Discard it, then edit the workout." with Discard.
- **Summary:** no plan-progress card and no "More workouts" link for a custom run.

### PF1: preview and edit plan parity (D-054; 1.8.0 `p022`–`p026`, `p029`, `p032`, `p075`, `p093`, `p104`, `p137`, `p138`, measured)

PF1 closes the PARITY-AUDIT rows of the workout preview and the edit plan; RX2 (REA4 C39/C40) is folded in (above, RX1). Measured from the `ui/` dumps (dp = px × 160 / 476). One layout, `WorkoutPreviewLayout`, serves the programme, free and custom previews.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p022`, `p137` | Programme-day preview | Title "Day N" / «اليوم N» (N = the day's place in the programme), the programme's title under it (15 grey); stats in 1.8.0's order: timer + minutes, flame + exercises, layers + level (17 grey bold, 28 dp apart; the start side first, D-050 mirroring). Start: "Start" / «ابدأ» gradient pill (60 dp; 1.8.0 about 60 dp, 15 dp from the sides; AZM 19 dp) inline under the stats (and the introduction), 20 dp above it; "Exercises" with "Edit ›" under it. |
| `p022`, `p023`, `p025` | ⋮ | 48 dp target at the hero's end: a round 24 % white disc on the ink hero, a plain glyph in the collapsed bar; opens a dark (`charcoal`) rounded menu (1.8.0: 162 × 45 dp) with the pencil and "Edit plan" / «تعديل الخطة» in white → the edit page. Shown while the plan can be edited (no workout in flight). |
| `p023` | Pinned Start | Once the inline Start has gone under the 56 dp bar, the same action is pinned at the bottom (13 dp padding, `cardBorder` top edge); scrolling back up returns it inline. |
| `p093` | Free preview | The listing's level in the stats; the "Introduction" header (17 bold, ≥ 48 dp, chevron at the end) folds its text away and back (open at first, PF1-D05; TalkBack: button, header, expanded state). |
| `p022`, `p138` | Rows | ⇄ (48 dp) on every row with an exercise, grey, accent once changed; it opens the RX1 replace sheet. A named alternative chosen there stays an SF2c substitution (sent to `start_workout`); any other choice is an RX1 replacement (device only). The old substitution sheet is retired. |
| `p075` | Fold and "You may like" | A list without sections (one training section) shows three rows, then "Show all ⌄" (accent, 82 × 51 dp, centred); open, it reads "Show less ⌃". A free workout ends with "You may like" / «قد يعجبك أيضًا» (17 bold, 30 dp above): up to six listed free workouts of the same area, then the same focus (96 dp Discover rows, 7 dp apart: title, "N min · level"); a row opens that preview. Absent while the listing loads or fails, and for a programme day or a custom workout. |
| `p104` | Left for later | "Continue · x% done" at the reading start, "Restart" at the end (both directions). |
| `p026`, `p032` | Edit plan | Title "Edit plan" / «تعديل الخطة»; rows ≥ 101 dp: 58 dp drag handle (the order inside a block, shared with the preview; TalkBack "Move up"/"Move down"), 91 × 79 media, the name, the target between − and + (grey `surfaceMuted` 32 dp rounded squares, radius 8, in 48 dp targets), the accent ⇄. A row opens the info sheet. Reset also clears the SF2c substitutions. Changes apply at once (no save). |
| `p029` | Info sheet from the edit plan | "Replace" (⇄ over the label, accent, ≥ 48 dp) at the name's end; "Duration"/"Repeat" with the same −/+ stepper (value `exercise-info-target`) writing to the plan at once; the rest of RP3's sheet unchanged. From the preview and the player the sheet stays read-only. |
| `p137` | Names | An exercise name has a capital at each word's start, the rest as written ("Bodyweight Squat", "Push-up"); Arabic names are unchanged. 1.8.0's capitals are English names in its Arabic UI, which AZM never shows. |

Deviations kept: no hero photo (D-043); no muscle-map or tutorial tabs (`p030`/`p031`, media needed); level text in the muted colour, not 1.8.0's orange/blue (WCAG AA, D-050); the custom preview has no level, no fold and no "You may like" (the user's own list), and keeps "Built by you".

### PF2: player get ready, quit overlay and result card (PF2-F01, written by PF7; D-054, D-055 C26, D-056; 1.8.0 `p094`, `p103`, `p107`–`p112`, `p072`, measured)

Source: `docs/handoffs/PF2-player-result.md` (merged in b21, implementation `ec9f932`). Measured from the `ui/` dumps (dp = px × 160 / 476) on the captured 425 × 920 dp phone. Goldens: `sr1_player_get_ready_{ar,en}_{100,200}`, `rp3b_quit_overlay_en_{100,200}`, `sd3b_workout_completion_*`, `pf2_bmi_sheet_{100,200}_{ar,en}`, `pf2_bmi_sheet_help_100_{ar,en}`; PF7 adds `pf7_preview_363_{ar,en}_200`, `pf7_weight_sheet_{ar,en}_200`, `pf7_height_sheet_{ar,en}_200`.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p094` | Player, get ready (`_GetReadyView`, `player-get-ready`) | Media at the top; under it the "READY TO GO!" title, the exercise name and the countdown ring (`player-get-ready-seconds`) sit in a `SliverFillRemaining` with spacers 85 : 83 : 64, so the title's top is at 52–66 % of the screen height and the ring's centre at 80–92 % (widget test). Get ready runs 3–15 s (LG1). Short screens and 200 % text scroll instead of overflowing. The back disc stays visible (minor difference). |
| `p103` | Quit overlay (`showQuitReasonSheet(inWorkout)`, `quit-reasons-overlay`) | A full-screen `showGeneralDialog`: the blue gradient at 0.93 alpha over the ghosted player (alpha chosen for white-text AA, PF2-D03). Back arrow 8 dp from the start edge (resumes the workout); "Quit" title 21 dp in, its top ≤ 123 dp (about 13 % of the height); RFC-0004 §D.2's question and its "Optional" line under it (PF2-D02); six reason tiles (D-056 Q3), 75 dp tall, 20 dp apart; "Quit ›" at the end, right under the list. A reason holds the choice; pain and "Quit ›" end the workout. The overlay's Restart restarts the current exercise (`WorkoutPlan.restartStepFor`: the first set of the exercise on screen, or of the next exercise during a rest, D-055 C26, PF2-D04); the preview's Restart (`p104`) still starts over. Mirrored in Arabic (D-050). |
| `p107` | Result card, feel | A subtitle shows until an answer (PF2-D09; "Skip" kept, RFC-0004). Faces from the reading start: too easy, just right, too hard. No Share (Q6). Calories "—" without a weight (RFC-0006 §B.4). |
| `p108` | Result card, weight | A tap opens `showWeightLogSheet` on the root navigator at 75.0: date pill, kg \| lb, the big value, the ruler, Cancel and Save. The privacy line has three states: account, device, and "not kept" (`pf5BodyNotRecordingNote`) with the sheet's recording-stopped panel. |
| `p109`, `p110` | Result card, BMI sheet (`showBmiSheet`, `bmi-sheet`) | Tall sheet: "BMI ?" title (the "?" `bmi-sheet-help` toggles AZM's own explanation in a dark bubble, no medical claim), weight on kg \| lbs with its ruler, height on cm \| ft with its ruler (whole inches), defaults 75.0 kg and 175 cm, Cancel and Save. Save writes the weight (today) first, then the height; a refusal stops the save (PF2-D10). Values in the theme's black, not blue. |
| `p111` | Result card, weight and BMI | `WeightBmiCard`; the BMI scale reads left to right in both directions with the Report's geometry (`BmiScaleGeometry`, PF2-D01, replacing RP1-D05's mirroring for this scale only). |
| `p112`, `p072` | Next → History | "Next" lands on History (the hero's back arrow still goes Home, PF2-D07). The week header sums the kcal estimates of the counted sessions (completed and partial), absent without any. |

200 % text (PF7, PF2-F02/F03): the preview's stats (minutes · exercises · level) wrap within their own width on a 363 dp phone; the ruler sheets' tick labels stay on one line, use the gap to the next label (92 dp) and the label row grows with the text scale (20 dp and a 75 dp ruler at 100 %); the big value scales down to the sheet's width; the date pill may wrap; the grey Cancel pill has 12 dp side padding so "Cancel" stays one word.

## Reference-parity screens: Discover and Report (RP4, D-043)

Rebuilt to the private design captures (`key/` d067, d068, d063, d064; `screens/` and `ui/` d060, d062,
d065, d066, d068-3..7). Sizes from the `ui/` dumps (dp = px × 160 / 420), on RP1's tokens and components; no new
colour. Behaviour: ANALYSIS.md F18 (report), F19 (history), F20 (discover).

### Discover (UI-05/UI-18, `ExerciseCatalogScreen` at `/exercises`)

| Part | Geometry and behaviour | Reference |
|---|---|---|
| Page | White (`card`) page; `AzmTabPageHeader` "DISCOVER" (28 bold, 16 dp in, 56 dp row) with the 48 dp history glyph → recent-workouts sheet (free workouts done, newest first, each once → preview) | d067 `tv_toolbar_title`, `action_show_history` |
| Featured banner | 20 dp side margins, ≥ 194 dp, radius 16, `primaryScreenGradient`; title 24 bold (2 lines) + meta 15 in white at the start; the minutes as an 80 sp decorative figure at the top end (not text-scaled). First beginner workout → preview | d067 `bgcardview` 371 × 194 |
| Row pager ("Picks for you", "Fast workout") | Section title `titleLarge` 20 dp in, 29 dp above; horizontal pages of two 112 dp rows, page = width − 40, next page peeks at the end edge; row = 96 dp image well (radius 12) + title 17 bold (1 line) + "N min · level" 15 secondary, 10 dp apart, hairline under the text. Picks: one per focus in turn (4); fast: the 4 shortest | d067 `explore_rv`, d068 |
| Collection banner | ≥ 140 dp, radius 16, `inkElevated`, "All free workouts" 24 bold + count 17, white → the full list (`free-workouts-entry`) | d067 "Stay active…" 371 × 140 |
| "For beginners" | 140 × 140 cards 12 dp apart, radius 16, `primaryScreenGradient`, `onPrimaryWash` disc at the top end, 48 dp glyph, title 16 bold white at the bottom start (text ≤ 130 %) → preview | d068 `explore_iconcard` |
| "Body focus" | Two columns, 9 dp gap, ≥ 127 dp tiles, radius 12, `inkElevated`, 56 dp glyph top end, name 17 bold white bottom start. CNT1 areas (abs, chest, arm, leg, shoulder & back) read from the `<area>-<level>` slug; without them the five focus values. Tile → list on `?area=` (that area's rows, area title, no focus chips) or `?focus=` | d068 `explore_cardview` 181 × 127 |
| Exercise library | AZM-only card after the sections → `ExerciseLibraryScreen` (UI-05 search, filters, rows unchanged) | — |
| Free-workout list rows | The reference row (above, title up to 2 lines); a Premium row keeps its pill and lock while Premium surfaces show (D-044) | d067 |

### Report (UI-14, `ProgressScreen`) and History (UI-13, `HistoryScreen`)

| Part | Geometry and behaviour | Reference |
|---|---|---|
| Page | `#F8F8F8` page, `AzmTabPageHeader` "REPORT"; cards `AzmCard` 16 dp from the edges; section headers `AzmSectionHeader` (19 bold, 20 dp in, `AzmSmallPillButton` or a blue text link at the end) | d063 |
| Totals card | Three equal columns: 26 dp glyph with a 14 dp `primaryTint` disc, figure 30 bold, label 15 secondary. Workouts = completed sessions; Kcal = RFC-0006 §B.4 over the lifetime active time with the latest logged weight, labelled "(est.)", "-" without a weight; Minutes = active seconds ÷ 60. Empty caller: DEF-10 sentence and "Start a workout" in its place | d063 `current_layout` |
| History card | Week strip (locale's first day: Sunday en, Saturday ar): weekday letters (33 dp, tertiary) over `AzmDayChip`s (today + pointer, completed days checked, numbers ≤ 130 % text); the whole strip is one button → History. Rule, then flame + current streak (32 bold) + "Day streak", and "Personal best" + best streak (19 bold) at the end, wrapping under at large text. Best = longest run of completed days in the history read, never below the current streak | d063 `calendarLayout`, `tvPersonalBest` |
| Weight card | Shown only while the weight log is connected (BEP1). "Current" + latest weight (30 bold figure, unit in the locale's face), Heaviest/Lightest at the end; 180 dp chart: six dashed gridlines with values, last seven days, rings joined by a line, the newest value in a dark bubble | d063 `ly_weight_chart` |
| Weight sheet | Theme sheet, 21 dp padding: "Weight" 21 bold + date pill (38 dp, date picker, today back to 5 years), kg/lb switch (64 × 32 segments), value 44 bold + unit, 75 dp ruler (10 dp per 0.1, long tick + value per whole unit, blue 2 dp centre line, one screen-reader slider), Cancel/Save 60 dp pills 16 dp apart. One entry per day (re-log replaces); kg stored | d066 |
| BMI card | Connected log only. Figure 30 bold, WHO class with its 17 dp colour dot; scale: six `bmiScale` bands 12 dp tall, 2 dp gaps, widths 31/46/106/76/77/76 of 412, pointer over the value, ticks 15 16 18.5 25 30 35 40 (left to right in both directions); rule; 49 dp height row (label, value 19 bold, 16 dp pencil) → height sheet; "Edit" → height sheet | d064 `bmiView` |
| History | App bar "History"; month header (32 dp arrows, "yyyy/MM" 17 bold; no month after the current), weekday letters, rule, 54 dp week rows of `AzmDayChip`; "Weekly summary"; per week a 68 dp header (range 17 bold, completed count 14, summed time) and full-width rules; rows: 66 dp image well, start date and time 14, title 17 bold, time; abandoned rows keep their status; bottom "Done" 60 dp gradient pill only when the result's Next opened History (`?after=1`, p112; DR3), none when reached from a chip, Discover or the Report (p072). A row opens the session sheet (type, programme, day, started, finished, duration, status, adjusted level) | d060, d062 |

### RP4 deviations (recorded)

- No new palette entry: the reference's discover blue (`#0270ED`→`#4199F0`) and beginner blue use `primaryScreenGradient`, its navy tiles use `inkElevated`; a palette addition is RP1's call.
- No reference artwork: AZM's glyphs in `surfaceMuted` wells and on the cards (D-043, D-046).
- Reference sections without AZM content (Challenge, With equipment, Stretch) are left out; the challenges live on Train (RP2).
- Titles keep their case (the reference capitalises Latin workout names); the Arabic Report is mirrored, the BMI scale and ruler stay number lines.
- History rows show time but no calories: the history read has no active seconds (BEP1).

### RP4b: the 1.8.0 deltas (D-048, measured)

Measured from the private design captures `key/` and `ui/` p087–p092, p072–p074, p112, p114–p116 (dp = px × 160 / 476; the device is 425 dp wide, AZM's test surface 360 dp, so widths below are shares of the content width). These rows supersede the RP4 rows above where they differ.

| Part | Geometry and behaviour | Reference |
|---|---|---|
| Discover bar | "DISCOVER" + two 48 dp glyphs at the end: search (→ `DiscoverSearchScreen`: grey rounded field, the free workouts matched on the title, list rows, "Sorry, no results found." state) then the history clock (→ `/progress/history`, pushed so Done returns) | p087 |
| Banners | 16 dp side margins, radius 16. Featured ≥ 197 dp: `AzmDiscoverColors.photo`, AZM figure (140 dp) at the end, title 24 bold + meta 15 white at the bottom start, 23 dp in. Collection ≥ 156 dp: `AzmDiscoverColors.collection`, title + count at the top start, 21 dp in | p087 393 × 197, 393 × 156 |
| Row pager | Section titles 26 dp below the block above, 13 dp above their content, 16 dp in. Pages of two 96 dp rows 19 dp apart, page = width − 32; row = 96 dp well (radius 12, AZM figure) + 16 dp + title 17 bold (1 line) + meta 15, hairline at the row foot | p087, p088 |
| Photo cards ("For beginners", "Challenge") | 149 × 149, 13 dp apart, radius 16, `AzmDiscoverColors.photo`, AZM figure (84 dp) at the top end, title 15 bold white (2 lines, ≤ 130 % text) at the bottom start, 13 dp in. Challenge = AZM's published programmes → programme detail | p088, p089 |
| "Body focus" | Two columns, 12 dp gaps, ≥ 136 dp tiles, radius 16, `AzmDiscoverColors.bodyFocus` (`#3F4660` → `#2A2D3C`), 56 dp white line glyph 22/21 dp from the top/end, name 17 bold white 13 dp from the bottom/start | p091 190 × 136 |
| Area page (`?area=`) | Dark header (`AzmDiscoverColors.photo`): back arrow, name 26 bold and AZM's introduction 15 in white, 27 dp in, AZM figure at the end; then every level's rows, no chips | p092 |
| List rows (area page, full list, search) | 87 dp: 16 dp in, 48 dp well (radius 8), 15 dp, title 17 (2 lines) over "N min · level" 15 secondary, hairline 16 dp in on both sides; a Premium row keeps its pill and lock (D-044) | p092 |
| Hidden sections | "With equipment" and "Stretching": AZM's catalogue has no equipment or stretching workout (RP4b-D03) | p089, p090 |
| Report streak row | "Day streak" (14 secondary) over flame 21 dp + count (19 bold) at the start; "Personal best" over the days (19 bold) at the end | p114 `tvDaysStreak`, `tvBestCount` |
| History | Grey page; the calendar on a white edge-to-edge card rounded (16) at its foot; "Weekly summary" 21 dp below; the weeks on one white card rounded at its head; rows 114 dp (24 dp vertical padding, 66 dp well, 19 dp). Calendar days: completed = blue circle with the number, today = on-surface (black) circle, days to come grey | p112, p073 |
| History row tap | Opens the workout's preview (free: `/workout?release=`, programme: `/workout?day=`); a workout still running on this device shows "Continue · x% done" there. No session-detail sheet (1.8.0 has none) | p074 |

RP4b deviations (recorded): AZM figures instead of photos (D-043/D-046); the 1.8.0 photo colours are in `core/ui/azm_discover_colors.dart`, outside the palette switch (as RP5-D08); the area page and the history mirror in Arabic (1.8.0 keeps them left to right, ANALYSIS-1.8.0 §3); the area page keeps AZM's level grouping through the listing order rather than level glyphs.

### RP5: onboarding stepper and Settings (measured)

Measured from the `ui/` hierarchy dumps (dp = px × 160 / 420) and the `key/` images. Screens: `lib/features/onboarding/presentation/onboarding_screen.dart` (+ `onboarding_widgets.dart`), `lib/features/profile/presentation/profile_screen.dart`.

| Element | Geometry | Reference |
|---|---|---|
| Stepper page | White (`card`), no app bar; header 48 dp: back `IconButton` 8 dp from the start, `AzmStepProgress` centred, "Skip" `bodyLarge` grey 6 dp from the end | d002, d005 `iv_back` x8 w47, `progress_bar` 165 × 4 at y71, `tv_skip` |
| Question | `headlineLarge` centred, 21 dp sides, 17 dp under the header; subtitle `bodyLarge` centred, 43 dp sides; content 45 dp lower | d002 `tv_title` y114, `tvSubTitle` x43 |
| Bottom pill | `AzmPrimaryButton` 60 dp, 27 dp sides, 21 dp above the bottom; disabled grey until gender/level/age are answered | d002 `tv_btn` x27 w358 h60 |
| Option card (`OnboardingOptionCard`) | White, 1 dp `outline`, radius 12; selected = `primaryGradient` with white `titleMedium`; min heights 52 (focus), 81 (activity, age), 100 (level), 115 (goal); 356 dp wide, 28 dp sides, 16 dp apart; glyph 25 dp at 27 dp, title at 96 dp | d005, d006, d008, d009 |
| Gender | Two halves, AZM's figure 160 × 360 (reference photo 201 × 431), label `headlineLarge` 18 dp under; selected half in the accent | d002 `view_male`/`tv_male` |
| Focus board (`OnboardingFocusAreaBoard`) | 411 × 431 dp scaled down to fit: cards 181 × 52 at x15, tops 28/100/171/242/313; AZM figure 177.5 × 431 at x230; 1 dp connectors to dots (arm 286,125; chest 320,134; abs 339,194; leg 290,338), elbows for chest and abs; mirrored in RTL | d005 `tv_*`, `line_*_male` |
| Weekly goal | Day cells 85 × 58, 11 dp apart, 4 then 3 centred, 20 dp between rows; divider; "First day of week" dropdown 358 × 58 (`titleLarge` capitals, ▾) | d010 `tv_day1..7`, `bg_day_select` |
| First-day sheet | Top radius 18; icon + `headlineSmall` title; wheel 273 × 145 with a 48 dp `surfaceVariant` pill; "Cancel" (grey pill) and "Save" (gradient pill) 60 dp, 16 dp apart, 21 dp sides | d011 |
| Unit switch (`OnboardingUnitToggle`) | 32 dp `surfaceVariant` stadium in a 48 dp target; selected segment = gradient pill, white `bodyLarge`; 16 dp from the end | d013 `tv_unit_kg/lb` 64 × 32 |
| Ruler (`OnboardingRuler`) | 64 dp + 10 dp; ticks 8.5 dp apart (0.1 kg/lb, 1 cm, 1 in); long tick and label every 10 (12 for ft); 1.2 dp blue indicator full height; 64 dp fades; value `displayMedium` blue + `titleMedium` unit; numbers left to right in both directions; slider semantics stepping 1 unit | d013, d015 `weightRuler`, `wIndicator` |
| Generating | `headlineLarge` title, ring 239 dp (14 dp stroke, `track` + accent), `displayMedium` percent, two checked lines; fills over 3 s, holds 0.4 s | d015 `round_progress` |
| Plan ready | 80 dp round badge 57 dp from the top; title, subtitle; card 358 × ≥299, radius 18, `primaryGradient`, title `headlineLarge` white capitals at 60 % width, body `bodyLarge` white, AZM illustration at the end; "START NOW" 60 dp and underlined "Go to homepage" pinned at the bottom. Details show the complete release description. An exact personalised full-body selection caused by distinct focus groups also explains that choice in the dialog. | d016 `iv_icon`, `card_suggest`, `tv_start`, `tv_main_page` |
| Settings tab | Page `page`; first white group with an 18 dp bottom radius: 56 dp bar with `headlineSmall` "SETTINGS" 16 dp in, account line (`titleLarge` + `bodyMedium` grey, 19 dp in), then `AzmListRow`s with 32 dp tiles; 38 dp gap; second group (18 dp top radius), then the version line `bodyMedium` grey, centred | d077, d078 `toolbar`, `ly_account`, rows 63 dp, gap 37.7 dp |
| Settings tiles (`AzmSettingsTileColors`) | Workout `#4CAF50`, General `#2196F3`, Voice `#FFA000`, Suggest `#00BCD4`, Language `#673AB7`, neutral `#607D8B` (d077 samples `#4CAF52` `#2097F5` `#FFA002` `#02C3DA` `#6B39B7` `#607F8A`, snapped to the Material values); decorative glyphs, same in both palettes | d077 |
| General Settings | White page, app bar, grey-glyph `AzmListRow`s | d086b |
| Dialogs (gender, birth year, units) | Theme `AlertDialog`, centred title, "CANCEL" grey / "SET" blue text actions; birth year as ‹ year › in `displayMedium` | d080 |
| Bottom bar | The shell uses `AzmBottomNavBar` (RP1-D07 closed): stopwatch, compass, bar chart, person | d077 `navView` |

RP5 deviations (recorded): the 18+ attestation opens the stepper and the four consents come before the weight and height rulers (D-041, SB3c); one unit system drives both switches (the reference keeps weight and height units apart, d088); the guest opens directly on "Your plan is ready!" (SA1f budget); General Settings is pushed over the tab instead of being its own route; the rulers' numbers run left to right in Arabic too.

#### RP5b: Settings and reminders at 1.8.0 (D-048, measured)

Measured from `docs/design/reference-ui/` (private, not published) (dp = px × 160 / 476; images crop the top 140 px). Supersedes the d077/d086b rows above where they differ; onboarding stays on 1.3.2. Screens: `profile_screen.dart` (Settings, General, units), `voice_options_screen.dart`, `profile_dialogs.dart` (gender and birth-year editors, for RP3b), `reminder_screens.dart` (list, primer).

| Element | Geometry | Reference |
|---|---|---|
| Settings tab | As RP5, rows in p117's order: Workout Settings, General Settings, Voice Options (TTS), Language (subtitle), Sync to Health Connect (HC1, see "Health Connect" above); 37 dp gap; Privacy, About, Sign out; version line. Rows 63 dp (Language 67 dp), tile 32 dp 19 dp from the edge, title 20 dp after it, dividers 16 dp in | p117 rows 187 px, `iv_icon` 95 px at x1112–1207, gap 1746–1857 |
| Settings tiles (`AzmSettingsTileColors`) | Workout `#67AD5B` (drop), General `#4895F5` (gear), Voice `#F5A13F` (mic), Suggest `#55C1D5`, Language `#5E3CAF` (globe), neutral `#657C89`; decorative glyphs | p117 tile-centre medians `#68AC5C` `#4894F4` `#F4A044` `#54C0D4` `#5C3CA8` `#647C88` |
| General Settings | White page, 56 dp bar with a divider; grey 24 dp glyphs 19 dp from the edge, 63 dp rows: reminders (alarm), units (ruler), keep the screen on (phone, switch), Privacy & your data (eye), Manage account; then AZM's weekly goal and theme | p121 `tv_title` rows 188 px, `iv_icon` 71 px at x1136 |
| Units (`UnitsScreen`) | Two 72 dp rows 19 dp in: unit name `bodyLarge` over value `bodyMedium` grey; a note that both change together | p125 `ly_weight_unit`, `ly_height_unit` 213 px |
| Voice Options (`VoiceOptionsScreen`) | Engine row ≥ 56 dp: glyph 17 dp in, title 17 dp after, 26 dp blue check disc 30 dp from the end (selected, mutually exclusive); voice rows indented 54 dp at the start: Test voice, Sound options (RP3's dialog), Voice language (value, no picker); device note | p126 `space_tts` 167 px, `iv_tts_check` 76 px at x89, `rvList` x0–1105 |
| Reminder card | Raised white card 5 dp from the edges, radius 4: time `headlineSmall` regular + switch (first line, 26 dp from the top), 24 dp lower "Repeat" (16, medium) over the weekdays `bodyMedium` grey, delete glyph at the end; AZM's next-occurrence and not-scheduled lines under the weekdays | p123 `select_time` 30 dp, `isSelected`, `repeat_title`, `select_day`, `btn_delete` |
| Add button | 62 dp blue circular FAB with "+", centred, 16 dp above the bottom; grey and inert at the RFC-0002 limit (the limit line explains) | p123 `btn_add` 184 px |
| Notification primer (`ReminderPrimer`) | Sheet (top radius 18) over the list, or the foot of the explain page: 209 dp AZM-drawn illustration on `#F5F5FD` (phone top, app row, floating "Show notifications" card with a drawn switch), close glyph at the end; 30 dp lower the `headlineMedium` title centred, `bodyLarge` body, AZM's promise line grey; 60 dp gradient "Allow" 27 dp from the edges; grey "Maybe later" | p122 `ivPhone` 622 px, `tv_turn_on`, `btnGrant` 178 px, `btnLater` |

RP5b deviations (recorded): p117's Suggest, Share, Rate and Feedback rows stay out (no channel or store link; AZM's Privacy, About and Sign out sit there); "Human voice" and p126's engine picker, engine download, "more settings" and the phone's TTS settings are not built (device TTS only; no platform intents); voice language follows the app language; one unit system for both unit rows (RP5-D04); the primer opens once per visit while the OS was never asked, and "Allow" is the only path to the OS prompt (RFC-0002 principle 3); AZM keeps the next-occurrence line, the limit line and the delivery notes on the reminder list; the time is the platform time picker (as p124).

#### BEP1c: the parity server support on screen (RFC-0007 §I.2, D-049)

These rows supersede the RP2b, RP3, RP4 and RP4b rows above where they differ. Strings are the `bep1c*` block of the `.arb` files.

| Surface | Behaviour |
|---|---|
| Where weight and height live | A guest: this phone only (ADR-0008 §2), as before. A permanent account with an in-force health notice: `body_measurements` (data-access 1.5.0), one row per local day; values entered on the phone before are copied up once and removed there (Q-6). A permanent account without the notice: nothing is stored. |
| Result page weight card (RP3) | Note under the card: "Kept on this phone only." (guest) or "Saved to your AZM account under the health notice…" (account, cloud glyph). Without the notice a save shows a snack bar "Training recording is off…" with "Open" (Privacy & your data); a failed save shows "Couldn't save…". The estimate and the BMI use the account's latest values. |
| Report Weight and BMI cards (RP4) | Shown for a permanent account with the notice (the account's series and latest height); hidden for a guest, as before. |
| Onboarding rulers (RP5, ONB2) | A permanent account whose notice is now in force writes them to the account; a guest's go through the body-metrics save path onto the phone (Report shows them; Health Connect receives them when on, HC2-F05). |
| History rows (RP4/RP4b) | Time is `active_duration_seconds` (start to finish only when the read lacks it); a completed row adds the calorie estimate (flame glyph, "N kcal") from the latest weight on or before its `finished_local_date` (Q-5), else "—". |
| Best streak (RP2b streak screen, RP4 Report card) | `metrics_best_streak()`; the current count stands in while it loads or fails. |
| First day of the week (RP2b editor, RP5 onboarding) | `profiles.week_starts_on`: onboarding sends the answer, else Sunday in both languages (ONB2, D-056 Q12; the step suggests Sunday); the weekly-goal editor saves it to the profile, which moves `metrics_weekly_goal`'s week; a day kept on the phone by an older build is copied up once. |
| Body focus, Discover, search | Area tabs and filters come from the listing's `area` (no slug pattern); every listing row adds "· N exercises" from the release's item count when the read carries it. "Last time" matches by the release's `workout_id`. |
| Export summary | Adds "Weight and height" (one row per local day) and the profile's first day of the week; "On this device only" lists reminders, workout settings, likes and dislikes, workouts with your own order or targets, gender, birth year, focus areas, activity level and, while the phone holds them, weight and height (RFC-0007 §E). |
### MUS1: in-workout music (D-048, 1.8.0 `p033`, `p039`, `p095`)

AZM ships no music; the playlist starts empty and fills from the system file picker (audio files only). Everything stays on the device. Screens: `workout_music_sheet.dart` (music sheet, music card, playlist), the player's media area and the workout settings sheet.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p094`, `p097` | Player top bar | A music disc (♪, the 40 dp `_RoundMediaButton`, 48 dp target) before the gear at the top end (get ready and exercise; the rest screen keeps back only). It pauses the set and opens the music sheet. |
| `p095` | Music card | White card radius 18 on the page grey: "Music" `bodyLarge` with its switch (on by default); the current track: 64 dp `surfaceMuted` disc with ♪ (AZM reads no album art), name `titleLarge` bold, "From your phone" grey; transport: playlist (`queue_music`, 48 dp) at the start, previous, the 64 dp `action` round play/pause, next (32 dp glyphs, mirrored in RTL like the control bar); the volume slider between a low and a high speaker (mirrored in RTL). Empty: a 64 dp disc with `library_music`, "No music yet" bold and the hint; controls off. |
| `p039` | Playlist ("Up next") | Title `titleLarge` with the blue `Import` pill (`action`, radius 8, ≥ 40 dp) at the end; rows: 48 dp disc, name bold (the current one in `action`), "From your phone", a delete glyph (48 dp target) at the end. Empty: the explanation (AZM has no music; files stay on this phone). Importing: the pill shows a spinner and "Importing…". |
| – | Music sheet (player) | Page grey sheet, 18 dp top radius, title 21 bold, close disc 32 dp; the music card, then the playlist on a white card; Done. |
| `p033`, `p095` | Workout settings sheet | The music card leads the sheet. From the player it has the full transport; from the preview it has the switch, track, playlist button and volume only, so no music starts outside a workout. |

Behaviour:

- **Start/stop:** the music starts when the player opens if the switch is on and the playlist has a track (`p095` plays from get ready on); it stops when the workout completes, is abandoned, is left for later, or the player closes. Pausing the workout does not pause the music. The playlist repeats; a finished track plays the next.
- **Ducking:** every audible cue tone holds the music at 25 % of its volume for 0.9 s and every voice line for its estimated length (1.5–8 s); a new cue extends the hold. On Android the cue tones' "may duck" focus also lets the system duck it.
- **States:** loading (spinner until the stored playlist is read), empty, error (an import that failed; a track that cannot play, with remove or import again), success. No network is involved, so there is no offline state; a resumed workout restarts the music when the player opens.

MUS1 deviations (recorded): no repeat button and no "play audio from other apps" link (`p095`); no downloadable tracks (`p039`: AZM ships no music); no album art; the music button is not on the rest screen; on iOS the music shares the ambient category, so the ringer switch silences it.

### PF4: Home, search and Discover polish (D-054, D-056 PAR1-Q2/Q6/Q12, D-055 C19)

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p002`, `p129` | Home order | Header (EN title in capitals; screen readers hear the normal case), search, weekly goal, then the running/unsynced workout card and the programme read's error card, then "Challenge" (section title) with the carousel, then AZM's state cards (today, rest day, catch-up, updated, completed, suggestion, "no programme yet", "or try a free workout"), body focus, custom workouts, "Explore more", the "Tell us" footer (PAR1-Q2). |
| `p002`, `p016` | Challenge card | Each programme's own gradient (`AzmTokens.programGradientFor`: index 0 the pill gradient, seven AZM pairs at ≥ 4.5:1 under white); the badge in the top **start** corner; the title on one line (two above 130 % text) with the round arrow; a 2 × 2 fact grid (daily minutes range from the days, level, length in days, days a week; one wrapping column above 130 %); the white 48 dp pill with the arrow after the label, 15 dp from the card sides. English capitals on the badge, title and pill. The reference's area and equipment facts wait for the programme read to carry them (RFC-0009/PI1). |
| `p007` | Explore more, Tell us | Dark (`ink`→`inkControl`) radius-18 banner, explore glyph, "Explore more workouts" `titleMedium` white, white "Go" pill → Discover. Footer: "Can't find what you want?" between hairlines, then the grey 48 dp pill "✎ Tell us what you want", a `mailto:` to `supportEmailPlaceholder` with a subject (PAR1-Q6; nothing is stored). No mail app: a snackbar with the address. Also at the end of Search browse (`p012`). |
| `p010` | First-day wheel | `AzmWheelChoiceSheet(wheel: true)`: three 56 dp rows (scaled with text), the centred one on the 48 dp grey pill in the primary text colour, others secondary grey; a tap centres a row; TalkBack gets one adjustable control (value, increase, decrease). Saturday, Sunday, … Friday. |
| `p011` | Streak | AZM's three-letter weekday names (`pf4WeekdayShort`, Arabic included), every day not done a grey-filled circle (`AzmPlanDayChip` locked), done the blue check; AZM-drawn laurel sprigs (warning tone) either side of "Best". |
| `p012`, `p014` | Search | Level chips in their own hue on a 10 % tint: beginner accent, intermediate `levelIntermediate` `#9A4A06`, advanced `levelAdvanced` `#B01B1B` (`#FCC560`/`#FCA5A5` on dark), each ≥ 4.5:1. Result rows "N min · N exercises". |
| `p065` | Body focus | Tab order abs, arm, chest, legs, back & shoulders; labels «عضلات البطن», «الساقين», «الظهر والكتفين» ("Abs", "Legs", "Back & shoulders"); unselected label in the chip text grey (4.7:1); a horizontal fling pages to the next area (toward the reading start) or back. |
| `p087`, `p088`, `p091`, `p092` | Discover | «اخترنا لك» / "Picked for you", «تمرين سريع» / "Quick workout", «التركيز على الجسم» / "Body focus"; list rows (area page, free-workout list) "N min · level" without the count. |

First day of the week (PAR1-Q12): the onboarding or editor choice; otherwise Sunday for Arabic and the locale's own (`intl`) for anything else. The weekly goal editor shows 4 days when the profile has none (D-055 C19).

PF4 deviations (recorded): the body-focus pager does not draw the next page's peek; the challenge card shows length and days a week where the reference shows target area and equipment; the CTA pill is 15 dp (not 28 dp) from the card sides so the English capitals fit at 360 dp; at 200 % the card clips its fourth fact (it stays in the map).

### ONB2: onboarding parity (D-054, D-056 Q1/Q12/Q13, D-057; reference 1.3.2 d002–d022)

Measured from the private design captures (dp = px × 160 / 420). The RP5 rows above still hold; ONB2 changes the flow and these values:

| 1.3.2 id | AZM | Values |
|---|---|---|
| `d002`–`d013` | Guest questions | A guest answers gender, focus, goal, level, activity, weekly goal and the rulers ("Question N of 7"); the 18+ attestation and the consents were given on `/welcome`, so the guest has no age or consent step and no back arrow on the first question. An account keeps all nine. |
| `d010`, `d011` | Weekly goal | 4 preselected; the first day shows SUNDAY and the sheet lists Sunday first in both languages. |
| `d012` | Health Connect offer | The first time the body step opens, check current availability and exercise permission. With the flag on, Health Connect available, AZM off and exercise permission missing, show the explanation once per run. Only Continue may enable sync or open a system screen. The [HC3 onboarding layout](../delivery/HC3-onboarding-disclosure-layout.md) centres the title, shows the decorative AZM connection marks and keeps the A1 disclosure directly before the two choices in the scrollable sheet. |
| `d013` | Rulers | Start at 75.0 kg (165.3 lb) and 175 cm (5 ft 9 in). |
| `d016` | Plan card | PLN1's rule over the listed programmes (`fetchProgramListings`, data-access 1.10.0). A white `radiusPill` badge «مخصّصة لك» / "Customised for you" (`labelLarge`, `action` text) at the top start, 16 dp in, only for a personal-plan template; the title then starts 10 dp under it. Loading: a white spinner in the 299 dp card. Error: cloud-off glyph, the message and an outlined white "Try again" (48 dp) in the card; START NOW waits. Empty (no match): "YOUR STARTER PLAN" and START NOW lands on Home. |
| `d017`–`d022` | START NOW | The reminders primer sheet (ONB-13) while the OS was never asked ("Allow" → the OS dialog, "Maybe later" → on), then the submit, enrolment in the plan and Day 1's preview pushed over Home. An enrolment that fails opens the programme page. "Go to homepage" completes onboarding and lands on Home with no primer. |

ONB2 deviations (recorded): no "What motivates you?" step and AZM's 4 goals (PAR1-Q13: no 1.8.x evidence; a schema change needs an RFC); no ads (`d018`, `d019`, D-044); no TTS voice-pack prompt (`d022`, Q11: device TTS only); AZM's figures and badge instead of photos and the coach (D-043); the guest's welcome gate stays (D-041, RFC-0005, ADR-0008); the primer and the Health Connect offer during onboarding depart from RFC-0002 and RFC-0006 §C.3 (ONB2-C01, C02); every 1.3.2 value here needs the REA3 1.8.x capture.

### DR10: first impression (PAR2 row DR10; D-060 Q4/Q9; 1.3.2 `d002`–`d016`)

These rows supersede the `d016` error and card values above and SA1's code-first `/welcome` layout. Goldens (rendered on Windows by the coordinator): `sa1f_welcome_*`, `rp5_onboarding_{level,activity,weekly_goal,body,plan_ready}_*`, `onb2_plan_*`.

| Ref | AZM | Values |
|---|---|---|
| — (no frame) | Welcome gate (`/welcome`) | The stepper's look: white `card` page, no app bar. A 48 dp header row with «قبل أن تبدأ» / "Before you start" (`bodyLarge`, muted) at the start and the language switch (`OnboardingUnitToggle`, labelled "Content language") at the end. The headline centred (`headlineLarge`, 21 dp in) with the intro under it (`bodyLarge`, centred). "Please confirm each one", then the four consents as `WelcomeConsentCard`s 28 dp from the edges, 12 dp apart: radius 12, 1 dp `outline`, a round check at the start; given, a 1.5 dp accent edge on a 6 % accent tint. Their titles and summaries are `LegalDocumentCopy`, unchanged (D-041, RFC-0005); four controls, none pre-ticked (ADR-0008 §5). The guest retention note stays on the screen (privacy, Q4). At the bottom: the 60 dp gradient "Start training" (grey until all four are given), "Tick all four to continue." or a progress line while starting, and the underlined muted "I already have an account". |
| `d008`, `d009`, `d010` | Option glyphs | `AzmOptionGlyph`: a 36 dp solid disc (28 dp beside the weekly-goal labels) with a white line icon, one hue per option from the programme-card and level tokens (white ≥ 4.5:1 on each). Level: green, amber, red. Activity: purple, teal, blue, orange. Weekly goal: rose (days), blue (first day). On a selected card the disc gets a 1.5 dp white ring. |
| `d013` | Device note | "Saved on this phone only." only for a guest; an account's rulers go to the account. |
| `d016` | Plan card | 299 dp minimum, radius 18, the pill gradient. AZM's `AzmBodyFigure` in white on the end half, 14 dp from the top and standing on the bottom edge, over a 150 dp `onPrimaryWash` disc; it stays inside the card (DR10-D03). The title in white capitals (`headlineLarge`) over at most 3 lines on the start 52 %, 28 dp from the top (16 dp with the badge); the description (`bodyLarge`, white) at the bottom, 24 dp up, on the start 58 %. |
| `d016` | Plan error | Header: cloud-off glyph, «لم تُحمَّل خطتك» / "Your plan didn't load" and "Try again, or go to the homepage and choose a plan later." The card turns neutral (`surfaceMuted`): a muted cloud-off glyph, the load message and the outlined "Try again" pill. START NOW is off until a retry finds a plan; "Go to homepage" stays on. |

DR10 deviations (recorded): no reference frame for the welcome gate (its content is AZM's legal gate); AZM's glyphs instead of the reference's emoji (D-043); the plan figure does not break out above the card.
## Parity docs pass (DOC9: PF5, PRG2, BOD1a, ONB2)

These sections are written from the merged handoffs of PF5, PRG2 and BOD1a, from their Windows goldens in `frontend/test/golden/goldens/`, and from the ONB2 handoff. They record what those rows built and the decisions behind it; nothing here is new. Where they disagree with a row above, these supersede it. WID1 adds its own section separately.

### PF5: Report empty states, reminders, language (PF5-F04; D-056 PAR1-Q5/Q10/Q12, RM2; 1.8.0 `p114`–`p116`, `p123`–`p125`, `p128`, `p133`)

Source: `docs/handoffs/PF5-report-reminders.md` (merged in b12). Goldens: `pf5_report_empty_{ar,en}_100`, `pf5_weight_sheet_empty_{ar,en}_100`, `pf5_language_dialog_{ar,en}_100`.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p114`, `p133` | Report header and totals | Tab and title «تقرير» / "Report" (was "Reports", X3). Totals always show their three columns. With no workout they read 0 / 0 / 0, and kcal is 0 with no active time. DEF-10's sentence card is retired. |
| `p114`, `p133` | History strip | The days start on the user's first day of the week (`userFirstWeekdayProvider`: the device choice, then `profiles.week_starts_on`, then Sunday in both languages, PF5-D04). The same order is used by the History calendar, the weekly summary, the reminder editor's weekdays and the reminder list's day summary. |
| `p114` | Weight card, empty | Shown to every caller (Q10). "Current" "--", Heaviest "--", Lightest "--"; the grid is drawn with no line, at 50–300 kg (100–600 lb); "Log" pill. Each "--" reads "No value yet" to TalkBack. The x-axis is today ±3; see the BOD1a section and RFC-0007 A1 §3. |
| `p115` | BMI card, empty | "--" over the full six-colour scale (15…40) with no pointer and no class. The height row is BOD1a's (below). |
| `p116` | Weight sheet | Starts at 75.0 kg; grey filled Cancel; opens on the root navigator, so it covers the bottom bar (`azm_bottom_sheet.dart` `useRootNavigator`, PF5-D05). The height sheet does the same. |
| `p123` | Reminders list | Title «ضبط التذكير» / "Set reminder". The time on a card is its own tap target: it opens the time picker and saves the new time on the same reminder. The rest of the card opens the editor. Arabic shows 24-hour time ("21:00"); English follows the phone's setting (PF5-D01). |
| `p124` | Time picker | Shared card/editor time: B67 supported normal100% Arabic24h portrait; Material for other normal/intermediate layouts and12h; B65 public-API24h from160% effective enlargement, as specified below. |
| `p128` | Language | `showLanguageDialog`: a modal radio list with no title and no buttons. Rows: «لغة النظام» / "System default", العربية, English. A tap applies the choice and closes the dialog. The Settings row opens it and shows the chosen value, or "System default" when none is set (PF5-F02, done by PRG2). |
| — | Reminder notification | Android actions: the 30-minute snooze and a new "Later" (10 min). Both use the same 23:00–05:00 guard and the single snooze slot (PF5-D03, RFC-0002 answer 6). iOS shows neither (PF5-F05). |

B64 picker-local correction ([coordinator decision](https://github.com/gjt21123/azm/pull/65#issuecomment-6780789127)):
light mode uses a neutral `#EEEEEE` dial face against the white dialog; dark keeps
its inherited Material defaults. Dial/input behavior, Arabic24h/English device
clock, actual system text scaling and selected-hand contrast are preserved. This
does not establish geometry/header/numeral/top00/12 ring-order parity. Independently
measured200% dual-ring glyph collisions in the historical
[B64 differential](../handoffs/evidence/b64/p124-differential.md) led to the accepted
[B65 correction](../delivery/briefs/B65-p124-large-text-legibility.md) below; operable
controls alone do not establish glyph legibility.

B65 [coordinator-approved large-text correction](https://github.com/gjt21123/azm/pull/66#issuecomment-6783521671):
[app-owned public-API24h fallback](../handoffs/evidence/b65/prototype-acceptance.md)
activates when live17sp text reaches27.2sp (linear160%); normal/below160% and EN12
retain Material. No prototype activation define. Actual glyph scaling is retained;
shared +3/−4 ring geometry,48dp semantic targets and an adjacent hour underline
replace the occluding disk. Minutes retain a rim arc. Short hand/underline is an
accepted accessibility difference; header/dialog geometry,top00/12 and numeral
identity remain distinct from reference parity. Native before/after artifacts stay
preserved. [Final Windows/Android acceptance](../handoffs/evidence/b65/platform-acceptance.md)
confirms the scoped behavior; coordinator owns merge/required-check disposition. No AM,
font/global theme/scaling clamp or notification policy change.

B66 [accepted EN12 period correction](../handoffs/evidence/b66/platform-acceptance.md)
on833b7602:when maximum AM/PM natural width exceeds Material's52dp portrait column,
the picker-local public dayPeriodTextStyle fits tracking to50dp and uses period-only
height1.28. Font family/weight/base17sp/live scaling,native shape/colors/targets,
numeric fields,Material dialog and B65 routing remain. Normal100% is pixel-identical
to the original;actual input/dial ink is complete. Coordinator accepts Windows4067/
3 skipped with unmodified goldens and four default Android package gates. Native
numeric-field noScaling,physical speech/IME/iOS and broader reference-parity limits
remain separate. Standard Arabic00/12 top ordering belongs to the bounded
[B67 intake](../delivery/briefs/B67-p124-standard-arabic-dial.md) after B66 merge.


B67 [coordinator-approved R1 integration](https://github.com/gjt21123/azm/pull/68#issuecomment-6787482755)
has [accepted scoped platform evidence](../handoffs/evidence/b67/platform-acceptance.md)
on source c8d0acdf:Windows38,independent verifier exit0/full4127+3 skipped with no
baseline updates and four Android package/certificate/id/ABI gates PASS.
The [original candidate evidence](../handoffs/evidence/b67/shipping-candidate.md)
remains source-specific. Accepted behavior:
normal100% Arabic24h portrait entry with safe width≥360dp/available height≥564dp
uses the app-owned filled16dp standard dial,00 inner-top/12 outer-top and09/21
retained. The unchanged17/44/56sp live-scaler roles gate this measured scope;
non-normal/intermediate scale,unsupported viewport and English retain Material.
B65≥160% runs first unchanged;B66 EN12 remains. No scaler override or activation
define. The whole-time semantics,real same-id saves/reopen,editor draft boundary,
unchanged numeric draft selection,repeated-confirm guard and keyboard scroll are
covered. Reviewed hour/header/input dialog frames match R1. For minute selections
between printed labels,intersecting unselected glyphs use onPrimary over the disk
and onSurface elsewhere;the minute37 comparison/antialias differences are explicit
in candidate evidence. The accepted invalid-hour caret-at-end
residual and protected hand gap remain. Reference header/numeral/face differences
remain outstanding. [B68](../delivery/briefs/B68-p124-standard-arabic-header.md)
is a proposed independent header-only measurement/alignment after B67 merges;
selection/persistence,English/intermediate/large-text routes stay protected.
Hosted failures/empty steps,iOS and physical IME/speech remain explicit,with
required-check disposition and merge owned by the coordinator.


PF5 deviations (recorded): RTL mirroring (D-050); the kcal label keeps "(est.)"; AZM's muted note under the weight card (BOD1a below); the Programs section stays (Q15); the height label is «الطول», where the reference has a translation error; no seeded 21:00 reminder (C33); AZM's "Next:" line and delivery notes stay on the reminder cards; the language list has 3 rows where the reference has 20 (Q5, accepted).

### PRG2: sequential map, Home card, Restart progress (PRG2-F06; RFC-0010 §E/§F/§H, D-055 C21/C45, D-057; 1.8.0 `p040`, `p002`, `p118`/`p135`)

Source: `docs/handoffs/PRG2-sequential-map-reset.md` (merged in b16). Goldens: `sf0_dark_program_schedule_{ar,en}_100` (the map), `sf0_dark_home_{ar,en}_100` (the Home card), `fb2b_entry_*` and `fb2b_sheet_*` ("N days left"), `rp5_general_settings_*` and `rp5b_general_*` (the Settings row). The Restart sheet has no golden yet; one is suggested for PF3's or the coordinator's next golden pass.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p040`, `d097` | Map day states | Three states. **Completed**: done check, and the day can be opened again to repeat it. **Current**: the frontier, i.e. the first day in `(week, day)` order without a completed session; there is exactly one, whatever the date. **Locked (by sequence)**: every day after the frontier, locked whatever its date. A tap on a locked day never navigates; it shows the 2 s toast "Finish the days before this one first" (d098). Abandoned, active or unknown sessions do not move the frontier. Dates are no longer states (`today`/`missed` removed); they stay in the spoken label only. |
| `p040` | Map "Go", hero | "Go", the challenge card's "Start day N", Home and the streak screen's Start all open the frontier. "N days left" = training days − completed (PRG2-D02, on the map and the detail page; before enrolment, the training-day total). |
| — | Locked day reached another way | A day preview reached by deep link still offers Start; the server answers `PROGRAM_DAY_LOCKED` («أنهِ الأيام التي قبله أولًا. حُدّثت خطتك.» / "Finish the days before this one first. Your plan was refreshed."), and the schedule refreshes (PRG2-F04). |
| `p002` | Home plan card | "Day N: workout · facts" (`prg2HomeNextDay`) opens the frontier. There is no calendar rest-day card and no catch-up card. A day finished today keeps the done state (`home-today-done`) and still offers the next day straight away (§E.1). |
| `p118`, `p135` | Restart progress entry | «إعادة ضبط التقدّم» / "Restart progress", with the hint "Workouts, plans and streak start over". Historical PRG2 temporarily put it in the programme ⋮ menu (`schedule-restart-progress`) and Settings → General (`settings-restart-progress`) until PF3 added Workout settings. RFC-0010 §F.4 is canonical; D-063 removes only the enrolled weekly-map duplicate, retaining the existing Workout settings reset row and its separate confirmation. Other historical surfaces are outside this slice. |
| `p118` (B.12) | Restart sheet (`showRestartProgressSheet`) | **Confirm**: title "Restart your progress?"; what is deleted (workouts, plans, streak, weekly-goal history, on the server and on this phone; cannot be undone); what stays (weight, height, body goals, custom workouts, settings, reminders); a line when a workout is in progress on this phone (it is discarded first, PRG2-D05); HC1's unticked Health Connect removal checkbox; the "Restart progress" action. **Working**: a busy action. **Offline**: "Connect to the internet to restart your progress."; never queued. **Error**: "Couldn't restart your progress. {reason}" with Retry; the same request id is used until a `200`. **Done**: "Progress restarted" / "Everything starts over. Choose a plan when you're ready."; Done returns Home. |
| — | Weekly goal default | 4 wherever a profile has none (RFC-0010 §H, D-055 C19). |

PRG2 deviations (recorded): "N days left" counts training days, because AZM's rest days are slots, not rows (PRG2-D02); the map prints no dates (spoken only, as RP2); AZM's own plan card stays below the carousel (Q2); the Restart sheet lists deleted and kept data and the Health Connect checkbox (RFC-0010 §F.4); General Settings has one extra row (PRG2-D01).

### BOD1a: Report body metrics for everyone (BOD1a-F04; RFC-0007 A1 §2/§3, D-056 Q10, D-057; 1.8.0 `p114`–`p116`, `p133`)

Source: `docs/handoffs/BOD1a-body-metrics-everyone.md` (merged in b16). Goldens: `bod1a_report_guest_{ar,en}_{100,200}`, `bod1a_recording_stopped_{ar,en}_{100,200}`, `pf5_report_empty_{ar,en}_100`. These rows supersede BEP1c's "Report Weight and BMI cards" row: the cards are no longer hidden for a guest.

| Caller | AZM | Values |
|---|---|---|
| Guest | Weight and BMI cards | Shown. Log, Edit and the height row open the ruler sheets. Values go to the phone only (`azm.body_metrics.v1`, one weight, BOD1a-D02), and the Report shows them (one chart point; heaviest = lightest = current). Muted note under the weight card: "Kept on this phone only. Save your progress to keep them in an account." (`bod1aBodyDeviceNote`, BOD1a-D03). |
| Account, health notice in force | Weight and BMI cards | Saves go through the day upsert (`body_measurements`). The Report keeps BEP1c's skeleton and error states. No note. |
| Account, recording withdrawn | Weight and BMI cards and sheets | The cards are shown empty, with the note "Weight and BMI are kept only while training recording is on in Privacy & your data." A sheet shows the **recording-stopped panel** instead of the ruler: title "Recording of training and body data is stopped", body "While recording is stopped, AZM keeps no weight or height, on this phone or in your account. Resume recording to log them again.", a gradient **Resume recording** (opens Privacy & your data, RFC-0005 §C.5; no consent inside the sheet, BOD1a-D01) and a grey **Close**. Nothing is stored and a stale device copy is never shown. A save refused as `forbidden` switches an open sheet to the same panel. |
| Consent unknown, offline | Save | The save re-reads the consent status, fails and queues nothing; offline shows the existing inline failure line. |
| Every caller, empty | Height row | "--" with the edit pencil (was "Not set"). |
| Every caller, empty | Semantics | "--" reads "No value yet" / «لا توجد قيمة بعد»; the empty chart reads "No weight recorded yet" / «لم يُسجَّل وزن بعد»; BMI reads "BMI: no value yet" (BOD1a-D04). |
| Every caller | Chart x-axis | **Today ±3**: seven days with today in the middle (`p115`), decided for parity (D-054, BOD1a-F02). Implemented by PF7 (`weightChartStart` in `report_widgets.dart`); the Report goldens that draw the chart are re-rendered on Windows (17–23 around the 20th). |

BOD1a deviations (recorded): RTL mirroring (D-050); the guest and stopped notes are AZM copy with no reference slot (privacy honesty; F06 asks legal); «الطول» kept; at 200 % the History header's "All records" now wraps within half the width.

### ONB2: onboarding steps (ONB2; ADR-0008 §5 as amended, D-056 Q1/Q12/Q13, D-057; 1.3.2 `d002`–`d022`)

Source: `docs/handoffs/ONB2-onboarding-parity.md`, implementation `46656a6` on `codex/onb2-onboarding-parity`, **not merged** when DOC9 was written. ONB2 also adds its own measured "ONB2: onboarding parity" table to this file, so this section lists only the steps in order. If the coordinator changes ONB2-D01..D07 at the merge, this section follows. Goldens (to be rendered on Windows at the ONB2 merge): `sa1f_guest_onboarding_{ar,en}_100`, `rp5_onboarding_*`, `onb2_plan_customised_{ar,en}_100`, `onb2_plan_error_{ar,en}_100`.

| # | Step | Account | Guest | Default and storage |
|---|---|---|---|---|
| — | Welcome (`/welcome`) | — | Age attestation and the four consents, before `signInAnonymously()` (ADR-0008 §5 steps 1–3) | Unchanged |
| 1 | 18+ attestation | Yes | No (given on `/welcome`, ONB2-D01) | — |
| 2 | Gender | Yes | Yes, as question 1: no back arrow, Skip, grey NEXT until answered | Device |
| 3 | Focus areas | Yes | Yes | Device |
| 4 | Goal (4 AZM goals) | Yes | Yes | Server (`general_fitness` when skipped, SA1f-D03) |
| 5 | Level | Yes | Yes, unanswered until chosen or skipped | Server |
| 6 | Activity | Yes | Yes | Device |
| 7 | Weekly goal and first day | Yes | Yes | 4 days, Sunday in both languages; server |
| 8 | Consents (SB3c) | Yes, before the rulers | No (given on `/welcome`) | — |
| 9 | Weight and height rulers | Yes | Yes | 75.0 kg / 175 cm. Account with the notice in force: server. Guest: device, through the body-metrics save path (HC2-F05). The Health Connect offer opens over this step once (RFC-0006 §C.3 note). |
| — | Generating | Yes | Yes | 3 s ring |
| — | Plan ready | Yes | Yes | PLN1's plan, with the "Customised for you" badge only for a personal-plan template; else RFC-0009 Q-8's full-body challenge; no match: the starter copy. Loading, error with "Try again", empty and success states. |
| — | START NOW | Yes | Yes | The reminders primer (ONB-13) while the OS was never asked (RFC-0002 note), then the answers are submitted, the plan is enrolled and Day 1's preview opens. "Go to homepage": Home, no primer. |

On the plan-ready screen, the first Start or Go to homepage action owns the transition through permission, submission and navigation. While it is pending both actions are disabled. A recoverable submission error retains the form and re-enables the choices. [DR14 verification](../delivery/DR14-single-plan-ready-action.md).

The guest counter reads "Question N of 7". Every step can be skipped to its default. The guest path to the first workout is at most 15 taps (SA1f-D02 retired). ONB2 deviations are recorded in ONB2's own section: no motivation step (Q13), no ads, no TTS prompt (Q11), AZM figures.
### WID1: home-screen widgets (D-055 C46; TECHNICAL-1.8.2.md C46; [WIREFRAME], needs capture REA4b)

No capture of the reference widgets exists (REA4b check 14). This is a functional wireframe on AZM's RP1b tokens; the 425 dp test phone checks it in DV3 and REA4b. Android only; iOS is out of scope.

| Widget | Size (min, cells) | Content, reading order |
|---|---|---|
| Streak 2×2 | 110 × 110 dp, 2 × 2 | Flame 40 dp (`#EC5B5F`, graphic); the count 32 sp bold black; "Day streak" / «من الأيام المتتالية» 13 sp `#6E6E6E`, two lines max. |
| Streak wide | 250 × 110 dp, 4 × 2 | Row: flame 32 dp, count 28 sp bold, title 14 sp grey (start-aligned, one line). Under it the week: seven cells, each the three-letter weekday (`pf4WeekdayShort`, 13 sp; today's in `#1D49F5`) over a 28 dp circle. |
| Weekly goal 2×2 | 110 × 110 dp, 2 × 2 | "Weekly goal" / «الهدف الأسبوعي» 13 sp bold; done 32 sp bold `#1D49F5` + "/target" 18 sp bold black (always "2/4" order); seven 10 dp dots. |
| Weekly goal wide | 250 × 110 dp, 4 × 2 | Home's goal card: title 16 sp bold at the start, done/target at the end (24/16 sp); the week's seven cells as in the wide streak, the circle carrying the day of the month. |

```
Streak 2×2      Streak wide (EN; AR mirrors)            Goal 2×2      Goal wide (EN; AR mirrors)
┌──────────┐    ┌──────────────────────────────────┐   ┌──────────┐  ┌──────────────────────────────────┐
│    🔥    │    │ 🔥 3  Day streak                 │   │Weekly goal│ │ Weekly goal                 2/4 │
│    3     │    │ Sun Mon Tue Wed Thu Fri Sat      │   │   2/4    │  │ Sun Mon Tue Wed Thu Fri Sat      │
│Day streak│    │  ○   ●✓  ●✓  ◎   ○   ○   ○       │   │ ○●●◎○○○  │  │ 30  ✓   ✓   2   3   4   5        │
└──────────┘    └──────────────────────────────────┘   └──────────┘  └──────────────────────────────────┘
```

- **Card:** white `#FFFFFF`, radius 18 dp (`radiusCardLarge`), padding 12 dp. Day states as `AzmDayChip`: done the blue `#1D49F5` circle with a white check; today white in the 2 dp `#C6D6FF` ring with the figure in `#1D49F5`; past black figure and upcoming `#6E6E6E` figure on the grey `#E9E8ED` circle (PF4 streak week). Light card only (no dark variant), system font (the launcher cannot load Tajawal/Inter).
- **Direction:** Arabic mirrors (week first day at the right, title at the right) from the app language in the snapshot, not the launcher's; English is LTR. The done/target pair stays "2/4" in both.
- **Data:** the snapshot Home writes (`HomeWidgetSync`): the current streak (`metrics_current_streak()`, BEP2/D-057 rules) and the weekly goal exactly as Home's card counts it (`homeWeekGoal`, goal default 4, first weekday per D-056 Q12). Only the two numbers, the seven marks, their dates and the language; cleared at sign-out. The widget never calls the network: offline it keeps the last snapshot and ages it — the streak survives the next day only if its last day counted, a new week starts at 0 with empty marks; it redraws at local midnight (inexact, non-waking alarm) and whenever the app writes.
- **States:** success as above; empty (no snapshot: fresh install, signed out) "Open AZM to see your streak and weekly goal" / «افتح عزم لترى سلسلتك وهدفك الأسبوعي» in `#1D49F5`; no goal: "–" with no total, described "Weekly goal not set". There is no loading or error state on the widget: it shows the last good snapshot (a failed read writes nothing).
- **Taps:** the whole widget is one target. Streak widgets open AZM on the streak screen above Home; goal widgets open Home. A running workout keeps the player; before sign-in or onboarding the router's gates choose the screen.
- **Accessibility:** one content description per widget ("Streak: 3 days", "Weekly goal: 2 of 4 days" / «السلسلة: 3 أيام», «الهدف الأسبوعي: 2 من 4»); inner views are not announced. Every text ≥ 13 sp; secondary text `#6E6E6E` (5.1:1 on white), never `textTertiary` (D-050).

WID1 deviations and open checks (recorded): sizes, the wide widgets' 4 × 2 footprint, the small goal's dots and the flame placement are AZM's guesses until REA4b captures the reference widget list (needs capture); no widget picker preview image (Android 12+ shows the live preview layout); the streak widget shows the current week's marks, which the reference may not.

### PI2a: Home curated sections (D-054; RFC-0009 §B.4, §C.3.2, §C.3.4; 1.8.0 `p001`, `p003`–`p008`, `p072`, `p076`, `p081`–`p086`, `p130`, `p131`, measured)

Home under body focus, in the reference's order: quick chips, custom workouts, Recommended, Just for you, Stretch & warm up, Popular goals, Explore more, the Tell us footer. Every curated section reads `content_sections` (surface `home`) and is hidden when it has nothing visible; with an empty or failed read Home keeps the PF4 order with the chips (§C.3.4). A `tabs` parent is shown while one child has a visible entry (CNT5d-F07).

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p003`, `p004` | Quick chips | Built in (CNT5d-D06). Two horizontally scrolling rows: Recent, Intermediate, Fat burn, Beginner / With equipment, Keep fit, Advanced. Grey `chipFill`, radius 10, accent glyph and label; hit area 48 dp (the reference's chip is 40 dp). Recent → History (`p072`); a level → the search level list (`p014`); Fat burn and Keep fit → the topic page (`topic-<topic>` section, else the listings with that topic); With equipment → Discover's `discover-with-equipment` list. |
| `p004`, `p005`, `p130` | Recommended | Header "Recommended"; a 130 dp radius-16 banner on the section's gradient with the collection title (24 sp bold), subtitle and an "N workouts" pill; AZM glyph in the photo slot. Tap → the list page. |
| `p005`, `p006`, `p130`, `p131`, `p081`, `p082` | Just for you | Title with "More ›"; a horizontal pager of two-row columns (column = width − 56 dp, the next one peeking); a row is the 80 dp image well at the start, title (2 lines) and "N min · level". "More" → the list page (every entry). |
| `p006`, `p131`, `p083` | Stretch & warm up | Title with "More ›"; a carousel of 190 × 118 dp cards (grows with the text), the name in white over the lower edge, AZM glyph in the photo slot. |
| `p006`, `p007`, `p084`–`p086`, `p131` | Popular goals | Pill tabs (selected: `primaryTint` with a 1.5 dp accent outline); a pager of white radius-18 cards, one per tab (viewport 0.86, the neighbour peeking); each card lists the tab's first three entries (72 dp well, round black arrow) and ends with "More ›" at the end side. A tab tap turns the page; a swipe selects the tab. |
| `p076`, `p081`–`p083` | List page | Back arrow and title; grey radius-12 rows (`SearchResultRow`): image well at the start, title, "N min · N exercises" (programmes: the programme facts). Loading, error with retry, empty ("There are no workouts here yet"), success. |
| `p001` | Launch promo | A bottom sheet: AZM's avatar slot above the start (no coach photo, D-043), the X (48 dp) at the end, title, line, a workout card on its gradient ("N min · level"), the full-width "Let's start!" → the workout's preview. Source: the first workout of `discover-featured`. Trigger (PI2-D03, needs capture REA3): once per featured workout per device, never while a workout runs, at most once per run. |

PI2a deviations (recorded): no photos (glyph wells, D-043); the promo card shows minutes and level, not kcal; the chip rows hold 7 chips until REA3 captures both rows scrolled to the end; Premium rows are hidden while Premium surfaces show (the search rule; D-044 shows everything).

### PI2b: Discover and search over the curated data, combined area pages (D-054; RFC-0009 §B.4, §C.3.2, §C.3.4; PI3 client; 1.8.0 `p012`, `p087`–`p092`, measured from `ui/`)

Discover draws `content_sections` (surface `discover`) by `layout` in `sort_order` when at least one section resolves; an empty or failed read keeps RP4b/PF4's built-in sections (§C.3.4). The sections read is awaited (skeleton) only while it loads.

| 1.8.0 id | AZM | Values |
|---|---|---|
| `p087` | `banner` with one stored item | The featured banner (393 × 197, radius 16): title (24 bold, 2 lines), "N min · level · N exercises", then the section's subtitle as the description (3 lines). No section title. Key = section key (`discover-featured`). |
| `p087` | `rows` | Section title (26 dp above, 13 dp below), then RP4b's two-row pager. Row key `<section key>-<slug>`. |
| `p087` | `card` | The collection banner (393 × 156): the section title and "N workouts"; tap → the list page of that section. |
| `p088`, `p089` | `carousel` | Section title and the 149 dp photo cards; a workout opens its preview, a programme its page (challenge workouts, not programmes). |
| `p089` | `banner` with several stored items | Section title, then a 197 dp dark (`bodyFocus` gradient) radius-16 banner: AZM's figure at the top end, the subtitle (or the count) at the bottom start, a white pill "View all" at the bottom end (under the line past 130 %). Tap → the list page. An unlisted item never turns it into a featured banner (judged on stored items). |
| `p090` | `grid` | A horizontal grid of two rows filled column by column: 160 × 107 dp picture tiles (radius 12), 8 dp, the name (one line), 13 dp between columns, 20 dp between rows; the third column peeks. Grows with the text. |
| `p091` | `tiles` | The four combined tiles from the items' `workout_area` (chest; arm → arm & shoulder; glute → glutes & legs; abs), 2 × 2, both tiles of a row as tall as the taller one; shown when the group has a listed workout. Spoken label "Name. Opens the list". |
| `p092` | Combined area page | Opened with `?area=` and `chest`, `armShoulder`, `gluteLeg` or `abs` (`chest` and `abs` keep the single areas' values). Rows: the server's `topic-area-*` section (`topic-area-chest`, `-arm-shoulder`, `-glute-leg`, `-abs`) in its order; without it, the member areas' workouts area by area (arm, forearm, shoulder & back; glutes, legs). Header label AZM's ("Arm & shoulder", "Glutes & legs"; «الذراع والكتف», «الأرداف والساقان»). Any other single area value still opens that one area. |
| — | AZM extras | After the sections: "All free workouts · N" (the filtered list, key `free-workouts-entry`) and the exercise library, as cards (D-056 Q15). |
| `p012` | Search "Workout type" | The stored topics plus the derived "With equipment" (the workouts of `discover-with-equipment`; the listing read has no item equipment), in the reference's column order: fat burn, warm-up / build muscle, with equipment / HIIT, stretching, then keep fit and mobility; a type shows only with a workout. Without any typed workout, RP2b's focus types stay. Tiles 170 × 75 dp, taller at 200 %. |
| `p012` | Search "Duration" | "≤ 10 min" is `isQuick` (≤ 600 s); the other tiles keep their minute ranges. The body-focus strip grows with two scaled label lines. |
| `p102` | Quit overlay | PF2-F04: the second button reads "Restart this exercise" / «إعادة هذه الحركة من البداية» (D-055 C26 restarts the current exercise). |

PI2b deviations (recorded): no photos (figures and glyphs, D-043); the featured banner keeps the meta line above the description; tile and page names are AZM's own words; the search body-focus wells stay per area (the reference mixes Full body and combined areas there, a later row).

## Pushed-page chrome (DR3, PARITY-AUDIT-2 X6)

| Reference | Part | Rule |
|---|---|---|
| `p040`, `p072`, `p076`, `p081`, `p092`, `p112`, `p121`–`p126` | Bottom bar | Shown on the four tab roots only. DR15: Home More pushes `/home/challenges` on the root navigator above Home; the standalone `/programs` catalog hides the shell bar; list map actions push above it, preserving Home and the selected category. Toolbar or system Back returns to the prior page. Direct `/programs` entry has toolbar Back to Home when no page can pop. Every route nested under a tab (`parentNavigatorKey` = the router's root navigator: History, the Settings sub-pages, exercise detail, the free-workout and area lists, programme detail and schedule) and every page a tab pushes imperatively (`Navigator.of(context, rootNavigator: true)`: General, Units, Voice, Workout settings, topic, More and chip lists, search results, Discover search, the exercise library) opens over the shell, so no bar shows under it. |
| `p040`, `p045`, `p063` | Plan toolbar | Expanded: the dark hero, white glyphs. Collapsed (scrolled past the hero): the card colour, the plan's title (one line), on-surface glyphs (`plan-toolbar`, `plan-toolbar-title`). |
| `p040` | Plan footer | The Go pill floats over the plan with no band and no divider; a page-coloured band appears only under text above the pill (an action error, the locked programme's line). The list keeps the pill's height, its padding and the safe area free under the last week. |
| `p040` | Coach bubble | The avatar is 44 dp (`spaceXxl − spaceXs`), unringed, inset 12 dp inside the bubble; the standalone 72/75 dp ringed avatar of the adjust flow is unchanged. |
| `p072`, `p112` | History | Abbreviated weekday names over the month (scaled down to the column, never wrapped); a week header stacks the summed time over the week's kcal at its end. Its merged accessibility label reads the localized week range, workout count, active time, and calorie estimate when present. |

## Media slot (DR2, PARITY-AUDIT-2 X1, X4; D-060 Q1, D-061; RFC-0011 §C.5)

`AzmMediaSlot` (`frontend/lib/core/ui/azm_media_slot.dart`) is the one slot for every picture until the 3D media arrive. It replaces the four stand-ins PAR2 X1 found (dark glyph squares, saturated gradient art, navy figure tiles, framed grey figures).

| Part | Rule |
|---|---|
| Light tone | `mediaWell` `#FAFAFA` (dark theme: `inkElevated`), radius from the caller; AZM's area figure (`discoverMediaAsset`, the exercise's placeholder) drawn **without** its development frame (`FramelessSvgAssetLoader` drops the SVG's `<rect>`; the assets are unchanged), 0.9 of the shorter side by default, in `graphic` `#3A97F7`. Rows (Home just-for-you, popular goals and body-focus rows), thumbnails, search and list rows, Discover banners, strips and stretch tiles, Home Recommended and stretch cards, the player and info-sheet wells, the preview hero. Text drawn on a light slot uses the text colours (Recommended, Discover banners, photo cards; the With-equipment pill becomes solid `action` with white, 6.32:1). |
| Layer tone | No well: an image layer over a surface that carries white text, which keeps its own fill for AA: the result hero (p107) and programme-map hero (p040) on `ink`, challenge cards (p002, p016) on the programme colour, the area header (p092). Placeholder: the neutral figure in white at 28 % on the `ink` heroes (no text over it at 425 dp) or in `ink` at 18 % on cards (a darker figure only raises white text's contrast; white at 14 % took the green card to 3.88:1), at the end. A resolved picture gets `heroScrim`, `ink` at 60 % (white text ≥ 4.5:1 over any photo). |
| Media key | `AzmMediaKey(subject, id, role)`: subject exercise / workout / program / section, the id the screen holds (exercise id, workout or programme release id, section key), role hero / cardFigure / rowImage / banner / thumbnail / poster. MEDIA1 provides `AzmMediaResolverScope(resolver:)`; with no scope or a null answer the placeholder shows, so a missing file never blocks a screen. |
| Preview hero (p022, p093) | The light slot fills the hero above the sheet and fades as it collapses; Back and ⋮ sit on `ink` 45 % discs (`#8E8E8E` over the well, white glyph 3.3:1). |
| Challenge card (p002) | `ProgramChallengeCard.breakOut` = 12 dp: a resolved picture rises that far above the card's top edge; the placeholder figure stays inside the card (a translucent overhang would vanish on the light page). A clipping parent (Home's horizontal carousel) must give the card that room (DR2-F01). |
| Semantics, direction | Decorative (excluded) unless the caller passes a label (the exercise wells keep their media labels). Media never mirror (MEDIA_SPEC §3.1): only the figure's alignment follows the reading direction. |

**DR2 deviations (recorded):** the result, map and card heroes keep their dark or programme-colour fill under the image layer instead of turning light, because their white text needs it for AA until a photo with the scrim exists. On the grey `page` (`#F8F8F8`) a `#FAFAFA` slot separates from the page by about 1.01:1, so the figure, not the slot edge, carries the shape there (owner Q1 chose the colour; D-061).
## Media resolver (MEDIA1, RFC-0011 §C.5, D-061)

`frontend/lib/core/media/` resolves every `AzmMediaSlot` that has a `mediaKey`. With no explicit `AzmMediaResolverScope`, the slot finds the app's `MediaResolverController` through the Riverpod container (no shell change) and rebuilds when a file lands.

| Part | Rule |
|---|---|
| Order | An approved slot for the viewer's variant, then `neutral`, then the caller's `fallback` (the release's own `exercise_media` image), then DR2's placeholder figure. `child` (the ART3 pilot behind `AZM_MEDIA_PILOT`) wins over all of them. Until ART4 batches are bound, every read is `[]` and every slot is the light placeholder. |
| Section identity (MEDIA1-F04) | Discover collection and With-equipment banners use `ContentSection.key` with role `banner`, independent of the translated title. The built-in collection has no content-section identity and passes no media key, keeping its intentional placeholder. |
| Roles | List rows and next-up: `thumbnail` or `poster`. Player well, info-sheet well: `loop` (DR2-F03). The rest card: `poster`. A loop falls back to its poster, and the poster to the thumbnail. Content roles (hero, card figure, row image, banner) have no stand-in. |
| Reduce motion | `MediaQuery.disableAnimations` makes a loop slot ask for its poster. This build ships no video decoder (`mediaLoopBuilderProvider` is null), so loops always show their poster for now. |
| Offline | A cached loop plays, else the cached poster, else the placeholder. There is no media error state. The last known slot rows are kept in the cache index. |
| Cache | Files are cached by object path under `<cache>/azm_media/{loops,images}`: an LRU of 150 MB for loops and 30 MB for images, never revalidated. A progress reset or data deletion keeps them; a guest's sign-out clears them. |
| Prefetch | When the player opens, the workout's exercises are fetched in item order, starting from the current one. |
| Model | `female` or `male`: the Workout settings › Gender › "Exercise model" choice, else the onboarding gender, else `female`. Device-only (`azm.media_model_variant.v1`). |
| Light-banner scrim (DR2-F04) | A resolved picture under dark text gets `lightBannerScrim` (white 95 %, start to end: featured and collection banners, Home Recommended) or `lightFootScrim` (white 95 %, bottom up: With-equipment, stretch cards). Muted `#6E6E6E` text stays at ≥ 4.56:1 even over a black photo; 85 % gave only 3.8:1. |

## Numbered maps (DR6, RFC-0011 §E.2, D-060 Q5, D-061)

Measured from `ui/p043-ch-bellyfat-overview.xml` and `ui/p044-…-s1.xml` at 425 dp (unscaled there, × width ÷ 425 below, D-060 Q2). Code: `programs/presentation/program_day_list.dart`; the rule in `programs/application/program_controller.dart`.

| Reference | Part | Rule |
|---|---|---|
| `p043`, `p044`, `p049`, `p055`, `p059` | Map style | `program_listings.map_style = day_list` draws the day list; `week_grid`, an unknown value, or a release with no listing in the catalog read (a retired release still serving an enrolment) draws the week grid. |
| `p043` | Day row | White card 84 dp tall, radius 18, 12.8 dp apart (1 dp `cardEdge`, invisible in light). At the start, 14 dp in: «يوم» / "Day" (caption, muted) over the ordinal (25 bold); the column is 42 dp and grows with large text. Then the stopwatch and the day's `m:ss` (16 bold, LTR) over a 94.5 × 6 dp bar (full when done). At the end, 16 dp in: a grey 27 dp lock while ahead, a blue check when done. |
| `p043` | Current day | The row expands: a 55 dp ring with the day's percent at the end, then the gradient Start pill (52 dp, 13 dp from the card's sides, 6 above, 19 below). The pill enrols before enrolment and opens the day's preview after it. The floating Go pill is not shown on a day list (the reference has none); the footer keeps the level switch, the paywall, Resume, "choose next" and errors. |
| `p043`, `p044` | Rest row | «يوم راحة» / "Rest day" (16 bold) with a cup in the time's place; the lock while ahead; nothing once passed (a rest day is never "done", §E.4). Spoken "Day N, rest day". |
| `p040`, `p045` | Grid rest cell | The rest slot is numbered like the other cells (the 35 dp grey circle, its number 1–7) with an 18 dp cup badge on its bottom-end edge; the bed icon is gone. |
| `p043`, `p016` | Days left / length | One rule: span = the last day's ordinal (day list) or 7 × weeks (grid); a day is passed when completed, a rest day when every workout day before it is completed; "N days left" = span − passed, and the challenge card's length = span. Progress (%, ring, trophies) still counts workout days. |
| `p002`, `p016` | Card pill | "Start day N" names the day by its ordinal `(week − 1) × 7 + day`, as the map numbers it. |

DR6 deviations (recorded): the list is mirrored in Arabic (D-050); the pill reads «ابدأ» / "Start" (AZM's words); the per-day bar and ring show 0 % or 100 % (the read has no per-day partial progress); page margins (16 dp against 20) and the hero belong to the map chrome (DR10b).

### DR14: onboarding option legibility (1.3.2 d008/d009)

Level/activity keep their 36 dp decorative slots, 19 sp bold names, 17 sp details,
100/81 dp card floors and 116/97 dp pitch at 425 dp. Their discs now use an
opaque 10% option-hue tint over white, with an opaque, slightly darker hue glyph and the
existing selected white ring. Beginner uses the outlined growth glyph, distinct
from intermediate/advanced bars. Graphic contrast retains the existing 4.5:1 floor. Labels,
selected semantics, typography, large-text growth and navigation are unchanged.
The bundled Arabic w700 raster matches its explicit 700-axis raster on Linux
and differs from regular; the checked-in Windows activity capture also shows
bold names. PAR3's regular-weight finding is not reproduced on this baseline.
Weekly goal d010 retains its existing solid 28 dp glyphs and layout (MATCH).
Fresh d008 starts with no selection and disabled NEXT, for guests and accounts
(ONB2). Choosing a level enables NEXT; revisiting retains that answer. Skip
supplies beginner only if unanswered. `dr14_fresh_level_golden_test.dart` covers
the fresh guest route at 425 dp in both languages, without pre-answer helpers.
Windows screenshot approval remains a separate coordinator gate.

### DR10b: compare-loop corrections (D-060 Q2; PAR2 rows DR3, DR10)

Measured at the 425 dp capture width from the `ui/` dumps (1.3.2: dp = px × 160 / 420; 1.8.0: × 160 / 476) and by string advance widths in the bundled fonts. Goldens: `dr10b_*_425` (`dr10b_compare_loop_golden_test.dart`) and RP5b's 425 dp Settings set.

| Ref | Part | Rule |
|---|---|---|
| `d002`, `d004` | Onboarding question | 30 sp bold; a question that does not fit one line shrinks in 0.5 sp steps down to 26 sp before it wraps (`d004` measures 26.5 sp). Applied before the user's text scale, so 200 % text wraps at full size. |
| `d002` | Gender figures | 201 × 431 dp at 425 dp, scaled down (never up) to the half width on narrower phones. |
| `d006` | Goal cards | Name 24 sp bold; the art fills the card's end 140 dp at full height with no inner frame (white on the selected card). |
| `d008`, `d009` | Option cards | Name 19 sp bold over a 17 sp detail. |
| — | Account consent step | The four-step consent page reuses `WelcomeConsentCard` (the welcome gate's card) with the same legal copy (DR10-F02); each consent stays its own control, none pre-ticked. |
| `p040` | Plan hero | Title 28 sp bold (measured ≈ 27), anchored 19 dp above the days line; the level line sits between them and adds 24 dp to the hero. |
| `p072` | History | Calendar days regular weight, bold only inside a filled circle (done, today). A session row is date / bold title / one line with the time, the kcal (flame in the flame colour), AZM's source chip, and the status only when the session did not complete; "Completed" is spoken in the row's label. |
| `p117` | Settings | Tab title 21 (`tabTitle`); the General page's switches are `AzmSwitch`. |

### DR5: workout density at 425 dp (D-060 Q2/Q4, DR1-F02/F03; PAR2 row DR5)

Measured at the 425 dp capture width from the `ui/` dumps (dp = px × 160 / 476), not PAR2's 360 dp shares. Fixed geometry goes through `AzmScale` (unscaled at 425 dp, × width ÷ 425 below, never above 1; hit areas floor at 48). Goldens: `dr5_*_425` and `dr5_*_360` (`dr5_workout_density_golden_test.dart`). Supersedes the PF1, RP3b and RX1 rows above where they differ.

| Ref | Part | Rule |
|---|---|---|
| `p022`, `p137` | Programme-day header | «اليوم N» / "Day N" with minutes and exercises only; the programme's title, its level and the day's notes sit behind ⓘ (`workout-preview-about`, a theme sheet with a solid Done; D-060 Q4). The stats' centre is 55 dp under the title's, "Exercises" 47 dp under Start, the first section title 61 dp under "Exercises". Rows keep the handle and ⇄ and are not folded (`p022`/`p023` list every row). |
| `p093`, `p075` | Free preview | Title, minutes · exercises · level, the open introduction (as before). Rows have no handle and no ⇄: media 20 dp from the start, the name 13 dp after it. The list folds to three rows across its sections ("Show all"). Reordering and replacing stay on the edit plan. |
| `p022`, `p026` | Rows | 101 dp, 91 × 79 media, the handle column 54 (preview) / 58 (edit), the hero 183 dp: all via `AzmScale`. A name wraps between words only: when its longest word is wider than the column, the type shrinks just enough to fit it (`WholeWordText`, PF7-F04). |
| `p026` | Edit plan | Light-grey bar (`scaffoldBackgroundColor`), no edge; the device-only note behind ⓘ (`workout-edit-about`); a hairline under each row from the name; −/+ are 24 dp grey squares (radius 6, 16 dp glyph) in 48 dp targets around a 15 regular value. |
| `p027`, `p077` | Replace and add sheets | Filter pill 120 × 40 drawn in a 48 dp target; an active filter is a 32 dp stadium drawn in a 48 dp target, on p027 the label is inert and the trailing glyph has its own localized, independently focusable remove button of at least 48 × 48 dp. Removing a criterion preserves the others. Long labels wrap at 320 dp with 200% text in Arabic and English. On p077 the whole active chip is its "Remove" button; search about 47 dp; the close disc 32 dp in a 48 dp target; media 91 / 75 and rows 89 / 91 via `AzmScale`. |
| `p028`, `p078`, `p077` | Sheet confirms | Filter Save and the add sheet's confirm are solid blue (`AzmPrimaryButton(solid: true)`, DR1-F02). |
| `p029`, `p101` | Info sheet | Fills the screen to 3 % under the top; 15 dp sides; the media well 283 dp tall (via `AzmScale`); "Duration"/"Repeat" with 32 dp outlined squares around a 28 bold value; instructions and tips as plain paragraphs (17, 12 dp apart); "Close" (sentence case) solid blue. |
| `p094` | Get ready | No back disc; the system Back opens the quit overlay as before. |
| `p097`, `p139` | Exercise | Control bar 74 dp at 425 dp (`p097`: 74.6; the ✓ pill 205 dp, 48 % of the width), via `AzmScale` with a 48 dp floor. Under the media the free height is shared 92 : 66 : 68 above the name, between the name and the count or timer, and above the bar (each gap at least 16–24 dp; the page scrolls when it does not fit). |
| `p098` | Rest | The card (≈ 364 dp, unchanged) and the next row at the top; "Rest", the timer and "Edit rest time" in the middle; "+20s" and SKIP 158 × 57 dp, 42 dp from the sides, 24 dp apart, pinned 21 dp above the bottom inset. "Edit rest time" is drawn 152 × 43 dp in a 48 dp target. |

**p077 applied criteria (#42):** After p078 Save, show one whole-chip localized Remove action per area, difficulty, type and equipment criterion. Each action has a minimum 48 × 48 dp target; remove only that criterion while preserving the search, selected exercises and other criteria. The chips wrap in the scrolling sheet at 320 dp/200% in AR/EN and disappear with the last criterion. p078 Cancel/system Back and the empty-state clear action retain their established behavior. Filtered p077 is validated against this AZM interaction contract; the reference filtered-state visual remains unproven. The unfiltered p077 reference remains the visual baseline.

**DR5 deviations (recorded):** "Edit rest time" keeps a 19 bold label (white on the wash is 3.7:1, AA large text) where the reference has 15 regular; the 48 dp hit areas stay around the 24 dp steppers, the 32 dp chips and the close discs; the rest screen keeps its back disc (the only visible exit besides Skip on a phone without a system Back); the next row on the rest screen stays on the blue, as `p098` draws it (PAR2's "inside the white card" was a misreading: `topCard` is 472 dp but its white `cardPlayView` ends at 400.7).
### DR16: resumed preview presentation (`p074`, `p104`)

This bounded rule supersedes PF1's inline placement **only while this preview offers Continue/Restart**. A matching running local session (paused/left for later, p104) or the latest eligible partial History session (p074, no local session) uses the same reserved bottom footer. It is a sibling of the scroll viewport, with a theme hairline, 13 dp padding and bottom/side safe areas. Intro, exercise list and all bottom content scroll entirely above it; no fixed overlay hides the final row. Continue stays at the reading start; from 1.5× text the pair stacks Continue first, with intrinsic height and no text clipping. Fresh Start, locked-day and pending-sync behavior remain as before.

Programme resume shows the published workout notes when nonblank, otherwise the existing localized programme description, under the open, collapsible Introduction header. Blank prose is omitted, never invented or translated from the reference. Programme identity/level stays available through ⓘ. The resumed hero ends at y230 dp from the physical screen top at 425 dp width, including the top safe inset (D-060 width rule below). Subtract that inset from its expanded extent; Back/⋮ stay below the inset in the 56 dp collapsed toolbar. If an unusually large inset leaves less than 56 dp, preserve the safe toolbar rather than clipping its targets. Ordinary previews keep their existing 183 dp below the inset; the resumed title is bold. Accepted main-part counts and localized noun remain unchanged.

**Reference reconciliation:** inspected `screens/p074-history-session-detail.jpg`, `screens/p104-after-quit-reason.jpg` and their `ui/` XML. Both hero/header boundaries are y685 px = 230.25 dp. p074 has long prose, actions at y2455–2633 px (825–885 dp) and Exercises below the viewport. p104 has short prose, actions at y1537–1715 px (517–576 dp) and visible exercise rows. Both XML action pairs belong to the header, not a distinct fixed-action mode. The owner's explicit pinned-action requirement takes precedence: AZM pins **both** resume states from first paint; p104 therefore intentionally differs from its inline reference position. This does not change local vs server resume semantics: local Restart replays the same session from step zero retaining logs; local Continue preserves its position; both clear the held reason. History Continue still needs a connection; History Restart starts afresh. Back only leaves the preview and preserves the paused session and reason.

Windows captures: `dr16_resume_preview_golden_test.dart`, bilingual 425 dp, 100/200% text, nonzero progress, held reason, safe areas and a genuine pushed back stack. The scenario uses approved bilingual contract-fixture programme content; it is not a published-content parity claim. See [ready brief](../delivery/DR16-RESUME-PREVIEW-READY.md). Two further `dr16_history_intro_{ar,en}_425_100` captures enter through the actual History row, with nonblank notes sourced verbatim from AZM `backend/content/program-catalog.v1.json` → `full-body-a.translations.{ar,en}.notes`. Tests also cover null/blank notes without an intro header or invented fallback for free workouts. This projects the existing owned notes onto the detail-read fixture; it does not claim a full published-content session fixture.

**History data boundary:** the production History query selects session/day identity and workout release id/title, not notes. The actual History row pushes `/workout?release=...` for free sessions, or `/workout?day=...` for programme sessions. The separate detail read selects localized `workout_release_translations(title,notes)`, so available notes can populate Introduction. Programme previews additionally have the active schedule's localized description fallback; a historical day outside the active programme retains its existing unavailable/day-not-in-program state. Free sessions have no programme description fallback. Missing/inaccessible notes remain absent. Repository unstaged workout assembly has nonblank notes in both locales for all 366 workouts; this is source evidence, not a live-production query or a guarantee of deployed availability. No remote data was read or changed. Photo/media parity and the wider DR16 stats/menu/row scope remain open.

### DR8: result, body metrics, quit and Report (D-060 Q2/Q3/Q4; PAR2 row DR8)

Measured at the 425 dp capture width from the private design captures p102–p116 (dp = px × 160 / 476). Goldens: `dr8_*_425` (`dr8_result_report_golden_test.dart`).

| Ref | Part | Rule |
|---|---|---|
| `p108`, `p109`, `p116` | `MeasureRuler` | A tick every 8.5 dp at 425 (85 dp a unit: 73–77 around 75.0), scaled down by the width rule. The needle's centre is the selected tick's centre (list padding `half − spacing / 2`; PAR2's 5 dp offset). 74 dp tall: the needle from the top, the values 17 dp under it in a 20 dp row (the value under the needle is not labelled), long ticks 30 dp and short ticks 14 dp standing on the bottom edge. The ruler runs to the sheet's edges and fades over its outer 17 %. |
| `p108`, `p109` | Sheet spacing | 10 dp from the value to the needle; 34 dp from a ruler to the next label or the pills. The BMI sheet's section labels 19 bold. |
| `p109` | BMI sheet values | Blue (accent); the weight log's value stays the body colour (`p108`, `p116`). Save is the solid sheet confirm (D-060 Q3, DR1-F02). |
| `p110` | BMI help | A rounded (10 dp) `inkControl` bubble 17 dp from the sheet's edges with a 19 × 10 dp pointer under the (?), white 15 sp text. |
| `p102` | Quit overlay | The count line 17 sp in the body colour with the figure in blue; the headline 30 bold, a neutral line when nothing is done (`dr8QuitStartHeadline`); Restart on `quitRestartFill` (#E2E6F1, sampled). |
| `p103` | Quit reasons | "Quit" 24 bold with an (i) that opens RFC-0004 §D.2's question and "Optional" line (D-060 Q4). Three reasons first (just looking, too hard, don't know how), "More" for no time, pain and other (D-056 Q3, PAR1-Q3); "More" and "Quit ›" share the line under the last tile. |
| `p107` | Result | Title 24 bold. The calorie note and "Saved to your history" move into an info sheet behind the hero's toolbar button (a cloud when saved, (i) otherwise); pending, failed, conflict and quit-verdict lines stay on the page. Share is not built (no new data flow). |
| `p114`, `p112` | Weekday labels | AZM's short names from `dr8WeekdayShort` (Sun…Sat, «أحد»…«سبت») in 14 sp over the Report's strip and History's month. |

The p102 overlay shows the paused screen under the wash. A completed-exercise count can appear over either active work or rest. At the 1264 × 2736 reference canvas the disc, count and headline begin at y860, y1171 and y1354, and the Continue and Restart actions begin at y1999 and y2237 (two-pixel rendering tolerance). The footer preserves the first-two-action anchors using a 40 scaled dp reserve, counting the system inset once. The third action center is y2565.5 physical px (two-pixel tolerance), with a ≥48 dp touch target. Its gap is 6.7 dp larger and its bottom clearance 6.7 dp smaller, retaining at least 6.3 dp inside larger safe-area insets without shifting the first two actions. On shorter screens the actions remain scrollable. The upper spacer yields to enlarged type. The authored headline may wrap independently in each locale.

DR8 deviations (recorded): the weight card's privacy line and the Report's "(estimated)" calorie label stay on the page (privacy and RFC-0006 §B.4 honesty, D-060 Q4's exception); the ruler's short ticks keep `tertiaryText` rather than the reference's lighter grey; toggles and pills stay mirrored in Arabic (D-050).
### DR4: Home and search composition (PAR2 row DR4, X9; D-060 Q2/Q8)

Measured at the 425 dp capture width from the 1.8.0 `ui/` dumps (dp = px × 160 / 476). Widths go through `AzmScale` (shrink below 425, never grow); type is not scaled. Goldens: `dr4_*_425` (`dr4_home_search_golden_test.dart`).

| Ref | Part | Rule |
|---|---|---|
| `p002`, `p065` | Home order | Header (title `tabTitle` 21), search, weekly goal, the challenge carousel, then body focus. With no enrolment, the suggested-programme card and "or try a ready workout" follow body focus (D-060 Q8); an enrolled user's today card stays under the carousel. |
| `p002` | Carousel | The list leaves `ProgramChallengeCard.breakOut` + 8 dp above the cards, so a resolved picture can rise above the card (DR2-F01). |
| `p002`, `p016` | Challenge card | Only the personalised card (the «مخصصة لك» first card) is the primary blue with the 2 × 2 fact grid. Every other card: "N days" (bold, the map's span), the title on up to two lines with the round arrow, the description on two lines. The badge is a small peach pill (radius 8, 13 sp bold ink) on the top edge at the end. The white pill's label and its 24 dp arrow disc, and the title arrow's chevron, take the card's colour (the action blue on the primary card, else the gradient's darker end; each holds 4.5:1 on white). |
| `p065`, `p084` | Area and goal tabs | `AzmSelectPill` (32 dp drawn in a 48 dp target, 12 dp apart). |
| `p004` | Create your own | Section title (19 bold), 15 dp, then a 184 dp primary-gradient hero, radius 18: the title 28 sp bold white at the start, the white "Go" pill under it, an 80 dp frosted pencil tile (white 22 % with a white hairline) at the end. The former body line is the hero's semantics hint. |
| `p007` | Explore more | 106 dp navy (`ink`) banner, an image layer (`AzmMediaKey.section('home-explore-more')`, no placeholder figure) under the ink scrim, title 22 sp bold white, the white "Go" pill at the end. |
| `p007`, `p013` | Tell-us footer | Full-width grey box (16 dp margins, radius 12, 51 dp), the pencil and label in the accent, 11 dp under the prompt. |
| `p011` | Streak hero | AZM's own drawn flame (coral tip into `warning`), the count as an 88 sp white numeral in its body; pale blue laurels. |
| `p012` | Search wells | Full body first, then abs, arm (+ forearm), glutes & legs, chest, back & shoulders; a 63 dp circle in an 83 dp column, 9 dp apart. Full body matches the `full_body` focus. Type and duration tiles are the accent at 8 % over the card. |
| `p014`, `p076` | Result rows | Rows 9 dp apart (pitch 103); title 18.5 sp medium. |
| `p001` | Launch promo | The workout card is an `ink` card with the image layer under the ink scrim, title `headlineSmall` white on two lines, meta in white. |
| `p016` | Challenge list | The app bar says «تحدي» / "Challenge", the same name as Home's section. |

B63 promo-local geometry observation/candidate (coordinator [measured correction approval](https://github.com/gjt21123/azm/pull/64#issuecomment-6779412569), [card/contour receipt](https://github.com/gjt21123/azm/pull/64#issuecomment-6779777142)): at capture DPR2.975, calibrated system insets138/66 px, normal card target y[1929,2297), CTA[2360,2531), with63 px between them. Promo-only reference dp: sheet side19.2, inner side19.2, bottom outside20/inside26.5; card extra side15, minimum123.7, top text12; card/CTA gap21.2, CTA minimum57.5 (48 dp floor); sheet corner approximately36.6 from lossless circular contour fit. Use D-060 sizing; intrinsic text growth/scrolling and authored metadata/media remain. Shared tokens/card radius stay unchanged. These measured landmarks do not establish whole-sheet, exact contour, copy/art or English-reference parity. [Differential and limitations](../handoffs/evidence/b63/p001-differential.md).

DR4 deviations (recorded): the badge's peach is a local constant in `program_cards.dart` (DR4-F02 moves it into `azm_tokens.dart`); the streak tip colour `#F7A1A4` is a graphic, not a text pair; the best-streak value stays grey regular (the reference's blue bold value would split an ICU plural string); body-focus row titles come from content and still differ from the tab names (content, DR4-F04).

## Visual reconciliation rule

D-007 يعتمد تنفيذ wireframes وظيفية code-first من هذا العقد. الآن وقد أُرفقت عقد Figma لكل شاشة، تعمل جلسات الصقل (UI polish) على النحو التالي: قراءة design context للعقدة المسماة عبر MCP فقط، تحديث `TOKENS.md` إن ظهرت قيمة جديدة مع مصدرها، تحديث components وgolden tests، ثم تسجيل "restyled from node X" في handoff الجلسة. لا تُستبدل assets الدقيقة برسم يدوي أو SVG مخمّن، ولا يُنسخ كود مولّد من Figma. الشاشات بلا عقدة (UI-02، خطوات onboarding الثلاث، صفوف sync في UI-12) تبقى code-first وتُطلب من المصمم.

### DR19 p106 next-workout sheet presentation

D-060 Q3/Q4 and PARITY-AUDIT-3 p106: the next-workout Done uses the solid-blue
sheet confirmation. The existing device-only daily-reminder explanation is behind
an info button with localized tooltip and dialog; closing help preserves the draft
and saves nothing. Confirm, opt-out, dismiss, clock preference, permission routing,
reminder limits, persistence and offline behavior retain the RP3b/RM2 contract.
The p106 clock opts into seven rows with thin blue rules, neutral selected text
and regular 18 sp numerals; hour/minute columns loop while AM/PM is finite.
At 425 dp its XML-measured row pitch is 39.664 dp; numeric columns are 40 dp,
period 46.723 dp, gaps 15.126/29.916 dp. D-060 Q2 shrinks this geometry below
425 dp; large text may grow rows/columns and the sheet scrolls. Other WorkoutWheel
callers retain the default DR1 band presentation and behavior. Clock visual
acceptance and result media remain open; see
[the bounded ready brief and source measurements](DR19-p106-ready.md).

P106's sheet regions follow the original XML, not a wheel/CTA offset: at capture
width the sheet starts y1183, title slot y1246–1365, picker y1428–2254, full-width
divider y2317–2318, and Done x51–1213/y2350–2509 on the 1264×2736 canvas.
D-060 scales design geometry down on narrower screens; 48 dp control floors and
natural translated/large-text growth take precedence. The bottom safe inset is
included once within the footer reserve. The layout tests allow 2 physical pixels
for fractional scaling/rounding. Windows baseline refresh remains coordinator-owned.

## Exercise info-sheet tabs (DR20, p029–p031/p101)

The bounded [DR20 presentation contract](DR20-exercise-info-tabs.md) supersedes the earlier sheet's always-visible Tips and single media well: localized Video/Muscles/Tutorial segments below the existing 283 dp well select its contents; target, genuine instructions, focus chips and footer remain shared. Video uses the existing loop/poster slot. Muscles lists genuine localized primary/secondary catalogue relations with a neutral artwork-unavailable well. Tutorial is a local unavailable state until approved content/bindings exist. Tips are behind the info toggle. Selection persists for the same row/release on rebuild/route return, resets for another exercise and starts at Video on opening. No fabricated anatomy, reference assets, external embed or new network flow.

### DR21: p135 rest-setting help (D-060 Q2/Q4)

The Workout settings rest row shows title, current value, an independent ≥48 dp info target and chevron. Its existing explanatory copy (`rp3SettingsRestHint`) is behind a scrollable, localized “About {Rest timer}” dialog, dismissed by Done, system Back or barrier. Row tap still opens p036; help never writes preferences. At 425 dp normal type the rest row uses 7 dp vertical padding around its 48 dp info target, plus a 1 dp divider: 63 dp high. Real-font English Music→Rest and Rest→Get-ready title-centre distances are each 63 dp (previously 64), versus XML 188 px / 2.975 = 63.19 dp. The XML clickable row itself is 187 px / 2.975 = 62.86 dp; these are separate measurements. Shared row padding stays 8 dp by default; sibling styles and sizes are unchanged. The duration uses up to one third of the available list width and wraps at large type, so its help target, title and chevron still fit. Large type grows the row; no fixed-height clipping. Privacy/safety copy is unchanged. Default 25, custom selection, p036/p037 wheels and per-plan rest eligibility are unchanged.


## DR15: challenge-card badge and sampled palette

This section supersedes earlier challenge-card badge placement and saturated
UUID-only colors. The peach personalised badge sits 14 dp from logical start,
11 dp above the card. Only an actual personalised template receives
`cl1bForYouPersonalised` and the fact grid; ordinary matches and the non-personal
Q-8 fallback have no recommendation badge. Separate Premium/free access rules
retain precedence and D-044 suppression. Text wraps inside the card at large
scales, with reserved title space and additional card-height growth above 130%.

Existing programme family keys select sampled, AA-adjusted gradients; unknown
families use a stable muted fallback. Personalised blue is a separate card
palette with small-text AA; action-button gradients are unchanged. White pills
use action blue for the personal card and the darker stop otherwise. See
[DR15 readiness, samples and measurements](DR15-card-visuals-ready.md) for exact
coordinates, colors, ratios, scope, deviations and AR/EN Windows scenarios.
B39 navigation and current filters are retained.


DR15-R1 accessibility clarification: the existing one-line personal title cap
applies through 130% text, preserving the accepted normal-scale composition.
Above 130%, the actual personalised title has no line cap or ellipsis. It uses
the full inner card width, followed by the separate 48 dp map arrow. Home and
the list allocate the measured additional title height, preserving the facts
and free action below it. This large-text exception supersedes the earlier
“two above 130%” title rule; no accepted decision requires truncation at 200%.
Use full font ascender/descender metrics. Test RenderParagraph.didExceedMaxLines
and selection bounds, not only Text.data or widget size. The original DR15
handoff remains immutable; see its R1 revision for corrected evidence and the
real-profile Home More personalised-list All/full-body scenarios.

B57 integration retains D-062/versioned tab membership and CT24 list-origin Start/Back. Approved beginner/full-body membership places the personalised card first in Muscle; missing membership retains legacy filtering. Source R2 ordinary-only captures are legacy evidence, not approved p057 acceptance.

B57 large-type clarification: above 130%, ordinary challenge titles also use the full inner width without maxLines/ellipsis and place the independent map target below. Home and the list measure all displayed titles when allocating height. Through 130%, the accepted personal one-line/ordinary two-line composition remains. Descriptions retain their existing caps; actions and full title semantics remain accessible.

B57 coordinator title correction: the personalised card in the approved Muscle list also shows its complete localized identifying title at normal scale (425 dp, plus narrow checks). Its title is uncapped/full-width with the map target below, and the list adds the measured height. Home and other normal-scale categories keep their accepted compact cap; ordinary cards are unaffected by this correction. Reference target-area/equipment facts versus AZM length/frequency remain a separate metadata difference; title acceptance does not resolve it or authorize proprietary artwork.

B57 palette isolation: DR15 cards use `challengeCardGradients`/`challengeCardGradientFor`; the existing indexed `programGradients` and legacy lookup remain exactly B56 for onboarding and other non-card consumers. Onboarding image differences caused by the earlier global replacement are regressions, not new baselines to accept.
