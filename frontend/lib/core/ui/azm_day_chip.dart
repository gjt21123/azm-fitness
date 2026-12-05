import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// Where a day stands, which fixes how an [AzmDayChip] draws it.
enum AzmDayState {
  /// A day already gone without a workout: the number in the text colour.
  past,

  /// Today: the number in white on the solid blue circle (d063 "20").
  today,

  /// A day with a workout: a white check on the blue circle (d096).
  done,

  /// A day still to come: the number in the tertiary grey (d063, d096).
  upcoming,
}

/// The weekly-goal and history day (d063, d096): a 38 dp circle with the
/// day number in the bold figures (17). [showPointer] adds the small
/// triangle under today (d063's history strip). For the 28-day plan's
/// circles use [AzmPlanDayChip].
///
/// [semanticLabel] names the day for screen readers ("Tuesday 20, done");
/// the chip is one node, selected when it is today. Tappable when [onTap]
/// is set, with a 48 dp target around the 38 dp circle.
class AzmDayChip extends StatelessWidget {
  const AzmDayChip({
    required this.day,
    required this.state,
    required this.semanticLabel,
    super.key,
    this.showPointer = false,
    this.onTap,
    this.ringToday = false,
  });

  final int day;
  final AzmDayState state;
  final String semanticLabel;
  final bool showPointer;
  final VoidCallback? onTap;

  /// 1.8.0 (`p002`, RP2b): today is the accent figure inside the light
  /// ring on the card, as [AzmPlanDayChip]'s current day, instead of the
  /// solid circle.
  final bool ringToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final ring = ringToday && state == AzmDayState.today;
    final filled =
        (state == AzmDayState.today && !ring) || state == AzmDayState.done;
    final figures = theme.textTheme.displaySmall?.copyWith(
      fontSize: AzmTokens.textSizeOption,
      color: switch (state) {
        AzmDayState.today when ring => surfaces.accent,
        AzmDayState.today || AzmDayState.done => AzmTokens.surface,
        AzmDayState.past => theme.colorScheme.onSurface,
        AzmDayState.upcoming => surfaces.tertiaryText,
      },
    );
    final circle = Container(
      width: AzmTokens.dayChipSize,
      height: AzmTokens.dayChipSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? AzmTokens.action : (ring ? surfaces.card : null),
        border: ring
            ? Border.all(color: AzmTokens.primaryTint, width: 2)
            : null,
      ),
      child: state == AzmDayState.done
          ? const Icon(Icons.check, color: AzmTokens.surface, size: 22)
          : Text('$day', style: figures),
    );
    return Semantics(
      container: true,
      selected: state == AzmDayState.today,
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: AzmTokens.minTapTarget / 2,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AzmTokens.minTapTarget,
            minHeight: AzmTokens.minTapTarget,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              circle,
              if (showPointer) ...<Widget>[
                const SizedBox(height: 4),
                const CustomPaint(
                  size: Size(12, 7),
                  painter: _PointerPainter(AzmTokens.action),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Where a plan day stands.
enum AzmPlanDayState {
  /// Not reached yet: the grey number on the grey circle (d097).
  locked,

  /// The day to do next: the blue number on white inside the light-blue
  /// ring (d097 "1").
  current,

  /// Done: a white check on the blue circle.
  done,
}

/// The 28-day plan's day (d097): a 35 dp circle. Same semantics rules as
/// [AzmDayChip]; selected when it is the current day.
class AzmPlanDayChip extends StatelessWidget {
  const AzmPlanDayChip({
    required this.day,
    required this.state,
    required this.semanticLabel,
    super.key,
    this.onTap,
  });

  final int day;
  final AzmPlanDayState state;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final figures = theme.textTheme.displaySmall?.copyWith(
      fontSize: AzmTokens.textSizeOption,
      fontWeight: FontWeight.w500,
      color: state == AzmPlanDayState.current
          ? surfaces.accent
          : surfaces.chipText,
    );
    final decoration = switch (state) {
      AzmPlanDayState.locked => BoxDecoration(
        shape: BoxShape.circle,
        color: surfaces.chipFill,
      ),
      AzmPlanDayState.current => BoxDecoration(
        shape: BoxShape.circle,
        color: surfaces.card,
        border: Border.all(color: AzmTokens.primaryTint, width: 2),
      ),
      AzmPlanDayState.done => const BoxDecoration(
        shape: BoxShape.circle,
        color: AzmTokens.action,
      ),
    };
    return Semantics(
      container: true,
      selected: state == AzmPlanDayState.current,
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: AzmTokens.minTapTarget / 2,
        child: SizedBox(
          width: AzmTokens.minTapTarget,
          height: AzmTokens.minTapTarget,
          child: Center(
            child: Container(
              width: AzmTokens.planDayChipSize,
              height: AzmTokens.planDayChipSize,
              alignment: Alignment.center,
              decoration: decoration,
              child: state == AzmPlanDayState.done
                  ? const Icon(Icons.check, color: AzmTokens.surface, size: 20)
                  : Text('$day', style: figures),
            ),
          ),
        ),
      ),
    );
  }
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter(this.color);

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
  bool shouldRepaint(_PointerPainter oldDelegate) => oldDelegate.color != color;
}
