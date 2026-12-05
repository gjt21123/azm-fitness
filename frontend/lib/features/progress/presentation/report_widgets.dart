import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/unit_system.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/profile.dart';
import '../../../core/ui/azm_day_chip.dart';
import '../application/body_metrics.dart';
import '../application/report_math.dart';
import '../../workout/domain/body_metrics.dart' show BmiBand, BmiScaleGeometry;

// ---------------------------------------------------------------------------
// RP4 (D-043): the Report's drawn parts, measured from d063/d064's dumps
// (dp = px × 160 / 420): the week strip, the weight chart and the BMI scale.
// ---------------------------------------------------------------------------

/// Latin digits in both locales, like every figure the app prints
/// (`program_dates.dart`); the order and month names are the locale's.
String _tag(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

String _latin(DateFormat format, DateTime date) =>
    (format..useNativeDigits = false).format(date);

/// "Oct 20" / "20 أكتوبر".
String formatShortDate(BuildContext context, DateTime date) =>
    _latin(DateFormat.MMMd(_tag(context)), date);

/// "Oct 20, 2026" / "20 أكتوبر 2026".
String formatDateWithYear(BuildContext context, DateTime date) =>
    _latin(DateFormat.yMMMd(_tag(context)), date);

/// "Oct 20, 11:34 AM" (d060) / "20 أكتوبر، 11:34 ص".
String formatDateTime(BuildContext context, DateTime date) {
  final arabic = Localizations.localeOf(context).languageCode == 'ar';
  return '${formatShortDate(context, date)}${arabic ? '، ' : ', '}'
      '${_latin(DateFormat.jm(_tag(context)), date)}';
}

/// "Tuesday 20 October" for screen readers.
String formatWeekdayLong(BuildContext context, DateTime date) =>
    _latin(DateFormat.MMMMEEEEd(_tag(context)), date);

/// The short weekday ("Sun", «أحد»), as 1.8.0 prints over the Report's
/// week strip (p114, DR8) and History's month (p112; DR3). AZM's own short
/// names, from the .arb (`dr8WeekdayShort`), without the article.
String weekdayShort(BuildContext context, DateTime date) => AppL10n.of(context)
    .dr8WeekdayShort(
      const <String>[
        'mon',
        'tue',
        'wed',
        'thu',
        'fri',
        'sat',
        'sun',
      ][date.weekday - 1],
    );

/// A weight in the profile's unit, one decimal ("76.3").
String formatWeightNumber(double kg, UnitSystem system) {
  final value = system == UnitSystem.imperial ? UnitConversion.kgToLb(kg) : kg;
  return value.toStringAsFixed(1);
}

String weightUnitLabel(AppL10n l10n, UnitSystem system) =>
    system == UnitSystem.imperial ? l10n.rp4UnitLb : l10n.rp4UnitKg;

String formatHeight(AppL10n l10n, double cm, UnitSystem system) {
  if (system == UnitSystem.imperial) {
    final totalInches = (cm / 2.54).round();
    return l10n.rp4UnitFtIn(totalInches ~/ 12, totalInches % 12);
  }
  return '${cm.round()} ${l10n.rp4UnitCm}';
}

/// The week strip of the history card (d063): seven [AzmDayChip]s under
/// their weekday letters and a 0.4 dp rule, today blue with its pointer, a
/// day with a completed workout checked. A tap anywhere opens [onOpen]
/// (the full history), as in the reference; the strip is one button and
/// each day one read-only node for screen readers.
class ReportWeekStrip extends StatelessWidget {
  const ReportWeekStrip({
    required this.today,
    required this.firstWeekday,
    required this.doneDays,
    required this.onOpen,
    super.key,
  });

  final DateTime today;
  final int firstWeekday;
  final Set<DateTime> doneDays;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final start = weekStart(today, firstWeekday);
    final todayDate = dateOnly(today);
    final days = <DateTime>[
      for (var i = 0; i < 7; i++)
        DateTime(start.year, start.month, start.day + i),
    ];
    // DR8 (p114): short weekday names in the 14 sp caption size.
    final letters = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: surfaces.tertiaryText);
    // One button for the whole strip: seven 48 dp targets do not fit a
    // 360 dp phone, and the reference opens the history from any day.
    return Semantics(
      container: true,
      button: true,
      label: l10n.rp4AllRecords,
      onTap: onOpen,
      child: InkWell(
        key: const Key('report-week-strip'),
        onTap: onOpen,
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        child: Column(
          children: <Widget>[
            ExcludeSemantics(
              child: SizedBox(
                height: 33,
                child: Row(
                  children: <Widget>[
                    for (final day in days)
                      Expanded(
                        child: Center(
                          child: Text(
                            weekdayShort(context, day),
                            style: letters,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Row(
              children: <Widget>[
                for (final day in days)
                  Expanded(
                    // The numbers sit in fixed 38 dp circles (d063): their
                    // text scales to 130 % at most; the full date is in the
                    // semantics.
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: AzmDayChip(
                        key: Key(
                          'report-day-${day.year}-${day.month}-${day.day}',
                        ),
                        day: day.day,
                        state: day == todayDate
                            ? AzmDayState.today
                            : doneDays.contains(day)
                            ? AzmDayState.done
                            : day.isAfter(todayDate)
                            ? AzmDayState.upcoming
                            : AzmDayState.past,
                        showPointer: day == todayDate,
                        semanticLabel: day == todayDate
                            ? l10n.rp4DayToday(formatWeekdayLong(context, day))
                            : doneDays.contains(day)
                            ? l10n.rp4DayDone(formatWeekdayLong(context, day))
                            : formatWeekdayLong(context, day),
                      ),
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

/// The first of the weight chart's seven days. PF7 (BOD1a-F02, DOC9-F03;
/// D-054, RFC-0007 A1 §3): the days are centred on [today], today ±3, as
/// the reference's p115 (20–26 around the 23rd).
DateTime weightChartStart(DateTime today) {
  final centre = dateOnly(today);
  return DateTime(centre.year, centre.month, centre.day - 3);
}

/// The weight chart (d063/d064): six dashed gridlines with their values at
/// the start, seven days centred on today ([weightChartStart]) along the
/// bottom, the logged weights as blue rings joined by a line, and the
/// newest one labelled in a dark bubble. 180 dp tall. One semantics node
/// naming the series. With no weight (PF5, p115) it is the empty grid: 50
/// to 300 kg (100 to 600 lb) in six lines over the seven days.
class WeightChart extends StatelessWidget {
  const WeightChart({
    required this.entries,
    required this.today,
    required this.unitSystem,
    super.key,
  });

  final List<WeightEntry> entries;
  final DateTime today;
  final UnitSystem unitSystem;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final latest = entries.isEmpty ? null : entries.last;
    final start = weightChartStart(today);
    return Semantics(
      // BOD1a (RFC-0007 A1 §3): the empty grid is announced as such.
      label: latest == null
          ? l10n.bod1aWeightChartEmpty
          : l10n.rp4WeightChartSemantics(
              entries.length,
              '${formatWeightNumber(latest.kg, unitSystem)} '
              '${weightUnitLabel(l10n, unitSystem)}',
            ),
      excludeSemantics: true,
      child: SizedBox(
        key: const Key('report-weight-chart'),
        height: 180,
        width: double.infinity,
        child: CustomPaint(
          painter: _WeightChartPainter(
            points: <(DateTime, double)>[
              for (final entry in entries)
                (
                  dateOnly(entry.day),
                  unitSystem == UnitSystem.imperial
                      ? UnitConversion.kgToLb(entry.kg)
                      : entry.kg,
                ),
            ],
            start: start,
            labelStyle: theme.textTheme.bodySmall!.copyWith(
              color: surfaces.tertiaryText,
            ),
            bubbleStyle: theme.textTheme.labelMedium!.copyWith(
              color: AzmTokens.surface,
            ),
            dayLabels: <String>[
              for (var i = 0; i < 7; i++)
                '${DateTime(start.year, start.month, start.day + i).day}',
            ],
            emptyRange: unitSystem == UnitSystem.imperial
                ? (100.0, 100.0)
                : (50.0, 50.0),
            lineColor: AzmTokens.action,
            gridColor: surfaces.cardBorder,
            bubbleColor: AzmTokens.inkControl,
            textDirection: Directionality.of(context),
          ),
        ),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  _WeightChartPainter({
    required this.points,
    required this.start,
    required this.labelStyle,
    required this.bubbleStyle,
    required this.dayLabels,
    required this.emptyRange,
    required this.lineColor,
    required this.gridColor,
    required this.bubbleColor,
    required this.textDirection,
  });

  final List<(DateTime, double)> points;
  final DateTime start;
  final TextStyle labelStyle;
  final TextStyle bubbleStyle;
  final List<String> dayLabels;

  /// The lowest gridline and the step between gridlines with no points.
  final (double, double) emptyRange;
  final Color lineColor;
  final Color gridColor;
  final Color bubbleColor;
  final TextDirection textDirection;

  static const double _axisWidth = 40;
  static const double _bottomAxis = 28;

  @override
  void paint(Canvas canvas, Size size) {
    final rtl = textDirection == TextDirection.rtl;
    // The value range: the logged values ± a step, six gridlines (d063:
    // 76–77.2 around one entry of 76.3, 0.2 apart).
    final values = points.map((point) => point.$2).toList();
    final double step;
    final double bottom;
    if (values.isEmpty) {
      (bottom, step) = emptyRange;
    } else {
      final low = values.reduce(math.min);
      final high = values.reduce(math.max);
      step = _niceStep(math.max(high - low, 1.0) / 4);
      bottom = (low / step).floor() * step - step;
    }
    final lines = 6;
    final top = bottom + step * (lines - 1);

    final plotTop = 8.0;
    final plotBottom = size.height - _bottomAxis;
    final plotStart = rtl ? 8.0 : _axisWidth;
    final plotEnd = rtl ? size.width - _axisWidth : size.width - 8;

    double yFor(double value) =>
        plotBottom - (value - bottom) / (top - bottom) * (plotBottom - plotTop);
    double xForIndex(double index) {
      final t = index / 6;
      final x = plotStart + (plotEnd - plotStart) * (0.06 + 0.88 * t);
      return rtl ? plotEnd + plotStart - x : x;
    }

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < lines; i++) {
      final value = bottom + step * i;
      final y = yFor(value);
      _dashed(canvas, Offset(plotStart, y), Offset(plotEnd, y), grid);
      final label = _text(_trim(value), labelStyle);
      final x = rtl
          ? size.width - _axisWidth + 6
          : _axisWidth - 6 - label.width;
      label.paint(canvas, Offset(x, y - label.height / 2));
    }
    for (var i = 0; i < 7; i++) {
      final label = _text(dayLabels[i], labelStyle);
      label.paint(
        canvas,
        Offset(xForIndex(i.toDouble()) - label.width / 2, plotBottom + 8),
      );
    }

    final visible = <Offset>[
      for (final (day, value) in points)
        if (!day.isBefore(start) && day.difference(start).inDays <= 6)
          Offset(
            xForIndex(day.difference(start).inDays.toDouble()),
            yFor(value),
          ),
    ];
    final line = Paint()
      ..color = lineColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < visible.length; i++) {
      canvas.drawLine(visible[i - 1], visible[i], line);
    }
    for (final point in visible) {
      canvas.drawCircle(point, 6, Paint()..color = AzmTokens.surface);
      canvas.drawCircle(point, 6, line);
      canvas.drawCircle(point, 2.5, Paint()..color = lineColor);
    }
    if (visible.isNotEmpty) {
      final last = visible.last;
      final label = _text(points.last.$2.toStringAsFixed(1), bubbleStyle);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(last.dx, last.dy - 24),
          width: label.width + 20,
          height: label.height + 10,
        ),
        const Radius.circular(AzmTokens.radiusPill),
      );
      canvas.drawRRect(rect, Paint()..color = bubbleColor);
      label.paint(
        canvas,
        Offset(
          rect.center.dx - label.width / 2,
          rect.center.dy - label.height / 2,
        ),
      );
    }
  }

  static double _niceStep(double raw) {
    for (final step in <double>[0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50]) {
      if (raw <= step) return step;
    }
    return 100;
  }

  static String _trim(double value) {
    final rounded = (value * 10).round() / 10;
    return rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1);
  }

  TextPainter _text(String value, TextStyle style) => TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  static void _dashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    const dash = 4.0;
    const gap = 4.0;
    final length = (to - from).distance;
    final direction = (to - from) / length;
    var travelled = 0.0;
    while (travelled < length) {
      final end = math.min(travelled + dash, length);
      canvas.drawLine(
        from + direction * travelled,
        from + direction * end,
        paint,
      );
      travelled = end + gap;
    }
  }

  @override
  bool shouldRepaint(_WeightChartPainter old) =>
      old.points != points ||
      old.start != start ||
      old.textDirection != textDirection ||
      old.emptyRange != emptyRange ||
      old.lineColor != lineColor;
}

/// The BMI scale (d064): six coloured bands 12 dp tall with 2 dp gaps, the
/// triangle pointer over the value, the WHO ticks under the band edges. It
/// reads left to right in both directions, like the reference's number
/// line (a scale of numbers, not text; RP4-D06).
class BmiScale extends StatelessWidget {
  const BmiScale({required this.bmi, super.key});

  /// Null draws the scale without its pointer (PF5, p115: no BMI yet).
  final double? bmi;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.bodySmall;
    // The ticks sit under fixed band edges: scaled to 130 % at most.
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              // CAL1: the same geometry as the result card's scale.
              final geometry = BmiScaleGeometry(width: width);
              final edges = geometry.starts;
              final bands = geometry.bandWidths;
              final value = bmi;
              final pointer = value == null ? null : geometry.markerX(value);
              return SizedBox(
                key: const Key('report-bmi-scale'),
                height: 50,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    if (pointer != null)
                      Positioned(
                        left: (pointer - 7).clamp(0, width - 14),
                        top: 0,
                        child: const CustomPaint(
                          size: Size(14, 8),
                          painter: _DownPointerPainter(AzmTokens.ink),
                        ),
                      ),
                    for (var i = 0; i < bands.length; i++)
                      Positioned(
                        left: edges[i],
                        top: 9,
                        width: bands[i],
                        height: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AzmTokens.bmiScale[i],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    for (var i = 0; i < BmiBand.ticks.length; i++)
                      Positioned(
                        // "16" starts at its edge: the first band is too
                        // narrow for two centred labels on a 360 dp phone.
                        left:
                            (i == 1
                                    ? geometry.tickX(i) + 2
                                    : geometry.tickX(i) - 16)
                                .clamp(0, width - 32),
                        top: 28,
                        width: 32,
                        child: Text(
                          _tick(BmiBand.ticks[i]),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          textAlign: i <= 1
                              ? TextAlign.left
                              : i == BmiBand.ticks.length - 1
                              ? TextAlign.right
                              : TextAlign.center,
                          style: labelStyle,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  static String _tick(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
}

class _DownPointerPainter extends CustomPainter {
  const _DownPointerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DownPointerPainter old) => old.color != color;
}

/// The BMI band's name (CAL1: [BmiBand] is the one classifier).
String bmiClassLabel(AppL10n l10n, BmiBand value) => switch (value) {
  BmiBand.severelyUnderweight => l10n.rp4BmiSeverelyUnderweight,
  BmiBand.underweight => l10n.rp4BmiUnderweight,
  BmiBand.healthy => l10n.rp4BmiHealthy,
  BmiBand.overweight => l10n.rp4BmiOverweight,
  BmiBand.obese => l10n.rp4BmiObese,
  BmiBand.severelyObese => l10n.rp4BmiSeverelyObese,
};
