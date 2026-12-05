import '../../../core/errors/azm_error.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart';
import 'session_feedback.dart';
import 'workout_plan.dart';

/// Where one locally recorded write stands against the server.
enum LocalSyncStatus { pending, synced, failed }

/// The local lifecycle of a session. `completing` means the user is done and
/// the completion or abandonment has not been confirmed by the server yet.
enum LocalSessionStatus { active, completing, completed, abandoned }

enum CompletionKind { complete, abandon }

/// A set the user logged, stored on the device before it reaches the server
/// (ADR-0004). `clientSetId` is the idempotency key; a replay with the same id
/// is `unchanged` or `updated`, never a duplicate.
class LocalSetLog {
  const LocalSetLog({
    required this.clientSetId,
    required this.exerciseIndex,
    required this.workoutItemId,
    required this.roundNumber,
    required this.setNumber,
    required this.completionState,
    required this.performedAt,
    this.reps,
    this.durationSeconds,
    this.distanceMetres,
    this.loadKg,
    this.rpe,
    this.syncStatus = LocalSyncStatus.pending,
    this.outcome,
    this.failureCode,
    this.failureKind,
  });

  factory LocalSetLog.fromJson(Map<String, dynamic> json) {
    final outcome = json['outcome'] as String?;
    final kind = json['failure_kind'] as String?;
    return LocalSetLog(
      clientSetId: json['client_set_id'] as String,
      exerciseIndex: json['exercise_index'] as int,
      workoutItemId: json['workout_item_id'] as String,
      roundNumber: json['round_number'] as int,
      setNumber: json['set_number'] as int,
      completionState: json['completion_state'] == 'skipped'
          ? SetCompletionState.skipped
          : SetCompletionState.completed,
      performedAt: DateTime.parse(json['performed_at'] as String).toUtc(),
      reps: json['reps'] as int?,
      durationSeconds: json['duration_seconds'] as int?,
      distanceMetres: json['distance_metres'] as num?,
      loadKg: json['load_kg'] as num?,
      rpe: json['rpe'] as num?,
      syncStatus: LocalSyncStatus.values.firstWhere(
        (value) => value.name == json['sync_status'],
        orElse: () => LocalSyncStatus.pending,
      ),
      outcome: outcome == null
          ? null
          : SetLogOutcome.values.firstWhere(
              (value) => value.name == outcome,
              orElse: () => SetLogOutcome.unchanged,
            ),
      failureCode: json['failure_code'] as String?,
      failureKind: kind == null
          ? null
          : AzmErrorKind.values.firstWhere(
              (value) => value.name == kind,
              orElse: () => AzmErrorKind.unknown,
            ),
    );
  }

  final String clientSetId;
  final int exerciseIndex;
  final String workoutItemId;
  final int roundNumber;
  final int setNumber;
  final SetCompletionState completionState;
  final DateTime performedAt;
  final int? reps;
  final int? durationSeconds;
  final num? distanceMetres;
  final num? loadKg;
  final num? rpe;
  final LocalSyncStatus syncStatus;

  /// The server's answer for this set once synced.
  final SetLogOutcome? outcome;

  /// The AZM wire code (or null) and client kind of the failure that rejected
  /// this set, when [syncStatus] is `failed`.
  final String? failureCode;
  final AzmErrorKind? failureKind;

  bool get isPending => syncStatus == LocalSyncStatus.pending;
  bool get isCompleted => completionState == SetCompletionState.completed;

  /// The failure as the UI renders it. Rebuilt from the persisted code so a
  /// message survives a restart.
  AzmFailure? get failure {
    if (syncStatus != LocalSyncStatus.failed) return null;
    final code = AzmErrorCode.fromWire(failureCode);
    if (code != null) return AzmFailure.code(code);
    return AzmFailure(kind: failureKind ?? AzmErrorKind.unknown);
  }

  SetLogInput toInput(String sessionExerciseId) => SetLogInput(
    clientSetId: clientSetId,
    sessionExerciseId: sessionExerciseId,
    roundNumber: roundNumber,
    setNumber: setNumber,
    completionState: completionState,
    reps: reps,
    durationSeconds: durationSeconds,
    distanceMetres: distanceMetres,
    loadKg: loadKg,
    rpe: rpe,
    performedAt: performedAt,
  );

  LocalSetLog copyWith({
    LocalSyncStatus? syncStatus,
    SetLogOutcome? outcome,
    AzmFailure? failure,
    bool clearFailure = false,
  }) {
    return LocalSetLog(
      clientSetId: clientSetId,
      exerciseIndex: exerciseIndex,
      workoutItemId: workoutItemId,
      roundNumber: roundNumber,
      setNumber: setNumber,
      completionState: completionState,
      performedAt: performedAt,
      reps: reps,
      durationSeconds: durationSeconds,
      distanceMetres: distanceMetres,
      loadKg: loadKg,
      rpe: rpe,
      syncStatus: syncStatus ?? this.syncStatus,
      outcome: outcome ?? this.outcome,
      failureCode: clearFailure
          ? null
          : (failure?.code?.wireName ?? failureCode),
      failureKind: clearFailure ? null : (failure?.kind ?? failureKind),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'client_set_id': clientSetId,
    'exercise_index': exerciseIndex,
    'workout_item_id': workoutItemId,
    'round_number': roundNumber,
    'set_number': setNumber,
    'completion_state': completionState.name,
    'performed_at': performedAt.toUtc().toIso8601String(),
    'reps': reps,
    'duration_seconds': durationSeconds,
    'distance_metres': distanceMetres,
    'load_kg': loadKg,
    'rpe': rpe,
    'sync_status': syncStatus.name,
    'outcome': outcome?.name,
    'failure_code': failureCode,
    'failure_kind': failureKind?.name,
  };
}

/// The final call the user asked for, kept until the server confirms it so a
/// retry sends the same `finished_at` and duration.
class PendingCompletion {
  const PendingCompletion({
    required this.kind,
    required this.finishedAt,
    required this.activeDurationSeconds,
  });

  factory PendingCompletion.fromJson(Map<String, dynamic> json) {
    return PendingCompletion(
      kind: json['kind'] == 'abandon'
          ? CompletionKind.abandon
          : CompletionKind.complete,
      finishedAt: DateTime.parse(json['finished_at'] as String).toUtc(),
      activeDurationSeconds: json['active_duration_seconds'] as int,
    );
  }

  final CompletionKind kind;
  final DateTime finishedAt;
  final int activeDurationSeconds;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': kind.name,
    'finished_at': finishedAt.toUtc().toIso8601String(),
    'active_duration_seconds': activeDurationSeconds,
  };
}

/// Everything the device keeps about the workout in flight, so the app can
/// resume after a kill and replay every write with its original identity.
class LocalWorkoutSession {
  const LocalWorkoutSession({
    required this.clientSessionId,
    required this.enrollmentId,
    required this.programDayId,
    required this.startedAt,
    required this.plan,
    this.contentLocale = 'ar',
    this.sessionId,
    this.startSynced = false,
    this.status = LocalSessionStatus.active,
    this.stepIndex = 0,
    this.isPaused = false,
    this.stepElapsedSeconds = 0,
    this.restExtensionSeconds = 0,
    this.accumulatedActiveSeconds = 0,
    this.setLogs = const <LocalSetLog>[],
    this.pendingCompletion,
    this.completionSynced = false,
    this.completionResult,
    this.abandonResult,
    this.closedByServer = false,
    this.feedback,
    this.pendingFeedback,
    this.feelSkipped = false,
    this.quitReasonAsked = false,
    this.heldQuitReason,
    this.carriedFeedback = const <CarriedFeedback>[],
    this.dismissed = false,
    this.customWorkoutId,
    this.customTitle,
    this.customRestSeconds,
    this.customItems = const <CustomWorkoutStartItem>[],
  });

  factory LocalWorkoutSession.fromJson(Map<String, dynamic> json) {
    final version = json['schema_version'];
    if (version != schemaVersion) {
      throw FormatException('unsupported local session schema $version');
    }
    final completion = json['completion_result'];
    final abandonment = json['abandon_result'];
    final pending = json['pending_completion'];
    final feedback = json['feedback'];
    final pendingFeedback = json['pending_feedback'];
    return LocalWorkoutSession(
      clientSessionId: json['client_session_id'] as String,
      enrollmentId: json['enrollment_id'] as String?,
      programDayId: json['program_day_id'] as String?,
      startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
      plan: WorkoutPlan.fromJson(json['plan'] as Map<String, dynamic>),
      contentLocale: json['content_locale'] as String? ?? 'ar',
      sessionId: json['session_id'] as String?,
      startSynced: json['start_synced'] as bool? ?? false,
      status: LocalSessionStatus.values.firstWhere(
        (value) => value.name == json['status'],
        orElse: () => LocalSessionStatus.active,
      ),
      stepIndex: json['step_index'] as int? ?? 0,
      isPaused: json['is_paused'] as bool? ?? false,
      stepElapsedSeconds: json['step_elapsed_seconds'] as int? ?? 0,
      restExtensionSeconds: json['rest_extension_seconds'] as int? ?? 0,
      accumulatedActiveSeconds: json['accumulated_active_seconds'] as int? ?? 0,
      setLogs: (json['set_logs'] as List<dynamic>? ?? const <dynamic>[])
          .map((row) => LocalSetLog.fromJson(row as Map<String, dynamic>))
          .toList(growable: false),
      pendingCompletion: pending == null
          ? null
          : PendingCompletion.fromJson(pending as Map<String, dynamic>),
      completionSynced: json['completion_synced'] as bool? ?? false,
      completionResult: completion == null
          ? null
          : CompleteWorkoutResult.fromJson(completion as Map<String, dynamic>),
      abandonResult: abandonment == null
          ? null
          : AbandonWorkoutResult.fromJson(abandonment as Map<String, dynamic>),
      closedByServer: json['closed_by_server'] as bool? ?? false,
      feedback: feedback == null
          ? null
          : FeedbackAnswer.fromJson(feedback as Map<String, dynamic>),
      pendingFeedback: pendingFeedback == null
          ? null
          : FeedbackAnswer.fromJson(pendingFeedback as Map<String, dynamic>),
      feelSkipped: json['feel_skipped'] as bool? ?? false,
      // A document written before FB2a never asked; it must not ask now.
      quitReasonAsked: json['quit_reason_asked'] as bool? ?? true,
      heldQuitReason: SessionQuitReason.fromWire(json['held_quit_reason']),
      carriedFeedback:
          (json['carried_feedback'] as List<dynamic>? ?? const <dynamic>[])
              .map(
                (row) => CarriedFeedback.fromJson(row as Map<String, dynamic>),
              )
              .toList(growable: false),
      dismissed: json['dismissed'] as bool? ?? false,
      customWorkoutId: json['custom_workout_id'] as String?,
      customTitle: json['custom_title'] as String?,
      customRestSeconds: (json['custom_rest_seconds'] as num?)?.toInt(),
      customItems: (json['custom_items'] as List<dynamic>? ?? const <dynamic>[])
          .map(
            (row) =>
                CustomWorkoutStartItem.fromJson(row as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  /// Version 1 since S13. SF3 added `rest_extension_seconds` additively with
  /// a default of 0 instead of bumping it: a document written before SF3
  /// loads with no extension, and one written by SF3 still loads in a build
  /// that predates it (`fromJson` ignores keys it does not know), losing only
  /// the extension of a rest in flight.
  ///
  /// RFC-0003 §4.2 (FW2a) made `enrollment_id` and `program_day_id`
  /// nullable without a bump either: every document an older build wrote
  /// carries both keys and still parses; a free session writes both null.
  ///
  /// RFC-0004 (FB2a) added the feedback keys the same way: a document
  /// written before them loads with no answer, nothing pending, and the quit
  /// question already settled, so a restored summary never asks it late.
  ///
  /// RFC-0008 §C.6 (CW1b-2) added the custom keys the same way:
  /// `custom_workout_id`, `custom_title`, `custom_rest_seconds` and
  /// `custom_items` (the exact `start_custom_workout` payload). A document
  /// without them is a programme or free session, as before.
  static const int schemaVersion = 1;

  final String clientSessionId;

  /// Both null for a free workout (RFC-0003), never only one.
  final String? enrollmentId;
  final String? programDayId;
  final DateTime startedAt;
  final WorkoutPlan plan;

  /// The locale the plan's exercise names and media were read in. The player
  /// re-reads them when the content locale changes (`ar`/`en`).
  final String contentLocale;

  /// Server id, known once `start_workout` has answered.
  final String? sessionId;
  final bool startSynced;
  final LocalSessionStatus status;

  /// Position in [WorkoutPlan.steps].
  final int stepIndex;
  final bool isPaused;

  /// Seconds already spent in the current step, folded in whenever the
  /// running segment closes (pause, advance, persist). A countdown resumes
  /// from here after a restart.
  final int stepElapsedSeconds;

  /// Seconds the user added to the **current** rest ("+20 s", WKO-17). Never
  /// a preference: it resets to 0 whenever the step changes (UI_CONTRACT,
  /// "Rest extension changes the current rest only"). Persisted so a kill
  /// mid-rest restores the same remaining time.
  final int restExtensionSeconds;

  /// Active seconds folded in so far, excluding pauses. The running segment
  /// is added on top by the controller and is not persisted until it closes.
  final int accumulatedActiveSeconds;
  final List<LocalSetLog> setLogs;
  final PendingCompletion? pendingCompletion;
  final bool completionSynced;
  final CompleteWorkoutResult? completionResult;
  final AbandonWorkoutResult? abandonResult;

  /// The server closed this session (completed or abandoned it) while this
  /// device still held it open, and the local state converged to the
  /// server's record (`rpc-workout-runtime.v1.md`, client recovery notes).
  /// The summary says so instead of presenting the server's totals as this
  /// device's own completion.
  final bool closedByServer;

  /// What the user answered on this session's summary or quit sheet, kept so
  /// the screen shows it after the answer has been sent (RFC-0004 §D.1).
  final FeedbackAnswer? feedback;

  /// The answer still to be upserted to `session_feedback` (`pendingFeedback`,
  /// RFC-0004 §B.4). It is sent after the closing call and never counts as
  /// unsynced work: feedback never blocks or delays the completion sync.
  final FeedbackAnswer? pendingFeedback;

  /// The user tapped "Skip" on "How did that feel?".
  final bool feelSkipped;

  /// The quit-reason sheet was already shown for this session (answered,
  /// skipped or dismissed), so the summary does not open it again.
  final bool quitReasonAsked;

  /// RP3b (1.8.0 `p103`): the reason the user gave on the blue "Quit"
  /// screen while leaving the workout for later. It is kept on the device
  /// only and is not feedback yet: it becomes the quit reason of the closing
  /// call if this session is later ended with "Quit" (RFC-0004 §D.2 order),
  /// and is dropped when the user continues or restarts the workout.
  final SessionQuitReason? heldQuitReason;

  /// Answers for earlier, already closed sessions not sent yet.
  final List<CarriedFeedback> carriedFeedback;

  /// The user left this finished session's summary while feedback was still
  /// pending: the document is kept only to deliver it, never shown again.
  final bool dismissed;

  /// CW1b-2: the definition a custom run came from. Sent with every replay;
  /// the server keeps it only while it is still the caller's definition.
  final String? customWorkoutId;

  /// The definition's name at start; set exactly for a custom run.
  final String? customTitle;

  /// The rest between exercises the run started with.
  final int? customRestSeconds;

  /// The exact `p_items` of the first `start_custom_workout` attempt, so
  /// every replay sends what it sent (rpc-workout-runtime 1.4.0 step 3).
  final List<CustomWorkoutStartItem> customItems;

  String get workoutReleaseId => plan.workoutReleaseId;

  /// A free workout outside a programme: replayed through
  /// `start_free_workout`, never through `start_workout`. Also true for a
  /// custom run, which has no enrolment either: check [isCustom] first.
  bool get isFree => enrollmentId == null;

  /// A user-built custom workout (RFC-0008 §B.2): replayed through
  /// `start_custom_workout` (the recovery notes route by `custom_title`).
  bool get isCustom => customTitle != null;

  bool get isFinished =>
      status == LocalSessionStatus.completed ||
      status == LocalSessionStatus.abandoned;

  /// The set logged in [step]'s slot (exercise, round, set), if any. One slot
  /// holds at most one log: re-logging it reuses its `client_set_id`.
  LocalSetLog? logFor(WorkoutStep step) {
    for (final log in setLogs) {
      if (log.exerciseIndex == step.exerciseIndex &&
          log.roundNumber == step.roundNumber &&
          log.setNumber == step.setNumber) {
        return log;
      }
    }
    return null;
  }

  Iterable<LocalSetLog> get pendingSetLogs =>
      setLogs.where((log) => log.isPending);

  Iterable<LocalSetLog> get failedSetLogs =>
      setLogs.where((log) => log.syncStatus == LocalSyncStatus.failed);

  /// Whether any feedback answer, this session's or a carried one, is still
  /// to be sent. Deliberately not part of [hasUnsyncedWork].
  bool get hasPendingFeedback =>
      pendingFeedback != null || carriedFeedback.isNotEmpty;

  /// This session's answer can go out: the server knows the session and has
  /// confirmed the closing call (the replay order's last step).
  bool get ownFeedbackSendable =>
      pendingFeedback != null &&
      sessionId != null &&
      startSynced &&
      completionSynced;

  /// Whether anything still has to reach the server.
  bool get hasUnsyncedWork =>
      !startSynced ||
      pendingSetLogs.isNotEmpty ||
      (pendingCompletion != null && !completionSynced);

  /// Totals computed on the device with the server's definition
  /// (`rpc-workout-runtime.v1.md`, `complete_workout`): completed sets only,
  /// volume as `load_kg * reps` where both exist. Shown until the server's own
  /// totals arrive, and labelled as such.
  WorkoutTotals get localTotals {
    var completedSets = 0;
    var skippedSets = 0;
    var totalReps = 0;
    num totalVolumeKg = 0;
    var totalDurationSeconds = 0;
    for (final log in setLogs) {
      if (!log.isCompleted) {
        skippedSets++;
        continue;
      }
      completedSets++;
      totalReps += log.reps ?? 0;
      totalDurationSeconds += log.durationSeconds ?? 0;
      if (log.loadKg != null && log.reps != null) {
        totalVolumeKg += log.loadKg! * log.reps!;
      }
    }
    return WorkoutTotals(
      completedSets: completedSets,
      skippedSets: skippedSets,
      totalReps: totalReps,
      totalVolumeKg: totalVolumeKg,
      totalDurationSeconds: totalDurationSeconds,
    );
  }

  LocalWorkoutSession copyWith({
    WorkoutPlan? plan,
    String? contentLocale,
    String? sessionId,
    bool? startSynced,
    LocalSessionStatus? status,
    int? stepIndex,
    bool? isPaused,
    int? stepElapsedSeconds,
    int? restExtensionSeconds,
    int? accumulatedActiveSeconds,
    List<LocalSetLog>? setLogs,
    PendingCompletion? pendingCompletion,
    bool? completionSynced,
    CompleteWorkoutResult? completionResult,
    AbandonWorkoutResult? abandonResult,
    bool? closedByServer,
    FeedbackAnswer? feedback,
    FeedbackAnswer? pendingFeedback,
    bool clearPendingFeedback = false,
    bool? feelSkipped,
    bool? quitReasonAsked,
    SessionQuitReason? heldQuitReason,
    bool clearHeldQuitReason = false,
    List<CarriedFeedback>? carriedFeedback,
    bool? dismissed,
  }) {
    return LocalWorkoutSession(
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      startedAt: startedAt,
      plan: plan ?? this.plan,
      contentLocale: contentLocale ?? this.contentLocale,
      sessionId: sessionId ?? this.sessionId,
      startSynced: startSynced ?? this.startSynced,
      status: status ?? this.status,
      stepIndex: stepIndex ?? this.stepIndex,
      isPaused: isPaused ?? this.isPaused,
      stepElapsedSeconds: stepElapsedSeconds ?? this.stepElapsedSeconds,
      restExtensionSeconds: restExtensionSeconds ?? this.restExtensionSeconds,
      accumulatedActiveSeconds:
          accumulatedActiveSeconds ?? this.accumulatedActiveSeconds,
      setLogs: setLogs ?? this.setLogs,
      pendingCompletion: pendingCompletion ?? this.pendingCompletion,
      completionSynced: completionSynced ?? this.completionSynced,
      completionResult: completionResult ?? this.completionResult,
      abandonResult: abandonResult ?? this.abandonResult,
      closedByServer: closedByServer ?? this.closedByServer,
      feedback: feedback ?? this.feedback,
      pendingFeedback: clearPendingFeedback
          ? null
          : (pendingFeedback ?? this.pendingFeedback),
      feelSkipped: feelSkipped ?? this.feelSkipped,
      quitReasonAsked: quitReasonAsked ?? this.quitReasonAsked,
      heldQuitReason: clearHeldQuitReason
          ? null
          : (heldQuitReason ?? this.heldQuitReason),
      carriedFeedback: carriedFeedback ?? this.carriedFeedback,
      dismissed: dismissed ?? this.dismissed,
      customWorkoutId: customWorkoutId,
      customTitle: customTitle,
      customRestSeconds: customRestSeconds,
      customItems: customItems,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schema_version': schemaVersion,
    'client_session_id': clientSessionId,
    'enrollment_id': enrollmentId,
    'program_day_id': programDayId,
    'started_at': startedAt.toUtc().toIso8601String(),
    'plan': plan.toJson(),
    'content_locale': contentLocale,
    'session_id': sessionId,
    'start_synced': startSynced,
    'status': status.name,
    'step_index': stepIndex,
    'is_paused': isPaused,
    'step_elapsed_seconds': stepElapsedSeconds,
    'rest_extension_seconds': restExtensionSeconds,
    'accumulated_active_seconds': accumulatedActiveSeconds,
    'set_logs': setLogs.map((log) => log.toJson()).toList(),
    'pending_completion': pendingCompletion?.toJson(),
    'completion_synced': completionSynced,
    'completion_result': completionResult?.toJson(),
    'abandon_result': abandonResult?.toJson(),
    'closed_by_server': closedByServer,
    'feedback': feedback?.toJson(),
    'pending_feedback': pendingFeedback?.toJson(),
    'feel_skipped': feelSkipped,
    'quit_reason_asked': quitReasonAsked,
    'held_quit_reason': heldQuitReason?.wireName,
    'carried_feedback': carriedFeedback.map((row) => row.toJson()).toList(),
    'dismissed': dismissed,
    // CW1b-2, additive and written only for a custom run, so a programme or
    // free document is byte-for-byte what an older build wrote.
    if (customTitle != null) ...<String, dynamic>{
      'custom_workout_id': customWorkoutId,
      'custom_title': customTitle,
      'custom_rest_seconds': customRestSeconds,
      'custom_items': customItems.map((item) => item.toJson()).toList(),
    },
  };
}
