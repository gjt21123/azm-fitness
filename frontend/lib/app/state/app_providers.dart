import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend/azm_backend.dart';
import '../../core/backend/supabase_backend.dart';
import '../../core/config/app_config.dart';
import '../../core/deeplinks/deep_link_source.dart';
import '../../core/errors/error_mapper.dart';
import '../../core/mocks/mock_backend.dart';
import '../../features/workout/data/sound_preference_store.dart';
import '../router/app_router.dart';
import '../router/auth_deep_link_listener.dart';
import '../theme/theme_mode_store.dart';
import 'locale_store.dart';

/// Runtime configuration. Overridden in `bootstrap.dart` and in tests.
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});

/// The mock backend instance, kept alive so its state survives rebuilds.
///
/// Exposed separately from [backendProvider] so a test or a demo build can
/// reach [MockBackend.failNext] without a cast.
final mockBackendProvider = Provider<MockBackend>((ref) => MockBackend());

/// The Supabase client, only built when the app is configured for it.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.usesMocks) {
    throw StateError('Supabase client requested while the app runs on mocks.');
  }
  return Supabase.instance.client;
});

/// The single backend the whole app talks to. Mocks are the default.
final backendProvider = Provider<AzmBackend>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.usesMocks) return ref.watch(mockBackendProvider);
  final backend = SupabaseBackend(ref.watch(supabaseClientProvider));
  ref.onDispose(backend.dispose);
  return backend;
});

/// Where OS deep links come from.
///
/// Inert on mock builds and in tests: only a real project sends the emails
/// that produce a `com.azm.fit://auth/*` link, and touching the plugin channel
/// in a widget test would fail. Tests override this provider to drive the two
/// deep-link entry points.
final deepLinkSourceProvider = Provider<DeepLinkSource>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.usesMocks) return const InertDeepLinkSource();
  return AppLinksDeepLinkSource();
});

/// Routes an incoming auth deep link to `/auth/confirm` or `/auth/reset`.
/// Started by `AzmApp`.
final authDeepLinkListenerProvider = Provider<AuthDeepLinkListener>((ref) {
  final listener = AuthDeepLinkListener(
    source: ref.watch(deepLinkSourceProvider),
    backend: ref.watch(backendProvider),
    navigate: (location) => ref.read(routerProvider).go(location),
  );
  ref.onDispose(listener.dispose);
  return listener;
});

final errorMapperProvider = Provider<AzmErrorMapper>(
  (ref) => const AzmErrorMapper(),
);

/// Bumped whenever a write may have changed the caller's enrollment or its
/// sessions (`enroll_in_program`, `leave_program`, a synced completion). The
/// program and schedule readers depend on it so they re-read instead of
/// showing a stale day as not done. Lives here because both the workout and
/// the programs features touch it and neither should import the other.
final enrollmentRefreshTickProvider = StateProvider<int>((ref) => 0);

/// Where the chosen language is persisted. Overridden in tests.
final localeStoreProvider = Provider<LocaleStore>(
  (ref) => const SharedPreferencesLocaleStore(),
);

/// The locale the user picked, or null to follow the device.
///
/// Arabic is the primary product locale, so a device locale outside `ar`/`en`
/// resolves to Arabic in [AzmLocales.resolve].
///
/// SR2: a *choice* survives the process. `bootstrap.dart` calls [restore]
/// before the first frame, so a relaunch (including one after `am
/// force-stop`) comes back in the language the user picked. Null (never
/// chosen, or reset to follow the device) is not stored: the key is removed.
class LocaleController extends Notifier<Locale?> {
  bool _chosen = false;

  @override
  Locale? build() => null;

  LocaleStore get _store => ref.read(localeStoreProvider);

  /// Reads the stored choice. Never throws at launch: a device store that is
  /// unavailable simply leaves the device language in place. A choice made
  /// before the read lands wins over it.
  Future<void> restore() async {
    try {
      final stored = await _store.read();
      if (stored != null && !_chosen) state = stored;
    } on Object {
      // Keep following the device; a missing store is not a launch failure.
    }
  }

  /// Applies [locale] now and persists it in the background. Synchronous so
  /// the many callers that switch language (Settings, tests) need no `await`;
  /// the store is written before the next frame in practice and a failure
  /// never undoes the choice.
  void select(Locale? locale) {
    _chosen = true;
    state = locale;
    unawaited(_persist(locale));
  }

  Future<void> _persist(Locale? locale) async {
    try {
      await _store.write(locale);
    } on Object {
      // The choice still applies to this run.
    }
  }

  void toggle() {
    final current = state ?? AzmLocales.arabic;
    select(
      current.languageCode == 'ar' ? AzmLocales.english : AzmLocales.arabic,
    );
  }
}

final localeControllerProvider = NotifierProvider<LocaleController, Locale?>(
  LocaleController.new,
);

class AzmLocales {
  const AzmLocales._();

  static const Locale arabic = Locale('ar');
  static const Locale english = Locale('en');
  static const List<Locale> supported = <Locale>[arabic, english];

  /// Resolution used by `MaterialApp.localeResolutionCallback`.
  static Locale resolve(
    Locale? deviceLocale,
    Iterable<Locale> supportedLocales,
  ) {
    if (deviceLocale != null) {
      for (final locale in supportedLocales) {
        if (locale.languageCode == deviceLocale.languageCode) return locale;
      }
    }
    return arabic;
  }
}

/// Where the chosen theme mode is persisted. Overridden in tests.
final themeModeStoreProvider = Provider<ThemeModeStore>(
  (ref) => const SharedPreferencesThemeModeStore(),
);

/// Owns the app's [ThemeMode] and persists every change.
///
/// The default stays [ThemeMode.system]; what SF0 adds is that a *choice*
/// survives the process. `bootstrap.dart` calls [restore] before the first
/// frame, so a relaunch (including one after `am force-stop`) comes back in
/// the theme the user picked instead of falling back to the phone's.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  ThemeModeStore get _store => ref.read(themeModeStoreProvider);

  /// Reads the stored choice. Never throws at launch: a device store that
  /// is unavailable simply leaves the default in place.
  Future<void> restore() async {
    try {
      final stored = await _store.read();
      if (stored != null) state = stored;
    } on Exception {
      // Keep [ThemeMode.system]; a missing store is not a launch failure.
    }
  }

  Future<void> select(ThemeMode mode) async {
    state = mode;
    try {
      await _store.write(mode);
    } on Exception {
      // The choice still applies to this run.
    }
  }

  Future<void> toggle() {
    return select(switch (state) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    });
  }
}

final themeModeControllerProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

/// Where the Sounds switch is persisted. Overridden in tests.
final soundPreferenceStoreProvider = Provider<SoundPreferenceStore>(
  (ref) => const SharedPreferencesSoundPreferenceStore(),
);

/// The Sounds switch (D-027): whether the player's cue tones play. Haptics
/// follow the phone's own touch-feedback setting and are not gated here.
///
/// On by default. The stored choice is read on first use rather than in
/// `bootstrap.dart`; a choice made before that read lands wins over it.
class SoundEnabledController extends Notifier<bool> {
  bool _chosen = false;

  @override
  bool build() {
    unawaited(_restore());
    return true;
  }

  SoundPreferenceStore get _store => ref.read(soundPreferenceStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (stored != null && !_chosen) state = stored;
    } on Object {
      // Keep the default; a missing store is not a failure.
    }
  }

  Future<void> select(bool enabled) async {
    _chosen = true;
    state = enabled;
    try {
      await _store.write(enabled);
    } on Object {
      // The choice still applies to this run.
    }
  }
}

final soundEnabledControllerProvider =
    NotifierProvider<SoundEnabledController, bool>(SoundEnabledController.new);
