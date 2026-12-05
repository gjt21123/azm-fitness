import 'package:shared_preferences/shared_preferences.dart';

/// Where the Sounds switch (D-027) lives between launches. On by default:
/// the cues are the point of the player when the phone is on the floor.
abstract interface class SoundPreferenceStore {
  /// The stored choice, or null when the user has never changed it.
  Future<bool?> read();

  Future<void> write(bool enabled);
}

/// The device store, one versioned key like every other key the app owns.
class SharedPreferencesSoundPreferenceStore implements SoundPreferenceStore {
  const SharedPreferencesSoundPreferenceStore();

  static const String key = 'azm.workout_sounds.v1';

  @override
  Future<bool?> read() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(key);
  }

  @override
  Future<void> write(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, enabled);
  }
}

/// The test double: same contract, no plugin.
class InMemorySoundPreferenceStore implements SoundPreferenceStore {
  InMemorySoundPreferenceStore([this._enabled]);

  bool? _enabled;

  bool? get value => _enabled;

  @override
  Future<bool?> read() async => _enabled;

  @override
  Future<void> write(bool enabled) async => _enabled = enabled;
}
