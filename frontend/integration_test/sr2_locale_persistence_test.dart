import 'dart:ui' show PlatformDispatcher;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/e2e_support.dart';

/// SR2 (G-22) on the device: the in-app language survives a cold restart,
/// through the real SharedPreferences store and a real `am force-stop`.
/// Contract mocks (the development project is being restored).
///
///   Phase A: flutter test integration_test/sr2_locale_persistence_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// The language chosen is the one the *device* is not using, so a stored
/// choice cannot be mistaken for the device's own language. Phase A starts
/// from "never chosen", chooses it, and checks the app switched. Phase B, a
/// fresh process, restores exactly as `bootstrap.dart` does before the first
/// frame and checks the app opens in the chosen language, then resets the
/// choice so the device is left as it was found.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');

  final deviceCode = PlatformDispatcher.instance.locale.languageCode;
  final chosen = deviceCode == 'ar' ? AzmLocales.english : AzmLocales.arabic;

  ProviderContainer boot() {
    return ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
        // No `localeStoreProvider` override: the real device store.
      ],
    );
  }

  String shownLanguage(WidgetTester tester) =>
      Localizations.localeOf(tester.element(find.byType(Scaffold).first))
          .languageCode;

  Future<String?> rawStoredCode() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    return preferences.getString(SharedPreferencesLocaleStore.key);
  }

  testWidgets('phase A: choose a language on a never-chosen device', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(SharedPreferencesLocaleStore.key);

    final container = boot();
    addTearDown(container.dispose);
    await container.read(localeControllerProvider.notifier).restore();
    expect(container.read(localeControllerProvider), isNull);
    await container.read(sessionControllerProvider.notifier).signIn();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    expect(shownLanguage(tester), deviceCode);
    mark(
      'SR2-A-NEVER-CHOSEN device=$deviceCode shown=${shownLanguage(tester)}',
    );

    container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    container.read(localeControllerProvider.notifier).select(chosen);
    await tester.pumpAndSettle();
    expect(shownLanguage(tester), chosen.languageCode);
    await pumpUntil(
      tester,
      () => preferences.getString(SharedPreferencesLocaleStore.key) != null,
      reason: 'the choice reaches the device store',
      timeout: const Duration(seconds: 10),
    );
    expect(await rawStoredCode(), chosen.languageCode);
    mark('SR2-A-CHOSEN ${chosen.languageCode} READY-FOR-KILL');
  });

  testWidgets('phase B: the fresh process opens in the chosen language', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    expect(await rawStoredCode(), chosen.languageCode);

    final container = boot();
    addTearDown(container.dispose);
    // Exactly what a cold start sees before `bootstrap.dart` restores.
    expect(container.read(localeControllerProvider), isNull);
    await container.read(localeControllerProvider.notifier).restore();
    expect(container.read(localeControllerProvider), chosen);
    await container.read(sessionControllerProvider.notifier).signIn();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    expect(shownLanguage(tester), chosen.languageCode);
    mark(
      'SR2-B-RESTORED device=$deviceCode shown=${shownLanguage(tester)} '
      'dir=${Directionality.of(tester.element(find.byType(Scaffold).first))}',
    );

    // Leave the device as found: "follow the device" again. Only the store
    // and the controller are checked: `MaterialApp` re-resolves a null locale
    // on the next device-locale change, not live, and no screen offers
    // "follow the device" yet.
    container.read(localeControllerProvider.notifier).select(null);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(localeControllerProvider), isNull);
    expect(await rawStoredCode(), isNull);
    mark('SR2-B-RESET DONE');
  });
}
