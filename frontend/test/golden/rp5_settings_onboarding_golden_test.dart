import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// RP5 (D-043): the reference onboarding stepper (d002, d005, d008, d010,
/// d013, d016; ONB2: the 75 kg / 175 cm rulers, Sunday, PLN1's plan with
/// its "Customised for you" and error states) and the Settings tab (d077, d086b), side by side with
/// the private design captures at the reference's 1080 × 2400
/// phone, in Arabic RTL and English LTR; the stepper's longest questions
/// also at 200 % text. Rendered on Windows (flutter.yml golden policy).
void main() {
  setUpAll(loadAzmGoldenFonts);

  ProviderContainer container(
    Locale locale, {
    bool onboarded = true,
    MockBackend? backend,
  }) {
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
          backend ?? MockBackend(onboarded: onboarded),
        ),
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  Future<void> pumpApp(
    WidgetTester tester,
    ProviderContainer c, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 420 / 160;
    addTearDown(tester.view.reset);
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(container: c, child: const AzmApp()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Answers up to [step] through the controller, so each golden shows one
  /// screen as the user reaches it.
  Future<void> goToStep(
    WidgetTester tester,
    ProviderContainer c,
    OnboardingStep step,
  ) async {
    c.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.male)
      ..toggleFocusArea(AzmFocusArea.arm)
      ..toggleFocusArea(AzmFocusArea.abs)
      ..selectFitnessLevel(FitnessLevel.beginner)
      ..selectTrainingDaysPerWeek(4)
      ..toggleConsent(LegalDocumentKind.terms)
      ..toggleConsent(LegalDocumentKind.privacy)
      ..toggleConsent(LegalDocumentKind.healthNotice);
    while (c.read(onboardingFormControllerProvider).currentStep != step) {
      c.read(onboardingFormControllerProvider.notifier).goNext();
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    for (final (step, name) in <(OnboardingStep, String)>[
      (OnboardingStep.gender, 'gender'),
      (OnboardingStep.focusAreas, 'focus'),
      (OnboardingStep.goal, 'goal'),
      (OnboardingStep.fitnessLevel, 'level'),
      (OnboardingStep.activityLevel, 'activity'),
      (OnboardingStep.weeklyGoal, 'weekly_goal'),
      (OnboardingStep.bodyMetrics, 'body'),
      (OnboardingStep.planReady, 'plan_ready'),
    ]) {
      testWidgets('onboarding $name ($label)', (tester) async {
        final c = container(locale, onboarded: false);
        addTearDown(c.dispose);
        await pumpApp(tester, c);
        await goToStep(tester, c, step);

        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile('goldens/rp5_onboarding_${name}_${label}_100.png'),
        );
      });
    }

    // ONB2 (d016, p002): the plan card when PLN1's rule found a
    // personal-plan template, and its error state.
    testWidgets('onboarding plan, customised ($label)', (tester) async {
      final backend = MockBackend(onboarded: false)
        ..programListingRows = const <ProgramListingRow>[
          ProgramListingRow(
            programId: 'c1000000-0000-4000-8000-0000000000aa',
            familyKey: 'personal-plan',
            level: 'beginner',
            personalLevel: 'beginner',
            personalFocus: 'full_body',
            publishedReleaseId: MockBackend.knownProgramReleaseId,
          ),
        ];
      final c = container(locale, backend: backend);
      addTearDown(c.dispose);
      await pumpApp(tester, c);
      await goToStep(tester, c, OnboardingStep.planReady);

      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('goldens/onb2_plan_customised_${label}_100.png'),
      );
    });

    testWidgets('onboarding plan, error ($label)', (tester) async {
      final backend = MockBackend(onboarded: false)
        ..failNextWithKind(
          MockOperation.fetchProgramListingRows,
          AzmErrorKind.network,
        );
      final c = container(locale, backend: backend);
      addTearDown(c.dispose);
      await pumpApp(tester, c);
      await goToStep(tester, c, OnboardingStep.planReady);

      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('goldens/onb2_plan_error_${label}_100.png'),
      );
    });

    for (final (step, name) in <(OnboardingStep, String)>[
      (OnboardingStep.focusAreas, 'focus'),
      (OnboardingStep.bodyMetrics, 'body'),
    ]) {
      testWidgets('onboarding $name at 200 % ($label)', (tester) async {
        final c = container(locale, onboarded: false);
        addTearDown(c.dispose);
        await pumpApp(tester, c, textScale: 2);
        await goToStep(tester, c, step);

        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile('goldens/rp5_onboarding_${name}_${label}_200.png'),
        );
      });
    }

    testWidgets('settings tab ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpApp(tester, c);
      c.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp5_settings_${label}_100.png'),
      );
    });

    testWidgets('general settings ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpApp(tester, c);
      c.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-general')));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp5_general_settings_${label}_100.png'),
      );
    });
  }
}
