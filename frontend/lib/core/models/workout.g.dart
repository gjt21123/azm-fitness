// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workout.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BlockSnapshot _$BlockSnapshotFromJson(Map<String, dynamic> json) =>
    BlockSnapshot(
      sortOrder: (json['sort_order'] as num).toInt(),
      kind: $enumDecode(
        _$BlockKindEnumMap,
        json['kind'],
        unknownValue: BlockKind.unknown,
      ),
      rounds: (json['rounds'] as num).toInt(),
      restBetweenRoundsSeconds: (json['rest_between_rounds_seconds'] as num)
          .toInt(),
    );

Map<String, dynamic> _$BlockSnapshotToJson(BlockSnapshot instance) =>
    <String, dynamic>{
      'sort_order': instance.sortOrder,
      'kind': _$BlockKindEnumMap[instance.kind]!,
      'rounds': instance.rounds,
      'rest_between_rounds_seconds': instance.restBetweenRoundsSeconds,
    };

const _$BlockKindEnumMap = {
  BlockKind.warmup: 'warmup',
  BlockKind.straight: 'straight',
  BlockKind.circuit: 'circuit',
  BlockKind.cooldown: 'cooldown',
  BlockKind.unknown: 'unknown',
};

ItemSnapshot _$ItemSnapshotFromJson(Map<String, dynamic> json) => ItemSnapshot(
  sortOrder: (json['sort_order'] as num).toInt(),
  targetKind: $enumDecode(
    _$TargetKindEnumMap,
    json['target_kind'],
    unknownValue: TargetKind.unknown,
  ),
  sets: (json['sets'] as num).toInt(),
  restSeconds: (json['rest_seconds'] as num).toInt(),
  targetMin: json['target_min'] as num?,
  targetMax: json['target_max'] as num?,
  tempo: json['tempo'] as String?,
  perSide: json['per_side'] as bool? ?? false,
  targetRpe: (json['target_rpe'] as num?)?.toInt(),
);

Map<String, dynamic> _$ItemSnapshotToJson(ItemSnapshot instance) =>
    <String, dynamic>{
      'sort_order': instance.sortOrder,
      'target_kind': _$TargetKindEnumMap[instance.targetKind]!,
      'target_min': instance.targetMin,
      'target_max': instance.targetMax,
      'sets': instance.sets,
      'rest_seconds': instance.restSeconds,
      'tempo': instance.tempo,
      'per_side': ?perSideToJson(instance.perSide),
      'target_rpe': ?instance.targetRpe,
    };

const _$TargetKindEnumMap = {
  TargetKind.reps: 'reps',
  TargetKind.duration: 'duration',
  TargetKind.distance: 'distance',
  TargetKind.unknown: 'unknown',
};

PrescriptionSnapshot _$PrescriptionSnapshotFromJson(
  Map<String, dynamic> json,
) => PrescriptionSnapshot(
  snapshotVersion: (json['snapshot_version'] as num).toInt(),
  block: BlockSnapshot.fromJson(json['block'] as Map<String, dynamic>),
  item: ItemSnapshot.fromJson(json['item'] as Map<String, dynamic>),
  adjustment: SnapshotAdjustment.maybeFromJson(json['adjustment']),
);

Map<String, dynamic> _$PrescriptionSnapshotToJson(
  PrescriptionSnapshot instance,
) => <String, dynamic>{
  'snapshot_version': instance.snapshotVersion,
  'block': instance.block.toJson(),
  'item': instance.item.toJson(),
  'adjustment': ?SnapshotAdjustment.toJsonOrNull(instance.adjustment),
};

SessionExerciseSnapshot _$SessionExerciseSnapshotFromJson(
  Map<String, dynamic> json,
) => SessionExerciseSnapshot(
  sessionExerciseId: json['session_exercise_id'] as String,
  sortOrder: (json['sort_order'] as num).toInt(),
  workoutItemId: json['workout_item_id'] as String?,
  prescribedExerciseReleaseId: json['prescribed_exercise_release_id'] as String,
  exerciseReleaseId: json['exercise_release_id'] as String,
  prescription: PrescriptionSnapshot.fromJson(
    json['prescription'] as Map<String, dynamic>,
  ),
  substitutionReason: json['substitution_reason'] as String?,
);

Map<String, dynamic> _$SessionExerciseSnapshotToJson(
  SessionExerciseSnapshot instance,
) => <String, dynamic>{
  'session_exercise_id': instance.sessionExerciseId,
  'sort_order': instance.sortOrder,
  'workout_item_id': instance.workoutItemId,
  'prescribed_exercise_release_id': instance.prescribedExerciseReleaseId,
  'exercise_release_id': instance.exerciseReleaseId,
  'substitution_reason': instance.substitutionReason,
  'prescription': instance.prescription.toJson(),
};

StartWorkoutResult _$StartWorkoutResultFromJson(Map<String, dynamic> json) =>
    StartWorkoutResult(
      sessionId: json['session_id'] as String,
      clientSessionId: json['client_session_id'] as String,
      enrollmentId: json['enrollment_id'] as String?,
      programDayId: json['program_day_id'] as String?,
      workoutReleaseId: json['workout_release_id'] as String?,
      status: $enumDecode(_$WorkoutSessionStatusEnumMap, json['status']),
      startedAt: DateTime.parse(json['started_at'] as String),
      created: json['created'] as bool,
      exercises:
          (json['exercises'] as List<dynamic>?)
              ?.map(
                (e) =>
                    SessionExerciseSnapshot.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const <SessionExerciseSnapshot>[],
      customWorkoutId: json['custom_workout_id'] as String?,
      customTitle: json['custom_title'] as String?,
      resume: json['resume'] == null
          ? null
          : ResumeInfo.fromJson(json['resume'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$StartWorkoutResultToJson(StartWorkoutResult instance) =>
    <String, dynamic>{
      'session_id': instance.sessionId,
      'client_session_id': instance.clientSessionId,
      'enrollment_id': instance.enrollmentId,
      'program_day_id': instance.programDayId,
      'workout_release_id': instance.workoutReleaseId,
      'status': _$WorkoutSessionStatusEnumMap[instance.status]!,
      'started_at': instance.startedAt.toIso8601String(),
      'created': instance.created,
      'exercises': instance.exercises.map((e) => e.toJson()).toList(),
      'custom_workout_id': ?instance.customWorkoutId,
      'custom_title': ?instance.customTitle,
      'resume': ?instance.resume?.toJson(),
    };

const _$WorkoutSessionStatusEnumMap = {
  WorkoutSessionStatus.active: 'active',
  WorkoutSessionStatus.completed: 'completed',
  WorkoutSessionStatus.abandoned: 'abandoned',
  WorkoutSessionStatus.partial: 'partial',
  WorkoutSessionStatus.unknown: 'unknown',
};

SetLogInput _$SetLogInputFromJson(Map<String, dynamic> json) => SetLogInput(
  clientSetId: json['client_set_id'] as String,
  sessionExerciseId: json['session_exercise_id'] as String,
  setNumber: (json['set_number'] as num).toInt(),
  completionState: $enumDecode(
    _$SetCompletionStateEnumMap,
    json['completion_state'],
  ),
  performedAt: DateTime.parse(json['performed_at'] as String),
  roundNumber: (json['round_number'] as num?)?.toInt() ?? 1,
  reps: (json['reps'] as num?)?.toInt(),
  durationSeconds: (json['duration_seconds'] as num?)?.toInt(),
  distanceMetres: json['distance_metres'] as num?,
  loadKg: json['load_kg'] as num?,
  rpe: json['rpe'] as num?,
);

Map<String, dynamic> _$SetLogInputToJson(
  SetLogInput instance,
) => <String, dynamic>{
  'client_set_id': instance.clientSetId,
  'session_exercise_id': instance.sessionExerciseId,
  'round_number': instance.roundNumber,
  'set_number': instance.setNumber,
  'completion_state': _$SetCompletionStateEnumMap[instance.completionState]!,
  'reps': instance.reps,
  'duration_seconds': instance.durationSeconds,
  'distance_metres': instance.distanceMetres,
  'load_kg': instance.loadKg,
  'rpe': instance.rpe,
  'performed_at': instance.performedAt.toIso8601String(),
};

const _$SetCompletionStateEnumMap = {
  SetCompletionState.completed: 'completed',
  SetCompletionState.skipped: 'skipped',
};

SetLogResult _$SetLogResultFromJson(Map<String, dynamic> json) => SetLogResult(
  clientSetId: json['client_set_id'] as String,
  setLogId: json['set_log_id'] as String,
  outcome: $enumDecode(_$SetLogOutcomeEnumMap, json['outcome']),
);

Map<String, dynamic> _$SetLogResultToJson(SetLogResult instance) =>
    <String, dynamic>{
      'client_set_id': instance.clientSetId,
      'set_log_id': instance.setLogId,
      'outcome': _$SetLogOutcomeEnumMap[instance.outcome]!,
    };

const _$SetLogOutcomeEnumMap = {
  SetLogOutcome.created: 'created',
  SetLogOutcome.updated: 'updated',
  SetLogOutcome.unchanged: 'unchanged',
};

RecordSetLogsResult _$RecordSetLogsResultFromJson(Map<String, dynamic> json) =>
    RecordSetLogsResult(
      sessionId: json['session_id'] as String,
      results:
          (json['results'] as List<dynamic>?)
              ?.map((e) => SetLogResult.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <SetLogResult>[],
    );

Map<String, dynamic> _$RecordSetLogsResultToJson(
  RecordSetLogsResult instance,
) => <String, dynamic>{
  'session_id': instance.sessionId,
  'results': instance.results.map((e) => e.toJson()).toList(),
};

WorkoutTotals _$WorkoutTotalsFromJson(Map<String, dynamic> json) =>
    WorkoutTotals(
      completedSets: (json['completed_sets'] as num).toInt(),
      skippedSets: (json['skipped_sets'] as num).toInt(),
      totalReps: (json['total_reps'] as num).toInt(),
      totalVolumeKg: json['total_volume_kg'] as num,
      totalDurationSeconds: (json['total_duration_seconds'] as num).toInt(),
    );

Map<String, dynamic> _$WorkoutTotalsToJson(WorkoutTotals instance) =>
    <String, dynamic>{
      'completed_sets': instance.completedSets,
      'skipped_sets': instance.skippedSets,
      'total_reps': instance.totalReps,
      'total_volume_kg': instance.totalVolumeKg,
      'total_duration_seconds': instance.totalDurationSeconds,
    };

EnrollmentStateSummary _$EnrollmentStateSummaryFromJson(
  Map<String, dynamic> json,
) => EnrollmentStateSummary(
  enrollmentId: json['enrollment_id'] as String,
  status: $enumDecode(_$EnrollmentStatusEnumMap, json['status']),
  completedAt: json['completed_at'] == null
      ? null
      : DateTime.parse(json['completed_at'] as String),
);

Map<String, dynamic> _$EnrollmentStateSummaryToJson(
  EnrollmentStateSummary instance,
) => <String, dynamic>{
  'enrollment_id': instance.enrollmentId,
  'status': _$EnrollmentStatusEnumMap[instance.status]!,
  'completed_at': instance.completedAt?.toIso8601String(),
};

const _$EnrollmentStatusEnumMap = {
  EnrollmentStatus.active: 'active',
  EnrollmentStatus.completed: 'completed',
  EnrollmentStatus.abandoned: 'abandoned',
};

CompleteWorkoutResult _$CompleteWorkoutResultFromJson(
  Map<String, dynamic> json,
) => CompleteWorkoutResult(
  sessionId: json['session_id'] as String,
  clientSessionId: json['client_session_id'] as String,
  status: $enumDecode(_$WorkoutSessionStatusEnumMap, json['status']),
  startedAt: DateTime.parse(json['started_at'] as String),
  finishedAt: DateTime.parse(json['finished_at'] as String),
  finishedLocalDate: json['finished_local_date'] as String,
  activeDurationSeconds: (json['active_duration_seconds'] as num).toInt(),
  alreadyCompleted: json['already_completed'] as bool,
  totals: WorkoutTotals.fromJson(json['totals'] as Map<String, dynamic>),
  enrollment: json['enrollment'] == null
      ? null
      : EnrollmentStateSummary.fromJson(
          json['enrollment'] as Map<String, dynamic>,
        ),
);

Map<String, dynamic> _$CompleteWorkoutResultToJson(
  CompleteWorkoutResult instance,
) => <String, dynamic>{
  'session_id': instance.sessionId,
  'client_session_id': instance.clientSessionId,
  'status': _$WorkoutSessionStatusEnumMap[instance.status]!,
  'started_at': instance.startedAt.toIso8601String(),
  'finished_at': instance.finishedAt.toIso8601String(),
  'finished_local_date': instance.finishedLocalDate,
  'active_duration_seconds': instance.activeDurationSeconds,
  'already_completed': instance.alreadyCompleted,
  'totals': instance.totals.toJson(),
  'enrollment': instance.enrollment?.toJson(),
};

SessionProgress _$SessionProgressFromJson(Map<String, dynamic> json) =>
    SessionProgress(
      done: (json['done'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      percent: (json['percent'] as num).toInt(),
    );

Map<String, dynamic> _$SessionProgressToJson(SessionProgress instance) =>
    <String, dynamic>{
      'done': instance.done,
      'total': instance.total,
      'percent': instance.percent,
    };

AbandonWorkoutResult _$AbandonWorkoutResultFromJson(
  Map<String, dynamic> json,
) => AbandonWorkoutResult(
  sessionId: json['session_id'] as String,
  status: $enumDecode(
    _$WorkoutSessionStatusEnumMap,
    json['status'],
    unknownValue: WorkoutSessionStatus.unknown,
  ),
  finishedAt: DateTime.parse(json['finished_at'] as String),
  alreadyAbandoned: json['already_abandoned'] as bool,
  finishedLocalDate: json['finished_local_date'] as String?,
  activeDurationSeconds: (json['active_duration_seconds'] as num?)?.toInt(),
  progress: json['progress'] == null
      ? null
      : SessionProgress.fromJson(json['progress'] as Map<String, dynamic>),
);

Map<String, dynamic> _$AbandonWorkoutResultToJson(
  AbandonWorkoutResult instance,
) => <String, dynamic>{
  'session_id': instance.sessionId,
  'status': _$WorkoutSessionStatusEnumMap[instance.status]!,
  'finished_at': instance.finishedAt.toIso8601String(),
  'already_abandoned': instance.alreadyAbandoned,
  'finished_local_date': ?instance.finishedLocalDate,
  'active_duration_seconds': ?instance.activeDurationSeconds,
  'progress': ?instance.progress?.toJson(),
};

ResumeInfo _$ResumeInfoFromJson(Map<String, dynamic> json) => ResumeInfo(
  sourceSessionId: json['source_session_id'] as String,
  nextSortOrder: (json['next_sort_order'] as num).toInt(),
  done: (json['done'] as num).toInt(),
  total: (json['total'] as num).toInt(),
  percent: (json['percent'] as num).toInt(),
);

Map<String, dynamic> _$ResumeInfoToJson(ResumeInfo instance) =>
    <String, dynamic>{
      'source_session_id': instance.sourceSessionId,
      'next_sort_order': instance.nextSortOrder,
      'done': instance.done,
      'total': instance.total,
      'percent': instance.percent,
    };

WorkoutSubstitution _$WorkoutSubstitutionFromJson(Map<String, dynamic> json) =>
    WorkoutSubstitution(
      workoutItemId: json['workout_item_id'] as String,
      exerciseId: json['exercise_id'] as String,
      reason: json['reason'] as String? ?? 'user_choice',
    );

Map<String, dynamic> _$WorkoutSubstitutionToJson(
  WorkoutSubstitution instance,
) => <String, dynamic>{
  'workout_item_id': instance.workoutItemId,
  'exercise_id': instance.exerciseId,
  'reason': instance.reason,
};

WorkoutSessionSummary _$WorkoutSessionSummaryFromJson(
  Map<String, dynamic> json,
) => WorkoutSessionSummary(
  id: json['id'] as String,
  clientSessionId: json['client_session_id'] as String,
  planDayId: json['program_day_id'] as String?,
  status: $enumDecode(
    _$WorkoutSessionStatusEnumMap,
    json['status'],
    unknownValue: WorkoutSessionStatus.unknown,
  ),
  startedAt: DateTime.parse(json['started_at'] as String),
  finishedAt: json['finished_at'] == null
      ? null
      : DateTime.parse(json['finished_at'] as String),
  enrollmentId: json['enrollment_id'] as String?,
  finishedLocalDate: json['finished_local_date'] as String?,
  day: json['day'] == null
      ? null
      : ProgramDayView.fromJson(json['day'] as Map<String, dynamic>),
  workoutRelease: json['workout_release'] == null
      ? null
      : SessionWorkoutRelease.fromJson(
          json['workout_release'] as Map<String, dynamic>,
        ),
  activeDurationSeconds: (json['active_duration_seconds'] as num?)?.toInt(),
  customWorkoutId: json['custom_workout_id'] as String?,
  customTitle: json['custom_title'] as String?,
  resumesSessionId: json['resumes_session_id'] as String?,
  resumeFromSortOrder: (json['resume_from_sort_order'] as num?)?.toInt(),
  progressRows: _progressRowsFromJson(json['exercises']),
  resumedBy: _resumedByFromJson(json['resumed_by']),
);

Map<String, dynamic> _$WorkoutSessionSummaryToJson(
  WorkoutSessionSummary instance,
) => <String, dynamic>{
  'id': instance.id,
  'client_session_id': instance.clientSessionId,
  'program_day_id': instance.planDayId,
  'status': _$WorkoutSessionStatusEnumMap[instance.status]!,
  'started_at': instance.startedAt.toIso8601String(),
  'finished_at': instance.finishedAt?.toIso8601String(),
  'enrollment_id': instance.enrollmentId,
  'finished_local_date': instance.finishedLocalDate,
  'day': instance.day?.toJson(),
  'workout_release': instance.workoutRelease?.toJson(),
  'active_duration_seconds': instance.activeDurationSeconds,
  'custom_workout_id': ?instance.customWorkoutId,
  'custom_title': ?instance.customTitle,
  'resumes_session_id': ?instance.resumesSessionId,
  'resume_from_sort_order': ?instance.resumeFromSortOrder,
  'exercises': ?_progressRowsToJson(instance.progressRows),
  'resumed_by': ?_resumedByToJson(instance.resumedBy),
};
