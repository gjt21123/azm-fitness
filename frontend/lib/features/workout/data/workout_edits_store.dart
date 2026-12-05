import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// RP3b (1.8.0 `p026`): the targets the user set on the preview's "Edit"
/// page, by scope ([workoutEditsScope]) and workout item id. Device-local:
/// published content is immutable and the server keeps its own
/// prescription; nothing here is sent.
typedef WorkoutEdits = Map<String, Map<String, num>>;

/// One programme day's workout belongs to its enrolment; a free workout to
/// no enrolment. The release id keeps a new version of the workout from
/// inheriting edits made for another.
String workoutEditsScope({
  required String? enrollmentId,
  required String workoutReleaseId,
}) => '${enrollmentId ?? 'free'}:$workoutReleaseId';

abstract interface class WorkoutEditsStore {
  Future<WorkoutEdits> read();

  Future<void> write(WorkoutEdits edits);

  /// Removes them (sign-out, S19-F05).
  Future<void> clear();
}

/// The document is one JSON object, so a corrupt value reads as no edits.
WorkoutEdits decodeWorkoutEdits(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return <String, Map<String, num>>{};
    return <String, Map<String, num>>{
      for (final scope in decoded.entries)
        if (scope.value is Map<String, dynamic>)
          scope.key: <String, num>{
            for (final item in (scope.value as Map<String, dynamic>).entries)
              if (item.value is num) item.key: item.value as num,
          },
    };
  } on FormatException {
    return <String, Map<String, num>>{};
  }
}

class SharedPreferencesWorkoutEditsStore implements WorkoutEditsStore {
  const SharedPreferencesWorkoutEditsStore();

  static const String key = 'azm.workout_edits.v1';

  @override
  Future<WorkoutEdits> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    return raw == null ? <String, Map<String, num>>{} : decodeWorkoutEdits(raw);
  }

  @override
  Future<void> write(WorkoutEdits edits) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, jsonEncode(edits));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

class InMemoryWorkoutEditsStore implements WorkoutEditsStore {
  InMemoryWorkoutEditsStore([WorkoutEdits? initial])
    : value = <String, Map<String, num>>{...?initial};

  WorkoutEdits value;

  @override
  Future<WorkoutEdits> read() async => <String, Map<String, num>>{
    for (final entry in value.entries) entry.key: <String, num>{...entry.value},
  };

  @override
  Future<void> write(WorkoutEdits edits) async =>
      value = <String, Map<String, num>>{...edits};

  @override
  Future<void> clear() async => value = <String, Map<String, num>>{};
}
