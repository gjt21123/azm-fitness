import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/home_widget_snapshot.dart';

/// Where a home-screen widget tap asks the app to open (WID1).
enum HomeWidgetTarget {
  /// The weekly-goal widgets: Home.
  home,

  /// The streak widgets: the streak screen above Home.
  streak,
}

/// WID1 (D-055 C46): the app's side of the Android home-screen widgets.
///
/// The app hands the widgets a [HomeWidgetSnapshot] (two numbers and the
/// week's day marks, nothing else) and clears it at sign-out; the widgets
/// never call the network. A widget tap comes back as a [HomeWidgetTarget].
///
/// Every call is best-effort: a phone or test without the channel changes
/// nothing and throws nothing.
abstract interface class HomeWidgetBridge {
  /// Stores [snapshot] for the widgets and redraws them.
  Future<void> write(HomeWidgetSnapshot snapshot);

  /// Deletes the snapshot; the widgets ask the user to open AZM.
  Future<void> clear();

  /// The tap that started the app, once; null for any other start.
  Future<HomeWidgetTarget?> takeLaunchTarget();

  /// Taps while the app is running.
  Stream<HomeWidgetTarget> get launches;
}

/// [HomeWidgetBridge] on `com.azm.fit/home_widget` (`HomeWidgetChannel.kt`).
/// Calls run one after another, so a sign-out [clear] always lands after
/// any [write] queued before it, and an unchanged snapshot is not resent.
class MethodChannelHomeWidgetBridge implements HomeWidgetBridge {
  MethodChannelHomeWidgetBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_onCall);
  }

  static const String channelName = 'com.azm.fit/home_widget';

  final MethodChannel _channel;
  final StreamController<HomeWidgetTarget> _launches =
      StreamController<HomeWidgetTarget>.broadcast();
  Future<void> _queue = Future<void>.value();
  Map<String, Object?>? _written;

  @override
  Stream<HomeWidgetTarget> get launches => _launches.stream;

  @override
  Future<void> write(HomeWidgetSnapshot snapshot) {
    final values = snapshot.toMap();
    return _enqueue(() async {
      if (mapEquals(values, _written)) return;
      await _channel.invokeMethod<void>('write', values);
      _written = values;
    });
  }

  @override
  Future<void> clear() => _enqueue(() async {
    _written = null;
    await _channel.invokeMethod<void>('clear');
  });

  @override
  Future<HomeWidgetTarget?> takeLaunchTarget() async {
    try {
      return parseHomeWidgetTarget(
        await _channel.invokeMethod<String>('takeLaunchTarget'),
      );
    } on Object {
      return null;
    }
  }

  Future<void> _enqueue(Future<void> Function() call) {
    final next = _queue.then((_) async {
      try {
        await call();
      } on Object {
        // No channel (another platform, a test) or a refused snapshot: the
        // widgets keep what they had.
      }
    });
    _queue = next;
    return next;
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method != 'launch') return null;
    final target = parseHomeWidgetTarget(call.arguments);
    if (target != null) _launches.add(target);
    return null;
  }
}

/// A bridge that does nothing: platforms without AZM widgets (iOS is out of
/// WID1's scope).
class NoHomeWidgetBridge implements HomeWidgetBridge {
  const NoHomeWidgetBridge();

  @override
  Future<void> write(HomeWidgetSnapshot snapshot) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<HomeWidgetTarget?> takeLaunchTarget() async => null;

  @override
  Stream<HomeWidgetTarget> get launches =>
      const Stream<HomeWidgetTarget>.empty();
}

/// Only the two names the native side sends; anything else is ignored.
HomeWidgetTarget? parseHomeWidgetTarget(Object? value) => switch (value) {
  'home' => HomeWidgetTarget.home,
  'streak' => HomeWidgetTarget.streak,
  _ => null,
};

/// The app's bridge: the channel on Android, nothing elsewhere. Tests
/// override it with a fake.
final homeWidgetBridgeProvider = Provider<HomeWidgetBridge>((ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const NoHomeWidgetBridge();
  }
  try {
    return MethodChannelHomeWidgetBridge();
  } on Object {
    // No binding yet (a plain unit test): nothing to talk to.
    return const NoHomeWidgetBridge();
  }
});
