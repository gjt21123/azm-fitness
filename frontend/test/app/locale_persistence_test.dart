import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SR2 / G-22: `LocaleController.build()` returned null on every launch, so
/// the language chosen in Settings was forgotten by the next cold start.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer containerWith(LocaleStore store) {
    return ProviderContainer(
      overrides: <Override>[localeStoreProvider.overrideWithValue(store)],
    );
  }

  test(
    'nothing is chosen until a choice is stored: follow the device',
    () async {
      final store = InMemoryLocaleStore();
      final container = containerWith(store);
      addTearDown(container.dispose);

      await container.read(localeControllerProvider.notifier).restore();
      expect(container.read(localeControllerProvider), isNull);
      expect(store.value, isNull);
    },
  );

  test('a choice is written and survives a cold restart', () async {
    final store = InMemoryLocaleStore();
    final first = containerWith(store);
    addTearDown(first.dispose);

    first.read(localeControllerProvider.notifier).select(AzmLocales.english);
    await pumpEventQueue();
    expect(first.read(localeControllerProvider), AzmLocales.english);
    expect(store.value, AzmLocales.english);

    // "The process was killed and the app relaunched."
    final relaunched = containerWith(store);
    addTearDown(relaunched.dispose);
    expect(relaunched.read(localeControllerProvider), isNull);
    await relaunched.read(localeControllerProvider.notifier).restore();
    expect(relaunched.read(localeControllerProvider), AzmLocales.english);
  });

  test('Arabic is stored too, not just the non-default language', () async {
    final store = InMemoryLocaleStore();
    final first = containerWith(store);
    addTearDown(first.dispose);
    first.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await pumpEventQueue();

    final relaunched = containerWith(store);
    addTearDown(relaunched.dispose);
    await relaunched.read(localeControllerProvider.notifier).restore();
    expect(relaunched.read(localeControllerProvider), AzmLocales.arabic);
  });

  test('toggle flips the language and persists each result', () async {
    final store = InMemoryLocaleStore();
    final container = containerWith(store);
    addTearDown(container.dispose);
    final controller = container.read(localeControllerProvider.notifier);

    controller.toggle(); // unchosen reads as Arabic, so → English
    await pumpEventQueue();
    expect(store.value, AzmLocales.english);
    controller.toggle();
    await pumpEventQueue();
    expect(store.value, AzmLocales.arabic);
  });

  test('selecting null forgets the choice and follows the device', () async {
    final store = InMemoryLocaleStore(AzmLocales.english);
    final container = containerWith(store);
    addTearDown(container.dispose);
    final controller = container.read(localeControllerProvider.notifier);
    await controller.restore();
    expect(container.read(localeControllerProvider), AzmLocales.english);

    controller.select(null);
    await pumpEventQueue();
    expect(container.read(localeControllerProvider), isNull);
    expect(store.value, isNull);
  });

  test(
    'a choice made before the restore lands wins over the stored one',
    () async {
      final store = InMemoryLocaleStore(AzmLocales.english);
      final container = containerWith(store);
      addTearDown(container.dispose);
      final controller = container.read(localeControllerProvider.notifier);

      controller.select(AzmLocales.arabic);
      await controller.restore();
      await pumpEventQueue();
      expect(container.read(localeControllerProvider), AzmLocales.arabic);
    },
  );

  test('a store that throws never blocks launch or the choice', () async {
    final container = containerWith(_BrokenLocaleStore());
    addTearDown(container.dispose);
    final controller = container.read(localeControllerProvider.notifier);

    await controller.restore();
    expect(container.read(localeControllerProvider), isNull);
    controller.select(AzmLocales.english);
    await pumpEventQueue();
    expect(container.read(localeControllerProvider), AzmLocales.english);
  });

  group('the device store', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('round-trips both languages under one versioned key', () async {
      const store = SharedPreferencesLocaleStore();
      expect(await store.read(), isNull);

      await store.write(AzmLocales.english);
      expect(await store.read(), AzmLocales.english);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString(SharedPreferencesLocaleStore.key), 'en');
      expect(SharedPreferencesLocaleStore.key, 'azm.locale.v1');

      await store.write(AzmLocales.arabic);
      expect(await store.read(), AzmLocales.arabic);
    });

    test('writing null removes the key', () async {
      const store = SharedPreferencesLocaleStore();
      await store.write(AzmLocales.english);
      await store.write(null);

      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.containsKey(SharedPreferencesLocaleStore.key),
        isFalse,
      );
      expect(await store.read(), isNull);
    });

    test('an unknown stored value reads as "never chosen"', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesLocaleStore.key: 'fr',
      });
      expect(await const SharedPreferencesLocaleStore().read(), isNull);
    });

    test('a choice goes through the device store to the next launch', () async {
      final first = ProviderContainer();
      addTearDown(first.dispose);
      first.read(localeControllerProvider.notifier).select(AzmLocales.english);
      await pumpEventQueue();

      final relaunched = ProviderContainer();
      addTearDown(relaunched.dispose);
      expect(relaunched.read(localeControllerProvider), isNull);
      await relaunched.read(localeControllerProvider.notifier).restore();
      expect(relaunched.read(localeControllerProvider), AzmLocales.english);
    });

    test('the controller restores what the device store holds', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesLocaleStore.key: 'en',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(localeControllerProvider.notifier).restore();
      expect(container.read(localeControllerProvider), const Locale('en'));
    });
  });
}

class _BrokenLocaleStore implements LocaleStore {
  @override
  Future<Locale?> read() async => throw StateError('no store');

  @override
  Future<void> write(Locale? locale) async => throw StateError('no store');
}
