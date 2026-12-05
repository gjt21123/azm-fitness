import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../profile/application/device_profile.dart';

/// The reference onboarding's option card (d005, d006, d008, d009): white,
/// a 1 dp outline, radius 12; selected, the left-to-right blue gradient
/// with white bold text. [height] is a floor so 200 % text grows the card.
///
/// Announced as a selectable button with its selected state.
class OnboardingOptionCard extends StatelessWidget {
  const OnboardingOptionCard({
    required this.selected,
    required this.onTap,
    required this.child,
    super.key,
    this.height = 52,
    this.padding = const EdgeInsetsDirectional.only(start: 21, end: 12),
    this.semanticLabel,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double height;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  static const double radius = AzmTokens.radiusCard;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: selected
          ? BorderSide.none
          : BorderSide(
              color: Theme.of(context).brightness == Brightness.dark
                  ? surfaces.cardBorder
                  : AzmTokens.outline,
            ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: Material(
        shape: shape,
        clipBehavior: Clip.antiAlias,
        color: selected ? null : surfaces.card,
        child: Ink(
          decoration: selected
              ? const BoxDecoration(gradient: AzmTokens.primaryGradient)
              : null,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: padding,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: selected
                        ? AzmTokens.surface
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: selected ? AzmTokens.surface : surfaces.accent,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: 1,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// AZM's decorative option glyph; the option label supplies its semantics.
/// Level/activity use [tinted] to reduce visual weight without fading the
/// glyph. Weekly-goal labels retain the original solid treatment (d010).
class AzmOptionGlyph extends StatelessWidget {
  const AzmOptionGlyph({
    required this.icon,
    required this.hue,
    super.key,
    this.size = 36,
    this.selected = false,
    this.tinted = false,
  });

  final IconData icon;
  final Color hue;
  final double size;
  final bool tinted;

  /// Opaque wash keeps contrast independent of the card underneath.
  Color get discColor => tinted
      ? Color.alphaBlend(hue.withValues(alpha: 0.10), AzmTokens.surface)
      : hue;

  // Preserve the original 4.5:1 floor against the lighter wash, including
  // the weakest option hue, without lowering the glyph's opacity.
  Color get glyphColor => tinted
      ? Color.lerp(hue, const Color(0xFF000000), 0.12)!
      : AzmTokens.surface;

  /// On the selected gradient card: a white ring separates the disc.
  final bool selected;

  /// Hues by meaning, from [AzmTokens.programGradients] and the level
  /// tokens.
  static Color get green => AzmTokens.programGradients[4].colors.first;
  static Color get amber => AzmTokens.levelIntermediate;
  static Color get red => AzmTokens.levelAdvanced;
  static Color get purple => AzmTokens.programGradients[1].colors.first;
  static Color get teal => AzmTokens.programGradients[2].colors.first;
  static Color get rose => AzmTokens.programGradients[3].colors.first;
  static Color get orange => AzmTokens.programGradients[5].colors.first;
  static Color get blue => AzmTokens.programGradients[7].colors.first;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: discColor,
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: AzmTokens.surface, width: 1.5)
              : null,
        ),
        child: Icon(icon, size: size * 0.58, color: glyphColor),
      ),
    );
  }
}

/// AZM's own body figure (the reference's photo slot in d002/d005 is a
/// photograph we never copy, D-043): a flat silhouette drawn from rounded
/// shapes in a 177.5 × 431 dp box, the reference figure's box.
class AzmBodyFigure extends StatelessWidget {
  const AzmBodyFigure({
    required this.gender,
    required this.color,
    super.key,
    this.width = 177.5,
    this.height = 431,
  });

  final AzmGender gender;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, height),
        painter: _BodyFigurePainter(gender: gender, color: color),
      ),
    );
  }
}

class _BodyFigurePainter extends CustomPainter {
  const _BodyFigurePainter({required this.gender, required this.color});

  final AzmGender gender;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = color;
    final female = gender == AzmGender.female;
    final cx = w / 2;
    // Head.
    canvas.drawCircle(Offset(cx, h * 0.075), h * 0.05, paint);
    // Neck.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.135),
          width: w * 0.12,
          height: h * 0.04,
        ),
        const Radius.circular(4),
      ),
      paint,
    );
    // Torso: shoulders to hips.
    final shoulder = female ? w * 0.27 : w * 0.33;
    final waist = female ? w * 0.17 : w * 0.24;
    final hip = female ? w * 0.27 : w * 0.25;
    final torso = Path()
      ..moveTo(cx - shoulder, h * 0.17)
      ..quadraticBezierTo(cx, h * 0.15, cx + shoulder, h * 0.17)
      ..lineTo(cx + waist, h * 0.38)
      ..lineTo(cx + hip, h * 0.5)
      ..lineTo(cx - hip, h * 0.5)
      ..lineTo(cx - waist, h * 0.38)
      ..close();
    canvas.drawPath(torso, paint);
    // Arms, slightly apart from the torso.
    for (final side in <double>[-1, 1]) {
      final arm = Path()
        ..moveTo(cx + side * shoulder, h * 0.17)
        ..lineTo(cx + side * (shoulder + w * 0.1), h * 0.2)
        ..lineTo(cx + side * (shoulder + w * 0.12), h * 0.46)
        ..lineTo(cx + side * (shoulder + w * 0.04), h * 0.46)
        ..lineTo(cx + side * (shoulder - w * 0.02), h * 0.24)
        ..close();
      canvas.drawPath(arm, paint);
      // Leg.
      final leg = Path()
        ..moveTo(cx + side * w * 0.015, h * 0.5)
        ..lineTo(cx + side * hip, h * 0.5)
        ..lineTo(cx + side * (hip - w * 0.06), h * 0.95)
        ..lineTo(cx + side * w * 0.05, h * 0.95)
        ..close();
      canvas.drawPath(leg, paint);
    }
  }

  @override
  bool shouldRepaint(_BodyFigurePainter oldDelegate) =>
      oldDelegate.gender != gender || oldDelegate.color != color;
}

/// The focus-area step's body (d005): five option cards 181 × 52 dp, 71 dp
/// apart, on the start side, AZM's figure on the end side, and a grey
/// connector from each card but "Full body" to a dot on the figure (white
/// ring when its card is selected). Laid out at the reference's 411 × 431
/// dp and scaled down on narrower screens; mirrored in RTL.
class OnboardingFocusAreaBoard extends StatelessWidget {
  const OnboardingFocusAreaBoard({
    required this.labels,
    required this.selected,
    required this.onToggle,
    required this.gender,
    super.key,
  });

  /// One label per [AzmFocusArea], in its order.
  final Map<AzmFocusArea, String> labels;
  final Set<AzmFocusArea> selected;
  final ValueChanged<AzmFocusArea> onToggle;
  final AzmGender gender;

  static const double boardWidth = 411.4;
  static const double boardHeight = 431.2;
  static const double cardStart = 14.9;
  static const double cardWidth = 181;
  static const double cardHeight = 51.8;

  /// Card tops relative to the board (d005 `tv_*`: 269.7 … 554.3 − 241.5).
  static const List<double> cardTops = <double>[
    28.2,
    99.5,
    170.7,
    241.5,
    312.8,
  ];
  static const double figureLeft = 229.7;
  static const double figureWidth = 177.5;

  /// Dot positions on the board (d005 `line_*_male` ends), LTR.
  static const Map<AzmFocusArea, Offset> dots = <AzmFocusArea, Offset>{
    AzmFocusArea.arm: Offset(285.7, 125),
    AzmFocusArea.chest: Offset(320, 134.1),
    AzmFocusArea.abs: Offset(339, 193.5),
    AzmFocusArea.leg: Offset(289.5, 338.3),
  };

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final surfaces = context.azmSurfaces;
    double x(double ltr, [double width = 0]) =>
        rtl ? boardWidth - ltr - width : ltr;

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: boardWidth,
        height: boardHeight,
        child: Stack(
          children: <Widget>[
            Positioned(
              left: x(figureLeft, figureWidth),
              top: 0,
              child: AzmBodyFigure(
                gender: gender,
                color: Theme.of(context).brightness == Brightness.dark
                    ? AzmTokens.inkControl
                    : AzmTokens.charcoal,
              ),
            ),
            Positioned.fill(
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _ConnectorPainter(
                    rtl: rtl,
                    selected: selected,
                    line: surfaces.mutedText,
                  ),
                ),
              ),
            ),
            for (final area in AzmFocusArea.values)
              Positioned(
                left: x(cardStart, cardWidth),
                top: cardTops[area.index],
                width: cardWidth,
                height: cardHeight,
                child: OnboardingOptionCard(
                  key: Key('onboarding-focus-${area.name}'),
                  selected: selected.contains(area),
                  onTap: () => onToggle(area),
                  child: Text(
                    labels[area]!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: selected.contains(area) ? AzmTokens.surface : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ConnectorPainter extends CustomPainter {
  const _ConnectorPainter({
    required this.rtl,
    required this.selected,
    required this.line,
  });

  final bool rtl;
  final Set<AzmFocusArea> selected;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double ltr) => rtl ? size.width - ltr : ltr;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const cardEnd =
        OnboardingFocusAreaBoard.cardStart + OnboardingFocusAreaBoard.cardWidth;
    for (final entry in OnboardingFocusAreaBoard.dots.entries) {
      final cardY =
          OnboardingFocusAreaBoard.cardTops[entry.key.index] +
          OnboardingFocusAreaBoard.cardHeight / 2;
      final dot = entry.value;
      final path = Path()..moveTo(x(cardEnd), cardY);
      if ((dot.dy - cardY).abs() < 2) {
        path.lineTo(x(dot.dx), dot.dy);
      } else {
        // An elbow: along the card's line, then up to the dot (d005).
        path
          ..lineTo(x(dot.dx - 6), cardY)
          ..quadraticBezierTo(x(dot.dx), cardY, x(dot.dx), cardY - 6)
          ..lineTo(x(dot.dx), dot.dy);
      }
      canvas.drawPath(path, stroke);
      final on = selected.contains(entry.key);
      canvas.drawCircle(
        Offset(x(dot.dx), dot.dy),
        4,
        Paint()..color = on ? AzmTokens.surface : AzmTokens.charcoal,
      );
      canvas.drawCircle(
        Offset(x(dot.dx), dot.dy),
        4,
        Paint()
          ..color = on ? AzmTokens.charcoal : AzmTokens.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_ConnectorPainter oldDelegate) =>
      oldDelegate.rtl != rtl ||
      oldDelegate.selected != selected ||
      oldDelegate.line != line;
}

/// The kg/lb and cm/ft switch (d013): a 115 × 32 dp `surfaceVariant` track
/// with two 64 dp segments overlapping by 13 dp; the selected one is the
/// blue gradient pill with a white label, the other a grey label. Each
/// segment is a 48 dp-tall selectable button for screen readers.
class OnboardingUnitToggle extends StatelessWidget {
  const OnboardingUnitToggle({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AzmTokens.minTapTarget),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(minHeight: 32),
          decoration: BoxDecoration(
            color: surfaces.surfaceMuted,
            borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
          ),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var index = 0; index < labels.length; index++)
                  Semantics(
                    button: true,
                    selected: index == selectedIndex,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                      onTap: () => onSelected(index),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 57.5,
                          minHeight: 32,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: index == selectedIndex
                            ? const ShapeDecoration(
                                shape: StadiumBorder(),
                                gradient: AzmTokens.primaryGradient,
                              )
                            : null,
                        child: Text(
                          labels[index],
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: index == selectedIndex
                                    ? AzmTokens.surface
                                    : surfaces.mutedText,
                              ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The reference's ruler (d013, d015): ticks 8.5 dp apart, a labelled long
/// tick every [ticksPerLabel] ticks, the 1 dp blue indicator 75 dp tall in
/// the middle, the ends faded to the page. Dragging moves the scale under
/// the indicator by one [step] per tick; the value snaps to whole ticks.
///
/// Numbers run left to right in both directions (a number line, not text).
/// For screen readers it is one adjustable slider labelled [semanticLabel],
/// valued [semanticValue], stepping by [semanticStep].
class OnboardingRuler extends StatefulWidget {
  const OnboardingRuler({
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.ticksPerLabel,
    required this.labelFor,
    required this.onChanged,
    required this.semanticLabel,
    required this.semanticValue,
    required this.semanticStep,
    super.key,
  });

  final double value;
  final double min;
  final double max;
  final double step;
  final int ticksPerLabel;

  /// The label of the long tick at [value] (a multiple of
  /// `step × ticksPerLabel`).
  final String Function(double value) labelFor;
  final ValueChanged<double> onChanged;
  final String semanticLabel;
  final String Function(double value) semanticValue;
  final double semanticStep;

  static const double tickSpacing = 8.5;
  static const double height = 64.4;

  @override
  State<OnboardingRuler> createState() => _OnboardingRulerState();
}

class _OnboardingRulerState extends State<OnboardingRuler> {
  double _drag = 0;

  double _snap(double value) {
    final ticks = ((value - widget.min) / widget.step).round();
    return (widget.min + ticks * widget.step).clamp(widget.min, widget.max);
  }

  void _onDrag(DragUpdateDetails details) {
    _drag += details.delta.dx;
    final ticks = (_drag / OnboardingRuler.tickSpacing).truncate();
    if (ticks == 0) return;
    _drag -= ticks * OnboardingRuler.tickSpacing;
    // Dragging the scale to the left brings larger numbers under the
    // indicator.
    final next = _snap(widget.value - ticks * widget.step);
    if (next != widget.value) widget.onChanged(next);
  }

  void _nudge(double delta) {
    final next = _snap(widget.value + delta);
    if (next != widget.value) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final up = math.min(widget.max, widget.value + widget.semanticStep);
    final down = math.max(widget.min, widget.value - widget.semanticStep);
    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: widget.semanticValue(widget.value),
      increasedValue: widget.semanticValue(up),
      decreasedValue: widget.semanticValue(down),
      onIncrease: () => _nudge(widget.semanticStep),
      onDecrease: () => _nudge(-widget.semanticStep),
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: _onDrag,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              height: OnboardingRuler.height + 10,
              width: double.infinity,
              child: CustomPaint(
                painter: _RulerPainter(
                  value: widget.value,
                  min: widget.min,
                  max: widget.max,
                  step: widget.step,
                  ticksPerLabel: widget.ticksPerLabel,
                  labelFor: widget.labelFor,
                  tick: surfaces.cardBorder,
                  longTick: AzmTokens.chevron,
                  label: surfaces.mutedText,
                  indicator: surfaces.accent,
                  fade: surfaces.card,
                  labelStyle: Theme.of(context).textTheme.bodyLarge!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.ticksPerLabel,
    required this.labelFor,
    required this.tick,
    required this.longTick,
    required this.label,
    required this.indicator,
    required this.fade,
    required this.labelStyle,
  });

  final double value;
  final double min;
  final double max;
  final double step;
  final int ticksPerLabel;
  final String Function(double value) labelFor;
  final Color tick;
  final Color longTick;
  final Color label;
  final Color indicator;
  final Color fade;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = OnboardingRuler.tickSpacing;
    final centre = size.width / 2;
    final bottom = size.height;
    final currentTick = (value - min) / step;
    final visible = (size.width / 2 / spacing).ceil() + 1;
    final first = math.max(0, currentTick.floor() - visible);
    final last = math.min(
      ((max - min) / step).round(),
      currentTick.ceil() + visible,
    );
    for (var index = first; index <= last; index++) {
      final dx = centre + (index - currentTick) * spacing;
      final isLong = index % ticksPerLabel == 0;
      final paint = Paint()
        ..color = isLong ? longTick : tick
        ..strokeWidth = isLong ? 2 : 1.5;
      canvas.drawLine(
        Offset(dx, bottom - (isLong ? 30 : 20)),
        Offset(dx, bottom),
        paint,
      );
      if (isLong) {
        final painter = TextPainter(
          text: TextSpan(
            text: labelFor(min + index * step),
            style: labelStyle.copyWith(color: label),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(
          canvas,
          Offset(dx - painter.width / 2, bottom - 38 - painter.height),
        );
      }
    }
    // The faded ends (64 dp each, d013).
    for (final start in <bool>[true, false]) {
      final rect = start
          ? Rect.fromLTWH(0, 0, 64, size.height)
          : Rect.fromLTWH(size.width - 64, 0, 64, size.height);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: start ? Alignment.centerLeft : Alignment.centerRight,
            end: start ? Alignment.centerRight : Alignment.centerLeft,
            colors: <Color>[fade, fade.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }
    canvas.drawLine(
      Offset(centre, 0),
      Offset(centre, bottom),
      Paint()
        ..color = indicator
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.min != min ||
      oldDelegate.step != step ||
      oldDelegate.tick != tick ||
      oldDelegate.indicator != indicator ||
      oldDelegate.fade != fade;
}

/// The first-day-of-week sheet (d011): a white sheet (top radius 18), an
/// icon and the title, a wheel of the seven days with the selected row on a
/// `surfaceVariant` pill (273 × 48 dp), then "Cancel" (grey pill) and
/// "Save" (gradient pill) side by side, 60 dp tall. Returns the chosen
/// weekday (`DateTime.monday` … `DateTime.sunday`) or null.
Future<int?> showFirstDayOfWeekSheet({
  required BuildContext context,
  required String title,
  required String cancelLabel,
  required String saveLabel,
  required int initialWeekday,
  required List<int> weekdays,
  required String Function(int weekday) dayName,
}) {
  return showModalBottomSheet<int>(
    context: context,
    // Its natural height (d011: 378 dp) can exceed the default 9/16 cap on
    // a short screen or at 200 % text; the content scrolls past that.
    isScrollControlled: true,
    backgroundColor: context.azmSurfaces.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzmTokens.radiusCardLarge),
      ),
    ),
    builder: (context) => _FirstDaySheet(
      title: title,
      cancelLabel: cancelLabel,
      saveLabel: saveLabel,
      initialWeekday: initialWeekday,
      weekdays: weekdays,
      dayName: dayName,
    ),
  );
}

class _FirstDaySheet extends StatefulWidget {
  const _FirstDaySheet({
    required this.title,
    required this.cancelLabel,
    required this.saveLabel,
    required this.initialWeekday,
    required this.weekdays,
    required this.dayName,
  });

  final String title;
  final String cancelLabel;
  final String saveLabel;
  final int initialWeekday;
  final List<int> weekdays;
  final String Function(int weekday) dayName;

  @override
  State<_FirstDaySheet> createState() => _FirstDaySheetState();
}

class _FirstDaySheetState extends State<_FirstDaySheet> {
  late int _selected = widget.initialWeekday;
  late final FixedExtentScrollController _controller =
      FixedExtentScrollController(
        initialItem: math.max(0, widget.weekdays.indexOf(_selected)),
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(21, 35, 21, 21),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              header: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(Icons.calendar_month, color: surfaces.accent, size: 28),
                  const SizedBox(width: 13),
                  Flexible(
                    child: Text(widget.title, style: text.headlineSmall),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 37),
            SizedBox(
              width: 273,
              height: 145,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: surfaces.surfaceMuted,
                      borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                    ),
                  ),
                  ListWheelScrollView.useDelegate(
                    key: const Key('onboarding-first-day-wheel'),
                    controller: _controller,
                    itemExtent: 48,
                    physics: const FixedExtentScrollPhysics(),
                    onSelectedItemChanged: (index) =>
                        setState(() => _selected = widget.weekdays[index]),
                    childDelegate: ListWheelChildBuilderDelegate(
                      childCount: widget.weekdays.length,
                      builder: (context, index) {
                        final weekday = widget.weekdays[index];
                        return Semantics(
                          button: true,
                          selected: weekday == _selected,
                          child: GestureDetector(
                            onTap: () => _controller.animateToItem(
                              index,
                              duration: AzmTokens.shortMotion,
                              curve: Curves.easeOut,
                            ),
                            child: Center(
                              child: Text(
                                widget.dayName(weekday),
                                style: text.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: weekday == _selected
                                      ? null
                                      : surfaces.mutedText,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 42),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton(
                    key: const Key('onboarding-first-day-cancel'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, AzmTokens.buttonHeightLarge),
                      backgroundColor: surfaces.surfaceMuted,
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      textStyle: text.titleLarge,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(widget.cancelLabel),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FilledButton(
                    key: const Key('onboarding-first-day-save'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, AzmTokens.buttonHeightLarge),
                      backgroundColor: Colors.transparent,
                      foregroundColor: AzmTokens.surface,
                      textStyle: text.titleLarge,
                      backgroundBuilder: (context, states, child) =>
                          DecoratedBox(
                            decoration: const ShapeDecoration(
                              shape: StadiumBorder(),
                              gradient: AzmTokens.primaryGradient,
                            ),
                            child: child,
                          ),
                    ),
                    onPressed: () => Navigator.of(context).pop(_selected),
                    child: Text(widget.saveLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
