import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A like or a dislike on one exercise (RP3, reference F29; d031's thumbs).
enum ExerciseReaction {
  like('like'),
  dislike('dislike');

  const ExerciseReaction(this.wireName);

  final String wireName;

  static ExerciseReaction? fromWire(Object? value) {
    for (final reaction in ExerciseReaction.values) {
      if (reaction.wireName == value) return reaction;
    }
    return null;
  }
}

/// Where the reactions live, by exercise id (the catalog exercise, so a
/// newer release of the same exercise keeps the answer). Device-local until
/// BEP1 gives them a table; nothing is sent.
abstract interface class ExerciseReactionStore {
  Future<Map<String, ExerciseReaction>> read();

  Future<void> write(Map<String, ExerciseReaction> reactions);

  /// Removes them (sign-out, S19-F05).
  Future<void> clear();
}

class SharedPreferencesExerciseReactionStore implements ExerciseReactionStore {
  const SharedPreferencesExerciseReactionStore();

  static const String key = 'azm.exercise_reactions.v1';

  @override
  Future<Map<String, ExerciseReaction>> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    if (raw == null) return const <String, ExerciseReaction>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const <String, ExerciseReaction>{};
      }
      return <String, ExerciseReaction>{
        for (final entry in decoded.entries)
          entry.key: ?ExerciseReaction.fromWire(entry.value),
      };
    } on FormatException {
      return const <String, ExerciseReaction>{};
    }
  }

  @override
  Future<void> write(Map<String, ExerciseReaction> reactions) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      key,
      jsonEncode(<String, String>{
        for (final entry in reactions.entries) entry.key: entry.value.wireName,
      }),
    );
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

class InMemoryExerciseReactionStore implements ExerciseReactionStore {
  InMemoryExerciseReactionStore([Map<String, ExerciseReaction>? initial])
    : value = <String, ExerciseReaction>{...?initial};

  Map<String, ExerciseReaction> value;

  @override
  Future<Map<String, ExerciseReaction>> read() async =>
      <String, ExerciseReaction>{...value};

  @override
  Future<void> write(Map<String, ExerciseReaction> reactions) async =>
      value = <String, ExerciseReaction>{...reactions};

  @override
  Future<void> clear() async => value = <String, ExerciseReaction>{};
}
