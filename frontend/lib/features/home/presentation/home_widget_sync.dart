import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/session_controller.dart';
import '../../workout/application/active_workout_controller.dart';
import '../application/home_widget_launch.dart';
import '../application/home_widget_snapshot.dart';
import '../data/home_widget_bridge.dart';
import 'streak_screen.dart';

/// WID1 (D-055 C46): Home's link to the Android home-screen widgets, around
/// Home's content.
///
/// - While Home is shown, every new [homeWidgetSnapshotProvider] value (the
///   streak and the weekly goal exactly as Home draws them) is written for
///   the widgets. Only a signed-in session writes, so nothing lands after
///   the sign-out clear.
/// - A streak-widget tap ([homeWidgetStreakRequestProvider]) opens the
///   streak screen once Home is on screen.
class HomeWidgetSync extends ConsumerStatefulWidget {
  const HomeWidgetSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<HomeWidgetSync> createState() => _HomeWidgetSyncState();
}

class _HomeWidgetSyncState extends ConsumerState<HomeWidgetSync> {
  @override
  void initState() {
    super.initState();
    ref.listenManual<HomeWidgetSnapshot?>(
      homeWidgetSnapshotProvider,
      (_, snapshot) => _write(snapshot),
      fireImmediately: true,
    );
    ref.listenManual<bool>(homeWidgetStreakRequestProvider, (_, requested) {
      if (requested) _openStreak();
    }, fireImmediately: true);
  }

  void _write(HomeWidgetSnapshot? snapshot) {
    if (snapshot == null) return;
    if (!ref.read(sessionControllerProvider).isSignedIn) return;
    unawaited(ref.read(homeWidgetBridgeProvider).write(snapshot));
  }

  void _openStreak() {
    // After this frame: the request may arrive while Home is first built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(homeWidgetStreakRequestProvider)) return;
      ref.read(homeWidgetStreakRequestProvider.notifier).state = false;
      final workout = ref.read(activeWorkoutControllerProvider);
      if (workout != null && workout.isRunning) return;
      unawaited(openStreakScreen(context));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
