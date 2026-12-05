import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_day_chip.dart';
import '../../workout/presentation/workout_labels.dart' show formatClock;
import 'plan_widgets.dart';

// ---------------------------------------------------------------------------
// DR6 (PARITY-AUDIT-2 p043/p044, p049/p050, p055/p056, p059/p060; RFC-0011
// §E.2, D-060 Q5, D-061): the day-list map for `map_style: day_list`.
//
// Geometry from `ui/p043-ch-bellyfat-overview.xml` and `ui/p044-…-s1.xml`
// (dp = px × 160 / 476, captured at 425 dp; D-060 Q2: unscaled at 425 dp,
// shrunk by width ÷ 425 below it, never grown):
// - a white row card 384.5 × 84, radius 18, 12.8 apart;
// - at the start, «يوم» (14) over the ordinal (25 bold), 14 dp in;
// - 79 dp in, the stopwatch glyph and the day's time (`m:ss`, 16 bold),
//   then a 94.5 dp thin bar 9 dp under it;
// - a rest row: a cup and «يوم راحة» (16 bold) in the time's place;
// - at the end, a grey lock while the day is ahead (rest rows too);
// - the current day expands to 161.7: a 0–100 % ring at the end, then the
//   gradient Start pill (52 tall) 13 dp in from the card's sides.
//
// The reference keeps the list left-to-right in Arabic; AZM mirrors it
// (D-050). Type sizes are the reference's sp and are not width-scaled
// (DR1's rule); the 13 sp floor holds.
// ---------------------------------------------------------------------------

/// The reference row's height (p043 rows 2–4).
const double _rowHeight = 84;

/// The gap between rows (p043: 572.1 − 559.3).
const double _rowGap = 12.8;

/// The start inset of «يوم» and the ordinal (p043: 33.9 − 20.2).
const double _ordinalInset = 14;

/// Where the time and its bar start (p043: 76.3 − 20.2 for the glyph).
const double _detailInset = 56;

/// The thin bar under the time (p043: 94.5 wide).
const double _barWidth = 94.5;

/// The current day's ring (p043: 55 dp, its centre 42 dp from the card's
/// end around «0%»).
const double _ringSize = 55;

/// The trailing inset: the ring 14 dp, the lock about 18 dp from the end.
const double _trailingInset = 16;

/// The row's vertical padding: 84 dp with «يوم» and the ordinal (62 dp).
const double _rowPadding = 11;

/// The Start pill inside the current day's card (p043: about 52 tall, 13
/// in from the card's sides, 19 above its bottom).
const double _startHeight = 52;

/// The day list (p043): one numbered row per day of the span, rest days
/// included (§E.2). [slots] are in ordinal order, `slots[i]` being day
/// `i + 1`; the current day expands with its ring and the Start pill.
class ProgramDayList extends StatelessWidget {
  const ProgramDayList({required this.slots, super.key});

  final List<PlanSlot> slots;

  @override
  Widget build(BuildContext context) {
    final scale = AzmScale.of(context);
    return Column(
      key: const Key('plan-day-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (index, slot) in slots.indexed) ...<Widget>[
          if (index > 0) SizedBox(height: scale.dp(_rowGap)),
          _DayListRow(ordinal: index + 1, slot: slot),
        ],
      ],
    );
  }
}

class _DayListRow extends StatelessWidget {
  const _DayListRow({required this.ordinal, required this.slot});

  final int ordinal;
  final PlanSlot slot;

  bool get _expanded => !slot.isRest && slot.state == AzmPlanDayState.current;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final scale = AzmScale.of(context);
    final locked = slot.state == AzmPlanDayState.locked && !slot.passed;
    final done = !slot.isRest && slot.state == AzmPlanDayState.done;

    final ordinalBlock = ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.dr6DayListDay,
            style: theme.textTheme.bodySmall?.copyWith(
              color: surfaces.mutedText,
              height: 1.2,
            ),
          ),
          Text(
            '$ordinal',
            key: Key('plan-day-list-ordinal-$ordinal'),
            style: theme.textTheme.displaySmall?.copyWith(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              height: 1.15,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );

    final seconds = slot.seconds;
    final Widget detail = slot.isRest
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.coffee_outlined, size: 18, color: surfaces.mutedText),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l10n.dr6DayListRest,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.timer_outlined,
                    size: 17,
                    color: surfaces.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    seconds == null || seconds <= 0
                        ? '–:––'
                        : formatClock(seconds),
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              SizedBox(
                width: scale.dp(_barWidth),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                  child: LinearProgressIndicator(
                    value: done ? 1 : 0,
                    minHeight: 6,
                    backgroundColor: surfaces.track,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AzmTokens.action,
                    ),
                  ),
                ),
              ),
            ],
          );

    final Widget? trailing = _expanded
        ? _DayRing(percent: done ? 100 : 0)
        : done
        ? const Icon(Icons.check_circle, size: 26, color: AzmTokens.action)
        : locked
        ? Icon(Icons.lock_outline, size: 27, color: AzmTokens.chevron)
        : null;

    final header = ConstrainedBox(
      // Less the 1 dp edge above and below.
      constraints: BoxConstraints(minHeight: scale.dp(_rowHeight) - 2),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: scale.dp(_ordinalInset),
          end: scale.dp(_trailingInset),
          top: _rowPadding,
          bottom: _rowPadding,
        ),
        child: Row(
          children: <Widget>[
            // At least the reference's 42 dp; wider when large text needs
            // it, so «يوم» / "Day" never breaks inside the word.
            ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: scale.dp(_detailInset - _ordinalInset),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  end: AzmTokens.spaceSm,
                ),
                child: Align(
                  widthFactor: 1,
                  alignment: AlignmentDirectional.centerStart,
                  child: ordinalBlock,
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ExcludeSemantics(child: detail),
              ),
            ),
            if (trailing != null) ExcludeSemantics(child: trailing),
          ],
        ),
      ),
    );

    final card = Container(
      key: Key('plan-day-list-row-$ordinal'),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        // p043: no visible edge; `cardEdge` is the card colour in light and
        // keeps the row apart from the dark page.
        border: Border.all(color: surfaces.cardEdge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          header,
          if (_expanded)
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                scale.dp(13),
                scale.dp(6),
                scale.dp(13),
                scale.dp(19),
              ),
              child: AzmPrimaryButton(
                key: const Key('plan-day-list-start'),
                minHeight: math.max(
                  AzmTokens.minTapTarget,
                  scale.dp(_startHeight),
                ),
                label: l10n.dr6DayListStart,
                onPressed: slot.onTap,
              ),
            ),
        ],
      ),
    );

    // The row is one node: the ordinal, the workout's name and facts, and
    // the state (the caller's label). The current row's Start is its own
    // button; the row's tap opens the day, as a grid circle does.
    return Semantics(
      key: slot.chipKey,
      container: true,
      button: slot.onTap != null && !_expanded,
      selected: _expanded,
      label: slot.semanticLabel,
      onTap: _expanded ? null : slot.onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
          onTap: _expanded ? null : slot.onTap,
          child: card,
        ),
      ),
    );
  }
}

/// The current day's ring (p043): the day's share done, «0%» inside.
class _DayRing extends StatelessWidget {
  const _DayRing({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final size = AzmScale.of(context).dp(_ringSize);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: percent / 100,
              strokeWidth: 4,
              backgroundColor: surfaces.track,
              valueColor: const AlwaysStoppedAnimation<Color>(AzmTokens.action),
            ),
          ),
          Text(
            l10n.rp2PlanPercent(percent),
            textDirection: TextDirection.ltr,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// The week of day [ordinal] (§E.1): 1 for days 1–7.
int ordinalWeek(int ordinal) => (ordinal - 1) ~/ 7 + 1;

/// The place of day [ordinal] in its week, 1–7.
int ordinalPosition(int ordinal) => (ordinal - 1) % 7 + 1;
