import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/session_controller.dart';
import '../../features/home/application/home_widget_launch.dart';
import '../../features/home/data/home_widget_bridge.dart';

/// WID1 (D-055 C46): the app-level hook of the Android home-screen widgets,
/// beside the reminder and Health Connect triggers and with the same anchor
/// (the router provider, through `watchReminderTriggers`).
///
/// - start: listen for widget taps ([homeWidgetLaunchesProvider]);
/// - sign-out, which also covers account deletion: the snapshot is deleted
///   and the widgets ask the user to open AZM; a pending streak tap is
///   dropped.
///
/// Home writes the snapshot while it is shown (`HomeWidgetSync`), from the
/// same figures it draws.
void watchHomeWidgetTriggers(Ref ref) {
  unawaited(ref.read(homeWidgetLaunchesProvider).start());

  ref.listen<AppSession>(sessionControllerProvider, (previous, next) {
    if (previous?.isSignedIn == true &&
        next.status == SessionStatus.signedOut) {
      ref.read(homeWidgetStreakRequestProvider.notifier).state = false;
      unawaited(ref.read(homeWidgetBridgeProvider).clear());
    }
  });
}
