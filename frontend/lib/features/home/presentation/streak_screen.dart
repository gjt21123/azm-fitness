import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_day_chip.dart';
import '../../programs/application/program_controller.dart';
import '../../programs/presentation/program_dates.dart';
import '../../programs/presentation/program_screens.dart' show scheduleGoDay;
import '../../progress/application/progress_controller.dart';
import '../../progress/application/report_math.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/presentation/workout_labels.dart' show formatIsoDate;
import '../../workout/presentation/workout_screens.dart';
import 'home_week.dart';

/// Opens the streak screen (`p011`) above the tab shell, as the reference
/// shows it without the bottom bar.
Future<void> openStreakScreen(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute<void>(builder: (_) => const StreakScreen()));

/// The streak screen (1.8.0 `p011`, dump `ui/p011-home-streak.xml`, dp =
/// px × 160 / 476): the back arrow, the large flame with the current count
/// in it (`metrics_current_streak()`), "Day streak", "Best: N days"
/// (`metrics_best_streak()`, BEP1c; the current count while it loads or
/// fails) between two laurel sprigs (PF4, AZM's own drawing), the white
/// week card (PF4: three-letter weekday names from AZM's strings, Arabic
/// included, over grey-filled day circles, today's name in blue, a done day
/// the blue check), the line under it and the pinned 60 dp "Start workout"
/// pill. Loading shows the flame without a number; a failed read
/// keeps the screen with a dash and the history's own figures.
class StreakScreen extends ConsumerWidget {
  const StreakScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final streak = ref.watch(currentStreakProvider);
    final history = homeHistory(ref);
    final days = homeCompletedDays(history);
    final today = dateOnly(ref.watch(todayProvider));
    final firstWeekday = ref.watch(homeFirstWeekdayProvider);
    final week = homeWeekDates(today, firstWeekday);
    final count = streak.valueOrNull?.streakDays;
    final doneToday =
        streak.valueOrNull?.completedToday ?? days.contains(today);
    final serverBest = ref.watch(bestStreakProvider).valueOrNull;
    final best = serverBest?.bestStreakDays ?? count ?? 0;
    final message = doneToday
        ? l10n.rp2bStreakDoneToday
        : (count ?? 0) > 0
        ? l10n.rp2bStreakGoing
        : l10n.rp2bStreakIdle;

    return Scaffold(
      key: const Key('home-streak-screen'),
      backgroundColor: surfaces.card,
      appBar: AppBar(backgroundColor: surfaces.card),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                children: <Widget>[
                  const SizedBox(height: AzmTokens.spaceLg),
                  _BigFlame(count: count, loading: streak.isLoading),
                  const SizedBox(height: AzmTokens.spaceMd),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.rp2bStreakTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const _Laurel(key: Key('home-streak-laurel-start')),
                      const SizedBox(width: AzmTokens.spaceSm),
                      Flexible(
                        child: Text(
                          l10n.rp2bStreakBest(best),
                          key: const Key('home-streak-best'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: surfaces.mutedText,
                          ),
                        ),
                      ),
                      const SizedBox(width: AzmTokens.spaceSm),
                      const _Laurel(
                        key: Key('home-streak-laurel-end'),
                        mirrored: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 46),
                  Container(
                    key: const Key('home-streak-week'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AzmTokens.spaceSm,
                      vertical: AzmTokens.spaceMd,
                    ),
                    decoration: BoxDecoration(
                      color: surfaces.card,
                      border: Border.all(color: AzmTokens.outline),
                      borderRadius: BorderRadius.circular(
                        AzmTokens.radiusCardLarge,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        for (final date in week)
                          Expanded(
                            child: Column(
                              children: <Widget>[
                                ExcludeSemantics(
                                  child: Text(
                                    // PF4: `intl` has no short Arabic
                                    // weekday, so the names are AZM's own.
                                    l10n.pf4WeekdayShort(
                                      _weekdayCode(date.weekday),
                                    ),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: date == today
                                          ? surfaces.accent
                                          : surfaces.mutedText,
                                      fontWeight: date == today
                                          ? FontWeight.w700
                                          : null,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: AzmTokens.spaceXs),
                                // PF4 (`p011`): every day not done is a
                                // grey-filled circle; a done day the blue
                                // check.
                                AzmPlanDayChip(
                                  key: Key(
                                    'home-streak-day-${formatIsoDate(date)}',
                                  ),
                                  day: date.day,
                                  state: days.contains(date)
                                      ? AzmPlanDayState.done
                                      : AzmPlanDayState.locked,
                                  semanticLabel: <String>[
                                    formatLongDate(context, date),
                                    if (days.contains(date))
                                      l10n.scheduleDayCompleted
                                    else if (date == today)
                                      l10n.scheduleDayToday,
                                  ].join(' · '),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceMd),
                  Text(
                    message,
                    key: const Key('home-streak-message'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 21),
              child: AzmPrimaryButton(
                key: const Key('home-streak-start'),
                minHeight: azmProminentButtonHeight,
                label: l10n.rp2bStreakStart,
                onPressed: () => _start(context, ref),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Start workout": the running workout, else the programme's day "Go"
  /// would open, else the free-workout list (no programme yet).
  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.of(context);
    final workout = ref.read(activeWorkoutControllerProvider);
    final schedule = ref.read(programScheduleProvider).valueOrNull;
    final day = schedule == null ? null : scheduleGoDay(schedule);
    Navigator.of(context).pop();
    if (workout != null && workout.isRunning) {
      router.go(workoutPlayerLocation);
    } else if (day != null) {
      router.go(workoutPreviewLocation(day.day.id));
    } else {
      router.goNamed(AzmRoutes.freeWorkoutsName);
    }
  }
}

/// The `select` value [AppL10n.pf4WeekdayShort] takes for [weekday].
String _weekdayCode(int weekday) => const <String>[
  'mon',
  'tue',
  'wed',
  'thu',
  'fri',
  'sat',
  'sun',
][weekday - 1];

/// PF4 (`p011`): a laurel sprig beside "Best": AZM's own drawing (a curved
/// stem with five leaves in the flame's warm tone), never the reference's
/// art. The end sprig is the start one mirrored; decorative.
class _Laurel extends StatelessWidget {
  const _Laurel({super.key, this.mirrored = false});

  final bool mirrored;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Transform.flip(
      flipX: mirrored != (Directionality.of(context) == TextDirection.rtl),
      child: CustomPaint(
        size: const Size(18, 28),
        // DR4 (p011): pale blue sprigs (decorative), not the flame red.
        painter: _LaurelPainter(AzmTokens.action.withValues(alpha: 0.3)),
      ),
    ),
  );
}

class _LaurelPainter extends CustomPainter {
  const _LaurelPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color;
    // The stem: a curve from the bottom centre up the outer side.
    final stem = Path()
      ..moveTo(size.width * 0.75, size.height)
      ..quadraticBezierTo(
        size.width * 0.05,
        size.height * 0.6,
        size.width * 0.6,
        size.height * 0.02,
      );
    canvas.drawPath(stem, stroke);
    // Five leaves along the stem, tilted outward.
    for (var i = 0; i < 5; i++) {
      final t = 0.12 + i * 0.19;
      final y = size.height * (1 - t);
      final x = size.width * (0.75 - 0.9 * t * (1 - t) * 1.6);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(-math.pi / 4)
        ..drawOval(
          Rect.fromCenter(center: const Offset(4, 0), width: 8, height: 3.6),
          fill,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_LaurelPainter oldDelegate) => oldDelegate.color != color;
}

/// DR4 (`p011`, dump `ui/p011-home-streak.xml`): the streak hero, a soft
/// drawn flame (AZM's own shape: a light coral tip into the streak red) with
/// the count as a large white numeral in its body (about 112 dp tall, as
/// the reference's text box). The Material glyph's inner cut-out hid the
/// digit (PAR2 p011). White on the red body is 3.4:1, above the 3:1 floor
/// for large text (D-050); the tip's lighter colour never sits under it.
class _BigFlame extends StatelessWidget {
  const _BigFlame({required this.count, required this.loading});

  final int? count;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return Semantics(
      label: count == null ? null : l10n.rp2bStreakTooltip(count!),
      excludeSemantics: true,
      child: SizedBox(
        height: 190,
        child: Center(
          child: SizedBox(
            width: 156,
            height: 190,
            child: CustomPaint(
              painter: const _FlamePainter(),
              child: Align(
                alignment: const Alignment(0, 0.55),
                child: loading
                    ? const SizedBox.shrink()
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          count == null ? '–' : '$count',
                          key: const Key('home-streak-count'),
                          textScaler: TextScaler.noScaling,
                          style: theme.textTheme.displayLarge?.copyWith(
                            color: AzmTokens.surface,
                            fontSize: 88,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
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

/// The streak flame's outline: a rounded body with a tip leaning to the
/// end and a small notch on the start side, filled from a light coral tip
/// into [AzmTokens.warning]. Not mirrored (a picture, MEDIA_SPEC §3.1).
class _FlamePainter extends CustomPainter {
  const _FlamePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0.52 * w, 0)
      ..cubicTo(0.64 * w, 0.17 * h, 0.97 * w, 0.33 * h, 0.97 * w, 0.62 * h)
      ..cubicTo(0.97 * w, 0.85 * h, 0.76 * w, h, 0.5 * w, h)
      ..cubicTo(0.24 * w, h, 0.03 * w, 0.85 * h, 0.03 * w, 0.62 * h)
      ..cubicTo(0.03 * w, 0.45 * h, 0.14 * w, 0.32 * h, 0.27 * w, 0.22 * h)
      ..cubicTo(0.29 * w, 0.31 * h, 0.35 * w, 0.37 * h, 0.41 * w, 0.39 * h)
      ..cubicTo(0.39 * w, 0.24 * h, 0.44 * w, 0.1 * h, 0.52 * w, 0)
      ..close();
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFFF7A1A4), AzmTokens.warning],
        stops: <double>[0, 0.45],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_FlamePainter oldDelegate) => false;
}
