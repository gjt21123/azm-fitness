import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// DEF-03, second half: the theme choice never left the process, so a
/// relaunch (and every `am force-stop`) fell back to [ThemeMode.system].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer containerWith(ThemeModeStore store) {
    return ProviderContainer(
      overrides: <Override>[themeModeStoreProvider.overrideWithValue(store)],
    );
  }

  test('the default is system until a choice is stored', () async {
    final store = InMemoryThemeModeStore();
    final container = containerWith(store);
    addTearDown(container.dispose);

    expect(container.read(themeModeControllerProvider), ThemeMode.system);
    await container.read(themeModeControllerProvider.notifier).restore();
    expect(container.read(themeModeControllerProvider), ThemeMode.system);
    expect(store.value, isNull);
  });

  test('a choice is written and survives a fresh container', () async {
    final store = InMemoryThemeModeStore();
    final first = containerWith(store);
    addTearDown(first.dispose);

    await first
        .read(themeModeControllerProvider.notifier)
        .select(ThemeMode.dark);
    expect(first.read(themeModeControllerProvider), ThemeMode.dark);
    expect(store.value, ThemeMode.dark);

    // "The process was killed and the app relaunched."
    final relaunched = containerWith(store);
    addTearDown(relaunched.dispose);
    expect(relaunched.read(themeModeControllerProvider), ThemeMode.system);
    await relaunched.read(themeModeControllerProvider.notifier).restore();
    expect(relaunched.read(themeModeControllerProvider), ThemeMode.dark);
  });

  test(
    'toggle cycles system → light → dark → system and persists each',
    () async {
      final store = InMemoryThemeModeStore();
      final container = containerWith(store);
      addTearDown(container.dispose);
      final controller = container.read(themeModeControllerProvider.notifier);

      await controller.toggle();
      expect(store.value, ThemeMode.light);
      await controller.toggle();
      expect(store.value, ThemeMode.dark);
      await controller.toggle();
      expect(store.value, ThemeMode.system);
    },
  );

  group('the device store', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('round-trips every mode under one versioned key', () async {
      const store = SharedPreferencesThemeModeStore();
      expect(await store.read(), isNull);

      for (final mode in ThemeMode.values) {
        await store.write(mode);
        expect(await store.read(), mode);
      }

      // The loop above ended on the last of `ThemeMode.values`.
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getString(SharedPreferencesThemeModeStore.key),
        'dark',
      );
      expect(SharedPreferencesThemeModeStore.key, 'azm.theme_mode.v1');
    });

    test('an unknown stored value reads as "never chosen"', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesThemeModeStore.key: 'sepia',
      });
      const store = SharedPreferencesThemeModeStore();
      expect(await store.read(), isNull);
    });

    test('the controller restores what the device store holds', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesThemeModeStore.key: 'light',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(themeModeControllerProvider.notifier).restore();
      expect(container.read(themeModeControllerProvider), ThemeMode.light);
    });
  });
}
