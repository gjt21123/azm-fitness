import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/local_workout_session.dart';

/// Where the one active workout lives between process runs (ADR-0004).
///
/// A single document: the app persists only the active workout and its
/// unsynced writes, never a general offline cache. Every mutation of the
/// session is written straight through, so a kill at any moment loses at most
/// the seconds of the running timer segment, which the controller deliberately
/// does not trust across a restart.
abstract interface class WorkoutSessionStore {
  /// The stored session, or null when there is none or it cannot be read.
  Future<LocalWorkoutSession?> load();

  Future<void> save(LocalWorkoutSession session);

  Future<void> clear();
}

/// The production store: one JSON string under one key.
class SharedPreferencesWorkoutSessionStore implements WorkoutSessionStore {
  const SharedPreferencesWorkoutSessionStore();

  /// Versioned so a future schema can migrate or discard deliberately.
  static const String key = 'azm.active_workout.v1';

  @override
  Future<LocalWorkoutSession?> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      return LocalWorkoutSession.fromJson(decoded);
    } on FormatException catch (error) {
      // A document this build cannot read is dropped rather than left to fail
      // on every launch; the loss is reported, not hidden.
      _reportDiscarded(error);
      await preferences.remove(key);
      return null;
    } on TypeError catch (error) {
      _reportDiscarded(error);
      await preferences.remove(key);
      return null;
    }
  }

  /// S19-F20: debug builds only, and the error's type only. A
  /// `FormatException` message quotes the source, which here is the stored
  /// workout (sets, feedback), and logcat ends up in bug reports and adb.
  static void _reportDiscarded(Object error) {
    if (!kDebugMode) return;
    debugPrint(
      'Discarding unreadable local workout session (${error.runtimeType}).',
    );
  }

  @override
  Future<void> save(LocalWorkoutSession session) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, jsonEncode(session.toJson()));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

/// A store that keeps the document in memory. Tests use it to simulate a
/// restart (a second controller reading the same store) and to count writes;
/// it round-trips through JSON so serialisation is exercised too.
class InMemoryWorkoutSessionStore implements WorkoutSessionStore {
  String? _raw;
  int saves = 0;

  bool get isEmpty => _raw == null;

  @override
  Future<LocalWorkoutSession?> load() async {
    final raw = _raw;
    if (raw == null) return null;
    return LocalWorkoutSession.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> save(LocalWorkoutSession session) async {
    saves++;
    _raw = jsonEncode(session.toJson());
  }

  @override
  Future<void> clear() async => _raw = null;
}
