import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

/// Where the chosen [ThemeMode] lives between launches.
///
/// Before SF0 nothing persisted it: [ThemeMode.system] was rebuilt on every
/// launch, so a phone in dark mode opened the app in the (then broken) dark
/// theme at first launch and the settings switch — which compared the *mode*
/// to [ThemeMode.dark] — read "off" while the app was dark (DEF-03, owner
/// field test 2026-09-10).
abstract interface class ThemeModeStore {
  /// The stored choice, or null when the user has never made one.
  Future<ThemeMode?> read();

  Future<void> write(ThemeMode mode);
}

/// The device store. One key, one string, versioned like every other key the
/// app owns.
class SharedPreferencesThemeModeStore implements ThemeModeStore {
  const SharedPreferencesThemeModeStore();

  static const String key = 'azm.theme_mode.v1';

  @override
  Future<ThemeMode?> read() async {
    final preferences = await SharedPreferences.getInstance();
    return decode(preferences.getString(key));
  }

  @override
  Future<void> write(ThemeMode mode) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, encode(mode));
  }

  /// `system` / `light` / `dark`; anything else (a downgrade, a corrupted
  /// value) reads as "never chosen" rather than throwing at launch.
  static String encode(ThemeMode mode) => mode.name;

  static ThemeMode? decode(String? raw) {
    return switch (raw) {
      'system' => ThemeMode.system,
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => null,
    };
  }
}

/// The test double: same contract, no plugin.
class InMemoryThemeModeStore implements ThemeModeStore {
  InMemoryThemeModeStore([this._mode]);

  ThemeMode? _mode;

  ThemeMode? get value => _mode;

  @override
  Future<ThemeMode?> read() async => _mode;

  @override
  Future<void> write(ThemeMode mode) async => _mode = mode;
}
