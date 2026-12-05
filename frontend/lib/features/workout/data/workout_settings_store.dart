import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/workout_settings.dart';

/// Where the workout settings (RP3, d079) live between launches.
abstract interface class WorkoutSettingsStore {
  /// The stored settings, or null when the user has never changed them.
  Future<WorkoutSettings?> read();

  Future<void> write(WorkoutSettings settings);
}

/// The device store: one versioned key, a JSON document.
class SharedPreferencesWorkoutSettingsStore implements WorkoutSettingsStore {
  const SharedPreferencesWorkoutSettingsStore();

  static const String key = 'azm.workout_settings.v1';

  @override
  Future<WorkoutSettings?> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? WorkoutSettings.fromJson(decoded)
          : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(WorkoutSettings settings) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, jsonEncode(settings.toJson()));
  }
}

/// The test double: same contract, no plugin.
class InMemoryWorkoutSettingsStore implements WorkoutSettingsStore {
  InMemoryWorkoutSettingsStore([this.value]);

  WorkoutSettings? value;

  @override
  Future<WorkoutSettings?> read() async => value;

  @override
  Future<void> write(WorkoutSettings settings) async => value = settings;
}
