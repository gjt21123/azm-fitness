import 'dart:ui' show Locale;

import 'package:shared_preferences/shared_preferences.dart';

/// Where the language the user picked lives between launches (SR2, G-22).
///
/// Before SR2 nothing persisted it: `LocaleController` was rebuilt as null on
/// every launch, so a user who chose English in Settings was back on the
/// device's language (or Arabic) after a restart.
///
/// Null means "follow the device": the key is absent, which is also the state
/// of a user who never chose.
abstract interface class LocaleStore {
  /// The stored choice, or null when the user has never made one.
  Future<Locale?> read();

  /// Stores [locale], or forgets the choice when it is null.
  Future<void> write(Locale? locale);
}

/// The device store. One versioned key holding the language code.
class SharedPreferencesLocaleStore implements LocaleStore {
  const SharedPreferencesLocaleStore();

  static const String key = 'azm.locale.v1';

  @override
  Future<Locale?> read() async {
    final preferences = await SharedPreferences.getInstance();
    return decode(preferences.getString(key));
  }

  @override
  Future<void> write(Locale? locale) async {
    final preferences = await SharedPreferences.getInstance();
    if (locale == null) {
      await preferences.remove(key);
    } else {
      await preferences.setString(key, encode(locale));
    }
  }

  static String encode(Locale locale) => locale.languageCode;

  /// `ar` / `en`; anything else (a downgrade, a corrupted value, a language
  /// the app does not ship) reads as "never chosen" instead of throwing at
  /// launch.
  static Locale? decode(String? raw) {
    return switch (raw) {
      'ar' => const Locale('ar'),
      'en' => const Locale('en'),
      _ => null,
    };
  }
}

/// The test double: same contract, no plugin.
class InMemoryLocaleStore implements LocaleStore {
  InMemoryLocaleStore([this._locale]);

  Locale? _locale;

  Locale? get value => _locale;

  @override
  Future<Locale?> read() async => _locale;

  @override
  Future<void> write(Locale? locale) async => _locale = locale;
}
