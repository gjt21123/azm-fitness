import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../health_connect/application/health_connect_controller.dart';
import '../../privacy/application/privacy_controller.dart'
    show wipeLocalTrainingData;
import '../../workout/application/active_workout_controller.dart';

/// The outcome of one "Restart progress" attempt, for the sheet.
sealed class ProgressResetOutcome {
  const ProgressResetOutcome();
}

/// The server confirmed; the device data of RFC-0010 §F.1 is cleared.
class ProgressResetDone extends ProgressResetOutcome {
  const ProgressResetDone(this.result, this.healthConnect);

  final ProgressResetResult result;

  /// What happened in Health Connect (the §F.3 step of RFC-0006).
  final HealthConnectRemoval healthConnect;
}

/// No connection. Nothing was sent or queued; the request id is kept.
class ProgressResetOffline extends ProgressResetOutcome {
  const ProgressResetOffline();
}

/// Any other failure; a retry replays the same request id.
class ProgressResetFailed extends ProgressResetOutcome {
  const ProgressResetFailed(this.failure);

  final AzmFailure failure;
}

/// RFC-0010 §F.4 (PRG2): "Restart progress" on `reset_progress`
/// (`rpc-account.v1.md` 1.2.0), reached from the programme's ⋮ menu and
/// Workout settings (PF3) ([showRestartProgressSheet] is the one entry
/// point).
///
/// - One `p_client_request_id` per sheet, kept until a `200`, so a retry
///   after a lost answer reuses the first call's cutoff and never deletes a
///   workout started after it (TM-45).
/// - Before the call the local active-workout document is discarded, so its
///   pending start or set writes cannot recreate a session after the cutoff
///   (contract step "the client discards its local active document before
///   the call").
/// - After the `200`, the device's training data goes (the SB3b wipe, which
///   keeps body data, settings, reminders and likes, §F.1), then the
///   Health Connect step (`afterProgressReset`) empties the workout outbox
///   and, when asked, deletes AZM's workout records there; body records and
///   their pending writes stay.
/// - Online only; never queued (RFC-0005 §E.3).
class ProgressResetController extends AutoDisposeNotifier<bool> {
  final String _requestId = ClientIds.newId();

  /// Whether a reset is in flight.
  @override
  bool build() => false;

  Future<ProgressResetOutcome> reset({
    required bool removeFromHealthConnect,
  }) async {
    final keepAlive = ref.keepAlive();
    state = true;
    try {
      await _discardActiveWorkout();
      final result = await ref
          .read(backendProvider)
          .resetProgress(clientRequestId: _requestId);
      await wipeLocalTrainingData(ref);
      final healthConnect = await ref
          .read(healthConnectControllerProvider.notifier)
          // HC2-F03 (PF3): the reset keeps weight and height (§F.1), so
          // the Health Connect step removes workouts only and empties only
          // the workout outbox.
          .afterProgressReset(removeRecords: removeFromHealthConnect);
      return ProgressResetDone(result, healthConnect);
    } on AzmFailure catch (failure) {
      return failure.kind == AzmErrorKind.network
          ? const ProgressResetOffline()
          : ProgressResetFailed(failure);
    } finally {
      state = false;
      keepAlive.close();
    }
  }

  Future<void> _discardActiveWorkout() async {
    if (ref.read(activeWorkoutControllerProvider) == null) return;
    ref.invalidate(activeWorkoutControllerProvider);
    try {
      await ref.read(workoutSessionStoreProvider).clear();
    } on Object {
      // The wipe after the call tries again.
    }
  }
}

final progressResetControllerProvider =
    AutoDisposeNotifierProvider<ProgressResetController, bool>(
      ProgressResetController.new,
    );
