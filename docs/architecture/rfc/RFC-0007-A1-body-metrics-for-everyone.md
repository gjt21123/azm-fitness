# RFC-0007 Amendment A1 (note): Weight and BMI shown to everyone

- Status: **Accepted** 2026-10-29 by the coordinator under the owner's delegation (D-057), recommended answers; coach, physiotherapist and legal answers stay provisional until their reviews
  Amends [RFC-0007](RFC-0007-parity-server-support.md) (**Accepted** 2026-10-24, D-049), §C.1 and §E, on the visibility of body metrics only. Records PAR1-Q10 as answered by
  D-056 (2): "Weight and BMI shown to everyone with empty states, storage stays gated".
- Author/owner: DOC8 docs session; the coordinator decides under the owner's delegation (D-040).
- Reviewers: frontend owner (§2, §3); privacy reviewer (§4).
- Affected sessions: **BOD1a** (frontend, cloud; §6), PF5 (already running; its Report empty states are
  reused), RFC-0010's BOD1b and RFC-0006 A1's HC2 (they build on these surfaces).
- **No backend, schema, RLS, RPC or contract change.**

## 1. Problem

PAR1 finding X2: AZM's Report hides the Weight and BMI sections, and the result screen hides its weight and
BMI rows, unless the account is permanent and the health notice is in force (`ProgressScreen`, BEP1c,
RFC-0007 §C.1). The reference always shows both, with "--" empty states (1.8.0 p114, p115, p133). RFC-0007
did not say the sections must be hidden; BEP1c gated the **surface** with the **storage** rule. D-056 separates
the two.

## 2. The rule

**Visibility is for everyone; storage keeps RFC-0007's gate.**

| User state | Sections shown | Entering a weight or height | Where it is stored |
|---|---|---|---|
| Permanent account, health notice in force | yes | the ruler sheets as today | server `body_measurements` (RFC-0007 §C.1) |
| Guest | **yes** (was hidden in Report) | the ruler sheets | device `azm.body_metrics.v1` only (ADR-0008 §2, RFC-0007 §E) |
| Permanent account, health notice withdrawn | **yes**, empty (the withdrawal destroyed the data, RFC-0005 §C) | the sheet opens an explanation instead of the ruler: "Recording of training and body data is stopped" with **Resume recording** (RFC-0005's existing flow) and Close | **nothing**, on the server or the device (RFC-0005 §E.4's wipe already cleared the device copy; a device fallback here would contradict the withdrawal) |
| Loading or offline (permanent) | yes, with the last values the client holds, or the loading state | the sheet saves through the existing write path; offline shows the existing error state and keeps nothing pending | as row 1 when the write succeeds |

Every rule of RFC-0007 §C.1 and §E (the day key, the restrictive policies, the one-time device-to-server copy,
the withdrawal wipe) is unchanged.

## 3. Empty states (the reference's, AZM's copy)

- **Weight card:** current "--", heaviest and lightest "--", the chart with its axes (the y-axis default band
  50–300 kg in kg or the lbs equivalent, the x-axis showing the current week's days) and no line; the "Log"
  pill opens the sheet (75.0 kg default start, PF5).
- **BMI card:** "--" and the full six-colour scale with ticks 15/16/18.5/25/30/35/40, **no marker** and no class
  label; "Edit" opens the BMI sheet (PF2's combined sheet when it exists, else the height sheet).
- **Height row:** "--" with the edit pencil.
- **Accessibility:** "--" has the semantics label "No value yet" / «لا توجد قيمة بعد»; the empty chart is
  announced as "No weight recorded yet" / «لم يُسجَّل وزن بعد»; colour never carries the only meaning (D-050).
- **Strings:** a `bod1a` block at the end of each ARB file.

**Decision note (BOD1a-F02, recorded by DOC9, 2026-10-29):** the weight chart's x-axis is **today ±3**, not "the
current week's days" as written above. That means seven days, from three days before today to three days after it,
with today in the middle. It follows the reference capture `p115`, which shows the 20th to the 26th around the 23rd,
for parity (D-054). The coordinator decided it at the b16 merge (coordinator note in
`docs/handoffs/BOD1a-body-metrics-everyone.md`; STATUS 187).

The code on `main` at this note still draws the last seven days ending today (`report_widgets.dart`
`WeightChart`'s `start`, from PF5). Moving it is a one-line frontend change plus a new render of the Report goldens that
draw the chart (among them `pf5_report_empty_*`, `bod1a_report_guest_*`, `rp4_report_*`, `s16_progress_*`).

## 4. Privacy

- Showing an empty section discloses nothing. A guest's values stay on the phone, as RFC-0007 §E already
  allows for the result screen and the calorie estimate; showing them in Report adds no storage.
- The withdrawn state stores nothing and points to the existing consent flow; it never asks for consent
  inside the sheet.
- The device-only list in the privacy notice is unchanged (guest weight and height are already on it).

## 5. Consequences for other RFCs

- RFC-0006 §B.4: unchanged; a guest's device weight is already an allowed input.
- RFC-0010 §G (target weight, body fat, BMR): the same visibility rule applies to the new rows (shown with
  "--" for everyone; stored under the same gate).
- RFC-0006 A1 (Health Connect): imports follow the storage column of §2.

## 6. BOD1a (bounded row)

- **Lane:** frontend, cloud; no backend dependency; after PF5 merges (same files).
- **Allowed paths:** `frontend/lib/features/progress/presentation/{progress_screens,report_widgets,body_metric_sheets}.dart`,
  `frontend/lib/features/progress/application/body_metrics.dart` (the gate split only),
  `frontend/lib/features/workout/presentation/result_cards.dart` (the result rows' visibility only, after PF2),
  the arb files (`bod1a` block), `frontend/test/**` (the `rp4`, `s16`, `rp3b` goldens and unit tests).
- **Acceptance:** §2's four states and §3's empty states in AR/EN, RTL, 200 % text; the withdrawn sheet; no
  write path reachable without the gate (unit-tested); goldens listed for the Windows render, none committed.
- **Verification:** `flutter pub get && flutter gen-l10n`, `dart format --output=none --set-exit-if-changed lib
  test integration_test`, `flutter analyze`, `flutter test`, `pwsh docs/delivery/verify-governance.ps1`,
  `git diff --check`.

## Decision

**Proposed.** It records an answer already given (D-056 (2), PAR1-Q10); the coordinator accepts it with
RFC-0010 or on its own, and opens BOD1a.
