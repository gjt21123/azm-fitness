import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/workout_music.dart';

/// Where the in-workout music settings and playlist (MUS1) live between
/// launches. Device-only: never synced, never exported, never uploaded.
abstract interface class MusicLibraryStore {
  /// The stored library, or null when nothing was ever saved.
  Future<WorkoutMusicLibrary?> read();

  Future<void> write(WorkoutMusicLibrary library);
}

/// The device store: one versioned key, a JSON document.
class SharedPreferencesMusicLibraryStore implements MusicLibraryStore {
  const SharedPreferencesMusicLibraryStore();

  static const String key = 'azm.workout_music.v1';

  @override
  Future<WorkoutMusicLibrary?> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? WorkoutMusicLibrary.fromJson(decoded)
          : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(WorkoutMusicLibrary library) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, jsonEncode(library.toJson()));
  }
}

/// The test double: same contract, no plugin.
class InMemoryMusicLibraryStore implements MusicLibraryStore {
  InMemoryMusicLibraryStore([this.value]);

  WorkoutMusicLibrary? value;

  @override
  Future<WorkoutMusicLibrary?> read() async => value;

  @override
  Future<void> write(WorkoutMusicLibrary library) async => value = library;
}
