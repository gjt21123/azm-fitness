import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// SA1f goldens (D-029): "before you start" (no Figma frame; UI-02/UI-03
/// controls and tokens), the guest's first onboarding question (ONB2,
/// PAR1-Q1: d002, no longer the shortened plan screen) and the
/// save-progress sheet, in Arabic RTL and English LTR. The consent screen is
/// also captured at 200% text scale, since it is the first screen of every
/// install.
void main() {
  setUpAll(loadAzmGoldenFonts);

  ProviderContainer container(Locale locale) {
    final c = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  Future<void> pumpAtScale(
    WidgetTester tester,
    ProviderContainer c,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(container: c, child: const AzmApp()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> asGuest(ProviderContainer c) => c
      .read(sessionControllerProvider.notifier)
      .startAsGuest(
        locale: c.read(localeControllerProvider)!.languageCode,
        consentedKinds: onboardingRequiredConsentKinds,
      );

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    for (final scale in <double>[1.0, 2.0]) {
      final scaleLabel = scale == 1.0 ? '100' : '200';
      testWidgets('welcome, nothing ticked ($label, $scaleLabel%)', (
        tester,
      ) async {
        final c = container(locale);
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).restore();
        await pumpAtScale(tester, c, scale);

        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile('goldens/sa1f_welcome_${label}_$scaleLabel.png'),
        );
      });
    }

    testWidgets('welcome, all four given ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await c.read(sessionControllerProvider.notifier).restore();
      await pumpAtScale(tester, c, 1.0);
      for (final kind in <String>[
        'ageEligibility',
        'healthNotice',
        'terms',
        'privacy',
      ]) {
        await tester.tap(find.byKey(Key('welcome-consent-$kind')));
        await tester.pumpAndSettle();
      }

      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('goldens/sa1f_welcome_given_${label}_100.png'),
      );
    });

    testWidgets('guest onboarding ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await asGuest(c);
      await pumpAtScale(tester, c, 1.0);

      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('goldens/sa1f_guest_onboarding_${label}_100.png'),
      );
    });

    testWidgets('save-progress sheet ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await asGuest(c);
      // A guest that has finished onboarding, on Settings → Account.
      final backend = c.read(mockBackendProvider)..setOnboarded(true);
      expect(backend.currentSessionIsGuest, isTrue);
      await c.read(sessionControllerProvider.notifier).refreshProfile();
      await pumpAtScale(tester, c, 1.0);
      c
          .read(routerProvider)
          .go('${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-save-progress')));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sa1f_save_progress_${label}_100.png'),
      );
    });
  }
}
