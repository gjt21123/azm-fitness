import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/catalog.dart';

/// RX1 (1.8.0 `p027`): the exercise the user put in a workout item's place,
/// by scope (`workoutEditsScope`, the enrolment or `free` and the workout
/// release) and workout item id. Device-local, like RP3b's edits (RFC-0007
/// P-09/P-10): published content is immutable and the server keeps its own
/// snapshot; nothing here is sent. The published release summary is kept
/// whole, so the preview and the player can name and show it offline.
typedef WorkoutReplacements = Map<String, Map<String, ExerciseReleaseSummary>>;

abstract interface class WorkoutReplacementsStore {
  Future<WorkoutReplacements> read();

  Future<void> write(WorkoutReplacements replacements);

  /// Removes them (sign-out, S19-F05).
  Future<void> clear();
}

/// The document is one JSON object; a corrupt value, or a summary this build
/// cannot read, reads as no replacement for that item.
WorkoutReplacements decodeWorkoutReplacements(String raw) {
  final result = <String, Map<String, ExerciseReleaseSummary>>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return result;
    for (final scope in decoded.entries) {
      final items = scope.value;
      if (items is! Map<String, dynamic>) continue;
      final byItem = <String, ExerciseReleaseSummary>{};
      for (final item in items.entries) {
        final value = item.value;
        if (value is! Map<String, dynamic>) continue;
        try {
          byItem[item.key] = ExerciseReleaseSummary.fromJson(value);
        } on Object {
          // Skip this one item.
        }
      }
      if (byItem.isNotEmpty) result[scope.key] = byItem;
    }
  } on FormatException {
    return result;
  }
  return result;
}

String encodeWorkoutReplacements(WorkoutReplacements replacements) =>
    jsonEncode(<String, Object?>{
      for (final scope in replacements.entries)
        scope.key: <String, Object?>{
          for (final item in scope.value.entries) item.key: item.value.toJson(),
        },
    });

class SharedPreferencesWorkoutReplacementsStore
    implements WorkoutReplacementsStore {
  const SharedPreferencesWorkoutReplacementsStore();

  static const String key = 'azm.workout_replacements.v1';

  @override
  Future<WorkoutReplacements> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    return raw == null
        ? <String, Map<String, ExerciseReleaseSummary>>{}
        : decodeWorkoutReplacements(raw);
  }

  @override
  Future<void> write(WorkoutReplacements replacements) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, encodeWorkoutReplacements(replacements));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

class InMemoryWorkoutReplacementsStore implements WorkoutReplacementsStore {
  InMemoryWorkoutReplacementsStore([WorkoutReplacements? initial])
    : value = <String, Map<String, ExerciseReleaseSummary>>{...?initial};

  WorkoutReplacements value;

  @override
  Future<WorkoutReplacements> read() async =>
      <String, Map<String, ExerciseReleaseSummary>>{
        for (final entry in value.entries)
          entry.key: <String, ExerciseReleaseSummary>{...entry.value},
      };

  @override
  Future<void> write(WorkoutReplacements replacements) async =>
      value = <String, Map<String, ExerciseReleaseSummary>>{...replacements};

  @override
  Future<void> clear() async =>
      value = <String, Map<String, ExerciseReleaseSummary>>{};
}
