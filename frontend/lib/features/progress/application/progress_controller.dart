import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/models/metrics.dart';
import '../../../core/models/workout.dart';

/// Lifetime totals (`metrics_totals`). Re-read whenever
/// [enrollmentRefreshTickProvider] moves — every session mutation
/// (start/complete/abandon/converge) bumps it, and a metric can change on
/// any of those.
final metricsTotalsProvider = FutureProvider.autoDispose<MetricsTotals>((ref) {
  ref.watch(enrollmentRefreshTickProvider);
  return ref.watch(backendProvider).fetchMetricsTotals();
});

/// This week's progress toward the profile's training-day goal
/// (`metrics_weekly_goal`), or null when the caller has no `profiles` row
/// yet.
final metricsWeeklyGoalProvider =
    FutureProvider.autoDispose<MetricsWeeklyGoal?>((ref) {
      ref.watch(enrollmentRefreshTickProvider);
      return ref.watch(backendProvider).fetchMetricsWeeklyGoal();
    });

/// One row per enrollment ever held (`metrics_program_progress`).
final metricsProgramProgressProvider =
    FutureProvider.autoDispose<List<MetricsProgramProgress>>((ref) {
      ref.watch(enrollmentRefreshTickProvider);
      return ref.watch(backendProvider).fetchMetricsProgramProgress();
    });

/// The current daily streak (`metrics_current_streak()`).
final currentStreakProvider = FutureProvider.autoDispose<CurrentStreak>((ref) {
  ref.watch(enrollmentRefreshTickProvider);
  return ref.watch(backendProvider).fetchCurrentStreak();
});

/// `metrics_best_streak()` (metrics 1.2.0, BEP1c): the longest run under the
/// current streak's own rule (M2), so best ≥ current always. Every signed-in
/// caller has a session (a guest too), so the server answers for everyone;
/// while it loads or fails the screens show the current streak as the best.
final bestStreakProvider = FutureProvider.autoDispose<BestStreak>((ref) {
  ref.watch(enrollmentRefreshTickProvider);
  return ref.watch(backendProvider).fetchBestStreak();
});

/// The caller's whole session history, every enrollment they have ever held
/// (`AzmBackend.fetchSessionHistory`). `enrollmentSessionsProvider` answers
/// the runtime's question for one enrollment and is deliberately left alone;
/// this one backs UI-13, where a program the caller finished or left is still
/// part of their history. Re-read on every session mutation, like the four
/// metrics providers above.
final sessionHistoryProvider =
    FutureProvider.autoDispose<List<WorkoutSessionSummary>>((ref) {
      ref.watch(enrollmentRefreshTickProvider);
      return ref.watch(backendProvider).fetchSessionHistory();
    });

/// The wall clock the history calendar reads for "today" and the visible
/// month. Every other read in this feature comes from a backend fixture a
/// golden test already controls; this was the one call site pulling from
/// the system clock directly, which drifts the calendar's day grid and
/// "today" highlight across a date or month rollover. A test overrides this
/// provider with a fixed instant instead (see the SDG handoff).
final nowProvider = Provider<DateTime>((ref) => DateTime.now());
