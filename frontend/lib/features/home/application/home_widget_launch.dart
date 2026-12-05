import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/app_router.dart';
import '../../../app/router/routes.dart';
import '../../auth/application/session_controller.dart';
import '../../workout/application/active_workout_controller.dart';
import '../data/home_widget_bridge.dart';

/// WID1: a streak-widget tap waiting for Home to open the streak screen
/// (`HomeWidgetLaunchGate`). Set by [HomeWidgetLaunches], cleared by Home
/// when it opens the screen and at sign-out.
final homeWidgetStreakRequestProvider = StateProvider<bool>((ref) => false);

/// WID1 (D-055 C46): a home-screen widget tap opens the app on Home; a
/// streak widget's tap also opens the streak screen above it.
///
/// - Cold start: the router's own gates (launch, sign-in, onboarding,
///   "resume active workout") decide the first screen as for any start;
///   Home then opens the streak screen if one was asked for.
/// - App running: go to Home, unless the session is not ready (the gates
///   own those screens) or a workout is running (the player owns the
///   screen; the tap only brings AZM forward).
///
/// Started once by the app-level trigger hook (`app/state/
/// home_widget_triggers.dart`), with the router's lifetime.
final homeWidgetLaunchesProvider = Provider<HomeWidgetLaunches>((ref) {
  final launches = HomeWidgetLaunches(
    bridge: ref.watch(homeWidgetBridgeProvider),
    sessionReady: () {
      final session = ref.read(sessionControllerProvider);
      return session.isSignedIn && session.isOnboarded;
    },
    workoutRunning: () =>
        ref.read(activeWorkoutControllerProvider)?.isRunning ?? false,
    requestStreak: (value) =>
        ref.read(homeWidgetStreakRequestProvider.notifier).state = value,
    goHome: () => ref.read(routerProvider).go(AzmRoutes.homePath),
  );
  ref.onDispose(launches.dispose);
  return launches;
});

class HomeWidgetLaunches {
  HomeWidgetLaunches({
    required this.bridge,
    required this.sessionReady,
    required this.workoutRunning,
    required this.requestStreak,
    required this.goHome,
  });

  final HomeWidgetBridge bridge;

  /// Signed in and onboarded: Home is reachable.
  final bool Function() sessionReady;
  final bool Function() workoutRunning;
  final void Function(bool value) requestStreak;
  final void Function() goHome;

  StreamSubscription<HomeWidgetTarget>? _subscription;

  /// Safe to call more than once; later calls do nothing.
  Future<void> start() async {
    if (_subscription != null) return;
    _subscription = bridge.launches.listen((target) => handle(target));
    final initial = await bridge.takeLaunchTarget();
    if (initial != null) handle(initial, coldStart: true);
  }

  void handle(HomeWidgetTarget target, {bool coldStart = false}) {
    if (workoutRunning()) {
      requestStreak(false);
      return;
    }
    requestStreak(target == HomeWidgetTarget.streak);
    if (coldStart) return;
    if (sessionReady()) goHome();
  }

  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }
}
