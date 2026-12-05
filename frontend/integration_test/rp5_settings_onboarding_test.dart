import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// RP5 on a device (awaiting DV3): the reference onboarding stepper and the
/// Settings tab against the contract mocks, in Arabic RTL and English LTR,
/// with the real `SharedPreferences` store for the device-only profile.
///
/// The `AZM-RP5:SHOT` marks are for the host to take screenshots beside
/// the private design captures (d002, d005, d013, d016, d077);
/// the pauses are not waits the flow needs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 4);

  ProviderContainer container({required bool onboarded}) {
    return ProviderContainer(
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
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    // ignore: avoid_print
    print('AZM-RP5:SHOT $name');
    await tester.pump(hold);
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('the onboarding stepper runs end to end ($code)', (
      tester,
    ) async {
      final c = container(onboarded: false);
      addTearDown(c.dispose);
      c.read(localeControllerProvider.notifier).select(locale);
      await c.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      final form = c.read(onboardingFormControllerProvider.notifier);
      final next = find.byKey(const Key('onboarding-next'));

      form.setAgeEligible(true);
      await tester.pumpAndSettle();
      await tap(tester, next);
      await shot(tester, 'gender_$code');
      await tap(tester, find.byKey(const Key('onboarding-gender-male')));
      await tap(tester, next);
      await tap(tester, find.byKey(const Key('onboarding-focus-arm')));
      await tap(tester, find.byKey(const Key('onboarding-focus-abs')));
      await shot(tester, 'focus_$code');
      await tap(tester, next);
      await tap(tester, next); // goal: optional
      form.selectFitnessLevel(
        c.read(onboardingFormControllerProvider).fitnessLevel ??
            guestDefaultFitnessLevel,
      );
      await tester.pumpAndSettle();
      await tap(tester, next);
      await tap(tester, next); // activity: optional
      await shot(tester, 'weekly_goal_$code');
      await tap(tester, next);
      for (final kind in <LegalDocumentKind>[
        LegalDocumentKind.terms,
        LegalDocumentKind.privacy,
        LegalDocumentKind.healthNotice,
      ]) {
        form.toggleConsent(kind);
      }
      await tester.pumpAndSettle();
      await tap(tester, next);
      await shot(tester, 'body_$code');
      await tester.drag(
        find.byKey(const Key('onboarding-weight-ruler')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      await tap(tester, next);
      await shot(tester, 'plan_ready_$code');

      await tap(tester, find.byKey(const Key('onboarding-go-home')));
      expect(c.read(sessionControllerProvider).profile?.isOnboarded, isTrue);
      final stored = await const SharedPreferencesDeviceProfileStore().read(
        c.read(sessionControllerProvider).profile!.userId,
      );
      expect(stored?.gender, AzmGender.male);
      expect(stored?.weightKg, greaterThan(75)); // ONB2: d013 starts at 75.
    });

    testWidgets('the Settings tab and General Settings render ($code)', (
      tester,
    ) async {
      final c = container(onboarded: true);
      addTearDown(c.dispose);
      c.read(localeControllerProvider.notifier).select(locale);
      await c.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      c.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      await shot(tester, 'settings_$code');

      await tap(tester, find.byKey(const Key('settings-general')));
      await shot(tester, 'general_settings_$code');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-list')), findsOneWidget);
    });
  }
}
