import 'package:flutter/material.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_day_chip.dart';

// ---------------------------------------------------------------------------
// RP2 (D-043): the pieces the reference's Home weekly goal (d096), 28-day plan
// (d097) and adjust flow (d103, d107) share. Geometry from the `ui/` dumps
// (dp = px × 160 / 420); recorded in UI_CONTRACT.md "Home, programme plan and
// adjust plan (RP2)". The reference's coach photo is never copied: AZM draws
// its own coach glyph in the same 72/75 dp slot (about 45 dp inside the
// plan bubble, DR3).
// ---------------------------------------------------------------------------

/// The coach in a circle (d096/d097 72 dp, d103/d107 75 dp): AZM's own
/// glyph on the plan-day grey, decorative (the message beside it carries
/// the meaning).
class AzmCoachAvatar extends StatelessWidget {
  const AzmCoachAvatar({super.key, this.size = 72, this.ringed = true});

  final double size;

  /// The card-coloured ring of the standalone avatar (d103/d107). DR3: the
  /// avatar inside [AzmCoachBubble] has none (p040).
  final bool ringed;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: surfaces.chipFill,
          border: ringed ? Border.all(color: surfaces.card, width: 3) : null,
        ),
        child: Icon(
          Icons.sports_gymnastics,
          size: size * 0.5,
          color: surfaces.accent,
        ),
      ),
    );
  }
}

/// The coach message (d096 inside the weekly-goal card, d097 under the
/// plan's hero): a `bubble` grey rounded box, the avatar at its start and
/// the message beside it. DR3 (PARITY-AUDIT-2 p040): the avatar is about
/// 45 dp, unringed and inset inside the bubble, not a 72 dp ringed circle
/// that fills the bubble's height. [notchStart] draws the small triangle on the
/// bubble's top edge, its tip [notchStart] dp from the start (d096 points
/// it at today's circle).
class AzmCoachBubble extends StatelessWidget {
  const AzmCoachBubble({required this.message, super.key, this.notchStart});

  final String message;
  final double? notchStart;

  /// p040's avatar: about 45 dp (from the 48 dp step, less the 4 dp one).
  static const double avatarSize = AzmTokens.spaceXxl - AzmTokens.spaceXs;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final bubble = Container(
      decoration: BoxDecoration(
        color: surfaces.bubble,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
      ),
      child: Row(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.all(AzmTokens.spaceSmMd),
            child: AzmCoachAvatar(
              key: Key('coach-bubble-avatar'),
              size: avatarSize,
              ringed: false,
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                0,
                AzmTokens.spaceSmMd,
                AzmTokens.spaceMd,
                AzmTokens.spaceSmMd,
              ),
              child: Text(
                message,
                key: const Key('coach-message'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ],
      ),
    );
    final notch = notchStart;
    if (notch == null) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 7,
          child: Stack(
            children: <Widget>[
              PositionedDirectional(
                start: notch - 6.5,
                top: 0,
                child: CustomPaint(
                  size: const Size(13, 7),
                  painter: _NotchPainter(surfaces.bubble),
                ),
              ),
            ],
          ),
        ),
        bubble,
      ],
    );
  }
}

class _NotchPainter extends CustomPainter {
  const _NotchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_NotchPainter oldDelegate) => oldDelegate.color != color;
}

/// One plan slot of a week (d097) or one row of a day list (DR6, p043): a
/// training day, or a numbered rest day (a slot without a `program_days`
/// row, CNT1-D03; RFC-0011 §E.2).
class PlanSlot {
  const PlanSlot.day({
    required this.day,
    required this.state,
    required this.semanticLabel,
    this.onTap,
    this.chipKey,
    this.seconds,
  }) : isRest = false,
       passed = false;

  /// [passed]: every workout day before it is done (§E.2). A rest day is
  /// behind the user then, never "done" (§E.4).
  const PlanSlot.rest({
    required this.day,
    required this.semanticLabel,
    this.passed = false,
  }) : isRest = true,
       state = AzmPlanDayState.locked,
       onTap = null,
       chipKey = null,
       seconds = null;

  /// The number the grid prints: the slot's place in its week (1–7).
  final int day;
  final bool isRest;
  final bool passed;
  final AzmPlanDayState state;
  final String semanticLabel;
  final VoidCallback? onTap;
  final Key? chipKey;

  /// The day's estimated time, for the day list's `m:ss` (DR6).
  final int? seconds;
}

/// A week of the plan (d097): the 21 dp week badge with its label and the
/// current week’s numbered day counter, the timeline line down the start, and the white
/// card of seven days (4 + 3) with chevrons between them and the week's
/// trophy in the eighth place.
///
/// [reached] colours the badge, the label and the line blue (the current
/// week and those before it); later weeks are grey with a dashed line.
class PlanWeekBlock extends StatelessWidget {
  const PlanWeekBlock({
    required this.week,
    required this.slots,
    required this.currentSlot,
    required this.reached,
    required this.trophyEarned,
    super.key,
  });

  final int week;
  final List<PlanSlot> slots;

  /// One-based position in this week, only when it contains the frontier.
  final int? currentSlot;
  final bool reached;
  final bool trophyEarned;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final tone = reached ? AzmTokens.action : surfaces.chipText;
    final badgeFill = reached ? AzmTokens.action : surfaces.chipFill;

    Widget cell(PlanSlot slot) => slot.isRest
        ? _RestDay(slot: slot)
        : AzmPlanDayChip(
            key: slot.chipKey,
            day: slot.day,
            state: slot.state,
            semanticLabel: slot.semanticLabel,
            onTap: slot.onTap,
          );

    Widget chevron() => Flexible(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Icon(Icons.chevron_right, size: 24, color: AzmTokens.chevron),
        ),
      ),
    );

    List<Widget> row(List<Widget> cells) {
      final children = <Widget>[];
      for (var i = 0; i < cells.length; i++) {
        if (i > 0) children.add(chevron());
        children.add(cells[i]);
      }
      return children;
    }

    final firstRow = <Widget>[for (final slot in slots.take(4)) cell(slot)];
    final secondRow = <Widget>[
      for (final slot in slots.skip(4).take(3)) cell(slot),
      _Trophy(week: week, earned: trophyEarned),
    ];

    return Column(
      key: Key('plan-week-$week'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: badgeFill,
                  ),
                  child: const Icon(
                    Icons.bolt,
                    size: 15,
                    color: AzmTokens.surface,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  l10n.scheduleWeek(week),
                  style: theme.textTheme.titleSmall?.copyWith(color: tone),
                ),
              ),
              if (currentSlot case final day?)
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '$day',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: AzmTokens.action,
                        ),
                      ),
                      TextSpan(
                        text: '/${slots.length}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  key: Key('plan-week-$week-progress'),
                  semanticsLabel: l10n.planCurrentWeekSlot(day, slots.length),
                )
              else if (slots.any((slot) => !slot.isRest))
                // p040/p041 week headers retain the same vertical pitch.
                ExcludeSemantics(
                  child: Text('\u200B', style: theme.textTheme.titleLarge),
                ),
            ],
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 21,
                child: Center(
                  child: CustomPaint(
                    size: const Size(2, double.infinity),
                    painter: _TimelinePainter(
                      color: reached ? AzmTokens.action : AzmTokens.chevron,
                      dashed: !reached,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(
                    top: 6,
                    bottom: AzmTokens.spaceSmMd,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: AzmTokens.spaceSmMd,
                  ),
                  decoration: BoxDecoration(
                    color: surfaces.card,
                    border: Border.all(color: surfaces.cardEdge),
                    borderRadius: BorderRadius.circular(
                      AzmTokens.radiusCardLarge,
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(children: row(firstRow)),
                      const SizedBox(height: AzmTokens.spaceXs),
                      Row(children: row(secondRow)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// DR6 (RFC-0011 §E.2, D-060 Q5): a rest slot is a numbered day like the
/// others (p040 numbers all seven), drawn as a locked circle with its
/// number and a small cup on its bottom-end edge; the bed icon is gone.
class _RestDay extends StatelessWidget {
  const _RestDay({required this.slot});

  final PlanSlot slot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Semantics(
      container: true,
      label: slot.semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        key: Key('plan-rest-day-${slot.day}'),
        width: AzmTokens.minTapTarget,
        height: AzmTokens.minTapTarget,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: <Widget>[
            Container(
              width: AzmTokens.planDayChipSize,
              height: AzmTokens.planDayChipSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: surfaces.chipFill,
              ),
              child: Text(
                '${slot.day}',
                style: theme.textTheme.displaySmall?.copyWith(
                  fontSize: AzmTokens.textSizeOption,
                  fontWeight: FontWeight.w500,
                  color: surfaces.chipText,
                ),
              ),
            ),
            PositionedDirectional(
              end: 2,
              bottom: 2,
              child: Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: surfaces.card,
                  border: Border.all(color: surfaces.chipFill),
                ),
                child: Icon(
                  Icons.coffee_outlined,
                  size: 11,
                  color: surfaces.chipText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The week's trophy (d097, 32 × 38 dp in the eighth place) with the week
/// number on its cup: grey until every training day of the week is done,
/// then the reference's rating gold.
class _Trophy extends StatelessWidget {
  const _Trophy({required this.week, required this.earned});

  final int week;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final color = earned ? AzmTokens.rating : AzmTokens.chevron;
    return Semantics(
      key: Key('plan-trophy-$week'),
      container: true,
      label: earned
          ? l10n.rp2PlanTrophyEarned(week)
          : l10n.rp2PlanTrophyLocked(week),
      excludeSemantics: true,
      child: SizedBox(
        width: AzmTokens.minTapTarget,
        height: AzmTokens.minTapTarget,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Icon(Icons.emoji_events, size: 38, color: color),
            Positioned(
              top: 9,
              child: Text(
                '$week',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AzmTokens.surface,
                  fontSize: 11,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter({required this.color, required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    final x = size.width / 2;
    if (!dashed) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      return;
    }
    const dash = 4.0;
    const gap = 4.0;
    for (var y = 0.0; y < size.height; y += dash + gap) {
      canvas.drawLine(Offset(x, y), Offset(x, y + dash), paint);
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dashed != dashed;
}
