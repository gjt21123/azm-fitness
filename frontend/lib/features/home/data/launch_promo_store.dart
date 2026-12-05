import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PI2a (1.8.0 `p001`): which featured workout the launch promo last
/// showed. One device key holding a content id: no personal or health
/// data, never synced (the same class as the theme and locale keys).
abstract interface class LaunchPromoStore {
  /// The workout id the promo last showed, or null.
  Future<String?> lastShownWorkoutId();

  Future<void> markShown(String workoutId);
}

class SharedPreferencesLaunchPromoStore implements LaunchPromoStore {
  const SharedPreferencesLaunchPromoStore();

  static const String key = 'azm.home.launchPromo.v1';

  @override
  Future<String?> lastShownWorkoutId() async {
    final preferences = await SharedPreferences.getInstance();
    final Object? raw = preferences.get(key);
    return raw is String ? raw : null;
  }

  @override
  Future<void> markShown(String workoutId) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, workoutId);
  }
}

/// An in-memory store for tests and previews.
class MemoryLaunchPromoStore implements LaunchPromoStore {
  MemoryLaunchPromoStore([this.workoutId]);

  String? workoutId;

  @override
  Future<String?> lastShownWorkoutId() async => workoutId;

  @override
  Future<void> markShown(String workoutId) async => this.workoutId = workoutId;
}

final launchPromoStoreProvider = Provider<LaunchPromoStore>(
  (ref) => const SharedPreferencesLaunchPromoStore(),
);
