import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/session_controller.dart';
import '../../features/health_connect/application/health_connect_controller.dart';
import '../../features/progress/application/body_metrics.dart';
import '../../features/workout/application/active_workout_controller.dart';
import '../../features/workout/application/workout_preferences.dart';
import '../../features/workout/domain/body_metrics.dart' as device;

/// RFC-0006 §D and §E.2 (D-047): the app-level Health Connect triggers,
/// beside the reminder triggers and with the same anchor (the router
/// provider, through `watchReminderTriggers`).
///
/// - start: the first read and a drain;
/// - resume: re-read the status and grants (a change made in Health
///   Connect's settings), then drain;
/// - a confirmed **completed** workout: the reminders' rule (`complete`
///   synced with the server, not a session the server closed elsewhere;
///   D-033 abandons never qualify), so an offline completion is written
///   only once the ADR-0004 replay confirms it;
/// - sign-out, which also covers account deletion: the switch goes off and
///   the outbox is cleared, the permission stays (§F.4).
///
/// HC2 (RFC-0006 A1, D-057) adds, beside the completion listener:
///
/// - a **partial** workout: the server answered `abandon_workout` with
///   `status: partial` (§D.2; dormant until PRG1, see
///   [healthConnectPartialAnswerProvider]);
/// - a weight or height saved in AZM: the account's typed values through
///   [BodyMetricsHooks.saves], a guest's device values from the result
///   card's [bodyMetricsControllerProvider] (§D.1);
/// - the Report opening ([BodyMetricsHooks.importRequests]): an import
///   (§C.3).
///
/// With the `AZM_HEALTH_CONNECT` flag off every trigger is a no-op.
void watchHealthConnectTriggers(Ref ref) {
  if (!ref.read(healthConnectFlagProvider)) return;
  final controller = ref.read(healthConnectControllerProvider.notifier);
  unawaited(controller.start());

  ref.listen<ActiveWorkout?>(activeWorkoutControllerProvider, (previous, next) {
    if (next == null || !_confirmedCompletion(next)) return;
    if (previous != null &&
        _confirmedCompletion(previous) &&
        previous.session.clientSessionId == next.session.clientSessionId) {
      return;
    }
    unawaited(controller.recordCompletion(next));
  });

  final partial = ref.read(healthConnectPartialAnswerProvider);
  ref.listen<ActiveWorkout?>(activeWorkoutControllerProvider, (previous, next) {
    if (next == null || !partial(next)) return;
    if (previous != null &&
        partial(previous) &&
        previous.session.clientSessionId == next.session.clientSessionId) {
      return;
    }
    unawaited(controller.recordPartial(next));
  });

  final hooks = ref.read(bodyMetricsHooksProvider);
  final saves = hooks.saves.listen(
    (save) => unawaited(controller.recordBodySave(save)),
  );
  final imports = hooks.importRequests.listen(
    (_) => unawaited(controller.importBody()),
  );
  ref.onDispose(() {
    unawaited(saves.cancel());
    unawaited(imports.cancel());
  });

  ref.listen<device.BodyMetrics>(bodyMetricsControllerProvider, (
    previous,
    next,
  ) {
    if (ref.read(bodyMetricsAccessProvider) != BodyMetricsAccess.device) {
      return;
    }
    for (final save in deviceBodyMetricSaves(previous, next, DateTime.now())) {
      unawaited(controller.recordBodySave(save));
    }
  });

  ref.listen<AppSession>(sessionControllerProvider, (previous, next) {
    if (previous?.isSignedIn == true &&
        next.status == SessionStatus.signedOut) {
      unawaited(controller.signOut());
    }
  });

  try {
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(controller.refresh()),
    );
    ref.onDispose(lifecycle.dispose);
  } on Object {
    // No widgets binding (a plain unit test): there is no resume to observe.
  }
}

bool _confirmedCompletion(ActiveWorkout workout) =>
    workout.phase == WorkoutPhase.completed &&
    workout.syncState == WorkoutSyncState.synced &&
    !workout.session.closedByServer;

/// A guest's device values that changed (A1 §D.1). A restore of the stored
/// values arrives here too; the controller skips a value that is already
/// the last one written or imported.
@visibleForTesting
List<BodyMetricSave> deviceBodyMetricSaves(
  device.BodyMetrics? previous,
  device.BodyMetrics next,
  DateTime now,
) {
  final saves = <BodyMetricSave>[];
  final kg = next.weightKg;
  final at = next.weightRecordedAt;
  if (kg != null && at != null && at != previous?.weightRecordedAt) {
    final local = at.toLocal();
    saves.add(
      BodyMetricSave(
        kind: BodyMetricKind.weight,
        day: DateTime(local.year, local.month, local.day),
        value: kg,
        savedAt: at.toUtc(),
      ),
    );
  }
  final cm = next.heightCm;
  if (cm != null && cm != previous?.heightCm) {
    saves.add(
      BodyMetricSave(
        kind: BodyMetricKind.height,
        day: DateTime(now.year, now.month, now.day),
        value: cm,
        savedAt: now.toUtc(),
      ),
    );
  }
  return saves;
}
