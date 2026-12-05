import 'package:json_annotation/json_annotation.dart';

import 'enrollment.dart';
import 'free_workout.dart';

part 'workout.g.dart';

enum WorkoutSessionStatus {
  @JsonValue('active')
  active,
  @JsonValue('completed')
  completed,
  @JsonValue('abandoned')
  abandoned,

  /// Ended before the last exercise with at least one completed set
  /// (rpc-workout-runtime 1.6.0, RFC-0010 §C.1): it counts in the streak and
  /// the weekly goal and can be continued once from History.
  @JsonValue('partial')
  partial,

  /// A status added after this build shipped; only ever decoded from a read.
  unknown,
}

enum SetCompletionState {
  @JsonValue('completed')
  completed,
  @JsonValue('skipped')
  skipped,
}

/// Per-item outcome of `record_set_logs`. `unchanged` is a success.
enum SetLogOutcome {
  @JsonValue('created')
  created,
  @JsonValue('updated')
  updated,
  @JsonValue('unchanged')
  unchanged,
}

/// `workout_blocks.block_kind` and `prescription.block.kind` (`block_kind`),
/// read side. The values are the **Client-visible enum values** table of
/// `data-access.v1.md` 1.0.3; an unrecognised value is data this build cannot
/// label yet, not a decode failure (S12-D02).
enum BlockKind {
  @JsonValue('warmup')
  warmup,
  @JsonValue('straight')
  straight,
  @JsonValue('circuit')
  circuit,
  @JsonValue('cooldown')
  cooldown,
  unknown,
}

/// `workout_items.target_kind` and `prescription.item.target_kind`
/// (`target_kind`), read side. The unit of `target_min`/`target_max` comes
/// from this value, never from the number: `reps` counts repetitions,
/// `duration` is seconds and `distance` is metres.
enum TargetKind {
  @JsonValue('reps')
  reps,
  @JsonValue('duration')
  duration,
  @JsonValue('distance')
  distance,
  unknown,
}

/// The block half of the prescription snapshot (`snapshot_version: 1`).
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class BlockSnapshot {
  const BlockSnapshot({
    required this.sortOrder,
    required this.kind,
    required this.rounds,
    required this.restBetweenRoundsSeconds,
  });

  factory BlockSnapshot.fromJson(Map<String, dynamic> json) =>
      _$BlockSnapshotFromJson(json);

  final int sortOrder;

  /// `block_kind`; published in `data-access.v1.md` 1.0.3, which closed the
  /// S05 gap that left this a bare string.
  @JsonKey(unknownEnumValue: BlockKind.unknown)
  final BlockKind kind;
  final int rounds;
  final int restBetweenRoundsSeconds;

  Map<String, dynamic> toJson() => _$BlockSnapshotToJson(this);
}

/// The item half of the prescription snapshot.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ItemSnapshot {
  const ItemSnapshot({
    required this.sortOrder,
    required this.targetKind,
    required this.sets,
    required this.restSeconds,
    this.targetMin,
    this.targetMax,
    this.tempo,
    this.perSide = false,
    this.targetRpe,
  });

  factory ItemSnapshot.fromJson(Map<String, dynamic> json) =>
      _$ItemSnapshotFromJson(json);

  final int sortOrder;

  /// `target_kind`; decides the unit of [targetMin] and [targetMax].
  @JsonKey(unknownEnumValue: TargetKind.unknown)
  final TargetKind targetKind;

  /// `numeric(8,2)` on the wire, so an integer or a decimal may arrive.
  final num? targetMin;
  final num? targetMax;
  final int sets;
  final int restSeconds;
  final String? tempo;

  /// Snapshot version 3 (rpc-workout-runtime 1.5.0, RFC-0001 §D): the target
  /// is done on each side. Versions 1 and 2 have no key and read as false.
  ///
  /// Written only when true, so a version 1 or 2 row round-trips unchanged.
  @JsonKey(defaultValue: false, includeIfNull: false, toJson: perSideToJson)
  final bool perSide;

  /// Version 3's effort ceiling on a 1–10 scale; null = none (and on
  /// versions 1 and 2).
  @JsonKey(includeIfNull: false)
  final int? targetRpe;

  Map<String, dynamic> toJson() => _$ItemSnapshotToJson(this);
}

/// `per_side` on the wire: `true`, or absent (read as false).
bool? perSideToJson(bool perSide) => perSide ? true : null;

/// The optional `prescription.adjustment` object of snapshot version 2
/// (rpc-workout-runtime 1.2.0, RFC-0004 §C.4): the enrolment's difficulty
/// level when the session started. Absent means level 0. `item` already holds
/// the effective targets; this only says where they came from.
///
/// Hand-written like [ProgramDayWorkout]: exempt rows carry `exempt` instead
/// of the base values, and an unexpected shape decodes to null, not a crash.
class SnapshotAdjustment {
  const SnapshotAdjustment({
    required this.level,
    required this.ruleVersion,
    required this.applied,
    this.adjustmentId,
    this.baseTargetMin,
    this.baseTargetMax,
    this.exempt,
  });

  static SnapshotAdjustment? maybeFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final level = (json['level'] as num?)?.toInt();
    if (level == null) return null;
    return SnapshotAdjustment(
      level: level,
      ruleVersion: (json['rule_version'] as num?)?.toInt() ?? 0,
      applied: json['applied'] as bool? ?? false,
      adjustmentId: json['adjustment_id'] as String?,
      baseTargetMin: json['base_target_min'] as num?,
      baseTargetMax: json['base_target_max'] as num?,
      exempt: json['exempt'] as String?,
    );
  }

  static Map<String, dynamic>? toJsonOrNull(SnapshotAdjustment? value) =>
      value?.toJson();

  /// `-2`..`2`; never 0 on the wire (a level-0 snapshot has no `adjustment`).
  final int level;
  final int ruleVersion;

  /// False for an exempt row (warm-up, cool-down, a distance target).
  final bool applied;
  final String? adjustmentId;
  final num? baseTargetMin;
  final num? baseTargetMax;

  /// `warmup`, `cooldown`, `kind` or `exercise` when not [applied].
  final String? exempt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'level': level,
    'rule_version': ruleVersion,
    'adjustment_id': ?adjustmentId,
    'applied': applied,
    'base_target_min': ?baseTargetMin,
    'base_target_max': ?baseTargetMax,
    'exempt': ?exempt,
  };
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class PrescriptionSnapshot {
  const PrescriptionSnapshot({
    required this.snapshotVersion,
    required this.block,
    required this.item,
    this.adjustment,
  });

  factory PrescriptionSnapshot.fromJson(Map<String, dynamic> json) =>
      _$PrescriptionSnapshotFromJson(json);

  final int snapshotVersion;
  final BlockSnapshot block;
  final ItemSnapshot item;

  /// Version 2's provenance object; null at level 0 and on version 1.
  @JsonKey(
    fromJson: SnapshotAdjustment.maybeFromJson,
    toJson: SnapshotAdjustment.toJsonOrNull,
    includeIfNull: false,
  )
  final SnapshotAdjustment? adjustment;

  Map<String, dynamic> toJson() => _$PrescriptionSnapshotToJson(this);
}

/// One `session_exercises` row from the `start_workout` snapshot.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SessionExerciseSnapshot {
  const SessionExerciseSnapshot({
    required this.sessionExerciseId,
    required this.sortOrder,
    required this.workoutItemId,
    required this.prescribedExerciseReleaseId,
    required this.exerciseReleaseId,
    required this.prescription,
    this.substitutionReason,
  });

  factory SessionExerciseSnapshot.fromJson(Map<String, dynamic> json) =>
      _$SessionExerciseSnapshotFromJson(json);

  final String sessionExerciseId;
  final int sortOrder;

  /// Null exactly for a custom row (`origin: "custom"`, rpc-workout-runtime
  /// 1.4.0); the client matches such a row by [sortOrder].
  final String? workoutItemId;
  final String prescribedExerciseReleaseId;

  /// Differs from [prescribedExerciseReleaseId] when the user substituted.
  final String exerciseReleaseId;
  final String? substitutionReason;
  final PrescriptionSnapshot prescription;

  bool get isSubstituted => exerciseReleaseId != prescribedExerciseReleaseId;

  Map<String, dynamic> toJson() => _$SessionExerciseSnapshotToJson(this);
}

/// Result of `start_workout`, `start_free_workout` and `start_custom_workout`
/// (workout runtime RPCs v1). [enrollmentId] and [programDayId] are both null
/// for a free or custom session (rpc-workout-runtime 1.1.0, RFC-0003);
/// [workoutReleaseId] is null and [customTitle] set for a custom one (1.4.0,
/// RFC-0008).
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class StartWorkoutResult {
  const StartWorkoutResult({
    required this.sessionId,
    required this.clientSessionId,
    required this.enrollmentId,
    required this.programDayId,
    required this.workoutReleaseId,
    required this.status,
    required this.startedAt,
    required this.created,
    this.exercises = const <SessionExerciseSnapshot>[],
    this.customWorkoutId,
    this.customTitle,
    this.resume,
  });

  factory StartWorkoutResult.fromJson(Map<String, dynamic> json) =>
      _$StartWorkoutResultFromJson(json);

  final String sessionId;
  final String clientSessionId;
  final String? enrollmentId;
  final String? programDayId;

  /// Null for a custom session (rpc-workout-runtime 1.4.0).
  final String? workoutReleaseId;
  final WorkoutSessionStatus status;
  final DateTime startedAt;

  /// False when the same `client_session_id` was replayed.
  final bool created;
  final List<SessionExerciseSnapshot> exercises;

  /// The definition a custom run came from; null once it was deleted, and for
  /// every other kind.
  @JsonKey(includeIfNull: false)
  final String? customWorkoutId;

  /// The definition's name at start; set exactly for a custom session.
  @JsonKey(includeIfNull: false)
  final String? customTitle;

  /// Set only by `resume_workout` (rpc-workout-runtime 1.6.0).
  @JsonKey(includeIfNull: false)
  final ResumeInfo? resume;

  Map<String, dynamic> toJson() => _$StartWorkoutResultToJson(this);
}

/// One item of the `p_sets` payload of `record_set_logs`.
@JsonSerializable(
  fieldRename: FieldRename.snake,
  explicitToJson: true,
  includeIfNull: true,
)
class SetLogInput {
  const SetLogInput({
    required this.clientSetId,
    required this.sessionExerciseId,
    required this.setNumber,
    required this.completionState,
    required this.performedAt,
    this.roundNumber = 1,
    this.reps,
    this.durationSeconds,
    this.distanceMetres,
    this.loadKg,
    this.rpe,
  });

  factory SetLogInput.fromJson(Map<String, dynamic> json) =>
      _$SetLogInputFromJson(json);

  final String clientSetId;
  final String sessionExerciseId;

  /// 1-50, default 1.
  final int roundNumber;

  /// 1-99.
  final int setNumber;
  final SetCompletionState completionState;
  final int? reps;
  final int? durationSeconds;
  final num? distanceMetres;
  final num? loadKg;

  /// 1.0-10.0 in 0.5 steps.
  final num? rpe;
  final DateTime performedAt;

  Map<String, dynamic> toJson() => _$SetLogInputToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SetLogResult {
  const SetLogResult({
    required this.clientSetId,
    required this.setLogId,
    required this.outcome,
  });

  factory SetLogResult.fromJson(Map<String, dynamic> json) =>
      _$SetLogResultFromJson(json);

  final String clientSetId;
  final String setLogId;
  final SetLogOutcome outcome;

  Map<String, dynamic> toJson() => _$SetLogResultToJson(this);
}

/// Result of `record_set_logs`. The batch commits or nothing does.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class RecordSetLogsResult {
  const RecordSetLogsResult({
    required this.sessionId,
    this.results = const <SetLogResult>[],
  });

  factory RecordSetLogsResult.fromJson(Map<String, dynamic> json) =>
      _$RecordSetLogsResultFromJson(json);

  final String sessionId;
  final List<SetLogResult> results;

  Map<String, dynamic> toJson() => _$RecordSetLogsResultToJson(this);
}

/// Totals computed from `completed` set logs.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutTotals {
  const WorkoutTotals({
    required this.completedSets,
    required this.skippedSets,
    required this.totalReps,
    required this.totalVolumeKg,
    required this.totalDurationSeconds,
  });

  factory WorkoutTotals.fromJson(Map<String, dynamic> json) =>
      _$WorkoutTotalsFromJson(json);

  final int completedSets;
  final int skippedSets;
  final int totalReps;

  /// Sum of `load_kg * reps` over completed sets carrying both values.
  final num totalVolumeKg;
  final int totalDurationSeconds;

  Map<String, dynamic> toJson() => _$WorkoutTotalsToJson(this);
}

/// The enrollment state `complete_workout` reports back, so the client can
/// refresh without a second read.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class EnrollmentStateSummary {
  const EnrollmentStateSummary({
    required this.enrollmentId,
    required this.status,
    this.completedAt,
  });

  factory EnrollmentStateSummary.fromJson(Map<String, dynamic> json) =>
      _$EnrollmentStateSummaryFromJson(json);

  final String enrollmentId;
  final EnrollmentStatus status;
  final DateTime? completedAt;

  Map<String, dynamic> toJson() => _$EnrollmentStateSummaryToJson(this);
}

/// Result of `complete_workout`.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class CompleteWorkoutResult {
  const CompleteWorkoutResult({
    required this.sessionId,
    required this.clientSessionId,
    required this.status,
    required this.startedAt,
    required this.finishedAt,
    required this.finishedLocalDate,
    required this.activeDurationSeconds,
    required this.alreadyCompleted,
    required this.totals,
    this.enrollment,
  });

  factory CompleteWorkoutResult.fromJson(Map<String, dynamic> json) =>
      _$CompleteWorkoutResultFromJson(json);

  final String sessionId;
  final String clientSessionId;
  final WorkoutSessionStatus status;
  final DateTime startedAt;
  final DateTime finishedAt;

  /// `finished_at` rendered in the profile timezone; a date, not an instant.
  final String finishedLocalDate;
  final int activeDurationSeconds;

  /// True when a completion replay found the session already completed.
  final bool alreadyCompleted;
  final WorkoutTotals totals;

  /// Null for a free session: `complete_workout` answers `"enrollment": null`
  /// (rpc-workout-runtime 1.1.0).
  final EnrollmentStateSummary? enrollment;

  Map<String, dynamic> toJson() => _$CompleteWorkoutResultToJson(this);
}

/// How far a session got (rpc-workout-runtime 1.6.0, RFC-0010 §C.4): the
/// leading exercises in `sort_order` that hold a set log, after a
/// resumption's offset, over every exercise of the snapshot.
@JsonSerializable(fieldRename: FieldRename.snake)
class SessionProgress {
  const SessionProgress({
    required this.done,
    required this.total,
    required this.percent,
  });

  factory SessionProgress.fromJson(Map<String, dynamic> json) =>
      _$SessionProgressFromJson(json);

  /// The server's rule on the History embed (data-access 1.9.0,
  /// `private.session_progress`): [rows] are the session's exercises with
  /// their set-log counts, in any order; [resumeFromSortOrder] is a
  /// resumption's first position (the source's exercises before it count
  /// as done). Positions are ranks over `sort_order` (BEP2-D05).
  factory SessionProgress.fromRows(
    List<SessionProgressRow> rows, {
    int? resumeFromSortOrder,
  }) {
    final ordered = <SessionProgressRow>[...rows]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final total = ordered.length;
    var offset = resumeFromSortOrder == null ? 0 : resumeFromSortOrder - 1;
    if (offset < 0) offset = 0;
    if (offset > total) offset = total;
    var done = offset;
    for (final row in ordered.skip(offset)) {
      if (row.logCount <= 0) break;
      done++;
    }
    return SessionProgress(
      done: done,
      total: total,
      percent: percentOf(done, total),
    );
  }

  final int done;
  final int total;

  /// `round(100 × done ÷ total)`, 0–100; 0 when [total] is 0.
  final int percent;

  /// The server's rounding (`round` half away from zero), clamped to 0–100.
  static int percentOf(int done, int total) {
    if (total <= 0) return 0;
    final value = (100 * done / total).round();
    return value < 0 ? 0 : (value > 100 ? 100 : value);
  }

  Map<String, dynamic> toJson() => _$SessionProgressToJson(this);
}

/// One `session_exercises` row of the History embed
/// `exercises:session_exercises(sort_order,logs:set_logs(count))`
/// (data-access 1.9.0): its position and how many set logs it holds.
class SessionProgressRow {
  const SessionProgressRow({required this.sortOrder, required this.logCount});

  factory SessionProgressRow.fromJson(Map<String, dynamic> json) {
    final logs = json['logs'];
    var count = 0;
    if (logs is List && logs.isNotEmpty && logs.first is Map) {
      count = ((logs.first as Map)['count'] as num?)?.toInt() ?? 0;
    }
    return SessionProgressRow(
      sortOrder: (json['sort_order'] as num).toInt(),
      logCount: count,
    );
  }

  final int sortOrder;
  final int logCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sort_order': sortOrder,
    'logs': <Map<String, dynamic>>[
      <String, dynamic>{'count': logCount},
    ],
  };
}

/// Result of `abandon_workout`. Set logs are kept for history.
///
/// Since rpc-workout-runtime 1.6.0 the server decides the verdict ([status]
/// is `partial` when a completed set exists, else `abandoned`) and answers
/// the local day, the active time and the [progress]; a document stored by
/// an older build has none of the three.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class AbandonWorkoutResult {
  const AbandonWorkoutResult({
    required this.sessionId,
    required this.status,
    required this.finishedAt,
    required this.alreadyAbandoned,
    this.finishedLocalDate,
    this.activeDurationSeconds,
    this.progress,
  });

  factory AbandonWorkoutResult.fromJson(Map<String, dynamic> json) =>
      _$AbandonWorkoutResultFromJson(json);

  final String sessionId;
  @JsonKey(unknownEnumValue: WorkoutSessionStatus.unknown)
  final WorkoutSessionStatus status;
  final DateTime finishedAt;
  final bool alreadyAbandoned;

  /// Set for a `partial` verdict, null for `abandoned`.
  @JsonKey(includeIfNull: false)
  final String? finishedLocalDate;
  @JsonKey(includeIfNull: false)
  final int? activeDurationSeconds;
  @JsonKey(includeIfNull: false)
  final SessionProgress? progress;

  /// The session counts (streak, weekly goal, History): RFC-0010 §C.6.
  bool get isPartial => status == WorkoutSessionStatus.partial;

  Map<String, dynamic> toJson() => _$AbandonWorkoutResultToJson(this);
}

/// The `resume` object of `resume_workout` (rpc-workout-runtime 1.6.0): the
/// source session and where the resumption starts.
@JsonSerializable(fieldRename: FieldRename.snake)
class ResumeInfo {
  const ResumeInfo({
    required this.sourceSessionId,
    required this.nextSortOrder,
    required this.done,
    required this.total,
    required this.percent,
  });

  factory ResumeInfo.fromJson(Map<String, dynamic> json) =>
      _$ResumeInfoFromJson(json);

  final String sourceSessionId;

  /// The first `sort_order` the player plays; the ones before are done.
  final int nextSortOrder;
  final int done;
  final int total;
  final int percent;

  Map<String, dynamic> toJson() => _$ResumeInfoToJson(this);
}

/// One row of the History embed `resumed_by:workout_sessions!resumes_session_id(id,status)`
/// (data-access 1.9.0): a session that resumes this one.
class ResumedByRow {
  const ResumedByRow({required this.id, required this.status});

  factory ResumedByRow.fromJson(Map<String, dynamic> json) => ResumedByRow(
    id: json['id'] as String,
    status: switch (json['status']) {
      'active' => WorkoutSessionStatus.active,
      'completed' => WorkoutSessionStatus.completed,
      'abandoned' => WorkoutSessionStatus.abandoned,
      'partial' => WorkoutSessionStatus.partial,
      _ => WorkoutSessionStatus.unknown,
    },
  );

  final String id;
  final WorkoutSessionStatus status;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'status': status.name,
  };
}

/// A substitution entry of the `p_substitutions` payload of `start_workout`.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutSubstitution {
  const WorkoutSubstitution({
    required this.workoutItemId,
    required this.exerciseId,
    this.reason = 'user_choice',
  });

  factory WorkoutSubstitution.fromJson(Map<String, dynamic> json) =>
      _$WorkoutSubstitutionFromJson(json);

  final String workoutItemId;
  final String exerciseId;

  /// At most 200 characters.
  final String reason;

  Map<String, dynamic> toJson() => _$WorkoutSubstitutionToJson(this);
}

/// One `workout_sessions` row as the enrollment history read returns it
/// (`data-access.v1.md`, "Readable resources"): enough to mark a program day
/// completed and to find a session by its client id after a reconnect.
///
/// [enrollmentId], [finishedLocalDate] and [day] are the three columns the
/// **cross-enrollment** history read adds on top of that select
/// (`data-access.v1.md` 1.0.5, S18). They are null for the enrollment-scoped
/// read, which does not ask for them and does not need them: it already knows
/// the enrollment, and its caller resolves the day from the enrollment's own
/// release.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutSessionSummary {
  const WorkoutSessionSummary({
    required this.id,
    required this.clientSessionId,
    required this.planDayId,
    required this.status,
    required this.startedAt,
    this.finishedAt,
    this.enrollmentId,
    this.finishedLocalDate,
    this.day,
    this.workoutRelease,
    this.activeDurationSeconds,
    this.customWorkoutId,
    this.customTitle,
    this.resumesSessionId,
    this.resumeFromSortOrder,
    this.progressRows,
    this.resumedBy,
  });

  factory WorkoutSessionSummary.fromJson(Map<String, dynamic> json) =>
      _$WorkoutSessionSummaryFromJson(json);

  final String id;
  final String clientSessionId;

  /// `program_day_id`, null for a free session (data-access 1.1.0: enrolment
  /// and day are both null, never only one).
  @JsonKey(name: 'program_day_id')
  final String? planDayId;

  /// Whether this is a free workout outside a programme (RFC-0003).
  bool get isFree => planDayId == null;
  @JsonKey(unknownEnumValue: WorkoutSessionStatus.unknown)
  final WorkoutSessionStatus status;
  final DateTime startedAt;
  final DateTime? finishedAt;

  /// The enrollment this session belongs to; only the cross-enrollment read
  /// selects it.
  final String? enrollmentId;

  /// `YYYY-MM-DD`, the server's own stamp of the local day this session was
  /// completed on, in the profile timezone in force at that moment
  /// (S04-D16). Null for an `active` or `abandoned` session, which the
  /// schema's own status check keeps unstamped, and null for a read that
  /// does not select it. Prefer it over converting [finishedAt] on the
  /// device: every server-side metric counts days by this column, and the
  /// device's own timezone need not be the profile's.
  final String? finishedLocalDate;

  /// The scheduled program day this session belongs to, embedded so a
  /// session of a program the caller has already left can still be labelled
  /// without loading that program's release.
  final ProgramDayView? day;

  /// The session's own workout release with its titles; only the
  /// whole-history read embeds it (data-access 1.1.0). A free row is
  /// labelled by it instead of a programme day.
  final SessionWorkoutRelease? workoutRelease;

  /// `active_duration_seconds`, named by the whole-history read since
  /// data-access 1.5.0 (RFC-0007 §D.3): the time History shows and the
  /// calorie estimate's input. Null for a read that does not select it.
  final int? activeDurationSeconds;

  /// data-access 1.6.0 (RFC-0008): the definition a custom session came from,
  /// null once deleted ([customTitle] stays). Null for every other kind.
  @JsonKey(includeIfNull: false)
  final String? customWorkoutId;

  /// The custom definition's name at start; set exactly for a custom session,
  /// whose [workoutRelease] is null.
  @JsonKey(includeIfNull: false)
  final String? customTitle;

  /// A user-built custom workout (RFC-0008 §B.2).
  bool get isCustom => customTitle != null;

  /// data-access 1.9.0 (RFC-0010 §C.4): the partial session this one
  /// resumes, and its first position; null for an ordinary session.
  @JsonKey(includeIfNull: false)
  final String? resumesSessionId;
  @JsonKey(includeIfNull: false)
  final int? resumeFromSortOrder;

  /// The History embed `exercises:session_exercises(sort_order,logs:set_logs(count))`;
  /// null for a read that does not select it.
  @JsonKey(
    name: 'exercises',
    fromJson: _progressRowsFromJson,
    toJson: _progressRowsToJson,
    includeIfNull: false,
  )
  final List<SessionProgressRow>? progressRows;

  /// The History embed `resumed_by:workout_sessions!resumes_session_id(id,status)`:
  /// the session that resumes this one (at most one); null when not read.
  @JsonKey(
    fromJson: _resumedByFromJson,
    toJson: _resumedByToJson,
    includeIfNull: false,
  )
  final List<ResumedByRow>? resumedBy;

  /// "x %" of a partial row (RFC-0010 §C.5), from the embed with the
  /// server's rule; null when the read did not embed the exercises.
  SessionProgress? get progress {
    final rows = progressRows;
    if (rows == null) return null;
    return SessionProgress.fromRows(
      rows,
      resumeFromSortOrder: resumeFromSortOrder,
    );
  }

  bool get isPartial => status == WorkoutSessionStatus.partial;

  /// Whether "Continue x %" may be offered for this row, judged on the row
  /// alone: a partial session nothing resumes yet (data-access 1.9.0). The
  /// caller also hides it for a programme row whose enrolment is no longer
  /// the active one; `resume_workout` stays the judge
  /// (`SESSION_NOT_RESUMABLE`).
  bool get canContinue => isPartial && (resumedBy?.isEmpty ?? false);

  Map<String, dynamic> toJson() => _$WorkoutSessionSummaryToJson(this);
}

List<SessionProgressRow>? _progressRowsFromJson(Object? json) => json is List
    ? <SessionProgressRow>[
        for (final row in json)
          if (row is Map<String, dynamic>) SessionProgressRow.fromJson(row),
      ]
    : null;

List<Map<String, dynamic>>? _progressRowsToJson(
  List<SessionProgressRow>? rows,
) => rows?.map((row) => row.toJson()).toList();

List<ResumedByRow>? _resumedByFromJson(Object? json) => json is List
    ? <ResumedByRow>[
        for (final row in json)
          if (row is Map<String, dynamic>) ResumedByRow.fromJson(row),
      ]
    : null;

List<Map<String, dynamic>>? _resumedByToJson(List<ResumedByRow>? rows) =>
    rows?.map((row) => row.toJson()).toList();

/// Re-exported so a caller importing the workout models also sees the shared
/// enrollment status enum used by [EnrollmentStateSummary].
typedef WorkoutEnrollmentStatus = EnrollmentStatus;
