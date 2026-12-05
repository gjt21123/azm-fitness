import '../../../core/models/workout.dart';

// ---------------------------------------------------------------------------
// RP4 (D-043): the pure figures the Report and History screens derive on the
// client from reads the app already makes. None of them is stored; each is
// recomputed from the server's own rows on every build.
// ---------------------------------------------------------------------------

/// A calendar date with no time, the key every day-based figure counts by.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// The local day a counted session counts on: the server's
/// `finished_local_date` (profile time zone, S04-D16) when present, else the
/// device-local date of its finish (or start). PRG1-F03 (RFC-0010 §D.3,
/// D-057): a `partial` session is a training day like a completed one, as
/// the server's metrics count it (the History calendar, the week header and
/// the Home week). Null for any other status (abandoned, active).
DateTime? completedDay(WorkoutSessionSummary session) {
  if (!countsAsTrained(session)) return null;
  final stamp = session.finishedLocalDate;
  if (stamp != null && stamp.length >= 10) {
    final parsed = DateTime.tryParse(stamp.substring(0, 10));
    if (parsed != null) return dateOnly(parsed);
  }
  return dateOnly((session.finishedAt ?? session.startedAt).toLocal());
}

/// Whether [session] is a training day: `completed` or `partial`
/// (RFC-0010 §D.2, §D.3).
bool countsAsTrained(WorkoutSessionSummary session) =>
    session.status == WorkoutSessionStatus.completed ||
    session.status == WorkoutSessionStatus.partial;

/// Every day with at least one completed or partial session.
Set<DateTime> completedDays(Iterable<WorkoutSessionSummary> sessions) =>
    <DateTime>{
      for (final session in sessions)
        if (completedDay(session) case final DateTime day) day,
    };

/// The first day of the week that holds [day], for a week starting on
/// [firstWeekday] (`DateTime.monday` … `DateTime.sunday`).
DateTime weekStart(DateTime day, int firstWeekday) {
  final date = dateOnly(day);
  final back = (date.weekday - firstWeekday) % 7;
  return DateTime(date.year, date.month, date.day - back);
}

/// `MaterialLocalizations.firstDayOfWeekIndex` (0 = Sunday) as a
/// `DateTime` weekday (7 = Sunday).
int weekdayFromMaterialIndex(int index) => index == 0 ? DateTime.sunday : index;

/// A session's time: its `active_duration_seconds` when the read carries it
/// (data-access 1.5.0, BEP1c), else start to finish; null while it has no
/// finish.
Duration? sessionElapsed(WorkoutSessionSummary session) {
  final finished = session.finishedAt;
  if (finished == null) return null;
  final active = session.activeDurationSeconds;
  if (active != null && active > 0) return Duration(seconds: active);
  final elapsed = finished.difference(session.startedAt);
  return elapsed.isNegative ? Duration.zero : elapsed;
}

/// One week of the history's "Weekly Summary" (d060): its counted
/// workouts (completed and, PRG1-F03, partial) and their summed elapsed
/// time, plus every session of the week (abandoned ones included, labelled
/// as such) newest first.
class WeeklySummary {
  const WeeklySummary({
    required this.start,
    required this.completedCount,
    required this.elapsed,
    required this.sessions,
  });

  final DateTime start;
  DateTime get end => DateTime(start.year, start.month, start.day + 6);
  final int completedCount;
  final Duration elapsed;
  final List<WorkoutSessionSummary> sessions;
}

/// Groups [sessions] by the week of their day (completed day, else start),
/// newest week first.
List<WeeklySummary> weeklySummaries(
  Iterable<WorkoutSessionSummary> sessions, {
  required int firstWeekday,
}) {
  final byWeek = <DateTime, List<WorkoutSessionSummary>>{};
  for (final session in sessions) {
    final day = completedDay(session) ?? dateOnly(session.startedAt.toLocal());
    byWeek.putIfAbsent(weekStart(day, firstWeekday), () => []).add(session);
  }
  final weeks = byWeek.keys.toList()..sort((a, b) => b.compareTo(a));
  return <WeeklySummary>[
    for (final start in weeks)
      () {
        final rows = byWeek[start]!
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        final completed = rows.where(countsAsTrained).toList(growable: false);
        return WeeklySummary(
          start: start,
          completedCount: completed.length,
          elapsed: completed.fold(
            Duration.zero,
            (sum, row) => sum + (sessionElapsed(row) ?? Duration.zero),
          ),
          sessions: rows,
        );
      }(),
  ];
}
