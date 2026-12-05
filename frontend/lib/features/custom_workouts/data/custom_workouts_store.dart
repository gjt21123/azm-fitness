import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/custom_workout.dart';

/// RFC-0008 §C.6 and Q-7: the device's copy of the caller's definitions and
/// of the library (per locale), so the list shows offline and a custom run
/// can start offline. A cache of kept server data (RFC-0005 §E.4): nothing
/// here is a user write, and it is dropped at sign-out with the other
/// per-user device state.
///
/// It also remembers that the one-time safety sheet (§B.5) was acknowledged
/// for the account signed in on this phone.
///
/// Each part has its own key, so the list read and the library read, which
/// run at the same time, never overwrite each other.
abstract interface class CustomWorkoutsStore {
  /// Null when the list was never read on this phone.
  Future<List<CustomWorkout>?> readWorkouts();

  Future<void> writeWorkouts(List<CustomWorkout> workouts);

  /// Null when the library was never read in [locale] on this phone.
  Future<List<CustomLibraryEntry>?> readLibrary(String locale);

  Future<void> writeLibrary(String locale, List<CustomLibraryEntry> entries);

  Future<bool> readSafetyAcknowledged();

  Future<void> writeSafetyAcknowledged();

  /// Removes everything (sign-out).
  Future<void> clear();
}

/// A corrupt or older value reads as nothing, never a crash.
List<CustomWorkout>? decodeCustomWorkouts(String raw) {
  try {
    return (jsonDecode(raw) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(CustomWorkout.fromJson)
        .toList(growable: false);
  } on Object {
    return null;
  }
}

List<CustomLibraryEntry>? decodeCustomLibrary(String raw) {
  try {
    return (jsonDecode(raw) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(CustomLibraryEntry.fromCache)
        .toList(growable: false);
  } on Object {
    return null;
  }
}

String encodeCustomWorkouts(List<CustomWorkout> workouts) => jsonEncode(
  <Map<String, dynamic>>[for (final workout in workouts) workout.toJson()],
);

String encodeCustomLibrary(List<CustomLibraryEntry> entries) => jsonEncode(
  <Map<String, dynamic>>[for (final entry in entries) entry.toCache()],
);

class SharedPreferencesCustomWorkoutsStore implements CustomWorkoutsStore {
  const SharedPreferencesCustomWorkoutsStore();

  static const String workoutsKey = 'azm.custom_workouts.v1';
  static const String libraryKeyPrefix = 'azm.custom_library.v1.';
  static const String safetyKey = 'azm.custom_safety_ack.v1';

  @override
  Future<List<CustomWorkout>?> readWorkouts() async {
    final raw = (await SharedPreferences.getInstance()).getString(workoutsKey);
    return raw == null ? null : decodeCustomWorkouts(raw);
  }

  @override
  Future<void> writeWorkouts(List<CustomWorkout> workouts) async {
    await (await SharedPreferences.getInstance()).setString(
      workoutsKey,
      encodeCustomWorkouts(workouts),
    );
  }

  @override
  Future<List<CustomLibraryEntry>?> readLibrary(String locale) async {
    final raw = (await SharedPreferences.getInstance()).getString(
      '$libraryKeyPrefix$locale',
    );
    return raw == null ? null : decodeCustomLibrary(raw);
  }

  @override
  Future<void> writeLibrary(
    String locale,
    List<CustomLibraryEntry> entries,
  ) async {
    await (await SharedPreferences.getInstance()).setString(
      '$libraryKeyPrefix$locale',
      encodeCustomLibrary(entries),
    );
  }

  @override
  Future<bool> readSafetyAcknowledged() async =>
      (await SharedPreferences.getInstance()).getBool(safetyKey) ?? false;

  @override
  Future<void> writeSafetyAcknowledged() async {
    await (await SharedPreferences.getInstance()).setBool(safetyKey, true);
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    for (final key in preferences.getKeys().toList()) {
      if (key == workoutsKey ||
          key == safetyKey ||
          key.startsWith(libraryKeyPrefix)) {
        await preferences.remove(key);
      }
    }
  }
}

/// For tests: the same encoding as the device store, kept in memory.
class InMemoryCustomWorkoutsStore implements CustomWorkoutsStore {
  String? workouts;
  final Map<String, String> library = <String, String>{};
  bool safetyAcknowledged = false;

  @override
  Future<List<CustomWorkout>?> readWorkouts() async =>
      workouts == null ? null : decodeCustomWorkouts(workouts!);

  @override
  Future<void> writeWorkouts(List<CustomWorkout> value) async =>
      workouts = encodeCustomWorkouts(value);

  @override
  Future<List<CustomLibraryEntry>?> readLibrary(String locale) async {
    final raw = library[locale];
    return raw == null ? null : decodeCustomLibrary(raw);
  }

  @override
  Future<void> writeLibrary(
    String locale,
    List<CustomLibraryEntry> entries,
  ) async => library[locale] = encodeCustomLibrary(entries);

  @override
  Future<bool> readSafetyAcknowledged() async => safetyAcknowledged;

  @override
  Future<void> writeSafetyAcknowledged() async => safetyAcknowledged = true;

  @override
  Future<void> clear() async {
    workouts = null;
    library.clear();
    safetyAcknowledged = false;
  }
}
