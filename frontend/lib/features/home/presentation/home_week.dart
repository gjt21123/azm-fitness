import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/metrics.dart';
import '../../../core/models/workout.dart';
import '../../../app/state/app_providers.dart';
import '../../auth/application/session_controller.dart';
import '../../profile/application/device_profile.dart';
import '../../programs/application/program_controller.dart'
    show ProgramSchedule;
import '../../progress/application/progress_controller.dart';
import '../../progress/application/report_math.dart';
import '../../workout/presentation/workout_labels.dart' show formatIsoDate;

// ---------------------------------------------------------------------------
// RP2b (D-048) and BEP1c (RFC-0007 §C.2): the week Home's weekly goal and the
// streak screen draw. The first day is `profiles.week_starts_on`, which
// onboarding and the weekly-goal editor (`p009`) write and which moves the
// server's `metrics_weekly_goal` week, so the day cells and the count agree.
// A choice an older build kept only on this device wins until it is copied
// up once ([weekStartDeviceCopyProvider]).
// ---------------------------------------------------------------------------

/// `DateTime.monday` … `DateTime.sunday`: the onboarding's (or the
/// editor's) choice, else [defaultFirstWeekday], Sunday (PAR1-Q12, D-056).
final homeFirstWeekdayProvider = Provider<int>((ref) {
  ref.watch(weekStartDeviceCopyProvider);
  return ref.watch(deviceProfileControllerProvider).firstDayOfWeek ??
      ref.watch(
        sessionControllerProvider.select((s) => s.profile?.weekStartsOn),
      ) ??
      defaultFirstWeekday(
        ref.watch(localeControllerProvider) ??
            PlatformDispatcher.instance.locale,
      );
});

/// PAR1-Q12 (D-056): the first day of the week when no one chose one:
/// Sunday in every language, as the reference's default (`m46.E`, B.5:
/// 1 = Sunday) and its Arabic and English strips (`p002`, `p011`, `p114`,
/// `p133`). PF5-F01 (PRG2): the locale's own first day (Monday for `en_GB`)
/// no longer leaks in, so Home agrees with Report, History and the
/// reminder editor (`userFirstWeekdayProvider`). [locale] is kept for the
/// callers; it no longer changes the answer. D-055 C20 said Saturday for
/// Arabic; D-056 Q12, later, says Sunday (SC-1).
int defaultFirstWeekday(Locale locale) => DateTime.sunday;

/// Copies a first day of the week kept on this device by RP2b/RP5 to
/// `profiles.week_starts_on` once, then drops the device copy. Silent;
/// a failure keeps the device value (still shown) for the next run.
final weekStartDeviceCopyProvider = FutureProvider<void>((ref) async {
  // Only the account and the device value re-run it, not the profile
  // refresh the copy itself causes.
  final userId = ref.watch(
    sessionControllerProvider.select((s) => s.profile?.userId),
  );
  final device = ref.watch(
    deviceProfileControllerProvider.select((p) => p.firstDayOfWeek),
  );
  if (userId == null || device == null) return;
  final stored = ref.read(sessionControllerProvider).profile?.weekStartsOn;
  final backend = ref.read(backendProvider);
  final session = ref.read(sessionControllerProvider.notifier);
  final deviceProfile = ref.read(deviceProfileControllerProvider.notifier);
  try {
    if (stored != device) {
      await backend.updateWeekStartsOn(device);
      await session.refreshProfile();
      ref.invalidate(metricsWeeklyGoalProvider);
    }
    await deviceProfile.clearFirstDayOfWeek();
  } on Object {
    // Kept on the device; shown from there until a later run copies it.
  }
});

/// The seven dates of the week that holds [today].
List<DateTime> homeWeekDates(DateTime today, int firstWeekday) {
  final start = weekStart(today, firstWeekday);
  return <DateTime>[
    for (var index = 0; index < 7; index++)
      DateTime(start.year, start.month, start.day + index),
  ];
}

/// The weekly goal as Home's card shows it (DEF-15/QA-28, BEP1c): the
/// server's week and count when its week starts on [firstWeekday], else the
/// week holding [today] counted from [history] (a first day kept on this
/// device and not copied up yet). The home-screen widgets (WID1) write the
/// same figures, so the two never disagree.
@immutable
class HomeWeekGoal {
  const HomeWeekGoal({
    required this.target,
    required this.completed,
    required this.dates,
    required this.completedDates,
  });

  /// `profiles.training_days_per_week`; null when the profile has none.
  final int? target;

  /// Distinct counted days (a completed or partial session) this week.
  final int completed;

  /// The week's seven dates from its first day.
  final List<DateTime> dates;

  /// `YYYY-MM-DD` of every counted day ([completedDay]: a completed or
  /// partial session) in [history].
  final Set<String> completedDates;
}

HomeWeekGoal homeWeekGoal({
  required MetricsWeeklyGoal? goal,
  required List<WorkoutSessionSummary> history,
  required DateTime today,
  required int firstWeekday,
}) {
  final serverWeekStart = goal == null
      ? null
      : ProgramSchedule.parseDate(goal.weekStart);
  // PF7 (WID1-F03, PF2-F05; RFC-0010 §D.3): a day counts exactly as
  // report_math's `completedDay` counts it, so a `partial` session marks its
  // day like a completed one on Home's card, its marks and the widgets.
  final completedDates = <String>{
    for (final session in history)
      if (completedDay(session) case final DateTime day) formatIsoDate(day),
  };
  final serverWeek =
      serverWeekStart != null && firstWeekday == serverWeekStart.weekday;
  final dates = serverWeek
      ? <DateTime>[
          for (var index = 0; index < 7; index++)
            DateTime(
              serverWeekStart.year,
              serverWeekStart.month,
              serverWeekStart.day + index,
            ),
        ]
      : homeWeekDates(today, firstWeekday);
  final completed = serverWeek
      ? goal!.completedDaysThisWeek
      : dates
            .where((date) => completedDates.contains(formatIsoDate(date)))
            .length;
  return HomeWeekGoal(
    target: goal?.weeklyGoalTarget,
    completed: completed,
    dates: dates,
    completedDates: completedDates,
  );
}

/// Every day with a completed session in the history the app holds.
Set<DateTime> homeCompletedDays(List<WorkoutSessionSummary> history) =>
    completedDays(history);

/// The most recent completed day of each workout in [history], keyed by
/// the release's `workout_id` (data-access 1.5.0, RFC-0007 P-06) so a newer
/// release of the same workout still matches its listing, and by release
/// id for a row whose read did not carry it: Home's "Last time" line.
Map<String, DateTime> lastCompletedByRelease(
  List<WorkoutSessionSummary> history,
) {
  final last = <String, DateTime>{};
  for (final session in history) {
    final release = session.workoutRelease;
    final day = completedDay(session);
    if (release == null || day == null) continue;
    for (final key in <String>[release.id, ?release.workoutId]) {
      final known = last[key];
      if (known == null || day.isAfter(known)) last[key] = day;
    }
  }
  return last;
}

/// CW1b-2 (RFC-0008 §B.3): the most recent completed day of each custom
/// definition in [history], keyed by `custom_workout_id`; a run whose
/// definition was deleted (id null) matches nothing.
Map<String, DateTime> lastCompletedByCustomWorkout(
  List<WorkoutSessionSummary> history,
) {
  final last = <String, DateTime>{};
  for (final session in history) {
    final id = session.customWorkoutId;
    final day = completedDay(session);
    if (!session.isCustom || id == null || day == null) continue;
    final known = last[id];
    if (known == null || day.isAfter(known)) last[id] = day;
  }
  return last;
}

/// The whole history, or empty while it loads or failed (every figure here
/// is a decoration of a read that has its own states elsewhere).
List<WorkoutSessionSummary> homeHistory(WidgetRef ref) =>
    ref.watch(sessionHistoryProvider).valueOrNull ??
    const <WorkoutSessionSummary>[];
