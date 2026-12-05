import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/presentation/onboarding_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// Goldens for the SD2b restyle: auth (UI-02, no frame — tokens and the
/// option-card mode switch), onboarding's ONB option-card questions
/// (ONB-03 `7:16`) and the profile/settings hub (SET-01 `18:2` merged with
/// SET-03 `18:118`). Every golden runs in Arabic RTL and English LTR at
/// 100% and 200% text scale, per the SD2 acceptance criteria. The
/// onboarding/auth error state now built on `AzmStateView` reuses SD2a's own
/// goldens for that primitive, so it is not re-captured here.
void main() {
  setUpAll(loadAzmGoldenFonts);

  ProviderContainer container(Locale locale, {bool onboarded = true}) {
    final c = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(
          MockBackend(onboarded: onboarded),
        ),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  Future<void> pumpAtScale(
    WidgetTester tester,
    Widget app,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: app,
      ),
    );
  }

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';

    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('auth sign-in ($localeLabel, $scaleLabel%)', (tester) async {
        final c = container(locale);
        addTearDown(c.dispose);
        await c
            .read(sessionControllerProvider.notifier)
            .restore(signedIn: false);

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(container: c, child: const AzmApp()),
          scale,
        );
        await tester.pumpAndSettle();
        // SA1f: signed out opens "before you start"; sign-in is one tap on.
        c.read(routerProvider).go(AzmRoutes.authPath);
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile(
            'goldens/sd2b_auth_signin_${localeLabel}_$scaleLabel.png',
          ),
        );
      });

      testWidgets('onboarding, first question ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final c = container(locale, onboarded: false);
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(container: c, child: const AzmApp()),
          scale,
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile(
            'goldens/sd2b_onboarding_${localeLabel}_$scaleLabel.png',
          ),
        );
      });

      // SF0/DEF-02: the 1.07:1 selected option survived twenty sessions
      // because no golden had ever shown one. This captures the state the
      // owner photographed, at 100% only (the shape is the same at 200%;
      // what is under test is the fill/label pair, not the layout).
      if (scale == 1.0) {
        testWidgets('onboarding, an option selected ($localeLabel)', (
          tester,
        ) async {
          final c = container(locale, onboarded: false);
          addTearDown(c.dispose);
          await c.read(sessionControllerProvider.notifier).signIn();

          await pumpAtScale(
            tester,
            UncontrolledProviderScope(container: c, child: const AzmApp()),
            scale,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byType(OnboardingOptionCard).first);
          await tester.pumpAndSettle();

          await expectLater(
            find.byType(Scaffold).first,
            matchesGoldenFile(
              'goldens/sd2b_onboarding_selected_${localeLabel}_100.png',
            ),
          );
        });
      }

      testWidgets('profile/settings hub ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final c = container(locale);
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(container: c, child: const AzmApp()),
          scale,
        );
        await tester.pumpAndSettle();
        c.read(routerProvider).go(AzmRoutes.profilePath);
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(Scaffold).last,
          matchesGoldenFile(
            'goldens/sd2b_profile_${localeLabel}_$scaleLabel.png',
          ),
        );
      });
    }
  }
}
