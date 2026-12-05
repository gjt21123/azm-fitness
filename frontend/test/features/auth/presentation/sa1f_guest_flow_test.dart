import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/domain/auth_failure.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/guest_test_support.dart';

/// SA1f (D-029, ADR-0008 §5): a new install reaches its first set as a guest,
/// through "before you start", the onboarding questions (ONB2, PAR1-Q1: the
/// shortened path is gone) and Day 1's preview, with no email.
/// Every test runs on mocks; the same path ran on `azm_api35` against the
/// development project (`integration_test/sa1f_guest_first_workout_test.dart`).
void main() {
  ProviderContainer containerWith(MockBackend backend, {Locale? locale}) {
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
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        getReadySecondsProvider.overrideWithValue(0),
        reminderStoreProvider.overrideWithValue(InMemoryReminderStore()),
        reminderSchedulerProvider.overrideWithValue(
          FakeReminderScheduler(enabled: true),
        ),
      ],
    );
    if (locale != null) {
      container.read(localeControllerProvider.notifier).select(locale);
    }
    return container;
  }

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;

  Future<void> pumpSignedOut(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await container.read(sessionControllerProvider.notifier).restore();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> giveAllConsents(WidgetTester tester) async {
    for (final kind in <String>[
      'ageEligibility',
      'healthNotice',
      'terms',
      'privacy',
    ]) {
      final box = find.byKey(Key('welcome-consent-$kind'));
      await tester.ensureVisible(box);
      await tester.tap(box);
      await tester.pumpAndSettle();
    }
  }

  for (final locale in <Locale>[AzmLocales.arabic, AzmLocales.english]) {
    final label = locale.languageCode == 'ar' ? 'Arabic RTL' : 'English LTR';

    testWidgets('install → first set with no email ($label)', (tester) async {
      final backend = MockBackend();
      final container = containerWith(backend, locale: locale);
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      expect(locationOf(container), AzmRoutes.welcomePath);
      expect(
        Directionality.of(tester.element(find.byKey(const Key('welcome')))),
        locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      // ADR-0008 §5: four separate controls, none pre-ticked.
      final boxes = tester.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(boxes, hasLength(4));
      expect(boxes.every((box) => box.value == false), isTrue);

      var taps = 0;
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        taps++;
        await tester.pumpAndSettle();
      }

      for (final kind in <String>[
        'ageEligibility',
        'healthNotice',
        'terms',
        'privacy',
      ]) {
        await tap(find.byKey(Key('welcome-consent-$kind')));
      }
      await tap(find.byKey(const Key('welcome-start')));

      expect(backend.currentSessionIsGuest, isTrue);
      expect(backend.consentedLegalDocumentVersionIds, hasLength(4));
      expect(locationOf(container), AzmRoutes.onboardingPath);
      // ONB2: the questions without the two gates the welcome screen
      // already recorded; every one skipped or left on its default.
      final form = container.read(onboardingFormControllerProvider);
      expect(form.currentStep, OnboardingStep.gender);
      expect(form.steps.where(onboardingQuestionSteps.contains), hasLength(7));
      taps += await skipGuestOnboardingQuestions(tester);
      expect(find.byKey(const Key('onboarding-guest')), findsOneWidget);

      // START NOW enrols in the suggested plan and opens Day 1 (d022).
      await tap(find.byKey(const Key('onboarding-guest-continue')));
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);

      await tap(find.byKey(const Key('workout-start')));
      expect(find.byKey(const Key('workout-player')), findsOneWidget);
      expect(
        container.read(activeWorkoutControllerProvider)?.phase,
        WorkoutPhase.activeWork,
      );
      // 5 on the welcome screen, 7 questions, START NOW, Start: the 8-tap
      // budget of SA1f-D02 is retired by PAR1-Q1 (D-056).
      expect(taps, lessThanOrEqualTo(14));
      expect(find.byType(TextField), findsNothing, reason: 'no email asked');

      await container.read(activeWorkoutControllerProvider.notifier).abandon();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Start stays disabled until all four consents are given', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpSignedOut(tester, container);

    // DR10: "Start" is the stepper's gradient pill around a FilledButton.
    FilledButton start() => tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const Key('welcome-start')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(start().onPressed, isNull);
    for (final kind in <String>['ageEligibility', 'healthNotice', 'terms']) {
      final box = find.byKey(Key('welcome-consent-$kind'));
      await tester.ensureVisible(box);
      await tester.tap(box);
      await tester.pumpAndSettle();
      expect(start().onPressed, isNull, reason: 'after $kind only');
    }
    expect(find.text('Tick all four to continue.'), findsOneWidget);
    expect(backend.hasCurrentSession, isFalse, reason: 'no guest yet');
  });

  testWidgets('offline: the screen stays, no guest and no consent is kept', (
    tester,
  ) async {
    final backend = MockBackend()
      ..failNextAuth(
        MockAuthOperation.signInAsGuest,
        AuthFailureReason.network,
      );
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpSignedOut(tester, container);
    await giveAllConsents(tester);

    await tester.ensureVisible(find.byKey(const Key('welcome-start')));
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();

    expect(locationOf(container), AzmRoutes.welcomePath);
    expect(find.byKey(const Key('welcome-error')), findsOneWidget);
    expect(find.textContaining("You're offline"), findsOneWidget);
    expect(backend.hasCurrentSession, isFalse);
    expect(backend.consentedLegalDocumentVersionIds, isEmpty);

    // Retry once the network is back. RP1: the error banner can push the
    // button below a phone viewport at the reference type scale.
    await tester.ensureVisible(find.byKey(const Key('welcome-start')));
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.onboardingPath);
  });

  testWidgets('a consent write that fails is retried on the same guest', (
    tester,
  ) async {
    final backend = MockBackend()
      ..failNextWithKind(MockOperation.insertConsents, AzmErrorKind.network);
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpSignedOut(tester, container);
    await giveAllConsents(tester);

    await tester.ensureVisible(find.byKey(const Key('welcome-start')));
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.welcomePath);
    expect(backend.guestSignInCount, 1);
    expect(backend.consentedLegalDocumentVersionIds, isEmpty);

    await tester.ensureVisible(find.byKey(const Key('welcome-start')));
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(backend.guestSignInCount, 1, reason: 'no second guest');
    expect(backend.consentedLegalDocumentVersionIds, hasLength(4));
    expect(locationOf(container), AzmRoutes.onboardingPath);
  });

  testWidgets('the guest answers the questions; skipped ones write the '
      'defaults and a general goal', (tester) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpSignedOut(tester, container);
    await giveAllConsents(tester);
    await tester.ensureVisible(find.byKey(const Key('welcome-start')));
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();

    final form = container.read(onboardingFormControllerProvider);
    expect(form.shortened, isTrue);
    expect(form.fitnessLevel, isNull, reason: 'asked, as for an account');
    expect(form.trainingDaysPerWeek, guestDefaultTrainingDaysPerWeek);
    expect(
      form.preferredSessionDurationSeconds,
      guestDefaultSessionDurationSeconds,
    );
    // ONB2: the guest opens on the gender question (d002), with no 18+ or
    // consent step (both given on the welcome screen) and no back arrow.
    expect(find.text("What's your gender?"), findsOneWidget);
    expect(find.bySemanticsLabel('Question 1 of 7'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-back')), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);

    await skipGuestOnboardingQuestions(tester);
    expect(find.text('Your plan is ready!'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const Key('onboarding-guest-go-home')),
    );
    await tester.tap(find.byKey(const Key('onboarding-guest-go-home')));
    await tester.pumpAndSettle();

    final session = container.read(sessionControllerProvider);
    expect(session.isOnboarded, isTrue);
    expect(session.isGuest, isTrue);
    expect(
      session.profile?.trainingDaysPerWeek,
      guestDefaultTrainingDaysPerWeek,
    );
    expect(session.profile?.fitnessLevel, guestDefaultFitnessLevel);
    expect(locationOf(container), AzmRoutes.homePath);
    expect(backend.userGoalIds, <String>{
      'c0a10000-0000-4000-8000-000000000003',
    });
  });

  testWidgets('a returning user goes to sign-in and back', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpSignedOut(tester, container);

    await tester.ensureVisible(find.byKey(const Key('welcome-have-account')));
    await tester.tap(find.byKey(const Key('welcome-have-account')));
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.authPath);
    // Google stays hidden without a client ID.
    expect(find.byKey(const Key('auth-google')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('auth-start-as-guest')));
    await tester.tap(find.byKey(const Key('auth-start-as-guest')));
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.welcomePath);
  });

  testWidgets('a returning user signs in with Google when it is configured', (
    tester,
  ) async {
    final backend = MockBackend(googleEnabled: true);
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpSignedOut(tester, container);
    container.read(routerProvider).go(AzmRoutes.authPath);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('auth-google')));
    await tester.tap(find.byKey(const Key('auth-google')));
    await tester.pumpAndSettle();

    final session = container.read(sessionControllerProvider);
    expect(session.isSignedIn, isTrue);
    expect(session.isGuest, isFalse);
    // A first Google sign-in is a new user: onboarding comes next.
    expect(locationOf(container), AzmRoutes.onboardingPath);
  });
}
