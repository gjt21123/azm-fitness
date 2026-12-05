import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart'
    show bodyMetricsClockProvider;
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/presentation/reminder_screens.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../golden/dr9_content_golden_test.dart' show answerTo;
import '../../../support/fake_health_connect_port.dart';
import '../../../support/guest_test_support.dart';

/// ONB2 (PAR1 "Onboarding", D-054, D-056 Q1/Q12/Q13, D-057): the guest
/// answers the questions too, the defaults follow d010/d013, the plan step
/// takes PLN1's rule over the listed programmes with its loading, error,
/// empty and success states, START NOW offers notifications (d020/d021) and
/// opens Day 1 (d022), and Health Connect is offered over the body step
/// (d012).
void main() {
  late FakeReminderScheduler scheduler;
  late InMemoryBodyMetricsStore bodyStore;

  ProviderContainer containerWith(
    MockBackend backend, {
    Locale locale = AzmLocales.english,
    bool notificationsAllowed = true,
    FakeReminderScheduler? testScheduler,
    List<Override>? healthConnect,
  }) {
    scheduler =
        testScheduler ?? FakeReminderScheduler(enabled: notificationsAllowed);
    bodyStore = InMemoryBodyMetricsStore();
    final container = ProviderContainer(
      overrides: <Override>[
        if (healthConnect == null)
          appConfigProvider.overrideWithValue(
            const AppConfig(
              backendMode: BackendMode.mock,
              supabaseUrl: '',
              supabasePublishableKey: '',
            ),
          ),
        mockBackendProvider.overrideWithValue(backend),
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        reminderStoreProvider.overrideWithValue(InMemoryReminderStore()),
        reminderSchedulerProvider.overrideWithValue(scheduler),
        bodyMetricsStoreProvider.overrideWithValue(bodyStore),
        bodyMetricsClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 10, 29, 9),
        ),
        onboardingCurrentYearProvider.overrideWithValue(() => 2026),
        ...?healthConnect,
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<void> pumpGuest(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await container
        .read(sessionControllerProvider.notifier)
        .startAsGuest(
          locale: container.read(localeControllerProvider)!.languageCode,
          consentedKinds: LegalDocumentKind.values.toSet(),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapNext(WidgetTester tester) =>
      tapVisible(tester, find.byKey(const Key('onboarding-next')));

  /// The guest's seven questions: female, Abs, no goal, Beginner, no
  /// activity, 4 days, then "GET MY PLAN" with the rulers' values.
  Future<void> answerAsGuest(WidgetTester tester) async {
    await tapVisible(tester, find.byKey(const Key('onboarding-gender-female')));
    await tapNext(tester);
    await tapVisible(tester, find.text('Abs'));
    await tapNext(tester);
    await tapNext(tester); // The goal is optional.
    await tapVisible(tester, find.text('Beginner'));
    await tapNext(tester);
    await tapNext(tester); // Activity is optional.
    await tapNext(tester); // Weekly goal: 4 days.
    await tapNext(tester); // "GET MY PLAN", then "Generating the plan".
    await tester.pumpAndSettle();
  }

  /// A personal-plan template on the fixture "Home Start" release:
  /// beginner core, the pair the rule picks for Abs at beginner.
  List<ProgramListingRow> withTemplate() => <ProgramListingRow>[
    const ProgramListingRow(
      programId: 'c1000000-0000-4000-8000-0000000000aa',
      familyKey: 'personal-plan',
      level: 'beginner',
      personalLevel: 'beginner',
      personalFocus: 'core',
      publishedReleaseId: MockBackend.knownProgramReleaseId,
    ),
  ];

  group('guest questions (PAR1-Q1)', () {
    testWidgets('a guest answers seven questions, keeps the defaults 4 days '
        'and Sunday, and its rulers reach the body-metrics save path', (
      tester,
    ) async {
      final backend = MockBackend(onboarded: false);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);

      expect(locationOf(container), AzmRoutes.onboardingPath);
      expect(find.bySemanticsLabel('Question 1 of 7'), findsOneWidget);
      await answerAsGuest(tester);
      expect(find.text('Your plan is ready!'), findsOneWidget);

      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-go-home')),
      );
      expect(locationOf(container), AzmRoutes.homePath);

      final profile = container.read(sessionControllerProvider).profile!;
      expect(profile.isOnboarded, isTrue);
      expect(profile.trainingDaysPerWeek, 4);
      expect(profile.weekStartsOn, DateTime.sunday);
      // HC2-F05: through BodyMetricsWriter onto the device, which the Health
      // Connect trigger observes; never to the server (ADR-0008 §2).
      final device = container.read(bodyMetricsControllerProvider);
      expect(device.weightKg, onboardingDefaultWeightKg);
      expect(device.heightCm, onboardingDefaultHeightCm);
      expect(backend.bodyMeasurementWrites, isEmpty);
    });

    testWidgets('a guest has no 18+ or consent step and no back arrow on '
        'the first question (Arabic RTL)', (tester) async {
      final container = containerWith(
        MockBackend(onboarded: false),
        locale: AzmLocales.arabic,
      );
      addTearDown(container.dispose);
      await pumpGuest(tester, container);

      expect(find.text('ما جنسك؟'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('ما جنسك؟'))),
        TextDirection.rtl,
      );
      expect(find.byKey(const Key('onboarding-back')), findsNothing);
      final steps = container.read(onboardingFormControllerProvider).steps;
      expect(steps, isNot(contains(OnboardingStep.ageEligibility)));
      expect(steps, isNot(contains(OnboardingStep.consents)));
      expect(find.byType(CheckboxListTile), findsNothing);
    });
  });

  group('the suggested plan (PLN1-F03, RFC-0010 M.6)', () {
    testWidgets('no template listed: the full-body challenge, without '
        '"Customised for you", and START NOW opens its Day 1', (tester) async {
      final backend = MockBackend(onboarded: false);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await answerAsGuest(tester);

      expect(find.text('HOME START'), findsOneWidget);
      expect(find.byKey(const Key('onboarding-plan-badge')), findsNothing);

      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-continue')),
      );
      final preview = find.byType(WorkoutPreviewScreen);
      expect(preview, findsOneWidget);
      expect(
        tester.widget<WorkoutPreviewScreen>(preview).programDayId,
        'd1000000-0000-4000-8000-000000000001',
      );
      final enrollment = await backend.fetchActiveEnrollment(locale: 'en');
      expect(enrollment?.release.id, MockBackend.knownProgramReleaseId);
    });

    testWidgets('a matching template shows "Customised for you"', (
      tester,
    ) async {
      final backend = MockBackend(onboarded: false)
        ..programListingRows = withTemplate();
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await answerAsGuest(tester);

      expect(find.byKey(const Key('onboarding-plan-badge')), findsOneWidget);
      expect(find.text('Customised for you'), findsOneWidget);
      final suggestion = await container.read(
        onboardingPlanSuggestionProvider(
          OnboardingPlanInputs.of(
            container.read(onboardingFormControllerProvider),
          ),
        ).future,
      );
      expect(suggestion?.isPersonalised, isTrue);
      expect(suggestion?.match.selection.focus.wireValue, 'core');
    });

    testWidgets('the badge in Arabic RTL', (tester) async {
      final backend = MockBackend(onboarded: false)
        ..programListingRows = withTemplate();
      final container = containerWith(backend, locale: AzmLocales.arabic);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-gender-female')),
      );
      await tapNext(tester);
      await tapVisible(tester, find.text('البطن'));
      await tapNext(tester);
      await skipGuestOnboardingQuestions(tester);
      expect(find.text('مخصّصة لك'), findsOneWidget);
    });

    testWidgets('nothing listed: the starter copy, and START NOW lands on '
        'Home with no enrolment', (tester) async {
      final backend = MockBackend(onboarded: false)
        ..programListingRows = <ProgramListingRow>[];
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await skipGuestOnboardingQuestions(tester);

      expect(find.text('YOUR STARTER PLAN'), findsOneWidget);
      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-continue')),
      );
      expect(locationOf(container), AzmRoutes.homePath);
      expect(await backend.fetchActiveEnrollment(locale: 'en'), isNull);
    });

    testWidgets('a failed read shows the error with a retry that loads the '
        'plan', (tester) async {
      final backend = MockBackend(onboarded: false)
        ..failNextWithKind(
          MockOperation.fetchProgramListingRows,
          AzmErrorKind.network,
        );
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await skipGuestOnboardingQuestions(tester);

      expect(
        find.text(
          "We couldn't load your plan. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.byKey(const Key('onboarding-plan-retry')));
      expect(find.text('HOME START'), findsOneWidget);
    });

    testWidgets('an enrolment that fails opens the programme page instead', (
      tester,
    ) async {
      final backend = MockBackend(onboarded: false)
        ..failNextWithKind(MockOperation.enrollInProgram, AzmErrorKind.network);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await skipGuestOnboardingQuestions(tester);

      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-continue')),
      );
      final detail = find.byType(ProgramDetailScreen);
      expect(detail, findsOneWidget);
      expect(
        tester.widget<ProgramDetailScreen>(detail).programReleaseId,
        MockBackend.knownProgramReleaseId,
      );
    });

    test('the rule lowers the level for the lowest activity (PLN1 v1)', () {
      final backend = MockBackend(onboarded: false)
        ..programListingRows = <ProgramListingRow>[
          ...withTemplate(),
          const ProgramListingRow(
            programId: 'c1000000-0000-4000-8000-0000000000bb',
            familyKey: 'personal-plan',
            level: 'intermediate',
            personalLevel: 'intermediate',
            personalFocus: 'core',
            publishedReleaseId: MockBackend.gatedProgramReleaseId,
          ),
        ];
      final container = containerWith(backend);
      addTearDown(container.dispose);
      Future<OnboardingPlanSuggestion?> suggest(AzmActivityLevel? activity) =>
          container.read(
            onboardingPlanSuggestionProvider(
              OnboardingPlanInputs(
                fitnessLevel: FitnessLevel.intermediate,
                activityLevel: activity,
                focusAreas: const <AzmFocusArea>{AzmFocusArea.abs},
              ),
            ).future,
          );
      return Future.wait(<Future<void>>[
        suggest(null).then(
          (plan) => expect(plan?.release.id, MockBackend.gatedProgramReleaseId),
        ),
        suggest(AzmActivityLevel.sedentary).then(
          (plan) => expect(plan?.release.id, MockBackend.knownProgramReleaseId),
        ),
      ]);
    });
  });

  group('plan-ready action ownership', () {
    final guestStart = find.byKey(const Key('onboarding-guest-continue'));
    final guestHome = find.byKey(const Key('onboarding-guest-go-home'));

    Future<void> openGuestPlan(WidgetTester tester, ProviderContainer c) async {
      await pumpGuest(tester, c);
      await skipGuestOnboardingQuestions(tester);
      await tester.ensureVisible(guestStart);
      await tester.pumpAndSettle();
    }

    Future<void> expectSingleDayOne(
      WidgetTester tester,
      ProviderContainer c,
      _CountingPlanBackend backend,
    ) async {
      expect(backend.enrollments, hasLength(1));
      expect(backend.enrollments.single.created, isTrue);
      expect(backend.enrollments.single.enrollmentId, isNotEmpty);
      expect(find.byType(WorkoutPreviewScreen), findsOneWidget);
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(locationOf(c), AzmRoutes.homePath);
    }

    for (final taps in [1, 2]) {
      testWidgets('granted permission and $taps Start taps push Day 1 once', (
        tester,
      ) async {
        final backend = _CountingPlanBackend();
        final slow = _DelayedPermission(enabled: true);
        final c = containerWith(backend, testScheduler: slow);
        addTearDown(c.dispose);
        await openGuestPlan(tester, c);
        await tester.tap(guestStart);
        await tester.pump(const Duration(milliseconds: 50));
        if (taps == 2) await tester.tap(guestStart);
        slow.ready.complete();
        await tester.pumpAndSettle();
        expect(backend.completions, 1);
        expect(slow.requestCount, 0);
        await expectSingleDayOne(tester, c, backend);
      });
    }

    for (final locale in AzmLocales.supported) {
      testWidgets(
        '${locale.languageCode}: unknown permission, Start, Start and Home present one primer',
        (tester) async {
          final backend = _CountingPlanBackend();
          final slow = _DelayedPermission(enabled: false);
          final c = containerWith(backend, testScheduler: slow, locale: locale);
          addTearDown(c.dispose);
          await openGuestPlan(tester, c);
          await tester.tap(guestStart);
          await tester.pump(const Duration(milliseconds: 50));
          expect(
            find.bySemanticsLabel(
              AppL10n.of(tester.element(guestStart)).stateLoading,
            ),
            findsOneWidget,
          );
          await tester.tap(guestStart);
          await tester.tap(guestHome);
          expect(backend.completions, 0);
          slow.ready.complete();
          await tester.pumpAndSettle();
          expect(
            find.byType(ReminderPrimer, skipOffstage: false),
            findsOneWidget,
          );
          await tapVisible(
            tester,
            find.byKey(const Key('reminder-explain-enable')),
          );
          expect(slow.requestCount, 1);
          expect(backend.completions, 1);
          await expectSingleDayOne(tester, c, backend);
        },
      );
    }

    for (final locale in AzmLocales.supported) {
      testWidgets(
        '${locale.languageCode}: primer Retry twice completes Day 1 once',
        (tester) async {
          final backend = _CountingPlanBackend();
          final port = _PendingPrimerPermission();
          final c = containerWith(backend, testScheduler: port, locale: locale);
          addTearDown(c.dispose);
          await openGuestPlan(tester, c);
          await tester.tap(guestStart);
          await tester.pumpAndSettle();
          final allow = find.byKey(const Key('reminder-explain-enable'));
          await tester.ensureVisible(allow);
          await tester.tap(allow);
          await tester.pump();
          port.reply.completeError(StateError('synthetic OS failure'));
          await tester.pumpAndSettle();
          final error = find.byKey(const Key('reminder-explain-error'));
          final retry = find.text(
            AppL10n.of(tester.element(error)).actionRetry,
          );
          await tester.ensureVisible(retry);
          await tester.pumpAndSettle();
          port.reply = Completer<bool>();
          await tester.tap(retry);
          await tester.tap(retry);
          await tester.pump();
          expect(port.requestCount, 2, reason: 'failure plus one retry');
          expect(backend.completions, 0);
          port.reply.complete(true);
          await tester.pumpAndSettle();
          expect(port.requestCount, 2);
          expect(backend.completions, 1);
          await expectSingleDayOne(tester, c, backend);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Home first wins even before the disabled frame paints', (
      tester,
    ) async {
      final backend = _CountingPlanBackend()
        ..completionGate = Completer<void>();
      final slow = _DelayedPermission(enabled: false);
      final c = containerWith(backend, testScheduler: slow);
      addTearDown(c.dispose);
      await openGuestPlan(tester, c);
      await tester.tap(guestHome);
      await tester.tap(guestStart);
      await tester.tap(guestHome);
      await tester.pump(const Duration(milliseconds: 50));
      expect(backend.completions, 1);
      backend.completionGate!.complete();
      slow.ready.complete();
      await tester.pumpAndSettle();
      expect(locationOf(c), AzmRoutes.homePath);
      expect(find.byType(ReminderPrimer, skipOffstage: false), findsNothing);
      expect(slow.requestCount, 0);
      expect(backend.enrollments, isEmpty);
    });

    testWidgets('permanent account can retry once after recoverable failure', (
      tester,
    ) async {
      final backend = _CountingPlanBackend()
        ..failNextWithKind(
          MockOperation.completeOnboarding,
          AzmErrorKind.network,
        );
      final slow = _DelayedPermission(enabled: true);
      final c = containerWith(backend, testScheduler: slow);
      addTearDown(c.dispose);
      await c.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      await answerTo(tester, c, OnboardingStep.planReady);
      await tester.pumpAndSettle();
      final start = find.byKey(const Key('onboarding-continue'));
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(start);
      slow.ready.complete();
      await tester.pumpAndSettle();
      expect(c.read(onboardingFormControllerProvider).submitError, isNotNull);
      expect(backend.completions, 1);
      expect(backend.enrollments, isEmpty);
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(backend.completions, 2);
      await expectSingleDayOne(tester, c, backend);
    });

    testWidgets('leaving during the permission read does not submit', (
      tester,
    ) async {
      final backend = _CountingPlanBackend();
      final slow = _DelayedPermission(enabled: false);
      final c = containerWith(backend, testScheduler: slow);
      addTearDown(c.dispose);
      await openGuestPlan(tester, c);
      await tester.tap(guestStart);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox.shrink());
      slow.ready.complete();
      await tester.pumpAndSettle();
      expect(slow.requestCount, 0);
      expect(backend.completions, 0);
      expect(backend.enrollments, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('after the plan: notifications (d020/d021)', () {
    testWidgets('START NOW shows the primer while the OS was never asked; '
        '"Allow" asks the OS, then Day 1 opens', (tester) async {
      final container = containerWith(
        MockBackend(onboarded: false),
        notificationsAllowed: false,
      );
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await skipGuestOnboardingQuestions(tester);

      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-continue')),
      );
      expect(find.byType(ReminderPrimer), findsOneWidget);
      expect(scheduler.requestCount, 0, reason: 'never before the primer');

      await tapVisible(
        tester,
        find.byKey(const Key('reminder-explain-enable')),
      );
      await tester.pumpAndSettle();
      expect(scheduler.requestCount, 1);
      expect(find.byType(WorkoutPreviewScreen), findsOneWidget);
    });

    testWidgets('"Maybe later" goes on to Day 1 without asking the OS', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(onboarded: false),
        notificationsAllowed: false,
      );
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await skipGuestOnboardingQuestions(tester);

      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-continue')),
      );
      await tapVisible(
        tester,
        find.byKey(const Key('reminder-explain-not-now')),
      );
      expect(scheduler.requestCount, 0);
      expect(find.byType(WorkoutPreviewScreen), findsOneWidget);
    });

    testWidgets('no primer once notifications are allowed', (tester) async {
      final container = containerWith(MockBackend(onboarded: false));
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await skipGuestOnboardingQuestions(tester);

      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-continue')),
      );
      expect(find.byType(ReminderPrimer), findsNothing);
      expect(
        container.read(remindersControllerProvider).permission,
        ReminderPermission.granted,
      );
    });
  });

  group('Health Connect over the body step (d012)', () {
    testWidgets('offered once through the explanation, never by itself', (
      tester,
    ) async {
      final port = FakeHealthConnectPort();
      final container = containerWith(
        MockBackend(onboarded: false),
        healthConnect: healthConnectOverrides(
          port: port,
          store: InMemoryHealthConnectStore(),
        ),
      );
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      await container.read(healthConnectControllerProvider.notifier).start();

      for (var step = 0; step < 6; step++) {
        await tapVisible(tester, find.byKey(const Key('onboarding-skip')));
      }
      expect(
        find.byKey(const Key('health-connect-explanation')),
        findsOneWidget,
      );
      expect(port.requestCount, 0, reason: 'nothing before "Continue"');

      await tapVisible(tester, find.byKey(const Key('health-connect-not-now')));
      expect(find.text('GET MY PLAN'), findsOneWidget);

      // Back and forth again: not offered a second time.
      await tapVisible(tester, find.byKey(const Key('onboarding-back')));
      await tapNext(tester);
      expect(find.byKey(const Key('health-connect-explanation')), findsNothing);
    });

    testWidgets('not offered when the flag is off', (tester) async {
      final container = containerWith(MockBackend(onboarded: false));
      addTearDown(container.dispose);
      await pumpGuest(tester, container);
      for (var step = 0; step < 6; step++) {
        await tapVisible(tester, find.byKey(const Key('onboarding-skip')));
      }
      expect(find.text('GET MY PLAN'), findsOneWidget);
      expect(find.byKey(const Key('health-connect-explanation')), findsNothing);
    });
  });
}

class _DelayedPermission extends FakeReminderScheduler {
  _DelayedPermission({required super.enabled});

  final ready = Completer<void>();

  @override
  Future<bool> notificationsEnabled() async {
    await ready.future;
    return super.notificationsEnabled();
  }
}

class _CountingPlanBackend extends MockBackend {
  _CountingPlanBackend() : super(onboarded: false);

  int completions = 0;
  Completer<void>? completionGate;
  final enrollments = <EnrollInProgramResult>[];

  @override
  Future<Profile> completeOnboarding() async {
    completions++;
    await completionGate?.future;
    return super.completeOnboarding();
  }

  @override
  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  }) async {
    final result = await super.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: programReleaseId,
    );
    enrollments.add(result);
    return result;
  }
}

class _PendingPrimerPermission extends FakeReminderScheduler {
  Completer<bool> reply = Completer<bool>();

  @override
  Future<bool> requestPermission() async {
    requestCount++;
    enabled = await reply.future;
    return enabled;
  }
}
