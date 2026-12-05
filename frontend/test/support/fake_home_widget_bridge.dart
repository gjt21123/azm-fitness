import 'dart:async';

import 'package:azm_app/features/home/application/home_widget_snapshot.dart';
import 'package:azm_app/features/home/data/home_widget_bridge.dart';

/// WID1: records what the app hands the home-screen widgets and plays
/// widget taps back, so no test reaches `com.azm.fit/home_widget`.
class FakeHomeWidgetBridge implements HomeWidgetBridge {
  /// Every call in order: the snapshot for `write`, `'clear'` for clear.
  final List<Object> calls = <Object>[];

  /// The tap [takeLaunchTarget] answers once (a cold start from a widget).
  HomeWidgetTarget? launchTarget;

  final StreamController<HomeWidgetTarget> _launches =
      StreamController<HomeWidgetTarget>.broadcast();

  List<HomeWidgetSnapshot> get writes => <HomeWidgetSnapshot>[
    for (final call in calls)
      if (call is HomeWidgetSnapshot) call,
  ];

  HomeWidgetSnapshot? get last => writes.isEmpty ? null : writes.last;

  /// A tap on a placed widget while the app runs.
  void tap(HomeWidgetTarget target) => _launches.add(target);

  @override
  Future<void> write(HomeWidgetSnapshot snapshot) async => calls.add(snapshot);

  @override
  Future<void> clear() async => calls.add('clear');

  @override
  Future<HomeWidgetTarget?> takeLaunchTarget() async {
    final target = launchTarget;
    launchTarget = null;
    return target;
  }

  @override
  Stream<HomeWidgetTarget> get launches => _launches.stream;
}
