import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/metrics.dart';
import '../../workout/application/active_workout_controller.dart';

// ---------------------------------------------------------------------------
// DR7c (RFC-0011 §F, D-061): "Restart plan" in a programme's ⋮ menu, on
// `restart_program` (rpc-program-enrollment 1.2.0). It ends this plan's
// enrolment and starts a new one at day 1; nothing is deleted.
// ---------------------------------------------------------------------------

/// The enrolment a plan's "Restart plan" restarts, and what the sheet says.
class PlanRestartTarget {
  const PlanRestartTarget({
    required this.enrollmentId,
    required this.programReleaseId,
    this.movesToNewRelease = false,
  });

  final String enrollmentId;

  /// The release the enrolment is pinned to (the map being shown).
  final String programReleaseId;

  /// The pinned release was superseded (S14-D06): the restart moves the user
  /// to the programme's newer published release, and the sheet says so.
  final bool movesToNewRelease;
}

/// RFC-0011 Q-11: a plan offers "Restart plan" only when it holds the
/// caller's active enrolment or the caller's latest completed one; a plan
/// never started has nothing to restart.
///
/// - [active] is the caller's active enrolment, if any. When it is pinned to
///   [programReleaseId] it is the target.
/// - Otherwise, with no active enrolment anywhere (`restart_program` refuses
///   a completed enrolment while another is active), the latest completed
///   row of [progress] (by `completed_at`) is the target when it is pinned
///   to [programReleaseId].
///
/// [publishedReleaseIds] are the releases the catalog lists; a completed
/// enrolment pinned to one not listed moves to a newer release.
PlanRestartTarget? planRestartTarget({
  required String programReleaseId,
  required ProgramEnrollmentView? active,
  required List<MetricsProgramProgress>? progress,
  Set<String>? publishedReleaseIds,
}) {
  if (active != null) {
    if (active.release.id != programReleaseId) return null;
    return PlanRestartTarget(
      enrollmentId: active.id,
      programReleaseId: programReleaseId,
      movesToNewRelease: active.release.isRetired,
    );
  }
  if (progress == null) return null;
  // The active enrolment read may lag the metrics read; never offer a
  // completed restart the server would refuse.
  if (progress.any((row) => row.enrollmentStatus == EnrollmentStatus.active)) {
    return null;
  }
  MetricsProgramProgress? latest;
  for (final row in progress) {
    if (row.enrollmentStatus != EnrollmentStatus.completed) continue;
    final at = row.completedAt;
    final best = latest?.completedAt;
    if (latest == null ||
        (at != null && (best == null || at.isAfter(best))) ||
        (at == null &&
            best == null &&
            row.startedOn.compareTo(latest.startedOn) > 0)) {
      latest = row;
    }
  }
  if (latest == null || latest.programReleaseId != programReleaseId) {
    return null;
  }
  return PlanRestartTarget(
    enrollmentId: latest.enrollmentId,
    programReleaseId: programReleaseId,
    movesToNewRelease:
        publishedReleaseIds != null &&
        !publishedReleaseIds.contains(latest.programReleaseId),
  );
}

/// The outcome of one restart attempt, for the sheet.
sealed class PlanRestartOutcome {
  const PlanRestartOutcome();
}

/// The server answered (a first call or a replay); the map and Home re-read.
class PlanRestartDone extends PlanRestartOutcome {
  const PlanRestartDone(this.result);

  final ProgramRestartResult result;
}

/// No connection. Nothing was queued; the client id is kept for the retry.
class PlanRestartOffline extends PlanRestartOutcome {
  const PlanRestartOffline();
}

/// `SESSION_ACTIVE_EXISTS`: a workout is still open in this plan. The sheet
/// offers to end it in the player (when this device runs it) or to discard
/// it, then restart.
class PlanRestartBlocked extends PlanRestartOutcome {
  const PlanRestartBlocked({required this.clientSessionId, this.sessionId});

  final String? clientSessionId;
  final String? sessionId;
}

/// Any other refusal; a retry replays the same client id.
class PlanRestartFailed extends PlanRestartOutcome {
  const PlanRestartFailed(this.failure);

  final AzmFailure failure;
}

/// "Restart plan" with an idempotent client id per enrolment.
///
/// One `p_client_enrollment_id` is kept per restarted enrolment until the
/// server answers, for the life of the app, so a retry after a lost answer
/// (or after the sheet was closed and opened again) replays the same
/// restart (contract step 2) instead of finding the old enrolment ended.
/// The state is whether a call is in flight.
class PlanRestartController extends Notifier<bool> {
  final Map<String, String> _clientEnrollmentIds = <String, String>{};

  @override
  bool build() => false;

  /// The client id the next call for [enrollmentId] sends. Test seam.
  String? pendingClientId(String enrollmentId) =>
      _clientEnrollmentIds[enrollmentId];

  /// A workout of [enrollmentId] running on this device, if any: the
  /// restart would be refused, so the sheet asks first.
  ActiveWorkout? runningWorkoutIn(String enrollmentId) {
    final workout = ref.read(activeWorkoutControllerProvider);
    if (workout == null || !workout.isRunning) return null;
    return workout.session.enrollmentId == enrollmentId ? workout : null;
  }

  Future<PlanRestartOutcome> restart(String enrollmentId) async {
    final running = runningWorkoutIn(enrollmentId);
    if (running != null) {
      return PlanRestartBlocked(clientSessionId: running.clientSessionId);
    }
    state = true;
    final clientEnrollmentId = _clientEnrollmentIds.putIfAbsent(
      enrollmentId,
      ClientIds.newId,
    );
    try {
      final result = await ref
          .read(backendProvider)
          .restartProgram(
            enrollmentId: enrollmentId,
            clientEnrollmentId: clientEnrollmentId,
          );
      _clientEnrollmentIds.remove(enrollmentId);
      // The map, Home and the metrics re-read the new enrolment.
      ref.read(enrollmentRefreshTickProvider.notifier).state++;
      return PlanRestartDone(result);
    } on AzmFailure catch (failure) {
      if (failure.kind == AzmErrorKind.network) {
        return const PlanRestartOffline();
      }
      if (failure.code == AzmErrorCode.sessionActiveExists) {
        final clientSessionId = failure.details['client_session_id'];
        final sessionId = failure.details['session_id'];
        return PlanRestartBlocked(
          clientSessionId: clientSessionId is String ? clientSessionId : null,
          sessionId: sessionId is String ? sessionId : null,
        );
      }
      return PlanRestartFailed(failure);
    } finally {
      state = false;
    }
  }

  /// "Discard the workout", then restart. The workout is ended as abandoned
  /// (`abandon_workout`): sets already logged stay in the history. A
  /// workout running on this device ends through its own controller, so its
  /// pending writes are sent first; one held elsewhere is closed by its
  /// client id.
  Future<PlanRestartOutcome> discardWorkoutAndRestart(
    String enrollmentId,
    PlanRestartBlocked blocked,
  ) async {
    state = true;
    try {
      final local = ref.read(activeWorkoutControllerProvider);
      final localMatches =
          local != null &&
          (local.clientSessionId == blocked.clientSessionId ||
              (local.isRunning && local.session.enrollmentId == enrollmentId));
      if (localMatches) {
        final controller = ref.read(activeWorkoutControllerProvider.notifier);
        if (local.isRunning) {
          await controller.abandon();
        } else {
          // Ended on this device but not yet sent: send it now.
          await controller.retrySync();
        }
        final after = ref.read(activeWorkoutControllerProvider);
        if (after != null && !after.isSynced) {
          final failure = after.failure;
          if (failure == null || failure.kind == AzmErrorKind.network) {
            return const PlanRestartOffline();
          }
          return PlanRestartFailed(failure);
        }
        await controller.dismiss();
      } else if (blocked.clientSessionId != null) {
        await _abandonElsewhere(blocked.clientSessionId!);
      }
    } on AzmFailure catch (failure) {
      return failure.kind == AzmErrorKind.network
          ? const PlanRestartOffline()
          : PlanRestartFailed(failure);
    } finally {
      state = false;
    }
    return restart(enrollmentId);
  }

  /// Closes a session this device does not run. A session older than the
  /// 24-hour window is closed at its own limit (S14-D07); one already ended
  /// elsewhere no longer blocks.
  Future<void> _abandonElsewhere(String clientSessionId) async {
    final backend = ref.read(backendProvider);
    try {
      await backend.abandonWorkout(
        clientSessionId: clientSessionId,
        finishedAt: ref.read(workoutClockProvider).now().toUtc(),
      );
    } on AzmFailure catch (failure) {
      if (failure.code == AzmErrorCode.sessionNotActive) return;
      if (failure.code != AzmErrorCode.sessionDurationInvalid) rethrow;
      final session = await backend.fetchSessionByClientId(clientSessionId);
      final startedAt = session?.startedAt;
      if (startedAt == null) rethrow;
      try {
        await backend.abandonWorkout(
          clientSessionId: clientSessionId,
          finishedAt: startedAt.add(ActiveWorkoutController.maxSessionDuration),
        );
      } on AzmFailure catch (retry) {
        if (retry.code != AzmErrorCode.sessionNotActive) rethrow;
      }
    }
  }
}

final planRestartControllerProvider =
    NotifierProvider<PlanRestartController, bool>(PlanRestartController.new);
