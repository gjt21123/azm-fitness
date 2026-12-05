// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'metrics.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MetricsTotals _$MetricsTotalsFromJson(Map<String, dynamic> json) =>
    MetricsTotals(
      sessionsCompleted: (json['sessions_completed'] as num).toInt(),
      sessionsAbandoned: (json['sessions_abandoned'] as num).toInt(),
      activeDurationSeconds: (json['active_duration_seconds'] as num).toInt(),
      totalReps: (json['total_reps'] as num).toInt(),
      totalVolumeKg: json['total_volume_kg'] as num,
      setsCompleted: (json['sets_completed'] as num).toInt(),
      setsSkipped: (json['sets_skipped'] as num).toInt(),
    );

Map<String, dynamic> _$MetricsTotalsToJson(MetricsTotals instance) =>
    <String, dynamic>{
      'sessions_completed': instance.sessionsCompleted,
      'sessions_abandoned': instance.sessionsAbandoned,
      'active_duration_seconds': instance.activeDurationSeconds,
      'total_reps': instance.totalReps,
      'total_volume_kg': instance.totalVolumeKg,
      'sets_completed': instance.setsCompleted,
      'sets_skipped': instance.setsSkipped,
    };

MetricsWeeklyGoal _$MetricsWeeklyGoalFromJson(Map<String, dynamic> json) =>
    MetricsWeeklyGoal(
      weekStart: json['week_start'] as String,
      weekEnd: json['week_end'] as String,
      completedDaysThisWeek: (json['completed_days_this_week'] as num).toInt(),
      weeklyGoalTarget: (json['weekly_goal_target'] as num?)?.toInt(),
    );

Map<String, dynamic> _$MetricsWeeklyGoalToJson(MetricsWeeklyGoal instance) =>
    <String, dynamic>{
      'weekly_goal_target': instance.weeklyGoalTarget,
      'week_start': instance.weekStart,
      'week_end': instance.weekEnd,
      'completed_days_this_week': instance.completedDaysThisWeek,
    };

MetricsProgramProgress _$MetricsProgramProgressFromJson(
  Map<String, dynamic> json,
) => MetricsProgramProgress(
  enrollmentId: json['enrollment_id'] as String,
  programReleaseId: json['program_release_id'] as String,
  enrollmentStatus: $enumDecode(
    _$EnrollmentStatusEnumMap,
    json['enrollment_status'],
    unknownValue: EnrollmentStatus.active,
  ),
  startedOn: json['started_on'] as String,
  programTotalDays: (json['program_total_days'] as num).toInt(),
  completedDays: (json['completed_days'] as num).toInt(),
  completedAt: json['completed_at'] == null
      ? null
      : DateTime.parse(json['completed_at'] as String),
  abandonedAt: json['abandoned_at'] == null
      ? null
      : DateTime.parse(json['abandoned_at'] as String),
);

Map<String, dynamic> _$MetricsProgramProgressToJson(
  MetricsProgramProgress instance,
) => <String, dynamic>{
  'enrollment_id': instance.enrollmentId,
  'program_release_id': instance.programReleaseId,
  'enrollment_status': _$EnrollmentStatusEnumMap[instance.enrollmentStatus]!,
  'started_on': instance.startedOn,
  'completed_at': instance.completedAt?.toIso8601String(),
  'abandoned_at': instance.abandonedAt?.toIso8601String(),
  'program_total_days': instance.programTotalDays,
  'completed_days': instance.completedDays,
};

const _$EnrollmentStatusEnumMap = {
  EnrollmentStatus.active: 'active',
  EnrollmentStatus.completed: 'completed',
  EnrollmentStatus.abandoned: 'abandoned',
};

CurrentStreak _$CurrentStreakFromJson(Map<String, dynamic> json) =>
    CurrentStreak(
      streakDays: (json['streak_days'] as num).toInt(),
      asOfDate: json['as_of_date'] as String,
      completedToday: json['completed_today'] as bool,
    );

Map<String, dynamic> _$CurrentStreakToJson(CurrentStreak instance) =>
    <String, dynamic>{
      'streak_days': instance.streakDays,
      'as_of_date': instance.asOfDate,
      'completed_today': instance.completedToday,
    };
