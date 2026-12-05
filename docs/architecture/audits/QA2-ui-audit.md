# QA2 — UI quality audit of the W14f screens

Status: `REVIEW_REQUIRED` (6 defects fixed with failing-first tests; 25 findings recorded for owners).
Session: QA2, lane QA (frontend presentation, l10n and tests only), branch `codex/qa2-ui-audit`,
start commit `6a03c7f` (`origin/main`). Method: S20 (`docs/handoffs/S20-qa.md`). Read the code, the
widget tests and the goldens. Run Flutter's `meetsGuideline` checkers, and drive each defect through
a test that fails before its fix.

## Scope

Every screen and sheet that was added or changed in `frontend/lib/features/**/presentation/**` between
`8ce1271` and `6a03c7f` (`git diff --stat 8ce1271 6a03c7f`), which covers STATUS items 41–83:

| Area | Files | Sessions |
|---|---|---|
| Paywall | `paywall/presentation/{paywall_sheet,paywall_offer_card,founders_card}.dart` | SP1, SP1b |
| Reminders | `reminders/presentation/{reminder_screens,reminder_offer_card}.dart` | SR6, SR6b |
| Workout | `workout/presentation/workout_screens.dart` (changed regions), `adjusted_plan_label.dart`, `feedback/{session_feel_card,quit_reason_sheet,feedback_suggestion_card}.dart` | SR3, SR5, FW2a, FB2a, FB2b, SF2c, SF3-A3 |
| Programmes | `programs/presentation/{adjust_plan,program_screens,program_day_labels}.dart` | FB2b, SP1, SF2c |
| Onboarding | `onboarding/presentation/onboarding_screen.dart` | SF3c |
| Discover | `catalog/presentation/{free_workout_screens,exercise_workouts,exercise_screens}.dart` | FW2b, FW2a, SF2b |
| Home, Profile, Progress | `home_screen.dart`, `profile_screen.dart`, `settings_screens.dart` (SB2 deletion, reminders row), `progress_screens.dart` | SA1f, SB2, SR6, FW2b, FB2b |

Ownership while QA2 ran: UX1 (paywall copy, the Home free-workout link, the summary's plan-progress
card, the sr2b integration tests) and FB2c (quit-sheet follow-ups). This session did not edit those
areas; findings about them are tagged with the owner.

## Method

1. **Read every changed presentation file**, checking it against `UI_CONTRACT.md`, RFC-0002/0003/0004
   and ADR-0009/0010. The pass looked at states, string literals, directional widgets and icons,
   number and date formatting, semantics, tap targets, colours versus tokens, and golden coverage.
   Four read-only passes ran in parallel, one per area. I verified every finding below against the
   code before recording it.
2. **ARB parity**: both files have the same key set and no key is missing from either. Five keys have
   identical values in both files, all intentionally (`{done}/{total}`, `{target} × {sets}`, language
   names, the support e-mail).
3. **S20 guidelines on the W14f screens that no accessibility test opened before** (new
   `test/accessibility/qa2_w14f_a11y_test.dart`). It runs `androidTapTargetGuideline`,
   `labeledTapTargetGuideline` and `textContrastGuideline` on:
   - the reminders list, editor and explanation;
   - account deletion;
   - the paywall sheet;
   - the adjust-plan sheet and preview;
   - the summary with the feel card.

   It covers AR and EN at 100 % and AR at 200 %. At 200 %, a `RenderFlex` overflow fails the test, so
   it doubles as the clipped-Arabic check. Each case first asserts a key that proves the right screen
   rendered. Result: **21/21 pass, with no overflow**.
4. **Screen-reader activation** (new `test/support/semantics_actions.dart`). `semanticsTap` performs
   `SemanticsAction.tap` on the node, which is what TalkBack and VoiceOver send. A pointer `tester.tap`
   does not send it. **The S20 `labeledTapTargetGuideline` cannot see QA2-F01**: it only inspects
   nodes that *have* a tap action, and the defect is a node that lost its tap action. Future QA should
   pair the guidelines with `semanticsTap` on every custom `Semantics(excludeSemantics: true)` control.
5. **Fixed only small, safe defects** inside `presentation/`, each with a test that failed before the
   fix (each failure was observed by reverting the fix, as recorded below). Every other issue is a
   finding.

## Fixed (each test failed before its fix, passes after)

| ID | Sev. | Defect | Fix | Test (failure before fix) |
|---|---|---|---|---|
| QA2-F01 | High | `Semantics(button: true, excludeSemantics: true)` around an `InkWell` with no `onTap` of its own. `excludeSemantics` drops the `InkWell`'s tap action, so a screen reader announces the control but double-tap does nothing. Affected: the **session-feel answers** (`session_feel_card.dart`; a TalkBack user could not rate a workout), the **free-workout rows** (`free_workout_screens.dart`), the **reminder weekday toggles** and the **reminder time picker** (`reminder_screens.dart`) | `onTap:` on each `Semantics`; the time picker also gets `enabled: !_saving` | `fb2a_feedback_screens_test` "QA2-F01: a screen reader can choose a feel answer"; `free_workout_screens_test` "QA2-F01: a screen reader can open a row"; `reminder_screens_test` "QA2-F01: … toggle a day and open the time picker". Before: `the screen-reader node … has no tap action` |
| QA2-F02 | Medium | Paywall "Restore purchases": `ref.read(premiumRefreshTickProvider…)` runs after the store's `await`. If the user closes the sheet while the store answers, that `ref` call throws `Bad state: Cannot use "ref" after the widget was disposed` and a restored grant is never re-read (`paywall_sheet.dart` `_restore`) | Read the notifier before the `await` | `sp1_paywall_test` "QA2-F02: closing the paywall while restoring …". Before: that `StateError`, tick `0` instead of `1` |
| QA2-F03 | Medium | Founders' pre-expiry notice counted `inHours ~/ 24` against a local calendar date. At 20:00 with the end at 18:00 the next day, it said "ends today (22 October)" on the 21st (`founders_card.dart`) | Count whole days between the two local dates | `sp1_paywall_test` "QA2-F03: days left count calendar days". Before: no "ends in 1 day, on October 22, 2026." The existing "7-day notice" test now uses whole days (3 d instead of 3 d 2 h); otherwise its result would have depended on the time of day the suite runs |
| QA2-F04 | Medium | Adjust-plan preview: **any** failed read set the footer to "Connect to the internet to change your plan". A server error therefore showed the error view *and* an offline line (`adjust_plan.dart` `_PreviewFooter(offline:)`) | Offline only when the read's failure kind is `network` | `fb2b_adjust_plan_test` "QA2-F04". Before: `adjust-apply-offline` found |
| QA2-F05 | Medium | Reminder editor: a device store that fails before the editor is initialised left the "Loading" skeleton up forever. There was no error and no retry, and re-entering did not help (`reminder_screens.dart` editor `build`) | The list's error view (`reminder-editor-error`) with retry → `load()` | `reminder_screens_test` "QA2-F05". Before: `reminder-editor-loading` still shown |
| QA2-F06 | Medium | `planAdjustmentControllerProvider` outlives the preview. After a failed Apply, Cancel, then opening a new preview, the new preview still showed "offline" with Apply disabled (or "Try again" after a server error) until the user tapped Retry (`adjust_plan.dart` `openAdjustPlanPreview`) | Clear a stale failure before pushing the preview (not while a call is in flight) | `fb2b_adjust_plan_test` "QA2-F06". Before: `adjust-apply-offline` found in the new preview |

No golden changes. The F01, F02 and F06 fixes do not change pixels. F04 and F05 change only error states,
which have no golden. F03 gives the same "3 days" for the `sp1_founders_ending` golden clock in UTC, which
is what the Windows golden job uses (21 Oct 12:00 → 24 Oct 18:00).

## Findings (not fixed here)

Severity: High blocks a user from a task; Medium is a wrong state or message, or a gap a release must
close; Low is polish or robustness. File:line references are at this branch's implementation commit.

| ID | Sev. | Where | Scenario | Owner |
|---|---|---|---|---|
| QA2-F07 | Medium | `workout_screens.dart:330`, `program_screens.dart:324` | The pinned preview and programme footers use the fixed light `AzmTokens.border`, so dark mode shows a bright line above Start/Enrol. One-line fix (`context.azmSurfaces.cardBorder`), but it changes dark goldens, which must be regenerated on Windows | frontend (next polish session) |
| QA2-F08 | Medium | `settings_screens.dart:344-367, 620-636, 688-689` | The account-deletion warning card and button use `AzmTokens.dangerTint`/`danger`/`Colors.white` in both themes, so dark mode shows a light-pink card with light-theme red. There is no dark golden or contrast test for SB2 in dark | frontend + design (dark danger surface; `dangerOnDark` exists but is unused) |
| QA2-F09 | Medium | `adjust_plan.dart:327` (offline title) | The preview's offline view is titled `stateOffline`, "Offline. Showing saved data." / «غير متصل. تُعرض البيانات المحفوظة.», but nothing saved is shown. It needs a plain "You're offline" title key | frontend + L10N1 (copy) |
| QA2-F10 | Medium | `adjust_plan.dart:215` | The preview is pushed on the tab navigator, so the bottom tab bar stays under Apply/Cancel (visible in `fb2b_preview_*_200` goldens). The contract says a pushed full-screen preview. Fix: `Navigator.of(context, rootNavigator: true)`; regenerate `fb2b_preview_*` on Windows | frontend |
| QA2-F11 | Medium | `adjust_plan.dart:236-238` | The snackbar's Undo ignores the result of `undo()`. Offline or on a server error the user gets no message, while "Undo last change" (`undoLastAdjustment`) does show one | frontend |
| QA2-F12 | Medium | `quit_reason_sheet.dart:78` with `QuitReasonSummaryPrompt` `:173-198` | On the summary of a zero-set workout (already ended), the *pain* screen's button still reads "End workout" | **FB2c** |
| QA2-F13 | Low | `quit_reason_sheet.dart:194-197` | `ref.read(...)` after `await showQuitReasonSheet` with no `mounted` check. It throws if the summary is torn down while the sheet is open (the same class of bug as F02) | **FB2c** |
| QA2-F14 | Low | `quit_reason_sheet.dart:94-112` | The quit options are bare `InkWell`s with no `button: true`, so a screen reader reads them as plain text. They still have a tap action, so they work | **FB2c** |
| QA2-F15 | Medium | `app_en.arb` `feedbackDontKnowHowHint` / `app_ar.arb` same key; `workout_screens.dart:1213-1219` | The hint says to tap "Instructions" / «التعليمات», but in the player that control is a book icon whose only label is its tooltip | FB2c or L10N1 (copy), or frontend (visible label) |
| QA2-F16 | Low | `free_workout_screens.dart:315-316` (`', '` in an Arabic semantics label); `settings_screens.dart:677` (`'{title}. {message}'`); `adjust_plan.dart:549-550` (`'{Now}: {value}'`); `onboarding_screen.dart:734` (`join(', ')`, Latin comma in Arabic); `reminder_screens.dart:312-313` (`'$date $time'`); `workout_screens.dart:869` (`'{activeTime} {clock}'`) | Sentence building and separators in code instead of ARB placeholders. The `' · '` joins (`exercise_workouts.dart:206`, `home_screen.dart:852`, `program_day_labels.dart:21`, `program_screens.dart:181,821`) are direction-neutral and consistent app-wide, so they are only noted here | frontend + L10N1 (new keys) |
| QA2-F17 | Low | `paywall_sheet.dart:159,232`; `exercise_workouts.dart:137`; `settings_screens.dart:538,699`; `onboarding_screen.dart:771`; `adjust_plan.dart:122,669` | Busy spinners have no `semanticsLabel`. While busy, a button that holds only a spinner has no spoken name. `onboarding_screen.dart:892` and the reminders skeletons do it right | frontend |
| QA2-F18 | Low | `reminder_screens.dart:375,384`; `onboarding_screen.dart:796` | Per-row labels do not tell rows apart: two reminders at the same time read the same, every delete reads "Delete reminder", and the plan-ready screen has five identical "Edit" buttons | frontend + L10N1 |
| QA2-F19 | Low | `reminder_screens.dart:894` | Weekday toggle: the label already says "{day}, selected" and the node also sets `selected: true`, so "selected" is read twice | frontend (the `reminder_screens_test` label assertions move with it) |
| QA2-F20 | Low | `paywall_sheet.dart:240-247`; `reminder_screens.dart:830-841` | The restore result and the editor's save error are not `liveRegion`s, and the Restore button is replaced by a spinner, so focus is lost and the result is not announced | frontend |
| QA2-F21 | Low | `founders_card.dart:70`; `reminder_screens.dart:522` | Titles are not marked `header: true` (the paywall and offer titles are) | frontend |
| QA2-F22 | Low | `free_workout_screens.dart:136-147` | The empty list reuses the Discover subtitle as its message and offers "Try again" after a successful but empty read | frontend + L10N1 |
| QA2-F23 | Low | `progress_screens.dart:753,775` | A free history row with no title falls back to "Free workout" as its heading, then shows the same "Free workout" chip under it | frontend |
| QA2-F24 | Low | `workout_screens.dart:424-433` | Substitution options draw radio icons but expose only `selected`, not `checked` / `inMutuallyExclusiveGroup` | frontend |
| QA2-F25 | Low | `workout_screens.dart:339, 945, 2287, 2302, 2315, 2326`; `quit_reason_sheet.dart:74` | Buttons with a fixed `height: 56` would clip a label that wraps to two lines. No current label wraps: the summary at AR 200 % passes the overflow check above. Prefer `minHeight` | frontend |
| QA2-F26 | Medium | tests | States with **no widget test**: adjust-plan loading and "nothing remaining", and the snackbar text on `ENROLLMENT_NOT_ACTIVE`; onboarding reference-data loading, error with retry and empty goals; account deletion "checking" and "deleting" (the spinner, disabled controls, `PopScope`); the exercise→workouts sheet's loading and server-error states; paywall plans loading and the `restored`/`unavailable` restore outcomes; reminder editor save error and the list toggle snackbars; the suggestion card's "harder" direction, its hidden state and the free-workout case; the free preview's loading state | frontend (a test-only follow-up) |
| QA2-F27 | Low | goldens | Missing captures: sp1/sp1b have no 200 % goldens; onboarding has step 1 only (no middle step with Back, plan-ready, consents or refusal); adjust plan covers success only; the free-workout list covers success only; there are none for the free preview or summary, the exercise→workouts sheet, the suggestion card or the "Adjusted: …" label; the sb2 offline/failed/deleted states and substitution are 100 % only; the founders card has no "ends today" or "1 day" capture | frontend (Windows golden regeneration) |
| QA2-F28 | Low | `sp1_paywall_golden_test.dart:120` (programme locked), `sr6_reminders_golden_test.dart` | These goldens capture without first asserting the state key. **None is vacuous today**: each state is reached and every capture is `await expectLater` on a real boundary. But a regression that lands on another state would be re-baselined silently. `sp1b`, `sr6b`, `fb2a`, `fb2b`, `fw2b`, `sb2` and `sf2c` already assert the key first | frontend |
| QA2-F29 | Low | `app_ar.arb:542` `paywallAnnualTrialTerms` | «{days} أيام» has no plural rule, which is ungrammatical for 1, 2 and 11+ days | **UX1** (paywall copy) |
| QA2-F30 | Low | `settings_screens.dart:545-561` | ADR-0010 §4 says offline deletion shows the button *disabled* with "connect to delete"; the screen replaces the form instead. The intent is met but the wording differs | coordinator (record a decision or align) |
| QA2-F31 | Low | `app/theme/*` (frozen) | No `chipTheme`, so a selected `ChoiceChip` (free-workout focus and level) has a check mark but no fill or border. Selection is still exposed in semantics | design + frontend (theme is SD2a-frozen) |

### Checked and fine

- **Strings**: no user-visible `Text` literal, tooltip or semantics label was added in the audited
  code. Both ARB files have the same keys. Arabic plurals carry `=0/=1/=2/few/other` where they count.
- **RTL**:
  - Asymmetric layout uses `EdgeInsetsDirectional`/`AlignmentDirectional`, and no `Positioned`
    left/right was added.
  - `chevron_right`, `arrow_forward`, `trending_*` and `undo` mirror on their own, while `play_arrow`,
    `swap_horiz`, `north`/`south` correctly do not.
  - Onboarding Back uses `BackButtonIcon`, and progress bars fill in the reading direction.
  - Weekday and date names use `DateFormat` with the locale. Digits stay Latin per
    `UI_CONTRACT.md` "Units and rounding".
- **Steppers**: the player's load and reps steppers expose a value, increased/decreased values and
  increase/decrease actions. Onboarding progress is one node, "Question X of Y". Each adjust-plan
  preview row is one node.
- **Tap targets ≥ 48 dp and contrast**: the guidelines pass on every screen in the method above,
  in both locales and in AR at 200 %. FW2a and FW2b already had their own guideline tests.
- **Goldens**: every capture in `fb2a`, `fb2b`, `fw2b`, `sb2`, `sf2c`, `sp1`, `sp1b`, `sr6` and `sr6b`
  is an `await expectLater` on the intended boundary after the state is pumped, so none is vacuous.

## Not run here

- **Goldens (`flutter test test/golden`)**: `NOT_RUN` locally. Per `.github/workflows/flutter.yml`,
  the goldens were generated on Windows and fail on Linux on glyph anti-aliasing. This session changed
  no PNG, and the fixes are pixel-neutral (see above). The hosted `verify-goldens` job is the evidence.
- **Device behaviour with TalkBack (F01 on a real screen reader)**: `NOT_RUN`, awaiting device (DV3).
  On the emulator, turn on TalkBack and double-tap each of: a feel answer, a free-workout row, a
  weekday toggle, the reminder time. Each must act.
