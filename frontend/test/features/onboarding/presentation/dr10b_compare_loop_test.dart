import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/presentation/welcome_screen.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/onboarding/domain/legal_document_copy.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/golden_harness.dart';

/// DR10b (PAR2 rows DR3/DR10, D-060 Q2/Q9): the account path's consent step
/// reuses the welcome gate's `WelcomeConsentCard` with the unchanged legal
/// copy (DR10-F02), and a question that nearly fits one line shrinks to fit
/// (d004) but never below 26 sp, while 200 % text wraps at full size. Arabic
/// RTL and English LTR at the 425 dp capture width.
void main() {
  // The real fonts: the one-line fit measures the bundled Outfit and Naskh,
  // not the square test font.
  setUpAll(loadAzmGoldenFonts);

  ProviderContainer containerWith(Locale locale) {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend(onboarded: false)),
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<ProviderContainer> pumpAt(
    WidgetTester tester,
    Locale locale,
    OnboardingStep step, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1264, 2736);
    tester.view.devicePixelRatio = 476 / 160;
    addTearDown(tester.view.reset);
    final container = containerWith(locale);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final form = container.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.male)
      ..toggleFocusArea(AzmFocusArea.arm)
      ..selectFitnessLevel(FitnessLevel.beginner)
      ..selectTrainingDaysPerWeek(4);
    while (container.read(onboardingFormControllerProvider).currentStep !=
        step) {
      form.goNext();
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return container;
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    testWidgets('the consent step uses the welcome cards, copy unchanged '
        '($l)', (tester) async {
      final container = await pumpAt(tester, locale, OnboardingStep.consents);
      final cards = find.byType(WelcomeConsentCard);
      expect(cards, findsNWidgets(3));
      for (final kind in <LegalDocumentKind>[
        LegalDocumentKind.terms,
        LegalDocumentKind.privacy,
        LegalDocumentKind.healthNotice,
      ]) {
        final copy = LegalDocumentCopy.of(kind, l);
        final card = find.byKey(Key('onboarding-consent-${kind.name}'));
        expect(card, findsOneWidget);
        expect(
          find.descendant(of: card, matching: find.text(copy.title)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text(copy.summary)),
          findsOneWidget,
        );
        // None is pre-ticked (ADR-0008 §5).
        expect(tester.widget<WelcomeConsentCard>(card).given, isFalse);
      }

      await tester.tap(find.byKey(const Key('onboarding-consent-terms')));
      await tester.pumpAndSettle();
      final given = container
          .read(onboardingFormControllerProvider)
          .consentedKinds;
      expect(given, contains(LegalDocumentKind.terms));
      expect(given, isNot(contains(LegalDocumentKind.privacy)));
      expect(
        tester
            .widget<WelcomeConsentCard>(
              find.byKey(const Key('onboarding-consent-terms')),
            )
            .given,
        isTrue,
      );
    });
  }

  TextStyle questionStyle(WidgetTester tester, String title) =>
      tester.widget<Text>(find.text(title)).style!;

  testWidgets('d004: the focus question shrinks to one line (en)', (
    tester,
  ) async {
    await pumpAt(tester, AzmLocales.english, OnboardingStep.focusAreas);
    const title = 'Please choose your focus area';
    final size = questionStyle(tester, title).fontSize!;
    expect(size, lessThan(30));
    expect(size, greaterThanOrEqualTo(26));
    // One line: the text is no taller than one line of its own height.
    final box = tester.getSize(find.text(title));
    expect(box.height, lessThan(size * 2));
  });

  testWidgets('d002: a question that fits keeps 30 sp (en)', (tester) async {
    await pumpAt(tester, AzmLocales.english, OnboardingStep.gender);
    expect(questionStyle(tester, "What's your gender?").fontSize, 30);
  });

  testWidgets('at 200 % the focus question wraps at full size (en)', (
    tester,
  ) async {
    await pumpAt(
      tester,
      AzmLocales.english,
      OnboardingStep.focusAreas,
      textScale: 2,
    );
    expect(questionStyle(tester, 'Please choose your focus area').fontSize, 30);
  });
}
