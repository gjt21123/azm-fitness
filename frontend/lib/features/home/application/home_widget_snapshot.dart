import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../programs/application/program_controller.dart';
import '../../progress/application/progress_controller.dart';
import '../../progress/application/report_math.dart';
import '../../workout/presentation/workout_labels.dart' show formatIsoDate;
import '../presentation/home_week.dart';

/// WID1 (D-055 C46): what the Android home-screen widgets draw, written by
/// the app whenever Home's streak or weekly goal changes
/// (`HomeWidgetChannel.kt`, `HomeWidgetSnapshot.kt` reads the same keys).
///
/// Privacy: the two numbers and the week's day marks, with the dates that
/// place them and the app language for the widget's text. No name, no
/// account id, no health or body data. Cleared at sign-out.
@immutable
class HomeWidgetSnapshot {
  const HomeWidgetSnapshot({
    required this.asOf,
    required this.streakDays,
    required this.streakDoneToday,
    required this.goalTarget,
    required this.goalDone,
    required this.weekStart,
    required this.firstWeekday,
    required this.doneMarks,
    required this.language,
  }) : assert(doneMarks.length == 7);

  /// The native side refuses any other version.
  static const int version = 1;

  /// The streak's "today" (`metrics_current_streak().as_of_date`).
  final DateTime asOf;
  final int streakDays;

  /// Whether [asOf] itself already counts: the widget keeps the streak one
  /// more day only then (one missed day breaks it, D-055 C17).
  final bool streakDoneToday;

  /// Null when the profile has no weekly goal.
  final int? goalTarget;
  final int goalDone;
  final DateTime weekStart;

  /// `DateTime.monday` … `DateTime.sunday` (the same numbers as
  /// `java.time.DayOfWeek`).
  final int firstWeekday;

  /// Seven flags from [weekStart]: a day with a completed session.
  final List<bool> doneMarks;

  /// `ar` or `en`.
  final String language;

  Map<String, Object?> toMap() => <String, Object?>{
    'v': version,
    'asOf': formatIsoDate(asOf),
    'streakDays': streakDays,
    'streakDoneToday': streakDoneToday,
    'goalTarget': goalTarget,
    'goalDone': goalDone,
    'weekStart': formatIsoDate(weekStart),
    'firstWeekday': firstWeekday,
    'doneMarks': doneMarks.map((done) => done ? '1' : '0').join(),
    'language': language,
  };
}

/// The snapshot from Home's own figures: the streak
/// (`metrics_current_streak()`, BEP2's rules) and [homeWeekGoal]. Null
/// until the streak, the goal and the history have all answered: a failed
/// or offline read writes nothing and the widgets keep the last snapshot,
/// which they age to today on their own.
final homeWidgetSnapshotProvider = Provider.autoDispose<HomeWidgetSnapshot?>((
  ref,
) {
  final streak = ref.watch(currentStreakProvider).valueOrNull;
  final goal = ref.watch(metricsWeeklyGoalProvider);
  final history = ref.watch(sessionHistoryProvider).valueOrNull;
  if (streak == null || !goal.hasValue || history == null) return null;
  final today = dateOnly(ref.watch(todayProvider));
  final firstWeekday = ref.watch(homeFirstWeekdayProvider);
  final locale =
      ref.watch(localeControllerProvider) ?? PlatformDispatcher.instance.locale;
  return buildHomeWidgetSnapshot(
    week: homeWeekGoal(
      goal: goal.value,
      history: history,
      today: today,
      firstWeekday: firstWeekday,
    ),
    streakDays: streak.streakDays,
    streakDoneToday: streak.completedToday,
    asOf: ProgramSchedule.parseDate(streak.asOfDate) ?? today,
    languageCode: locale.languageCode,
  );
});

@visibleForTesting
HomeWidgetSnapshot buildHomeWidgetSnapshot({
  required HomeWeekGoal week,
  required int streakDays,
  required bool streakDoneToday,
  required DateTime asOf,
  required String languageCode,
}) {
  final target = week.target;
  return HomeWidgetSnapshot(
    asOf: asOf,
    streakDays: streakDays < 0 ? 0 : streakDays,
    streakDoneToday: streakDoneToday,
    goalTarget: target != null && target >= 1 && target <= 7 ? target : null,
    goalDone: week.completed.clamp(0, 7),
    weekStart: week.dates.first,
    firstWeekday: week.dates.first.weekday,
    doneMarks: <bool>[
      for (final date in week.dates)
        week.completedDates.contains(formatIsoDate(date)),
    ],
    language: languageCode == 'ar' ? 'ar' : 'en',
  );
}
