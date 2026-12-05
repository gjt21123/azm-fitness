import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/onboarding/presentation/onboarding_widgets.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart'
    show bodyMetricsClockProvider;
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// UI-03/DEF-21, rebuilt to the reference stepper (RP5, D-043: d002–d016):
/// one question per step (18+ gate, gender, focus areas, goal, level,
/// activity, weekly goal with the first day, consents, then weight and
/// height after the health notice), "Generating the plan", then "Your plan
/// is ready!", in both locales.
void main() {
  late InMemoryDeviceProfileStore deviceStore;

  ProviderContainer containerWith(MockBackend backend, {Locale? locale}) {
    deviceStore = InMemoryDeviceProfileStore();
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        deviceProfileStoreProvider.overrideWithValue(deviceStore),
        // ONB2: notifications already allowed, so START NOW shows no primer
        // here (onb2_onboarding_parity_test.dart covers it).
        reminderStoreProvider.overrideWithValue(InMemoryReminderStore()),
        reminderSchedulerProvider.overrideWithValue(
          FakeReminderScheduler(enabled: true),
        ),
        bodyMetricsStoreProvider.overrideWithValue(InMemoryBodyMetricsStore()),
        bodyMetricsClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 10, 29, 9),
        ),
      ],
    );
    if (locale != null) {
      container.read(localeControllerProvider.notifier).select(locale);
    }
    return container;
  }

  Future<void> pumpOnboarding(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String locationOf(ProviderContainer container) {
    final router = container.read(routerProvider);
    return router.routerDelegate.currentConfiguration.uri.path;
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapNext(WidgetTester tester) async {
    await tapVisible(tester, find.byKey(const Key('onboarding-next')));
  }

  AzmPrimaryButton next(WidgetTester tester) =>
      tester.widget<AzmPrimaryButton>(find.byKey(const Key('onboarding-next')));

  /// Answers every question in order and waits out "Generating the plan",
  /// leaving the tester on "Your plan is ready!" without tapping it.
  Future<void> fillHappyPath(WidgetTester tester) async {
    await tapVisible(tester, find.text('Yes'));
    await tapNext(tester);
    await tapVisible(tester, find.byKey(const Key('onboarding-gender-male')));
    await tapNext(tester);
    await tapVisible(tester, find.text('Arm'));
    await tapVisible(tester, find.text('Abs'));
    await tapNext(tester);
    await tapVisible(tester, find.text('Fat loss'));
    await tapNext(tester);
    await tapVisible(tester, find.text('Beginner'));
    await tapNext(tester);
    await tapNext(tester); // Activity is optional.
    await tapVisible(tester, find.byKey(const Key('onboarding-days-4')));
    await tapNext(tester);
    for (final title in <String>[
      'Terms of use',
      'Privacy policy',
      'Health notice',
    ]) {
      await tapVisible(tester, find.widgetWithText(CheckboxListTile, title));
    }
    await tapNext(tester);
    expect(find.text('Weight'), findsOneWidget);
    await tapNext(tester); // "GET MY PLAN" with the rulers' values.
    await tester.pumpAndSettle();
  }

  testWidgets('shows one question per step, with progress and back/next', (
    tester,
  ) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    expect(locationOf(container), AzmRoutes.onboardingPath);
    expect(find.bySemanticsLabel('Question 1 of 9'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-back')), findsNothing);
    expect(
      find.byKey(const Key('onboarding-skip')),
      findsNothing,
      reason: 'the 18+ gate is never skippable',
    );
    expect(find.text("What's your gender?"), findsNothing);

    await tapVisible(tester, find.text('Yes'));
    await tapNext(tester);
    expect(find.bySemanticsLabel('Question 2 of 9'), findsOneWidget);
    expect(find.text("What's your gender?"), findsOneWidget);
    expect(find.text('Let us know you better'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-back')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-skip')), findsOneWidget);

    // Back returns to the age question, still answered "Yes".
    await tapVisible(tester, find.byKey(const Key('onboarding-back')));
    expect(find.bySemanticsLabel('Question 1 of 9'), findsOneWidget);
    expect(container.read(onboardingFormControllerProvider).ageEligible, true);
    expect(next(tester).onPressed, isNotNull);
  });

  testWidgets('renders in Arabic RTL', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.arabic,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    expect(find.text('أهلية العمر'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('أهلية العمر'))),
      TextDirection.rtl,
    );

    await tapVisible(tester, find.text('نعم'));
    await tapNext(tester);
    expect(find.text('ما جنسك؟'), findsOneWidget);
    await tapVisible(tester, find.text('أنثى'));
    await tapNext(tester);
    expect(find.text('اختر منطقة التركيز'), findsOneWidget);
    // Mirrored: the cards sit on the right, the figure on the left.
    final card = tester.getCenter(find.text('كامل الجسم'));
    expect(card.dx, greaterThan(400));
    await tapNext(tester);
    expect(find.text('ما أهدافك الأساسية؟'), findsOneWidget);
    expect(find.text('خسارة الوزن'), findsOneWidget);
  });

  testWidgets('answering "no" to age eligibility refuses onboarding', (
    tester,
  ) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    expect(
      find.text('I confirm that I am 18 years of age or older.'),
      findsOne,
    );
    await tapVisible(tester, find.text('No'));

    expect(find.text("You can't use AZM yet"), findsOneWidget);
    expect(
      find.text('AZM requires users to be 18 years old or older.'),
      findsOneWidget,
    );
    expect(locationOf(container), AzmRoutes.onboardingPath);
    expect(
      find.widgetWithText(OutlinedButton, 'Back to the age question'),
      findsOneWidget,
    );
  });

  // S19-F01: leaving the refusal must clear the answer and the consent.
  testWidgets('leaving the refusal returns to an unanswered age question', (
    tester,
  ) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    await tapVisible(tester, find.text('No'));
    expect(find.text("You can't use AZM yet"), findsOneWidget);

    await tester.tap(find.byType(OutlinedButton));
    await tester.pumpAndSettle();

    final form = container.read(onboardingFormControllerProvider);
    expect(form.ageEligible, isNull);
    expect(
      form.consentedKinds,
      isNot(contains(LegalDocumentKind.ageEligibility)),
    );
    expect(form.currentStep, OnboardingStep.ageEligibility);

    expect(find.text("You can't use AZM yet"), findsNothing);
    expect(find.bySemanticsLabel('Question 1 of 9'), findsOneWidget);
    for (final label in <String>['Yes', 'No']) {
      final card = tester.widget<OnboardingOptionCard>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(OnboardingOptionCard),
        ),
      );
      expect(
        card.selected,
        isFalse,
        reason: '"$label" must not be preselected',
      );
    }
    expect(
      next(tester).onPressed,
      isNull,
      reason: 'the age step needs a new explicit answer',
    );

    // Only a new explicit "yes" records the attestation.
    await tapVisible(tester, find.text('Yes'));
    final answered = container.read(onboardingFormControllerProvider);
    expect(answered.ageEligible, isTrue);
    expect(answered.consentedKinds, contains(LegalDocumentKind.ageEligibility));
  });

  testWidgets('the Arabic age question and refusal say 18', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.arabic,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    expect(find.text('أؤكد أن عمري 18 عاماً أو أكثر.'), findsOneWidget);
    await tapVisible(tester, find.text('لا'));
    expect(
      find.text('يتطلب عزم أن يكون عمر المستخدم 18 عاماً أو أكثر.'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'العودة إلى سؤال العمر'),
      findsOneWidget,
    );
  });

  testWidgets('"Next" waits for the age and gender answers, as in d002', (
    tester,
  ) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    expect(next(tester).onPressed, isNull);
    await tapVisible(tester, find.text('Yes'));
    expect(next(tester).onPressed, isNotNull);
    await tapNext(tester);

    expect(next(tester).onPressed, isNull, reason: 'gender needs an answer');
    await tapVisible(tester, find.byKey(const Key('onboarding-gender-female')));
    expect(next(tester).onPressed, isNotNull);
    await tapNext(tester);

    // Focus areas and the goal let "Next" go without a choice (d004, d006).
    expect(next(tester).onPressed, isNotNull);
    await tapNext(tester);
    expect(find.text('What are your main goals?'), findsOneWidget);
    expect(next(tester).onPressed, isNotNull);
  });

  testWidgets('"Skip" leaves gender unset and moves on', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    await tapVisible(tester, find.text('Yes'));
    await tapNext(tester);
    await tapVisible(tester, find.byKey(const Key('onboarding-skip')));

    expect(find.text('Please choose your focus area'), findsOneWidget);
    expect(container.read(onboardingFormControllerProvider).gender, isNull);
  });

  testWidgets('focus areas: "Full body" and the single areas exclude each '
      'other', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);
    final controller = container.read(onboardingFormControllerProvider.notifier)
      ..toggleFocusArea(AzmFocusArea.arm)
      ..toggleFocusArea(AzmFocusArea.abs);
    expect(
      container.read(onboardingFormControllerProvider).focusAreas,
      <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.abs},
    );
    controller.toggleFocusArea(AzmFocusArea.fullBody);
    expect(
      container.read(onboardingFormControllerProvider).focusAreas,
      <AzmFocusArea>{AzmFocusArea.fullBody},
    );
    controller.toggleFocusArea(AzmFocusArea.leg);
    expect(
      container.read(onboardingFormControllerProvider).focusAreas,
      <AzmFocusArea>{AzmFocusArea.leg},
    );
  });

  testWidgets('the weekly goal sets the day count and the first day of the '
      'week through its sheet', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);
    container.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.male)
      ..selectFitnessLevel(FitnessLevel.beginner);
    for (var step = 0; step < 6; step++) {
      container.read(onboardingFormControllerProvider.notifier).goNext();
    }
    await tester.pumpAndSettle();
    expect(find.text('Set your weekly goal'), findsOneWidget);
    expect(
      container.read(onboardingFormControllerProvider).trainingDaysPerWeek,
      4,
      reason: 'ONB2: d010 preselects 4',
    );
    expect(find.text('SUNDAY'), findsOneWidget, reason: 'ONB2: Sunday');

    await tapVisible(tester, find.byKey(const Key('onboarding-days-5')));
    expect(
      container.read(onboardingFormControllerProvider).trainingDaysPerWeek,
      5,
    );

    await tapVisible(tester, find.byKey(const Key('onboarding-first-day')));
    expect(find.text('First day of week'), findsNWidgets(2));
    await tester.tap(find.text('Monday'));
    await tester.pumpAndSettle();
    await tapVisible(
      tester,
      find.byKey(const Key('onboarding-first-day-save')),
    );

    expect(
      container.read(onboardingFormControllerProvider).firstDayOfWeek,
      DateTime.monday,
    );
    expect(find.text('MONDAY'), findsOneWidget);
  });

  testWidgets('weight and height come after the health notice, with unit '
      'switches and rulers', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);
    final order = container.read(onboardingFormControllerProvider).steps;
    expect(
      order.indexOf(OnboardingStep.consents),
      lessThan(order.indexOf(OnboardingStep.bodyMetrics)),
      reason: 'SB3c: body measurements only after the health notice',
    );
    container.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.male)
      ..selectFitnessLevel(FitnessLevel.beginner)
      ..toggleConsent(LegalDocumentKind.terms)
      ..toggleConsent(LegalDocumentKind.privacy)
      ..toggleConsent(LegalDocumentKind.healthNotice);
    for (var step = 0; step < 8; step++) {
      container.read(onboardingFormControllerProvider.notifier).goNext();
    }
    await tester.pumpAndSettle();

    expect(find.text('Let us know you better'), findsOneWidget);
    expect(find.text('75.0'), findsOneWidget, reason: 'ONB2: d013 ≈75 kg');
    expect(find.text('175'), findsOneWidget, reason: 'ONB2: d013 175 cm');
    expect(find.text('GET MY PLAN'), findsOneWidget);

    await tapVisible(tester, find.text('lb'));
    expect(find.text('165.3'), findsOneWidget);
    expect(find.text('5'), findsWidgets);
    expect(find.text('9'), findsWidgets, reason: '175 cm is 5 ft 9 in');
    expect(
      container.read(onboardingFormControllerProvider).unitSystem,
      UnitSystem.imperial,
    );

    await tapVisible(tester, find.text('kg'));
    await tester.drag(
      find.byKey(const Key('onboarding-weight-ruler')),
      const Offset(-200, 0),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(onboardingFormControllerProvider).weightKg,
      greaterThan(75),
      reason: 'dragging the scale left brings larger numbers in',
    );
  });

  testWidgets('completing the stepper onboards the user, keeps the '
      "device-only answers and opens the suggested plan's Day 1", (
    tester,
  ) async {
    final backend = MockBackend(onboarded: false);
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);

    await fillHappyPath(tester);

    expect(find.text('Your plan is ready!'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-plan-card')), findsOneWidget);
    expect(find.text('START NOW'), findsOneWidget);
    expect(find.text('Go to homepage'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-next')), findsNothing);

    await tapVisible(tester, find.byKey(const Key('onboarding-continue')));

    // ONB2 (d022): enrolled in the suggested plan (RFC-0009 Q-8's beginner
    // challenge on mocks) and Day 1's preview pushed over Home, so "back"
    // returns there.
    final preview = find.byType(WorkoutPreviewScreen);
    expect(preview, findsOneWidget);
    expect(
      tester.widget<WorkoutPreviewScreen>(preview).programDayId,
      'd1000000-0000-4000-8000-000000000001',
    );
    final enrollment = await backend.fetchActiveEnrollment(locale: 'en');
    expect(enrollment?.release.id, MockBackend.knownProgramReleaseId);
    final profile = container.read(sessionControllerProvider).profile!;
    expect(profile.isOnboarded, isTrue);
    expect(profile.trainingDaysPerWeek, 4);
    expect(profile.fitnessLevel, FitnessLevel.beginner);
    final stored = deviceStore.entries[profile.userId]!;
    expect(stored.gender, AzmGender.male);
    expect(stored.focusAreas, <AzmFocusArea>{
      AzmFocusArea.arm,
      AzmFocusArea.abs,
    });
    // BEP1c: a permanent account whose health notice is now in force stores
    // the rulers in its account (one row today), not on the phone, and the
    // first day of the week in its profile (en_US's Sunday, kept).
    expect(stored.weightKg, isNull);
    expect(stored.heightCm, isNull);
    expect(stored.firstDayOfWeek, isNull);
    final row = backend.bodyMeasurementRows.single;
    expect(row.weightKg, 75);
    expect(row.heightM, 1.75);
    expect(profile.weekStartsOn, DateTime.sunday);
  });

  testWidgets('a guest sends no body values; the first day goes to the '
      'profile (Arabic: Sunday)', (tester) async {
    final backend = MockBackend(onboarded: false);
    final container = containerWith(backend, locale: AzmLocales.arabic);
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .startAsGuest(
          locale: 'ar',
          consentedKinds: LegalDocumentKind.values.toSet(),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.listen(onboardingFormControllerProvider, (_, _) {});
    final form = container.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.female)
      ..selectFitnessLevel(FitnessLevel.beginner)
      ..setBodyMetrics(weightKg: 64, heightCm: 165);
    await container.read(onboardingReferenceDataProvider.future);
    await form.submit();
    expect(
      container.read(onboardingFormControllerProvider).submitError,
      isNull,
    );
    await tester.pumpAndSettle();

    final profile = container.read(sessionControllerProvider).profile!;
    expect(profile.weekStartsOn, DateTime.sunday, reason: 'D-056 Q12');
    // ADR-0008 §2: nothing of the body reaches the server for a guest. (Where
    // the device answers land for a guest is RP5's; BEP1c-F01.)
    expect(backend.bodyMeasurementWrites, isEmpty);
  });

  test('the default first day is Sunday in both languages (D-056 Q12)', () {
    for (final locale in AzmLocales.supported) {
      expect(onboardingDefaultFirstDay(locale.languageCode), DateTime.sunday);
    }
  });

  testWidgets('"Go to homepage" completes onboarding and lands on Home', (
    tester,
  ) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);
    await fillHappyPath(tester);

    await tapVisible(tester, find.byKey(const Key('onboarding-go-home')));
    expect(locationOf(container), AzmRoutes.homePath);
  });

  testWidgets('system back from the plan returns to the last question, not '
      'to "Generating"', (tester) async {
    final container = containerWith(
      MockBackend(onboarded: false),
      locale: AzmLocales.english,
    );
    addTearDown(container.dispose);
    await pumpOnboarding(tester, container);
    await fillHappyPath(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      container.read(onboardingFormControllerProvider).currentStep,
      OnboardingStep.bodyMetrics,
    );
    expect(find.text('GET MY PLAN'), findsOneWidget);
  });

  testWidgets(
    'CONSENTS_MISSING from the backend surfaces as the existing localized message',
    (tester) async {
      final backend = MockBackend(onboarded: false);
      backend.failNext(
        MockOperation.insertConsents,
        AzmErrorCode.consentsMissing,
      );
      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpOnboarding(tester, container);

      await fillHappyPath(tester);
      await tapVisible(tester, find.byKey(const Key('onboarding-continue')));

      expect(
        find.text('Accept the required documents to continue.'),
        findsOneWidget,
      );
      expect(locationOf(container), AzmRoutes.onboardingPath);
      expect(
        deviceStore.entries,
        isEmpty,
        reason: 'nothing is kept on the device before the consents land',
      );
    },
  );

  testWidgets(
    'ONBOARDING_INCOMPLETE from the backend surfaces as the existing localized message',
    (tester) async {
      final backend = MockBackend(onboarded: false);
      backend.failNext(
        MockOperation.completeOnboarding,
        AzmErrorCode.onboardingIncomplete,
      );
      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpOnboarding(tester, container);

      await fillHappyPath(tester);
      await tapVisible(tester, find.byKey(const Key('onboarding-continue')));

      expect(
        find.text('Finish setting up your profile first.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'offline/resume: every answer survives a submit that fails offline, and '
    'a retry completes onboarding',
    (tester) async {
      final backend = MockBackend(onboarded: false)
        ..failNextWithKind(MockOperation.insertConsents, AzmErrorKind.network);
      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpOnboarding(tester, container);

      await fillHappyPath(tester);
      await tapVisible(tester, find.byKey(const Key('onboarding-continue')));

      expect(
        find.text('No connection. Check your network and try again.'),
        findsOneWidget,
      );
      // Still on the plan, with every earlier answer intact.
      expect(find.text('Your plan is ready!'), findsOneWidget);
      final form = container.read(onboardingFormControllerProvider);
      expect(form.gender, AzmGender.male);
      expect(form.trainingDaysPerWeek, 4);
      expect(locationOf(container), AzmRoutes.onboardingPath);

      // The retry needs no re-answering.
      await tapVisible(tester, find.byKey(const Key('onboarding-continue')));
      expect(find.byType(WorkoutPreviewScreen), findsOneWidget);
    },
  );
}
