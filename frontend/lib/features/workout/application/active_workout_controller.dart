import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart';
import '../../../core/models/workout_release.dart';
import '../../custom_workouts/application/custom_workouts_controller.dart';
import '../../programs/application/plan_adjustment.dart';
import '../data/workout_session_store.dart';
import '../domain/local_workout_session.dart';
import '../domain/session_feedback.dart';
import '../domain/workout_plan.dart';
import '../domain/workout_settings.dart';
import 'feedback_suggestion.dart';
import 'replace_exercise.dart';
import 'workout_clock.dart';
import 'workout_feedback.dart';
import 'workout_preferences.dart';
import 'workout_substitutions.dart';

/// The runtime phase of a workout, from `docs/design/UI_CONTRACT.md`:
///
/// ```text
/// idle → preparing → activeWork
/// activeWork ↔ paused
/// activeWork → activeRest → activeWork
/// activeWork|activeRest → completing → completed
/// ```
///
/// `abandoned` is the terminal phase of `abandon_workout`; the contract's
/// diagram folds it into `completed`, the RPCs do not.
///
/// `preparing` (WKO-11, SR1) is the "get ready" countdown before the first
/// set, and before the current set when a workout restored from the device
/// is resumed. It lives only in memory: the stored document is the same as
/// for the work step it leads into, and no active time is counted while it
/// runs.
enum WorkoutPhase {
  preparing,
  activeWork,
  activeRest,
  paused,
  completing,
  completed,
  abandoned,
}

/// The sync axis of the same contract; it runs in parallel with the phase:
///
/// ```text
/// any active phase → persistedLocally → syncPending → synced
/// syncPending → syncFailed → syncPending
/// ```
enum WorkoutSyncState { persistedLocally, syncPending, synced, syncFailed }

/// The workout in flight as the UI sees it.
class ActiveWorkout {
  const ActiveWorkout({
    required this.session,
    required this.phase,
    required this.syncState,
    required this.activeSeconds,
    required this.stepElapsedSeconds,
    this.failure,
    this.conflictingClientSessionId,
    this.resumedFromStorage = false,
    this.prepareRemainingSeconds,
    this.transitionRestSeconds,
  });

  final LocalWorkoutSession session;
  final WorkoutPhase phase;
  final WorkoutSyncState syncState;

  /// Active seconds so far, including the running segment. Pauses excluded.
  final int activeSeconds;

  /// Seconds spent in the current step, including the running segment.
  final int stepElapsedSeconds;

  /// The last sync failure, if the last attempt failed.
  final AzmFailure? failure;

  /// Set when `start_workout` answered `SESSION_ACTIVE_EXISTS` for another
  /// session: the user must resume or end that one, never start a duplicate.
  final String? conflictingClientSessionId;

  /// True when this state was read back from the device after a restart.
  final bool resumedFromStorage;

  /// Seconds left in the "get ready" countdown; set only while [phase] is
  /// [WorkoutPhase.preparing].
  final int? prepareRemainingSeconds;

  /// The workout settings' "Training rest" (RP3, d079): the length of a rest
  /// between two different exercises ([WorkoutPlan.isTransitionRest]); null
  /// keeps every rest at the programme's own length.
  final int? transitionRestSeconds;

  WorkoutPlan get plan => session.plan;
  String get clientSessionId => session.clientSessionId;

  WorkoutStep? get currentStep => session.stepIndex < plan.steps.length
      ? plan.steps[session.stepIndex]
      : null;

  PlannedExercise? get currentExercise {
    final step = currentStep;
    return step == null ? null : plan.exercises[step.exerciseIndex];
  }

  /// The length of the current timed step: the planned duration, plus the
  /// user's "+20 s" on a rest ([LocalWorkoutSession.restExtensionSeconds]).
  /// Null for a step the user finishes.
  int? get currentStepDurationSeconds {
    final step = currentStep;
    final duration = step?.durationSeconds;
    if (step == null || duration == null) return null;
    if (!step.isRest) return duration;
    final setting = transitionRestSeconds;
    final base = setting != null && plan.isTransitionRest(session.stepIndex)
        ? setting
        : duration;
    return base + session.restExtensionSeconds;
  }

  /// Seconds left in a timed step, or null for a step the user finishes.
  int? get stepRemainingSeconds {
    final duration = currentStepDurationSeconds;
    if (duration == null) return null;
    final remaining = duration - stepElapsedSeconds;
    return remaining < 0 ? 0 : remaining;
  }

  /// The step "Previous" returns to, or null when there is none: the work
  /// step before the current position (a rest returns to the set it
  /// follows). From the first set of an exercise that is the last set of the
  /// previous exercise, across block boundaries (SR4; SF3 stopped at the
  /// block). Only while the workout is running and not paused, so never
  /// during "get ready".
  int? get previousStepIndex {
    if (phase != WorkoutPhase.activeWork && phase != WorkoutPhase.activeRest) {
      return null;
    }
    final steps = plan.steps;
    final index = session.stepIndex;
    if (index >= steps.length) return null;
    for (var i = index - 1; i >= 0; i--) {
      if (steps[i].isWork) return i;
    }
    return null;
  }

  /// Whether "Skip exercise" applies (SR4): on a set, running or paused,
  /// like "Skip set"; never during "get ready" or on a rest.
  bool get canSkipExercise {
    final step = currentStep;
    return step != null &&
        step.isWork &&
        (phase == WorkoutPhase.activeWork || phase == WorkoutPhase.paused);
  }

  /// The sets of the current exercise visit ([WorkoutPlan.exerciseVisit]),
  /// in order; empty when the current step is not a set.
  List<WorkoutStep> get currentExerciseSets {
    final step = currentStep;
    if (step == null || !step.isWork) return const <WorkoutStep>[];
    final visit = plan.exerciseVisit(session.stepIndex);
    return plan.steps
        .sublist(visit.start, visit.end)
        .where((s) => s.isWork)
        .toList(growable: false);
  }

  /// How many sets of the current exercise visit are logged `completed`.
  /// "Skip exercise" asks first when this is not zero.
  int get currentExerciseCompletedSets {
    final step = currentStep;
    if (step == null || !step.isWork) return 0;
    return session.setLogs
        .where(
          (log) =>
              log.isCompleted &&
              log.exerciseIndex == step.exerciseIndex &&
              log.roundNumber == step.roundNumber,
        )
        .length;
  }

  /// The set already logged for the current work step, if the user came back
  /// to it with "Previous". Re-logging it keeps its `client_set_id`.
  LocalSetLog? get currentStepLog {
    final step = currentStep;
    if (step == null || !step.isWork) return null;
    return session.logFor(step);
  }

  /// Work steps already passed, for progress.
  int get completedWorkSteps =>
      plan.steps.take(session.stepIndex).where((step) => step.isWork).length;

  bool get isRunning =>
      phase == WorkoutPhase.preparing ||
      phase == WorkoutPhase.activeWork ||
      phase == WorkoutPhase.activeRest ||
      phase == WorkoutPhase.paused;

  bool get isFinished =>
      phase == WorkoutPhase.completed || phase == WorkoutPhase.abandoned;

  /// The completion screen only claims `synced` after the server confirms.
  bool get isSynced => syncState == WorkoutSyncState.synced;

  bool get isOffline => failure?.kind == AzmErrorKind.network;

  /// `start_workout` was refused for a reason no retry can fix: the
  /// enrollment is gone or abandoned elsewhere (`ENROLLMENT_NOT_FOUND`,
  /// `ENROLLMENT_NOT_ACTIVE`), the day or release is not available, the
  /// entitlement lapsed, the payload was rejected, or access was denied.
  /// `start_free_workout`'s `RELEASE_NOT_AVAILABLE` (the workout was retired
  /// or unlisted before an offline start) and `ENTITLEMENT_REQUIRED` are
  /// final the same way (RFC-0003 §4.3, S15-D05), and so is
  /// `start_custom_workout`'s `CUSTOM_EXERCISE_UNAVAILABLE` (an exercise
  /// left the library or its release was retired before an offline start,
  /// rpc-workout-runtime 1.4.0; kind `validation`). The
  /// sets logged on this device can never reach the server under this
  /// session, so the player says why and offers to discard the workout
  /// instead of retrying forever. `SESSION_ACTIVE_EXISTS` is not a refusal:
  /// it has its own resolution ([conflictingClientSessionId]); transport,
  /// server and expired-session failures are retried.
  bool get startRefused {
    final f = failure;
    if (f == null || session.startSynced) return false;
    if (syncState != WorkoutSyncState.syncFailed) return false;
    if (f.code == AzmErrorCode.sessionActiveExists) return false;
    return switch (f.kind) {
      AzmErrorKind.network ||
      AzmErrorKind.server ||
      AzmErrorKind.authExpired ||
      AzmErrorKind.unknown => false,
      AzmErrorKind.forbidden ||
      AzmErrorKind.notFound ||
      AzmErrorKind.conflict ||
      AzmErrorKind.validation ||
      AzmErrorKind.precondition => true,
    };
  }

  /// Server totals once confirmed, the device's own otherwise.
  WorkoutTotals get totals =>
      session.completionResult?.totals ?? session.localTotals;

  bool get hasServerTotals => session.completionResult != null;

  /// True when `complete_workout` reported the enrollment completed; never
  /// for a free session, whose completion carries no enrolment.
  bool get programCompleted =>
      session.completionResult?.enrollment?.status ==
      WorkoutEnrollmentStatus.completed;

  /// The closing call was capped at `started_at + 24 h`: a stale session the
  /// app closed for the user, not a workout they just finished (S14-D07).
  bool get closedAtCap {
    final pending = session.pendingCompletion;
    return pending != null &&
        !pending.finishedAt.isBefore(
          session.startedAt.add(ActiveWorkoutController.maxSessionDuration),
        );
  }

  /// RFC-0004 §D.1: "How did that feel?" is asked on a completion the user
  /// just made, at once and with no wait for the sync; never on an
  /// abandoned session, one the server closed, or one closed at the cap.
  bool get asksFeel {
    if (session.closedByServer || closedAtCap) return false;
    return switch (phase) {
      WorkoutPhase.completed => true,
      WorkoutPhase.completing =>
        session.pendingCompletion?.kind == CompletionKind.complete,
      _ => false,
    };
  }

  /// RFC-0004 §D.2 and §G.5: a workout that ended abandoned without the user
  /// choosing "End workout" (D-033's zero-set end) still gets the quit sheet
  /// once, on the summary.
  bool get asksQuitReason {
    if (session.quitReasonAsked) return false;
    if (session.closedByServer || closedAtCap) return false;
    return switch (phase) {
      WorkoutPhase.abandoned => true,
      WorkoutPhase.completing =>
        session.pendingCompletion?.kind == CompletionKind.abandon,
      _ => false,
    };
  }

  ActiveWorkout copyWith({
    LocalWorkoutSession? session,
    WorkoutPhase? phase,
    WorkoutSyncState? syncState,
    int? activeSeconds,
    int? stepElapsedSeconds,
    AzmFailure? failure,
    bool clearFailure = false,
    String? conflictingClientSessionId,
    bool clearConflict = false,
    bool? resumedFromStorage,
    int? prepareRemainingSeconds,
    bool clearPrepare = false,
    int? transitionRestSeconds,
    bool clearTransitionRest = false,
  }) {
    return ActiveWorkout(
      session: session ?? this.session,
      phase: phase ?? this.phase,
      syncState: syncState ?? this.syncState,
      activeSeconds: activeSeconds ?? this.activeSeconds,
      stepElapsedSeconds: stepElapsedSeconds ?? this.stepElapsedSeconds,
      failure: clearFailure ? null : (failure ?? this.failure),
      conflictingClientSessionId: clearConflict
          ? null
          : (conflictingClientSessionId ?? this.conflictingClientSessionId),
      resumedFromStorage: resumedFromStorage ?? this.resumedFromStorage,
      prepareRemainingSeconds: clearPrepare
          ? null
          : (prepareRemainingSeconds ?? this.prepareRemainingSeconds),
      transitionRestSeconds: clearTransitionRest
          ? null
          : (transitionRestSeconds ?? this.transitionRestSeconds),
    );
  }
}

/// The store the active workout is persisted in. Overridden in tests.
final workoutSessionStoreProvider = Provider<WorkoutSessionStore>(
  (ref) => const SharedPreferencesWorkoutSessionStore(),
);

/// The clock the player runs on. Overridden in tests.
final workoutClockProvider = Provider<WorkoutClock>(
  (ref) => const SystemWorkoutClock(),
);

/// Length of the "get ready" countdown in seconds; 0 starts the set at once.
/// The workout settings' "Countdown Time" (RP3, d079/d081: 10–15 s); the
/// tests override it.
final getReadySecondsProvider = Provider<int>(
  (ref) => ref.watch(
    workoutSettingsControllerProvider.select((s) => s.getReadySeconds),
  ),
);

/// The length of a rest between two different exercises, from the workout
/// settings' rest timer (RP3, d079/d080: 5–180 s, 25 s by default; RP3b,
/// `p036`: the "Default" or "Custom" tab, and 0 when "Enable rest" is off,
/// which skips those rests); null plays every rest at the programme's own
/// length, which is what the tests written before RP3 expect.
final transitionRestSecondsProvider = Provider<int?>(
  (ref) => ref.watch(
    workoutSettingsControllerProvider.select((s) => s.effectiveRestSeconds),
  ),
);

/// RP3b (`p140`): whether exercises that support both modes play as timed
/// sets. Overridden in tests.
final workoutTimeModeProvider = Provider<bool>(
  (ref) =>
      ref.watch(workoutSettingsControllerProvider.select((s) => s.timeMode)),
);

/// Owns the workout in flight: the step sequence, the monotonic timer, the
/// local document and the replay of every write to the server.
///
/// Every mutation is written to the store before the server is asked, and
/// every server call reuses the same client ids
/// (`rpc-workout-runtime.v1.md`, client recovery notes; ADR-0004). The flush
/// order is always `start_workout`, then `record_set_logs`, then the
/// completion, which is the contract's replay order.
class ActiveWorkoutController extends Notifier<ActiveWorkout?> {
  Timer? _ticker;
  Duration? _segmentStart;
  Future<void>? _inFlightFlush;
  bool _flushRequested = false;
  bool _relocalizing = false;

  /// Monotonic start of the running "get ready" countdown; null outside
  /// [WorkoutPhase.preparing].
  Duration? _prepareStart;

  /// True when the user paused during "get ready": resuming runs the
  /// countdown again instead of dropping them straight into the set.
  bool _pausedWhilePreparing = false;

  /// Ticks since the last periodic persist of the running segment.
  int _ticksSincePersist = 0;

  /// The remaining second (3, 2 or 1) the last countdown cue was played for,
  /// so a second is never signalled twice.
  int? _lastCountdownCue;

  /// The whole elapsed second of the running segment the last tick acted on.
  /// The ticker samples faster than once a second so timer jitter can never
  /// skip a displayed second (SF3 device run: a 1 s period went 57 → 59 and
  /// lost the "2" of the 3-2-1); a sample inside the same second is ignored.
  int? _lastTickSecond;

  /// How often the ticker samples the monotonic clock.
  static const Duration _tickPeriod = Duration(milliseconds: 250);

  /// How often the running segment's seconds are folded into the stored
  /// document, so a kill loses at most this much active time.
  static const int _persistEveryTicks = 15;

  /// Contract cap for one `record_set_logs` batch.
  static const int _maxBatch = 200;

  /// The most "+20 s" can add to one rest, so a stuck finger cannot turn a
  /// rest into an hour.
  static const int maxRestExtensionSeconds = 600;

  /// Length of the "get ready" countdown (WKO-11) when the user has not set
  /// one: the reference's 15 s (BR-01). D-043's behaviour parity (RP3)
  /// replaces the 10 s of the 2026-10-16 audit (DS4, D-031).
  static const int defaultGetReadySeconds =
      WorkoutSettings.defaultGetReadySeconds;

  /// A session lasts at most 24 hours (`rpc-workout-runtime.v1.md` 1.0.2):
  /// `complete_workout` and `abandon_workout` refuse a `finished_at` later
  /// than `started_at + 24 h` with `SESSION_DURATION_INVALID`, and
  /// `started_at + 24 h` exactly is accepted. A stale session (the app was
  /// closed mid-workout and reopened days later) is therefore closed at the
  /// cap, never with "now" (S14-D07).
  static const Duration maxSessionDuration = Duration(hours: 24);

  /// How long a sign-out waits for the last flush of the outgoing account's
  /// writes before it drops them (S19-F05, [flushBeforeSignOut]).
  static const Duration signOutFlushBudget = Duration(seconds: 5);

  @override
  ActiveWorkout? build() {
    ref.onDispose(() => _ticker?.cancel());
    // A changed "Training rest" applies from the next rest of a running
    // workout; the one counting down takes the new length at once.
    ref.listen<int?>(transitionRestSecondsProvider, (_, next) {
      final current = state;
      if (current == null) return;
      state = next == null
          ? current.copyWith(clearTransitionRest: true)
          : current.copyWith(transitionRestSeconds: next);
    });
    // RP3b: "Choose mode" applies to the workout in flight at once; only the
    // targets change, so the step index and the logged sets stay valid.
    ref.listen<bool>(workoutTimeModeProvider, (_, timeMode) {
      final current = state;
      if (current == null || !current.isRunning) return;
      final plan = current.session.plan.withEdits(
        targets: current.session.plan.targetEdits,
        timeMode: timeMode,
      );
      state = current.copyWith(session: current.session.copyWith(plan: plan));
      unawaited(_persist());
    });
    return null;
  }

  WorkoutSessionStore get _store => ref.read(workoutSessionStoreProvider);
  WorkoutClock get _clock => ref.read(workoutClockProvider);
  WorkoutCuePlayer get _cues => ref.read(workoutCuePlayerProvider);
  int get _getReadySeconds => ref.read(getReadySecondsProvider);
  int? get _transitionRestSeconds => ref.read(transitionRestSecondsProvider);
  AzmBackend get _backend => ref.read(backendProvider);

  // --- Lifecycle -----------------------------------------------------------

  /// Reads the stored session, if any. A running step comes back **paused**:
  /// the wall clock across a process death is not the monotonic clock the
  /// timer trusts, so no time is credited for the gap.
  ///
  /// [hasSession] is whether an account is signed in on this device. The
  /// document carries no owner, and a sign-out always removes it
  /// ([forgetForSignOut]), so one found with no session left behind is
  /// owned by nobody this device can prove: it is dropped, never kept for
  /// whoever signs in next (S19-F05).
  Future<void> restore({bool hasSession = true}) async {
    if (!hasSession) {
      await _clearForSignOut();
      return;
    }
    final stored = await _store.load();
    if (stored == null) return;
    if (stored.dismissed) {
      // Kept only to deliver feedback for a summary the user already left.
      unawaited(_deliverParked(stored));
      return;
    }
    final session = stored.status == LocalSessionStatus.active
        ? stored.copyWith(isPaused: true)
        : stored;
    if (session.status == LocalSessionStatus.active) _cues.prepare();
    state = ActiveWorkout(
      session: session,
      phase: _phaseFor(session),
      syncState: session.hasUnsyncedWork
          ? WorkoutSyncState.syncPending
          : WorkoutSyncState.synced,
      activeSeconds: session.accumulatedActiveSeconds,
      stepElapsedSeconds: session.stepElapsedSeconds,
      resumedFromStorage: true,
      transitionRestSeconds: _transitionRestSeconds,
    );
    if (session.hasUnsyncedWork || session.hasPendingFeedback) {
      unawaited(flush());
    }
  }

  /// Starts a workout for [programDayId] of the caller's enrollment, from the
  /// workout release the day points at. The session is persisted and the
  /// player is usable before `start_workout` answers; the RPC is replayed on
  /// the same `client_session_id` until it does.
  ///
  /// [substitutions] are the preview's choices (SF2c, DEF-07): the chosen
  /// alternative's published release by workout item id. The plan plays them
  /// at once and every replay of the start sends them as `p_substitutions`
  /// ([substitutionsOf]). [replacements] (RX1) are played on this device
  /// only and never sent ([WorkoutPlan.withReplacements]).
  Future<void> start({
    required String enrollmentId,
    required String programDayId,
    required WorkoutReleaseView release,
    required String contentLocale,
    Map<String, ExerciseReleaseSummary> substitutions =
        const <String, ExerciseReleaseSummary>{},
    List<String> itemOrder = const <String>[],
    Map<String, num> targetEdits = const <String, num>{},
    Map<String, ExerciseReleaseSummary> replacements =
        const <String, ExerciseReleaseSummary>{},
  }) => _start(
    enrollmentId: enrollmentId,
    programDayId: programDayId,
    release: release,
    contentLocale: contentLocale,
    substitutions: substitutions,
    itemOrder: itemOrder,
    targetEdits: targetEdits,
    replacements: replacements,
  );

  /// Starts the listed free workout [release] with no enrolment (RFC-0003
  /// §4.3): the same plan, player and local-first replay as [start], with
  /// `start_free_workout` as replay step 1, and the same [substitutions].
  Future<void> startFree({
    required WorkoutReleaseView release,
    required String contentLocale,
    Map<String, ExerciseReleaseSummary> substitutions =
        const <String, ExerciseReleaseSummary>{},
    List<String> itemOrder = const <String>[],
    Map<String, num> targetEdits = const <String, num>{},
    Map<String, ExerciseReleaseSummary> replacements =
        const <String, ExerciseReleaseSummary>{},
  }) => _start(
    enrollmentId: null,
    programDayId: null,
    release: release,
    contentLocale: contentLocale,
    substitutions: substitutions,
    itemOrder: itemOrder,
    targetEdits: targetEdits,
    replacements: replacements,
  );

  /// CW1b-2 (RFC-0008 §C.6, §D.10): starts the user-built [definition] with
  /// the published release of each item from [library] (by exercise id),
  /// the library read the device cached with the list, so a run starts
  /// offline. The same player and local-first replay as [start], with
  /// `start_custom_workout` as replay step 1 sending the exact items stored
  /// at the start. The player's reps ⇄ time choice still applies; it is a
  /// play choice the server never sees.
  Future<void> startCustom({
    required CustomWorkout definition,
    required Map<String, CustomLibraryEntry> library,
    required String contentLocale,
  }) async {
    final plan = WorkoutPlan.fromCustom(
      definition,
      library: library,
    ).withEdits(timeMode: ref.read(workoutTimeModeProvider));
    return _launch(
      plan,
      (carried) => LocalWorkoutSession(
        clientSessionId: ClientIds.newId(),
        enrollmentId: null,
        programDayId: null,
        startedAt: _clock.now(),
        plan: plan,
        contentLocale: contentLocale,
        carriedFeedback: carried,
        customWorkoutId: definition.id,
        customTitle: definition.name,
        customRestSeconds: definition.restSeconds,
        customItems: plan.customStartItems,
      ),
    );
  }

  /// The client ids of the resumptions asked for in this run, by source
  /// client id, so a retry after a lost answer replays the same
  /// `resume_workout` (`created: false`) instead of leaving an orphan
  /// active session on the server.
  final Map<String, String> _resumeIds = <String, String>{};

  /// "Continue x %" from History (RFC-0010 §C.4, §C.5): asks the server for a
  /// new session linked to the partial [source] with a copy of its snapshot,
  /// then opens it in the player at `resume.next_sort_order`, the earlier
  /// exercises counted as done.
  ///
  /// Online only (ADR-0004, RFC-0010 §C.5: nothing is queued): the session
  /// exists on the server before the player opens, so the document is stored
  /// with its start already synced and every later write replays as for
  /// any other session. Throws the [AzmFailure] of the call, with nothing
  /// stored; `SESSION_NOT_RESUMABLE` also re-reads History, where Continue
  /// then disappears.
  Future<void> resumePartial({
    required WorkoutSessionSummary source,
    required String contentLocale,
  }) async {
    final current = state;
    if (current != null && current.isRunning) {
      throw StateError('a workout is already running');
    }
    final clientSessionId = _resumeIds.putIfAbsent(
      source.clientSessionId,
      ClientIds.newId,
    );
    final StartWorkoutResult result;
    try {
      result = await _backend.resumeWorkout(
        clientSessionId: clientSessionId,
        sourceClientSessionId: source.clientSessionId,
        startedAt: _clock.now(),
      );
    } on AzmFailure catch (failure) {
      if (failure.code == AzmErrorCode.sessionNotResumable) {
        _resumeIds.remove(source.clientSessionId);
        ref.read(enrollmentRefreshTickProvider.notifier).state++;
      }
      rethrow;
    }
    final names = await _exerciseNamesFor(result, contentLocale);
    final plan = WorkoutPlan.fromSnapshot(
      result,
      exercises: names.byReleaseId,
      title: result.customTitle ?? names.title,
    ).withEdits(timeMode: ref.read(workoutTimeModeProvider));
    final next = result.resume?.nextSortOrder ?? 1;
    await _launch(
      plan,
      (carried) => LocalWorkoutSession(
        clientSessionId: result.clientSessionId,
        enrollmentId: result.enrollmentId,
        programDayId: result.programDayId,
        startedAt: result.startedAt,
        plan: plan,
        contentLocale: contentLocale,
        sessionId: result.sessionId,
        startSynced: true,
        stepIndex: resumeStepIndex(plan, next),
        carriedFeedback: carried,
        customWorkoutId: result.customWorkoutId,
        customTitle: result.customTitle,
      ),
    );
    _resumeIds.remove(source.clientSessionId);
    // Home and History re-read: the source now has a resumption.
    ref.read(enrollmentRefreshTickProvider.notifier).state++;
  }

  /// The first step of the exercise at [nextSortOrder] (a resumption's
  /// start, rpc-workout-runtime 1.6.0 `resume.next_sort_order`): the first
  /// exercise whose `sort_order` is at least that; the plan's start when
  /// none is.
  @visibleForTesting
  static int resumeStepIndex(WorkoutPlan plan, int nextSortOrder) {
    final exerciseIndex = plan.exercises.indexWhere(
      (exercise) => exercise.sortOrder >= nextSortOrder,
    );
    if (exerciseIndex <= 0) return 0;
    final step = plan.steps.indexWhere(
      (step) => step.isWork && step.exerciseIndex >= exerciseIndex,
    );
    return step < 0 ? 0 : step;
  }

  /// The names and media of a resumed snapshot's exercises, by release id:
  /// the workout release in [locale] (with its named alternatives, which a
  /// substituted row plays), or the custom library for a custom session. A
  /// failed read leaves them empty; the player then shows the snapshot
  /// without names until [relocalize] or the next start reads them.
  Future<({Map<String, ExerciseReleaseSummary> byReleaseId, String? title})>
  _exerciseNamesFor(StartWorkoutResult result, String locale) async {
    final releaseId = result.workoutReleaseId;
    try {
      if (releaseId == null) {
        final library = await ref.read(customLibraryProvider(locale).future);
        return (
          byReleaseId: <String, ExerciseReleaseSummary>{
            for (final entry in library.entries)
              entry.release.id: entry.release,
          },
          title: null,
        );
      }
      final release = await _backend.fetchWorkoutRelease(
        locale: locale,
        workoutReleaseId: releaseId,
      );
      return (
        byReleaseId: _exerciseSummariesOf(release),
        title: release?.translation?.title,
      );
    } on Object {
      return (
        byReleaseId: const <String, ExerciseReleaseSummary>{},
        title: null,
      );
    }
  }

  /// Every exercise summary [release] carries, by release id: each item's
  /// own and its named alternatives (SF2c).
  static Map<String, ExerciseReleaseSummary> _exerciseSummariesOf(
    WorkoutReleaseView? release,
  ) => <String, ExerciseReleaseSummary>{
    if (release != null)
      for (final block in release.blocks)
        for (final item in block.items)
          if (item.exercise
              case final exercise?) ...<String, ExerciseReleaseSummary>{
            for (final alternative in exercise.namedAlternatives)
              alternative.id: alternative,
            item.exerciseReleaseId: exercise,
          },
  };

  Future<void> _start({
    required String? enrollmentId,
    required String? programDayId,
    required WorkoutReleaseView release,
    required String contentLocale,
    required Map<String, ExerciseReleaseSummary> substitutions,
    List<String> itemOrder = const <String>[],
    Map<String, num> targetEdits = const <String, num>{},
    Map<String, ExerciseReleaseSummary> replacements =
        const <String, ExerciseReleaseSummary>{},
  }) async {
    // RFC-0004 §C.4: the prediction scales with the level last read from
    // the server; the snapshot of `start_workout` wins when it answers.
    final adjustment = enrollmentId == null
        ? null
        : ref.read(currentAdjustmentProvider(enrollmentId)).valueOrNull;
    // RP3: the preview's drag order, then its substitutions (SF2c); RX1:
    // the replaced exercises; RP3b: the "Edit" targets and the time mode on
    // top (after the replacements: the time mode follows the load rule of
    // the exercise performed). All but the substitutions stay on this
    // device.
    final plan =
        applyPreviewSubstitutions(
              applyPreviewOrder(
                WorkoutPlan.fromRelease(
                  release,
                  level: adjustment?.level ?? 0,
                  adjustmentId: adjustment?.id,
                ),
                itemOrder,
              ),
              substitutions,
            )
            .withReplacements(replacements)
            .withEdits(
              targets: targetEdits,
              timeMode: ref.read(workoutTimeModeProvider),
            );
    return _launch(
      plan,
      (carried) => LocalWorkoutSession(
        clientSessionId: ClientIds.newId(),
        enrollmentId: enrollmentId,
        programDayId: programDayId,
        startedAt: _clock.now(),
        plan: plan,
        contentLocale: contentLocale,
        carriedFeedback: carried,
      ),
    );
  }

  /// Opens [plan] in the player as the session [create] builds, persists it
  /// and starts the replay. Shared by every kind of start.
  Future<void> _launch(
    WorkoutPlan plan,
    LocalWorkoutSession Function(List<CarriedFeedback> carried) create,
  ) async {
    final current = state;
    if (current != null && current.isRunning) {
      throw StateError('a workout is already running');
    }
    _ticker?.cancel();
    // There is one stored document: feedback still owed for an earlier,
    // closed session moves into the new one instead of being overwritten.
    final carried = current != null && current.isFinished
        ? _outstandingFeedback(current.session)
        : const <CarriedFeedback>[];
    final session = create(carried);
    state = ActiveWorkout(
      session: session,
      phase: _phaseFor(session),
      syncState: WorkoutSyncState.persistedLocally,
      activeSeconds: 0,
      stepElapsedSeconds: 0,
      transitionRestSeconds: _transitionRestSeconds,
    );
    if (carried.isEmpty) await _carryParkedFeedback();
    if (plan.steps.isEmpty) {
      // A release with no items cannot be published (S06 publish guard), but a
      // client must not spin on an empty plan if it ever sees one.
      await _beginCompletion(CompletionKind.complete);
      return;
    }
    _cues.prepare();
    // The first step is always a set (`buildSteps` never leads with a rest),
    // so the workout opens on "get ready" rather than on the clock.
    if (_getReadySeconds > 0) {
      _beginPreparing();
    } else {
      _openSegment();
      _ensureTicker();
      _cues.play(WorkoutCue.setStart);
    }
    await _persist();
    unawaited(flush());
  }

  // --- Player actions ------------------------------------------------------

  void pause() {
    final current = state;
    if (current == null) return;
    if (current.phase == WorkoutPhase.preparing) {
      // Nothing has been counted yet; the stored document already says
      // "this step, nothing elapsed", so only the countdown stops.
      _prepareStart = null;
      _pausedWhilePreparing = true;
      _ticker?.cancel();
      _ticker = null;
      state = current.copyWith(
        session: current.session.copyWith(isPaused: true),
        phase: WorkoutPhase.paused,
        clearPrepare: true,
      );
      unawaited(_persist());
      return;
    }
    if (current.phase != WorkoutPhase.activeWork &&
        current.phase != WorkoutPhase.activeRest) {
      return;
    }
    final session = _closeSegment(current.session).copyWith(isPaused: true);
    _ticker?.cancel();
    _ticker = null;
    state = current.copyWith(
      session: session,
      phase: WorkoutPhase.paused,
      activeSeconds: session.accumulatedActiveSeconds,
      stepElapsedSeconds: session.stepElapsedSeconds,
    );
    unawaited(_persist());
  }

  void resume() {
    final current = state;
    if (current == null || current.phase != WorkoutPhase.paused) return;
    final session = current.session.copyWith(isPaused: false);
    // "Get ready" again when the user comes back to a set from outside the
    // workout (the app was closed and restored) or paused during the
    // countdown itself. A set paused mid-way in the same run, and any rest,
    // continue where they stopped.
    final step = session.stepIndex < session.plan.steps.length
        ? session.plan.steps[session.stepIndex]
        : null;
    final prepareAgain =
        _getReadySeconds > 0 &&
        step != null &&
        step.isWork &&
        (current.resumedFromStorage || _pausedWhilePreparing);
    _pausedWhilePreparing = false;
    state = current.copyWith(
      session: session,
      phase: _phaseFor(session),
      resumedFromStorage: false,
    );
    if (prepareAgain) {
      _beginPreparing();
    } else {
      _openSegment();
      _ensureTicker();
    }
    unawaited(_persist());
  }

  /// RP3b (1.8.0 `p102`, `p104`): "Restart this workout" plays the same
  /// session again from its first set, after "get ready". Nothing is
  /// deleted: sets logged earlier stay recorded and logging a slot again
  /// reuses its `client_set_id` (`updated`), like "Previous". A reason held
  /// for later ([holdQuitReason]) is dropped: the user did not quit.
  ///
  /// D-055 C26 (PF2): the quit overlay's "Restart" passes
  /// [currentExercise], which goes back to the first set of the exercise
  /// on screen ([WorkoutPlan.restartStepFor]) instead of the first set of
  /// the workout; the preview's "Restart" (`p104`) still starts over.
  void restart({bool currentExercise = false}) {
    final current = state;
    if (current == null || !current.isRunning) return;
    _ticker?.cancel();
    _ticker = null;
    _prepareStart = null;
    _pausedWhilePreparing = false;
    _lastCountdownCue = null;
    final folded =
        current.phase == WorkoutPhase.paused ||
            current.phase == WorkoutPhase.preparing
        ? current.session
        : _closeSegment(current.session);
    final session = folded.copyWith(
      stepIndex: currentExercise
          ? current.plan.restartStepFor(current.session.stepIndex)
          : 0,
      stepElapsedSeconds: 0,
      restExtensionSeconds: 0,
      isPaused: false,
      clearHeldQuitReason: true,
    );
    state = current.copyWith(
      session: session,
      phase: _phaseFor(session),
      activeSeconds: session.accumulatedActiveSeconds,
      stepElapsedSeconds: 0,
      resumedFromStorage: false,
      clearPrepare: true,
    );
    if (_getReadySeconds > 0) {
      _beginPreparing();
    } else {
      _openSegment();
      _ensureTicker();
      _cues.play(WorkoutCue.setStart);
    }
    unawaited(_persist());
  }

  /// RP3b (`p103`): a reason chosen on the blue "Quit" screen leaves the
  /// workout paused for later and keeps the reason on the device
  /// ([LocalWorkoutSession.heldQuitReason]); it is sent only if the session
  /// is later ended with "Quit" ([abandon]).
  Future<void> holdQuitReason(SessionQuitReason reason) async {
    final current = state;
    if (current == null || !current.isRunning) return;
    if (current.phase != WorkoutPhase.paused) pause();
    final latest = state!;
    state = latest.copyWith(
      session: latest.session.copyWith(heldQuitReason: reason),
    );
    await _persist();
  }

  /// RP3b (`p104` "Continue · x% done"): back into a workout left for later;
  /// the reason held for it is dropped, as the user did not quit.
  void continueWorkout() {
    final current = state;
    if (current == null || !current.isRunning) return;
    if (current.session.heldQuitReason != null) {
      state = current.copyWith(
        session: current.session.copyWith(clearHeldQuitReason: true),
      );
    }
    resume();
    unawaited(_persist());
  }

  /// "Start now": ends the "get ready" countdown early and starts the set.
  void startNow() {
    if (state?.phase != WorkoutPhase.preparing) return;
    _finishPreparing(countdownEnded: false);
  }

  /// Records the current set as `completed`. A timed step defaults its
  /// duration to the target; a `completed` set needs at least one value
  /// (`record_set_logs` rule 3), which the UI validates before calling.
  Future<void> logSet({
    int? reps,
    int? durationSeconds,
    num? distanceMetres,
    num? loadKg,
    num? rpe,
  }) {
    return _recordCurrentSet(
      completionState: SetCompletionState.completed,
      reps: reps,
      durationSeconds: durationSeconds,
      distanceMetres: distanceMetres,
      loadKg: loadKg,
      rpe: rpe,
    );
  }

  Future<void> skipSet() =>
      _recordCurrentSet(completionState: SetCompletionState.skipped);

  /// "Skip exercise" (SR4, gap G-02): records every remaining set of the
  /// current exercise visit ([WorkoutPlan.exerciseVisit]) as `skipped` and
  /// moves to the next exercise's first set, or into completion after the
  /// last exercise. Each slot is built by the same rule as [skipSet]
  /// ([_slotLog]); a slot already logged (the user came back with "Previous")
  /// is kept as it is, never overwritten or deleted. The new logs are
  /// appended in set order, so `record_set_logs` replays them in that order
  /// and, on the same client ids, idempotently. Like [skipSet] it works
  /// paused, and does nothing during "get ready" or on a rest.
  ///
  /// Unlike the design reference (the private design analysis BR-04),
  /// no rest is inserted: AZM's rests are the prescribed recovery after the
  /// sets performed (G-03), and a skipped exercise performed none.
  ///
  /// [fromStep] is the step the user asked on: when the player has moved on
  /// meanwhile (a timed set ran out behind a confirmation), nothing happens,
  /// so the next exercise is never skipped by accident.
  Future<void> skipExercise({int? fromStep}) async {
    final current = state;
    if (current == null || !current.canSkipExercise) return;
    final session = current.session;
    if (fromStep != null && fromStep != session.stepIndex) return;
    final plan = session.plan;
    final end = plan.exerciseVisit(session.stepIndex).end;
    final logs = <LocalSetLog>[...session.setLogs];
    for (var index = session.stepIndex; index < end; index++) {
      final step = plan.steps[index];
      if (!step.isWork || session.logFor(step) != null) continue;
      logs.add(
        _slotLog(session, step, completionState: SetCompletionState.skipped),
      );
    }
    _advance(session.copyWith(setLogs: logs, isPaused: false), to: end);
    unawaited(flush());
  }

  void skipRest() {
    final current = state;
    if (current == null || current.currentStep?.isRest != true) return;
    if (current.phase == WorkoutPhase.paused) {
      // Skipping while paused resumes into the next step.
      _advance(current.session.copyWith(isPaused: false));
      return;
    }
    if (current.phase != WorkoutPhase.activeRest) return;
    _advance(current.session);
  }

  /// WKO-17 "+20 s": lengthens the **current** rest by [seconds]. It never
  /// writes a preference (UI_CONTRACT), and the next step starts from its own
  /// planned length again. The extension is persisted with the running
  /// segment folded in, so a kill mid-rest restores the same remaining time.
  void extendRest(int seconds) {
    final current = state;
    if (current == null || seconds <= 0) return;
    if (current.currentStep?.isRest != true) return;
    if (current.phase != WorkoutPhase.activeRest &&
        current.phase != WorkoutPhase.paused) {
      return;
    }
    var total = current.session.restExtensionSeconds + seconds;
    if (total > maxRestExtensionSeconds) total = maxRestExtensionSeconds;
    if (total == current.session.restExtensionSeconds) return;
    final running = _segmentStart != null;
    final session = _closeSegment(current.session)
        .copyWith(restExtensionSeconds: total);
    if (running) _openSegment();
    _lastCountdownCue = null;
    state = current.copyWith(
      session: session,
      activeSeconds: session.accumulatedActiveSeconds,
      stepElapsedSeconds: session.stepElapsedSeconds,
    );
    unawaited(_persist());
  }

  /// "Previous": back to the set before the current position, into the
  /// previous exercise and across blocks ([ActiveWorkout.previousStepIndex]).
  /// A set already logged
  /// there is kept, never deleted; logging it again reuses its
  /// `client_set_id`, which `record_set_logs` answers `updated`
  /// (`rpc-workout-runtime.v1.md`, ordered behaviour 4: "existing and
  /// different while the session is `active`: `updated`").
  void previous() {
    final current = state;
    final target = current?.previousStepIndex;
    if (current == null || target == null) return;
    final folded = _closeSegment(current.session);
    final session = folded.copyWith(
      stepIndex: target,
      stepElapsedSeconds: 0,
      restExtensionSeconds: 0,
    );
    _lastCountdownCue = null;
    state = current.copyWith(
      session: session,
      phase: _phaseFor(session),
      activeSeconds: session.accumulatedActiveSeconds,
      stepElapsedSeconds: 0,
      resumedFromStorage: false,
    );
    _openSegment();
    _ensureTicker();
    _cues.play(WorkoutCue.setStart);
    unawaited(_persist());
  }

  /// Ends the workout without completing it. Logged sets are kept for
  /// history (`abandon_workout`).
  ///
  /// [quitReason] is the quit sheet's answer (RFC-0004 §D.2), or null for
  /// *skip*, a dismissed sheet and the *pain* option, which is never stored
  /// or sent (§E.2). Either way the sheet counts as asked.
  Future<void> abandon({SessionQuitReason? quitReason}) async {
    final current = state;
    if (current == null || !current.isRunning) return;
    // RP3b: a reason given earlier on the "Quit" screen, when the user left
    // the workout for later, is the reason unless a new one is given now.
    state = current.copyWith(
      session: _withQuitReason(
        current.session.copyWith(clearHeldQuitReason: true),
        quitReason ?? current.session.heldQuitReason,
      ),
    );
    await _beginCompletion(CompletionKind.abandon);
  }

  // --- Feedback (RFC-0004 §D.1, §D.2, §B.4) --------------------------------

  /// "How did that feel?" answered on the summary. Shown at once; the answer
  /// is written to the stored document and sent after the closing call. It
  /// may change while the screen is open; the last answer wins.
  Future<void> rateFeel(SessionFeel feel) async {
    final current = state;
    if (current == null || !current.asksFeel) return;
    final answer = FeedbackAnswer(feel: feel);
    final session = current.session;
    state = current.copyWith(
      session: session.copyWith(
        feedback: (session.feedback ?? const FeedbackAnswer()).merge(answer),
        pendingFeedback: (session.pendingFeedback ?? const FeedbackAnswer())
            .merge(answer),
        feelSkipped: false,
      ),
    );
    await _persist();
    unawaited(flush());
  }

  /// "Skip" on "How did that feel?": nothing is sent.
  Future<void> skipFeel() async {
    final current = state;
    if (current == null || !current.asksFeel) return;
    state = current.copyWith(
      session: current.session.copyWith(feelSkipped: true),
    );
    await _persist();
  }

  /// The quit sheet's answer for a workout that ended abandoned on its own
  /// ([ActiveWorkout.asksQuitReason]); null for skip, dismiss and *pain*.
  Future<void> recordQuitReason(SessionQuitReason? quitReason) async {
    final current = state;
    if (current == null || current.session.quitReasonAsked) return;
    state = current.copyWith(
      session: _withQuitReason(current.session, quitReason),
    );
    await _persist();
    if (quitReason != null) unawaited(flush());
  }

  static LocalWorkoutSession _withQuitReason(
    LocalWorkoutSession session,
    SessionQuitReason? quitReason,
  ) {
    if (quitReason == null) return session.copyWith(quitReasonAsked: true);
    final answer = FeedbackAnswer(quitReason: quitReason);
    return session.copyWith(
      quitReasonAsked: true,
      feedback: (session.feedback ?? const FeedbackAnswer()).merge(answer),
      pendingFeedback: (session.pendingFeedback ?? const FeedbackAnswer())
          .merge(answer),
    );
  }

  Future<void> retrySync() => flush();

  /// Re-reads the plan's exercise names and media in [locale] when the user
  /// switches the content language mid-workout. Nothing about the session's
  /// identity or progress changes; a read failure keeps the old names.
  Future<void> relocalize(String locale) async {
    final current = state;
    if (current == null || current.session.contentLocale == locale) return;
    if (_relocalizing) return;
    _relocalizing = true;
    try {
      if (current.session.isCustom) {
        await _relocalizeCustom(locale);
        return;
      }
      final release = await _backend.fetchWorkoutRelease(
        locale: locale,
        workoutReleaseId: current.session.workoutReleaseId,
      );
      final latest = state;
      if (latest == null) return;
      // A substituted item plays its alternative, whose summary arrives in
      // the item's alternatives embed, not as an item's own exercise (SF2c).
      final byReleaseId = _exerciseSummariesOf(release);
      state = latest.copyWith(
        session: latest.session.copyWith(
          plan: byReleaseId.isEmpty
              ? latest.session.plan
              : latest.session.plan.withExercises(
                  byReleaseId,
                  title: release?.translation?.title,
                ),
          contentLocale: locale,
        ),
      );
      await _persist();
    } on AzmFailure {
      // Keep the names already on the device; the locale is recorded so the
      // player does not retry on every frame. The next start reads fresh.
      final latest = state;
      if (latest != null) {
        state = latest.copyWith(
          session: latest.session.copyWith(contentLocale: locale),
        );
      }
    } finally {
      _relocalizing = false;
    }
  }

  /// CW1b-2: a custom run's names come from the custom library in
  /// [locale] (its device copy offline), by release id; the title is the
  /// user's own and never changes.
  Future<void> _relocalizeCustom(String locale) async {
    Map<String, ExerciseReleaseSummary> byReleaseId;
    try {
      final library = await ref.read(customLibraryProvider(locale).future);
      byReleaseId = <String, ExerciseReleaseSummary>{
        for (final entry in library.entries) entry.release.id: entry.release,
      };
    } on Object {
      byReleaseId = const <String, ExerciseReleaseSummary>{};
    }
    final latest = state;
    if (latest == null) return;
    state = latest.copyWith(
      session: latest.session.copyWith(
        plan: byReleaseId.isEmpty
            ? latest.session.plan
            : latest.session.plan.withExercises(byReleaseId),
        contentLocale: locale,
      ),
    );
    await _persist();
  }

  /// `SESSION_ACTIVE_EXISTS`: the server still holds another active session.
  /// The contract offers resuming it or abandoning it; this session's plan is
  /// the one the user is following, so the other is abandoned with its own
  /// client id and this one's start is replayed unchanged.
  Future<void> resolveConflictByAbandoningOther() async {
    final current = state;
    final other = current?.conflictingClientSessionId;
    if (current == null || other == null) return;
    try {
      await _backend.abandonWorkout(
        clientSessionId: other,
        finishedAt: _clock.now(),
      );
    } on AzmFailure catch (failure) {
      if (failure.code == AzmErrorCode.sessionDurationInvalid) {
        // The other session is older than 24 hours: it can only be closed
        // inside its own window, never with "now" (S14-D07; runtime contract
        // 1.0.2, client recovery notes). Read its start back and close it at
        // `started_at + 24 h`.
        final startedAt = await _startedAtOf(other);
        if (startedAt == null) {
          _fail(failure);
          return;
        }
        try {
          await _backend.abandonWorkout(
            clientSessionId: other,
            finishedAt: startedAt.add(maxSessionDuration),
          );
        } on AzmFailure catch (retry) {
          if (retry.code != AzmErrorCode.sessionNotActive) {
            _fail(retry);
            return;
          }
        }
      } else if (failure.code != AzmErrorCode.sessionNotActive) {
        // Already completed or abandoned elsewhere is fine: it no longer
        // blocks. Anything else is reported.
        _fail(failure);
        return;
      }
    }
    state = state?.copyWith(clearConflict: true, clearFailure: true);
    await flush();
  }

  /// `started_at` of one of the caller's sessions by client id, of either
  /// kind (data-access 1.1.0: the other session may be a free one, or belong
  /// to a programme this one is not part of); null when it is not there or
  /// the read fails.
  Future<DateTime?> _startedAtOf(String clientSessionId) async {
    try {
      final session = await _backend.fetchSessionByClientId(clientSessionId);
      return session?.startedAt;
    } on AzmFailure {
      return null;
    }
  }

  /// A workout whose start the server refused for good ([ActiveWorkout.
  /// startRefused]) is dropped on the user's explicit request, and Home
  /// re-reads the enrollment because the refusal usually means it changed
  /// elsewhere (left, completed, or the release is gone).
  Future<void> discardRefusedStart() async {
    final current = state;
    if (current == null || !current.startRefused) return;
    await _forget();
    ref.read(enrollmentRefreshTickProvider.notifier).state++;
  }

  /// Forgets a finished, synced workout. Refused while anything is unsynced:
  /// the retry must keep the same identities (use [discard] for that).
  Future<void> dismiss() async {
    final current = state;
    if (current == null) return;
    if (!current.isFinished || current.session.hasUnsyncedWork) return;
    await _forget();
  }

  /// Drops the local document regardless of sync state. Only offered by the
  /// UI behind an explicit confirmation on a workout that cannot be synced.
  Future<void> discard() => _forget();

  // --- Sign-out (S19-F05, SEC1-D03) ----------------------------------------
  //
  // The document has no owner id and every replay runs under whichever token
  // is current, so a workout left on the device at sign-out would be resumed
  // and replayed into the next account (a free workout lands in its
  // history). A sign-out therefore ends this device's custody of it: one
  // bounded flush while the outgoing token still exists, then everything is
  // dropped. A guest who signs in to an existing account (ADR-0008 §1, no
  // merge) is the same case: the guest's pending work is flushed to the guest
  // account or lost, never carried into the other one.

  /// The last attempt to deliver the outgoing account's unsynced sets,
  /// completion and feedback, bounded by [budget]. Never throws: whatever is
  /// still unsent afterwards is dropped by [forgetForSignOut].
  Future<void> flushBeforeSignOut({
    Duration budget = signOutFlushBudget,
  }) async {
    try {
      final pending = <Future<void>>[];
      final current = state;
      if (current != null &&
          (current.session.hasUnsyncedWork ||
              current.session.hasPendingFeedback ||
              current.session.carriedFeedback.isNotEmpty)) {
        pending.add(flush());
      }
      if (current == null) {
        final stored = await _store.load();
        if (stored != null && stored.dismissed) {
          pending.add(_deliverParked(stored));
        }
      }
      if (pending.isEmpty) return;
      await Future.wait(pending).timeout(budget);
    } on Object {
      // Offline, refused or too slow: the sign-out goes ahead regardless.
    }
  }

  /// Drops the workout in memory and on the device, with its unsynced writes,
  /// pending and parked feedback and the feedback-suggestion marks. Called
  /// once the backend has signed out. Never throws.
  Future<void> forgetForSignOut() => _clearForSignOut();

  Future<void> _clearForSignOut() async {
    _ticker?.cancel();
    _ticker = null;
    _segmentStart = null;
    _prepareStart = null;
    _pausedWhilePreparing = false;
    state = null;
    try {
      await _store.clear();
    } on Object {
      // Unreachable storage: nothing more can be removed from here.
    }
    try {
      await ref.read(feedbackSuggestionStoreProvider).clear();
    } on Object {
      // Same.
    }
    // RP3: the weight, height and exercise thumbs entered on this device
    // belong to the outgoing user too. Dropped from memory at once and from
    // the device in the background: the sign-out never waits on them.
    try {
      unawaited(ref.read(bodyMetricsControllerProvider.notifier).clear());
      unawaited(ref.read(exerciseReactionsControllerProvider.notifier).clear());
      // RP3b: and the preview's "Edit" targets; RX1: and the replaced
      // exercises.
      unawaited(ref.read(workoutEditsControllerProvider.notifier).clear());
      unawaited(
        ref.read(workoutReplacementsControllerProvider.notifier).clear(),
      );
      // PF1-F01 (PRG1): and RX2's past replace choices, even when no replace
      // sheet was opened in this run to hear the sign-out event.
      unawaited(ref.read(replaceHistoryControllerProvider.notifier).clear());
      // CW1b: and the device copy of the custom workouts and library, with
      // the safety-sheet acknowledgement (RFC-0008 §C.6).
      unawaited(_clearCustomWorkouts());
      ref.invalidate(customWorkoutsControllerProvider);
    } on Object {
      // Same.
    }
  }

  Future<void> _clearCustomWorkouts() async {
    try {
      await ref.read(customWorkoutsStoreProvider).clear();
    } on Object {
      // Unreachable storage: nothing more can be removed from here.
    }
  }

  /// Folds the running segment into the stored document without pausing, for
  /// lifecycle events (the app going to the background).
  Future<void> persistNow() async {
    final current = state;
    if (current == null) return;
    if (_segmentStart == null) {
      await _persist();
      return;
    }
    final session = _closeSegment(current.session);
    _openSegment();
    state = current.copyWith(session: session);
    await _persist();
  }

  /// The flush currently running, if any. A test awaits it instead of calling
  /// [flush], which would be a genuine retry once the running one has ended.
  @visibleForTesting
  Future<void>? get inFlightFlush => _inFlightFlush;

  /// One timer tick. Public so a test with a manual clock can drive it.
  @visibleForTesting
  void tick() {
    final current = state;
    if (current == null) return;
    if (_prepareStart != null) {
      _tickPreparing(current);
      return;
    }
    if (_segmentStart == null) return;
    final elapsed = (_clock.monotonic - _segmentStart!).inSeconds;
    if (elapsed == _lastTickSecond) return;
    _lastTickSecond = elapsed;
    final step = current.currentStep;
    final duration = current.currentStepDurationSeconds;
    final activeSeconds = current.session.accumulatedActiveSeconds + elapsed;
    final stepElapsed = current.session.stepElapsedSeconds + elapsed;
    state = current.copyWith(
      activeSeconds: activeSeconds,
      stepElapsedSeconds: stepElapsed,
    );

    if (duration != null) {
      // The audible 3-2-1 (D-027), on the same state change that renders the
      // large digits, so sight and sound agree.
      final remaining = duration - stepElapsed;
      if (remaining >= 1 && remaining <= 3 && remaining != _lastCountdownCue) {
        _lastCountdownCue = remaining;
        _cues.play(WorkoutCue.countdown);
      }
    }

    if (step != null && duration != null && stepElapsed >= duration) {
      if (step.isRest) {
        _advance(current.session, restCountdownEnded: true);
      } else {
        // A timed work step completes itself at zero: the user's hands are
        // busy, and the duration is the target by definition.
        unawaited(
          logSet(
            durationSeconds: step.durationSeconds,
            reps: null,
            distanceMetres: null,
          ),
        );
      }
      return;
    }

    _ticksSincePersist++;
    if (_ticksSincePersist >= _persistEveryTicks) {
      _ticksSincePersist = 0;
      unawaited(persistNow());
    }
  }

  // --- Internals: steps ----------------------------------------------------

  Future<void> _recordCurrentSet({
    required SetCompletionState completionState,
    int? reps,
    int? durationSeconds,
    num? distanceMetres,
    num? loadKg,
    num? rpe,
  }) async {
    final current = state;
    final step = current?.currentStep;
    if (current == null || step == null || !step.isWork) return;
    if (current.phase != WorkoutPhase.activeWork &&
        current.phase != WorkoutPhase.paused) {
      return;
    }
    final isCompleted = completionState == SetCompletionState.completed;
    final duration =
        durationSeconds ??
        (isCompleted && reps == null && distanceMetres == null && step.isTimed
            ? step.durationSeconds
            : null);
    if (isCompleted &&
        reps == null &&
        duration == null &&
        distanceMetres == null) {
      // `record_set_logs` rule 3 would reject it; refuse it here instead of
      // storing a set that can never sync.
      throw ArgumentError('a completed set needs at least one value');
    }

    final log = _slotLog(
      current.session,
      step,
      completionState: completionState,
      reps: reps,
      durationSeconds: duration,
      distanceMetres: distanceMetres,
      loadKg: loadKg,
      rpe: rpe,
    );
    final logs = <LocalSetLog>[
      for (final other in current.session.setLogs)
        if (other.clientSetId != log.clientSetId) other,
      log,
    ];
    _advance(current.session.copyWith(setLogs: logs, isPaused: false));
    unawaited(flush());
  }

  /// The log for [step]'s slot, stamped now. Re-logging a slot already
  /// recorded (after "Previous" or a resume) keeps its client id, so the
  /// server answers `updated` rather than `SET_SLOT_CONFLICT`; a new slot
  /// gets a new id. A `skipped` set carries no values.
  LocalSetLog _slotLog(
    LocalWorkoutSession session,
    WorkoutStep step, {
    required SetCompletionState completionState,
    int? reps,
    int? durationSeconds,
    num? distanceMetres,
    num? loadKg,
    num? rpe,
  }) {
    final isCompleted = completionState == SetCompletionState.completed;
    return LocalSetLog(
      clientSetId: session.logFor(step)?.clientSetId ?? ClientIds.newId(),
      exerciseIndex: step.exerciseIndex,
      workoutItemId: session.plan.exercises[step.exerciseIndex].workoutItemId,
      roundNumber: step.roundNumber,
      setNumber: step.setNumber,
      completionState: completionState,
      performedAt: _clock.now(),
      reps: isCompleted ? reps : null,
      durationSeconds: isCompleted ? durationSeconds : null,
      distanceMetres: isCompleted ? distanceMetres : null,
      loadKg: isCompleted ? loadKg : null,
      rpe: isCompleted ? rpe : null,
    );
  }

  /// Moves to the next step, or to step [to] when given ("Skip exercise"),
  /// or into completion after the last one. Any rest extension belongs to
  /// the step being left and is dropped. The cue says what begins: a rest,
  /// or a set ("go" when a rest ran out by itself).
  void _advance(
    LocalWorkoutSession base, {
    bool restCountdownEnded = false,
    int? to,
  }) {
    final current = state;
    if (current == null) return;
    final folded = _closeSegment(base).copyWith(restExtensionSeconds: 0);
    var nextIndex = to ?? folded.stepIndex + 1;
    // RP3b: "Enable rest" off (a transition rest of 0 s) skips those rests.
    while (_transitionRestSeconds == 0 &&
        nextIndex < folded.plan.steps.length &&
        folded.plan.steps[nextIndex].isRest &&
        folded.plan.isTransitionRest(nextIndex)) {
      nextIndex++;
    }
    _lastCountdownCue = null;
    // A set logged or skipped while paused in "get ready" leaves it for good:
    // a later pause on the next step must not run the countdown again.
    _pausedWhilePreparing = false;
    if (nextIndex >= folded.plan.steps.length) {
      state = current.copyWith(
        session: folded.copyWith(stepIndex: nextIndex, stepElapsedSeconds: 0),
        activeSeconds: folded.accumulatedActiveSeconds,
        stepElapsedSeconds: 0,
      );
      unawaited(_beginCompletion(CompletionKind.complete));
      return;
    }
    final session = folded.copyWith(
      stepIndex: nextIndex,
      stepElapsedSeconds: 0,
    );
    state = current.copyWith(
      session: session,
      phase: _phaseFor(session),
      activeSeconds: session.accumulatedActiveSeconds,
      stepElapsedSeconds: 0,
      resumedFromStorage: false,
    );
    _openSegment();
    _ensureTicker();
    _cues.play(
      session.plan.steps[nextIndex].isRest
          ? WorkoutCue.restStart
          : (restCountdownEnded ? WorkoutCue.go : WorkoutCue.setStart),
    );
    unawaited(_persist());
  }

  Future<void> _beginCompletion(CompletionKind kind) async {
    final current = state;
    if (current == null) return;
    _ticker?.cancel();
    _ticker = null;
    _prepareStart = null;
    _pausedWhilePreparing = false;
    // D-033 (QA-25): a workout that ends with zero **completed** sets is
    // recorded as abandoned, never completed, so it never counts as a
    // training/programme/streak day. This covers every path that reaches a
    // natural completion with nothing logged: skipping every set one by one
    // and SR4's "Skip exercise" run to the last exercise. An explicit "End
    // workout" already asks for [CompletionKind.abandon] directly and is
    // unaffected.
    final effectiveKind =
        kind == CompletionKind.complete &&
            current.session.localTotals.completedSets == 0
        ? CompletionKind.abandon
        : kind;
    if (effectiveKind == CompletionKind.complete) {
      _cues.play(WorkoutCue.complete);
    }
    final folded = _closeSegment(current.session);
    final session = folded.copyWith(
      status: LocalSessionStatus.completing,
      isPaused: false,
      pendingCompletion:
          folded.pendingCompletion ??
          _pendingCompletionFor(folded, effectiveKind),
    );
    state = current.copyWith(
      session: session,
      phase: WorkoutPhase.completing,
      syncState: WorkoutSyncState.syncPending,
      activeSeconds: session.accumulatedActiveSeconds,
      clearFailure: true,
      clearPrepare: true,
    );
    await _persist();
    await flush();
  }

  /// The final call, with `finished_at` no later than `started_at + 24 h`
  /// and the active duration inside the server's window
  /// (`0..86400`, at most elapsed plus 60 seconds). Sending "now" for a
  /// session older than the cap answers `SESSION_DURATION_INVALID` and the
  /// completion would never sync (S14-D07).
  PendingCompletion _pendingCompletionFor(
    LocalWorkoutSession session,
    CompletionKind kind,
  ) {
    final now = _clock.now();
    final cap = session.startedAt.add(maxSessionDuration);
    final finishedAt = now.isAfter(cap) ? cap : now;
    final elapsedSeconds = finishedAt.difference(session.startedAt).inSeconds;
    var activeSeconds = session.accumulatedActiveSeconds;
    if (activeSeconds > elapsedSeconds + 60) {
      activeSeconds = elapsedSeconds + 60;
    }
    if (activeSeconds > maxSessionDuration.inSeconds) {
      activeSeconds = maxSessionDuration.inSeconds;
    }
    if (activeSeconds < 0) activeSeconds = 0;
    return PendingCompletion(
      kind: kind,
      finishedAt: finishedAt,
      activeDurationSeconds: activeSeconds,
    );
  }

  // --- Internals: "get ready" ---------------------------------------------

  /// Enters [WorkoutPhase.preparing] on the current step. No segment is open,
  /// so neither the active clock nor the step's own elapsed time moves.
  void _beginPreparing() {
    final current = state;
    if (current == null) return;
    _segmentStart = null;
    _prepareStart = _clock.monotonic;
    _lastCountdownCue = null;
    _lastTickSecond = null;
    state = current.copyWith(
      phase: WorkoutPhase.preparing,
      prepareRemainingSeconds: _getReadySeconds,
    );
    _ensureTicker();
  }

  void _tickPreparing(ActiveWorkout current) {
    final elapsed = (_clock.monotonic - _prepareStart!).inSeconds;
    if (elapsed == _lastTickSecond) return;
    _lastTickSecond = elapsed;
    final remaining = _getReadySeconds - elapsed;
    if (remaining <= 0) {
      _finishPreparing(countdownEnded: true);
      return;
    }
    // The same audible 3-2-1 the timed steps use (D-027).
    if (remaining <= 3 && remaining != _lastCountdownCue) {
      _lastCountdownCue = remaining;
      _cues.play(WorkoutCue.countdown);
    }
    state = current.copyWith(prepareRemainingSeconds: remaining);
  }

  /// Leaves "get ready" into the step it was counting down to: "go" when the
  /// countdown ran out, the ordinary set-start cue when the user cut it short.
  void _finishPreparing({required bool countdownEnded}) {
    final current = state;
    if (current == null) return;
    _prepareStart = null;
    _lastCountdownCue = null;
    state = current.copyWith(
      phase: _phaseFor(current.session),
      clearPrepare: true,
    );
    _openSegment();
    _ensureTicker();
    _cues.play(countdownEnded ? WorkoutCue.go : WorkoutCue.setStart);
  }

  /// [_phaseFor], except that a running "get ready" countdown is kept: the
  /// stored document cannot tell it apart from the set it leads into.
  WorkoutPhase _livePhase(LocalWorkoutSession session) {
    final phase = _phaseFor(session);
    if (_prepareStart != null && phase == WorkoutPhase.activeWork) {
      return WorkoutPhase.preparing;
    }
    return phase;
  }

  // --- Internals: time -----------------------------------------------------

  void _openSegment() {
    _segmentStart = _clock.monotonic;
    _ticksSincePersist = 0;
    _lastTickSecond = null;
  }

  /// Folds the running segment into [session] and stops it.
  LocalWorkoutSession _closeSegment(LocalWorkoutSession session) {
    final start = _segmentStart;
    _segmentStart = null;
    if (start == null) return session;
    final elapsed = (_clock.monotonic - start).inSeconds;
    if (elapsed <= 0) return session;
    return session.copyWith(
      accumulatedActiveSeconds: session.accumulatedActiveSeconds + elapsed,
      stepElapsedSeconds: session.stepElapsedSeconds + elapsed,
    );
  }

  void _ensureTicker() {
    _ticker ??= Timer.periodic(_tickPeriod, (_) => tick());
  }

  static WorkoutPhase _phaseFor(LocalWorkoutSession session) {
    switch (session.status) {
      case LocalSessionStatus.completing:
        return WorkoutPhase.completing;
      case LocalSessionStatus.completed:
        return WorkoutPhase.completed;
      case LocalSessionStatus.abandoned:
        return WorkoutPhase.abandoned;
      case LocalSessionStatus.active:
        if (session.isPaused) return WorkoutPhase.paused;
        if (session.stepIndex >= session.plan.steps.length) {
          return WorkoutPhase.completing;
        }
        return session.plan.steps[session.stepIndex].isRest
            ? WorkoutPhase.activeRest
            : WorkoutPhase.activeWork;
    }
  }

  // --- Internals: persistence and sync ------------------------------------

  Future<void> _persist() async {
    final current = state;
    if (current == null) return;
    await _store.save(current.session);
  }

  Future<void> _forget() async {
    _ticker?.cancel();
    _ticker = null;
    _segmentStart = null;
    _prepareStart = null;
    _pausedWhilePreparing = false;
    final current = state;
    final outstanding = current == null
        ? const <CarriedFeedback>[]
        : _outstandingFeedback(current.session);
    if (outstanding.isEmpty) {
      await _store.clear();
      state = null;
      return;
    }
    // RFC-0004 §B.4: the document is not forgotten while feedback is
    // pending. It stays, marked dismissed, until the answers are delivered.
    final parked = current!.session.copyWith(
      dismissed: true,
      carriedFeedback: outstanding,
      clearPendingFeedback: true,
    );
    await _store.save(parked);
    state = null;
    unawaited(_deliverParked(parked));
  }

  /// The answers [session] still owes the server that can be sent on their
  /// own: earlier carried ones, and its own once its closing call is
  /// confirmed. An answer for a session the server never saw is dropped.
  static List<CarriedFeedback> _outstandingFeedback(
    LocalWorkoutSession session,
  ) {
    return <CarriedFeedback>[
      ...session.carriedFeedback,
      if (session.ownFeedbackSendable)
        CarriedFeedback(
          sessionId: session.sessionId!,
          answer: session.pendingFeedback!,
        ),
    ];
  }

  /// Moves the answers of a parked document into the new workout's.
  Future<void> _carryParkedFeedback() async {
    final stored = await _store.load();
    if (stored == null || !stored.dismissed) return;
    final current = state;
    if (current == null || stored.carriedFeedback.isEmpty) return;
    state = current.copyWith(
      session: current.session.copyWith(
        carriedFeedback: stored.carriedFeedback,
      ),
    );
  }

  Future<void>? _parkedDelivery;

  /// Sends a parked document's answers in the background, then clears it,
  /// unless a new workout has replaced it meanwhile (that one carries them).
  /// A newer document parked while this delivery was in flight is delivered
  /// next, not left for the next start (RV1-F08).
  Future<void> _deliverParked(LocalWorkoutSession parked) {
    return _parkedDelivery ??= () async {
      try {
        var next = parked;
        while (true) {
          final remaining = await _sendCarried(next.carriedFeedback);
          final stored = await _store.load();
          if (stored == null || !stored.dismissed) return;
          if (stored.clientSessionId != next.clientSessionId) {
            next = stored;
            continue;
          }
          if (remaining.isEmpty) {
            await _store.clear();
          } else {
            await _store.save(stored.copyWith(carriedFeedback: remaining));
          }
          return;
        }
      } finally {
        _parkedDelivery = null;
      }
    }();
  }

  /// The parked delivery running, if any. Tests await it.
  @visibleForTesting
  Future<void>? get parkedDelivery => _parkedDelivery;

  /// Upserts [answers] in order and returns the ones still owed. A success
  /// or a `FEEDBACK_INVALID` (or any validation refusal: a retry cannot fix
  /// it) removes an answer; a transport, auth or server failure keeps it and
  /// the rest for the next replay. Nothing is logged: answers are personal.
  Future<List<CarriedFeedback>> _sendCarried(
    List<CarriedFeedback> answers,
  ) async {
    for (var i = 0; i < answers.length; i++) {
      if (!await _sendFeedback(answers[i].sessionId, answers[i].answer)) {
        return answers.sublist(i);
      }
    }
    return const <CarriedFeedback>[];
  }

  /// True when the answer is settled (sent or dropped), false to retry.
  Future<bool> _sendFeedback(String sessionId, FeedbackAnswer answer) async {
    if (answer.isEmpty) return true;
    try {
      await _backend.upsertSessionFeedback(
        sessionId: sessionId,
        feel: answer.feel?.wireName,
        quitReason: answer.quitReason?.wireName,
      );
      return true;
    } on AzmFailure catch (failure) {
      return isFeedbackInvalid(failure) ||
          failure.kind == AzmErrorKind.validation;
    }
  }

  /// Replay step 4 (rpc-workout-runtime 1.2.0): the feedback upserts, after
  /// the closing call. Never touches the sync state or the failure: the UI
  /// shows no feedback sync state, and a failure here waits for the next
  /// replay (a set, a resume, a restart, a retry) like every other write.
  Future<void> _flushFeedback() async {
    var current = state;
    if (current == null) return;
    final carried = current.session.carriedFeedback;
    if (carried.isNotEmpty) {
      final remaining = await _sendCarried(carried);
      current = state;
      if (current == null) return;
      state = current = current.copyWith(
        session: current.session.copyWith(carriedFeedback: remaining),
      );
      await _persist();
      if (remaining.isNotEmpty) return;
    }
    if (!current.session.ownFeedbackSendable) return;
    final answer = current.session.pendingFeedback!;
    final settled = await _sendFeedback(current.session.sessionId!, answer);
    if (!settled) return;
    current = state;
    if (current == null) return;
    // A different answer given while this one was in flight stays pending
    // and goes in the next pass.
    if (current.session.pendingFeedback == answer) {
      state = current.copyWith(
        session: current.session.copyWith(clearPendingFeedback: true),
      );
      await _persist();
    }
  }

  void _fail(AzmFailure failure) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      syncState: WorkoutSyncState.syncFailed,
      failure: failure,
    );
  }

  /// Replays everything unsynced, in the contract's order. Re-entrant: a call
  /// during a flush schedules one more pass instead of a second concurrent
  /// replay, so no write is ever in flight twice.
  Future<void> flush() {
    final inFlight = _inFlightFlush;
    if (inFlight != null) {
      _flushRequested = true;
      return inFlight;
    }
    final run = _runFlush();
    _inFlightFlush = run;
    return run;
  }

  Future<void> _runFlush() async {
    try {
      do {
        _flushRequested = false;
        await _flushOnce();
        // A request made while this pass ran gets one more pass, unless the
        // pass failed: then the next user action or an explicit retry asks
        // again, instead of the same failing call going out twice in a row.
      } while (_flushRequested &&
          state != null &&
          state!.syncState != WorkoutSyncState.syncFailed);
    } finally {
      _inFlightFlush = null;
    }
  }

  Future<void> _flushOnce() async {
    var current = state;
    if (current == null) return;
    if (!current.session.hasUnsyncedWork) {
      if (current.syncState != WorkoutSyncState.synced) {
        state = current.copyWith(
          syncState: WorkoutSyncState.synced,
          clearFailure: true,
        );
      }
      await _flushFeedback();
      return;
    }
    state = current = current.copyWith(
      syncState: WorkoutSyncState.syncPending,
      clearFailure: true,
    );

    // 1. start_workout, or start_free_workout for a free session, replayed on
    //    the same client id through the RPC that started it (RFC-0003 §2.3).
    if (!current.session.startSynced) {
      final StartWorkoutResult result;
      final local = current.session;
      try {
        // The preview's substitutions are read back from the stored plan,
        // so every replay sends what the first attempt sent (SF2c).
        final substitutions = substitutionsOf(local.plan);
        // CW1b-2: a custom document is routed by its title first (it has
        // no enrolment either), with the items it stored at the start.
        result = local.isCustom
            ? await _backend.startCustomWorkout(
                clientSessionId: local.clientSessionId,
                // Always written at the start; a document without it would
                // send an id that is no definition, which the server stores
                // as null (step 10), never an error.
                customWorkoutId: local.customWorkoutId ?? local.clientSessionId,
                title: local.customTitle!,
                restSeconds:
                    local.customRestSeconds ??
                    CustomWorkoutLimits.defaultRestSeconds,
                items: local.customItems,
                startedAt: local.startedAt,
              )
            : local.isFree
            ? await _backend.startFreeWorkout(
                clientSessionId: local.clientSessionId,
                workoutReleaseId: local.workoutReleaseId,
                startedAt: local.startedAt,
                substitutions: substitutions,
              )
            : await _backend.startWorkout(
                clientSessionId: local.clientSessionId,
                enrollmentId: local.enrollmentId!,
                programDayId: local.programDayId!,
                startedAt: local.startedAt,
                substitutions: substitutions,
              );
      } on AzmFailure catch (failure) {
        if (failure.code == AzmErrorCode.sessionActiveExists) {
          final other = failure.details['client_session_id'];
          state = state?.copyWith(
            conflictingClientSessionId: other is String ? other : null,
          );
        }
        _fail(failure);
        if (state?.startRefused ?? false) {
          // The enrollment or the day changed under this device (left or
          // completed elsewhere, release gone, entitlement lapsed): Home and
          // the schedule re-read so they stop offering the stale state.
          ref.read(enrollmentRefreshTickProvider.notifier).state++;
        }
        return;
      }
      current = state;
      if (current == null) return;
      var session = current.session.copyWith(
        sessionId: result.sessionId,
        startSynced: true,
        plan: current.session.plan.attachSnapshot(result),
      );
      if (result.status != WorkoutSessionStatus.active &&
          session.status == LocalSessionStatus.active) {
        // The replay found a session ended elsewhere while this device still
        // held it open. Server state wins and the summary says so.
        session = session.copyWith(
          status: result.status == WorkoutSessionStatus.completed
              ? LocalSessionStatus.completed
              : LocalSessionStatus.abandoned,
          completionSynced: true,
          closedByServer: true,
        );
        _ticker?.cancel();
        _ticker = null;
        _segmentStart = null;
        _prepareStart = null;
      }
      state = current = current.copyWith(
        session: session,
        // `start_workout` usually answers while "get ready" is still
        // counting down; that must not jump the user into the set.
        phase: _livePhase(session),
        clearConflict: true,
        clearPrepare: _prepareStart == null,
      );
      await _persist();
    }

    // 2. record_set_logs, in batches, until nothing is pending or a batch is
    //    rejected for a reason a retry cannot fix. The set list is re-read
    //    from the state after every await: a set logged while a batch is in
    //    flight must not be overwritten by the batch's result.
    while (true) {
      current = state;
      if (current == null) return;
      final pending = current.session.pendingSetLogs
          .take(_maxBatch)
          .toList(growable: false);
      if (pending.isEmpty) break;

      final inputs = <SetLogInput>[];
      final unresolvable = <String>[];
      for (final log in pending) {
        final sessionExerciseId = current.plan.sessionExerciseIdFor(
          log.workoutItemId,
        );
        if (sessionExerciseId == null) {
          // The server snapshot has no row for this item: the set can never
          // be recorded and is reported, not retried forever.
          unresolvable.add(log.clientSetId);
        } else {
          inputs.add(log.toInput(sessionExerciseId));
        }
      }
      if (unresolvable.isNotEmpty) {
        final failure = AzmFailure.code(
          AzmErrorCode.setLogInvalid,
          details: const <String, Object?>{'field': 'session_exercise_id'},
        );
        _updateLogs((logs) {
          for (final id in unresolvable) {
            logs = _mark(logs, id, LocalSyncStatus.failed, failure: failure);
          }
          return logs;
        });
        await _persist();
      }
      if (inputs.isEmpty) continue;

      try {
        final result = await _backend.recordSetLogs(
          clientSessionId: current.session.clientSessionId,
          sets: inputs,
        );
        _updateLogs((logs) {
          for (final outcome in result.results) {
            logs = _mark(
              logs,
              outcome.clientSetId,
              LocalSyncStatus.synced,
              outcome: outcome.outcome,
            );
          }
          return logs;
        });
      } on AzmFailure catch (failure) {
        final index = failure.details['index'];
        final perItem =
            failure.code == AzmErrorCode.setLogInvalid ||
            failure.code == AzmErrorCode.setSlotConflict ||
            failure.code == AzmErrorCode.timestampOutOfRange;
        if (perItem && index is int && index >= 0 && index < inputs.length) {
          // The batch is all or nothing; the offending set is parked and the
          // rest of the batch goes again without it.
          _updateLogs(
            (logs) => _mark(
              logs,
              inputs[index].clientSetId,
              LocalSyncStatus.failed,
              failure: failure,
            ),
          );
          await _persist();
          continue;
        }
        if (failure.code == AzmErrorCode.sessionNotActive) {
          // The server closed the session. With a completion pending, that
          // step converges; while the user is still training, converge now
          // so the player stops taking sets the server will never accept.
          _updateLogs((logs) {
            for (final input in inputs) {
              logs = _mark(
                logs,
                input.clientSetId,
                LocalSyncStatus.failed,
                failure: failure,
              );
            }
            return logs;
          });
          await _persist();
          if (state?.session.pendingCompletion == null) {
            await _convergeWithServer(failure);
            return;
          }
          break;
        }
        _fail(failure);
        return;
      }
      await _persist();
    }

    // 3. complete_workout or abandon_workout.
    current = state;
    if (current == null) return;
    final pendingCompletion = current.session.pendingCompletion;
    if (pendingCompletion != null && !current.session.completionSynced) {
      try {
        if (pendingCompletion.kind == CompletionKind.complete) {
          final result = await _backend.completeWorkout(
            clientSessionId: current.session.clientSessionId,
            finishedAt: pendingCompletion.finishedAt,
            activeDurationSeconds: pendingCompletion.activeDurationSeconds,
          );
          current = state;
          if (current == null) return;
          state = current = current.copyWith(
            session: current.session.copyWith(
              status: LocalSessionStatus.completed,
              completionSynced: true,
              completionResult: result,
            ),
            phase: WorkoutPhase.completed,
          );
        } else {
          await _sendAbandon(pendingCompletion);
        }
      } on AzmFailure catch (failure) {
        if (failure.code == AzmErrorCode.sessionNotActive) {
          await _convergeWithServer(failure);
          return;
        }
        if (failure.code == AzmErrorCode.sessionEmpty) {
          // D-057 (rpc-workout-runtime 1.6.0): the server holds no completed
          // set for this session (the device's were refused or parked), so
          // it cannot complete; the contract says replay it as
          // `abandon_workout`, which the server answers `abandoned`.
          try {
            await _endAsAbandonAfterEmpty(pendingCompletion);
          } on AzmFailure catch (second) {
            if (second.code == AzmErrorCode.sessionNotActive) {
              await _convergeWithServer(second);
            } else {
              _fail(second);
            }
            return;
          }
        } else {
          _fail(failure);
          return;
        }
      }
      await _persist();
      // Home and the schedule re-read the enrollment: `complete_workout` may
      // have completed it.
      ref.read(enrollmentRefreshTickProvider.notifier).state++;
    }

    current = state;
    if (current == null) return;
    state = current.copyWith(
      syncState: WorkoutSyncState.synced,
      clearFailure: true,
      clearConflict: true,
    );
    // 4. The feedback upserts, only now that the session is closed.
    await _flushFeedback();
  }

  /// `abandon_workout` with the measured active seconds (rpc-workout-runtime
  /// 1.6.0: the server decides `partial` or `abandoned` and answers the
  /// progress the summary shows).
  Future<void> _sendAbandon(PendingCompletion pending) async {
    var current = state;
    if (current == null) return;
    final result = await _backend.abandonWorkout(
      clientSessionId: current.session.clientSessionId,
      finishedAt: pending.finishedAt,
      activeDurationSeconds: pending.activeDurationSeconds,
    );
    current = state;
    if (current == null) return;
    state = current.copyWith(
      session: current.session.copyWith(
        status: LocalSessionStatus.abandoned,
        completionSynced: true,
        abandonResult: result,
      ),
      phase: WorkoutPhase.abandoned,
    );
  }

  /// `SESSION_EMPTY`: the pending completion becomes an abandon with the
  /// same instant and active time, is stored first (a kill replays the
  /// abandon, never the refused completion) and is sent at once.
  Future<void> _endAsAbandonAfterEmpty(PendingCompletion pending) async {
    final current = state;
    if (current == null) return;
    final abandon = PendingCompletion(
      kind: CompletionKind.abandon,
      finishedAt: pending.finishedAt,
      activeDurationSeconds: pending.activeDurationSeconds,
    );
    state = current.copyWith(
      session: current.session.copyWith(pendingCompletion: abandon),
    );
    await _persist();
    await _sendAbandon(abandon);
  }

  /// `SESSION_NOT_ACTIVE` on the completion replay: the contract says fetch
  /// the session and, if the server shows it completed, converge without a
  /// second completion. Abandoned converges the same way.
  Future<void> _convergeWithServer(AzmFailure original) async {
    final current = state;
    if (current == null) return;
    // The read by client id serves both kinds; the enrolment-scoped read
    // cannot find a free session (rpc-workout-runtime 1.1.0).
    final WorkoutSessionSummary? match;
    try {
      match = await _backend.fetchSessionByClientId(
        current.session.clientSessionId,
      );
    } on AzmFailure catch (failure) {
      _fail(failure);
      return;
    }
    if (match == null || match.status == WorkoutSessionStatus.active) {
      _fail(original);
      return;
    }
    final status = match.status == WorkoutSessionStatus.completed
        ? LocalSessionStatus.completed
        : LocalSessionStatus.abandoned;
    final latest = state;
    if (latest == null) return;
    // The session may still be running on this device (the conflict surfaced
    // on a set-log batch): stop the clock and fold the running segment so the
    // summary's device totals are the ones the user saw.
    _ticker?.cancel();
    _ticker = null;
    _prepareStart = null;
    _pausedWhilePreparing = false;
    final folded = _closeSegment(latest.session);
    state = latest.copyWith(
      session: folded.copyWith(
        status: status,
        isPaused: false,
        completionSynced: true,
        sessionId: match.id,
        closedByServer: true,
      ),
      phase: status == LocalSessionStatus.completed
          ? WorkoutPhase.completed
          : WorkoutPhase.abandoned,
      syncState: WorkoutSyncState.synced,
      activeSeconds: folded.accumulatedActiveSeconds,
      clearFailure: true,
      clearPrepare: true,
    );
    await _persist();
    ref.read(enrollmentRefreshTickProvider.notifier).state++;
  }

  /// Applies [change] to the **current** set list, never to one captured
  /// before an await.
  void _updateLogs(List<LocalSetLog> Function(List<LocalSetLog> logs) change) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      session: current.session.copyWith(
        setLogs: change(current.session.setLogs),
      ),
    );
  }

  static List<LocalSetLog> _mark(
    List<LocalSetLog> logs,
    String clientSetId,
    LocalSyncStatus status, {
    SetLogOutcome? outcome,
    AzmFailure? failure,
  }) {
    return logs
        .map(
          (log) => log.clientSetId == clientSetId
              ? log.copyWith(
                  syncStatus: status,
                  outcome: outcome,
                  failure: failure,
                  clearFailure: status == LocalSyncStatus.synced,
                )
              : log,
        )
        .toList(growable: false);
  }
}

final activeWorkoutControllerProvider =
    NotifierProvider<ActiveWorkoutController, ActiveWorkout?>(
      ActiveWorkoutController.new,
    );
