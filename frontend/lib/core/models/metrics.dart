import 'package:json_annotation/json_annotation.dart';

import 'enrollment.dart';

part 'metrics.g.dart';

/// `public.metrics_totals` (`contracts/backend/metrics.v1.md` 1.0.0):
/// lifetime totals. Always answers exactly one row, so a brand-new caller
/// reads zeros, never an absent row.
///
/// The contract is explicit that this row **mixes terminal and in-flight
/// sessions on purpose**: [sessionsCompleted]/[sessionsAbandoned]/
/// [activeDurationSeconds] count only terminal sessions, while [totalReps]/
/// [totalVolumeKg]/[setsCompleted]/[setsSkipped] include sets already logged
/// on a session that is still `active`. The UI must render these as two
/// distinct groups, never as one contradictory "lifetime" panel.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MetricsTotals {
  const MetricsTotals({
    required this.sessionsCompleted,
    required this.sessionsAbandoned,
    required this.activeDurationSeconds,
    required this.totalReps,
    required this.totalVolumeKg,
    required this.setsCompleted,
    required this.setsSkipped,
  });

  factory MetricsTotals.fromJson(Map<String, dynamic> json) =>
      _$MetricsTotalsFromJson(json);

  final int sessionsCompleted;
  final int sessionsAbandoned;
  final int activeDurationSeconds;
  final int totalReps;
  final num totalVolumeKg;
  final int setsCompleted;
  final int setsSkipped;

  Map<String, dynamic> toJson() => _$MetricsTotalsToJson(this);
}

/// `public.metrics_weekly_goal`: this ISO week's progress toward
/// `profiles.training_days_per_week`, in the caller's own profile timezone.
/// No row at all when the caller has no `profiles` row yet.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MetricsWeeklyGoal {
  const MetricsWeeklyGoal({
    required this.weekStart,
    required this.weekEnd,
    required this.completedDaysThisWeek,
    this.weeklyGoalTarget,
  });

  factory MetricsWeeklyGoal.fromJson(Map<String, dynamic> json) =>
      _$MetricsWeeklyGoalFromJson(json);

  /// Nullable until onboarding sets `training_days_per_week`.
  final int? weeklyGoalTarget;

  /// `YYYY-MM-DD`, Monday of the caller's current ISO week.
  final String weekStart;

  /// `YYYY-MM-DD`, Sunday of the same week.
  final String weekEnd;

  /// Distinct completed local days this week, not a session count.
  final int completedDaysThisWeek;

  Map<String, dynamic> toJson() => _$MetricsWeeklyGoalToJson(this);
}

/// One row of `public.metrics_program_progress` per enrollment the caller
/// has ever had, any status — a left program still shows how far it got.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MetricsProgramProgress {
  const MetricsProgramProgress({
    required this.enrollmentId,
    required this.programReleaseId,
    required this.enrollmentStatus,
    required this.startedOn,
    required this.programTotalDays,
    required this.completedDays,
    this.completedAt,
    this.abandonedAt,
  });

  factory MetricsProgramProgress.fromJson(Map<String, dynamic> json) =>
      _$MetricsProgramProgressFromJson(json);

  final String enrollmentId;
  final String programReleaseId;
  @JsonKey(unknownEnumValue: EnrollmentStatus.active)
  final EnrollmentStatus enrollmentStatus;

  /// `YYYY-MM-DD`.
  final String startedOn;
  final DateTime? completedAt;
  final DateTime? abandonedAt;

  /// The pinned release's total scheduled-day count, including a retired
  /// release's (retired releases stay readable, `data-access.v1.md`).
  final int programTotalDays;

  /// Distinct program days with at least one completed session — repeating
  /// or replaying a day never inflates this past [programTotalDays].
  final int completedDays;

  double get fraction =>
      programTotalDays == 0 ? 0 : completedDays / programTotalDays;

  Map<String, dynamic> toJson() => _$MetricsProgramProgressToJson(this);
}

/// `public.metrics_current_streak()`. Always exactly one row, including for
/// a caller with no `profiles` row yet.
///
/// `streakDays` counts **days trained**, not calendar days elapsed — render
/// it as "days trained in a row", never as "days since you started"
/// (`metrics.v1.md`, "Frontend impact").
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class CurrentStreak {
  const CurrentStreak({
    required this.streakDays,
    required this.asOfDate,
    required this.completedToday,
  });

  factory CurrentStreak.fromJson(Map<String, dynamic> json) =>
      _$CurrentStreakFromJson(json);

  final int streakDays;

  /// `YYYY-MM-DD`, the caller's "today" in their own profile timezone.
  final String asOfDate;
  final bool completedToday;

  Map<String, dynamic> toJson() => _$CurrentStreakToJson(this);
}
