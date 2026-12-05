import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/session_controller.dart';
import '../../features/reminders/application/reminders_controller.dart';
import '../../features/workout/application/active_workout_controller.dart';
import 'app_providers.dart';
import 'health_connect_triggers.dart';
import 'home_widget_triggers.dart';

/// RFC-0002 §3: the app-level reconcile triggers for local reminders. Called
/// once by the router provider, so it lives as long as the app (the same
/// anchor as `watchCompletedGuestWorkouts`).
///
/// - start: the first read and reconcile;
/// - resume (and with it any permission change made in system settings);
/// - a confirmed **completed** workout: `complete` synced with the server,
///   not a session the server closed elsewhere (the SR5 condition; D-033
///   abandons never qualify);
/// - an in-app language change (the notification text is localized at
///   schedule time);
/// - sign-out, which also covers account deletion (RFC-0002 answer 3): every
///   AZM reminder is cancelled and the key deleted.
///
/// Every step is best-effort: on a device or test without the plugins the
/// controller reports a failed load and schedules nothing.
void watchReminderTriggers(Ref ref) {
  final controller = ref.read(remindersControllerProvider.notifier);
  unawaited(controller.start());

  ref.listen<ActiveWorkout?>(activeWorkoutControllerProvider, (previous, next) {
    if (next == null || !_confirmedCompletion(next)) return;
    if (previous != null &&
        _confirmedCompletion(previous) &&
        previous.session.clientSessionId == next.session.clientSessionId) {
      return;
    }
    unawaited(controller.recordCompletion(next.session.clientSessionId));
  });

  ref.listen<Locale?>(localeControllerProvider, (_, _) {
    unawaited(controller.reconcile());
  });

  ref.listen<AppSession>(sessionControllerProvider, (previous, next) {
    if (previous?.isSignedIn == true &&
        next.status == SessionStatus.signedOut) {
      unawaited(controller.clearAll());
    }
  });

  try {
    final lifecycle = AppLifecycleListener(
      onResume: () => unawaited(controller.refreshPermission()),
    );
    ref.onDispose(lifecycle.dispose);
  } on Object {
    // No widgets binding (a plain unit test): there is no resume to observe.
  }

  // HC1 (RFC-0006 §D): Health Connect listens to the same completions and
  // sign-out, with the same anchor.
  watchHealthConnectTriggers(ref);

  // WID1 (D-055 C46): the home-screen widgets' taps and sign-out clear.
  watchHomeWidgetTriggers(ref);
}

bool _confirmedCompletion(ActiveWorkout workout) =>
    workout.phase == WorkoutPhase.completed &&
    workout.syncState == WorkoutSyncState.synced &&
    !workout.session.closedByServer;
