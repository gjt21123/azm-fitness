import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/application/paywall_offer_controller.dart';
import 'package:azm_app/features/paywall/data/paywall_offer_store.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/guest_test_support.dart';
import '../../support/workout_test_harness.dart';

/// A reminder offer that takes the summaries a test names (SP1b-D01; SR6
/// replaces [NoReminderOfferGate] with the real one).
class _FakeReminderGate implements PostWorkoutReminderOfferGate {
  final Set<int> claimedCalls = <int>{};
  int calls = 0;

  @override
  Future<bool> claimsSummary(String clientSessionId) async =>
      claimedCalls.contains(++calls);
}

/// A mock whose history holds [completed] completed sessions, for the
/// onboarding tests, where no workout can run before onboarding ends.
class _HistoryBackend extends MockBackend {
  _HistoryBackend({required this.completed}) : super(onboarded: false);

  final int completed;

  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() async =>
      <WorkoutSessionSummary>[
        for (var i = 0; i < completed; i++)
          WorkoutSessionSummary(
            id: 'history-$i',
            clientSessionId: 'history-client-$i',
            planDayId: Fixture.dayOne,
            status: WorkoutSessionStatus.completed,
            startedAt: DateTime.utc(2026, 8, 1 + i),
          ),
      ];
}

/// SP1b: ADR-0009 §5 rules 3 and 4 (the soft offers), the free-access
/// switch, and `ENTITLEMENT_REQUIRED` in the player.
void main() {
  const workoutOffer = Key('paywall-offer-afterThirdWorkout');
  const welcomeOffer = Key('paywall-offer-onboardingEnd');

  group('rule 3: after the third completed workout', () {
    late WorkoutHarness h;
    late InMemoryPaywallOfferStore offers;
    late _FakeReminderGate reminder;

    WorkoutHarness harness({WorkoutHarness? previous}) => previous == null
        ? WorkoutHarness(
            overrides: <Override>[
              paywallOfferStoreProvider.overrideWithValue(offers),
              postWorkoutReminderOfferGateProvider.overrideWithValue(reminder),
            ],
          )
        : WorkoutHarness.restarted(previous);

    setUp(() async {
      offers = InMemoryPaywallOfferStore();
      reminder = _FakeReminderGate();
      h = harness();
      await h.container.read(sessionControllerProvider.notifier).signIn();
    });
    tearDown(() async {
      await h.settle();
      h.dispose();
    });

    /// FB2a: "How did that feel?" sits above the offer, so the summary is
    /// pumped on a surface tall enough for the offer to be built.
    Future<void> pumpHost(WidgetTester tester, Widget widget) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(widget);
    }

    Widget host(ProviderContainer container, {Locale? locale}) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale ?? AzmLocales.english,
          supportedLocales: AzmLocales.supported,
          localizationsDelegates: const <LocalizationsDelegate<Object>>[
            AppL10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const WorkoutSummaryScreen(),
        ),
      );
    }

    /// Completes day one to a server-confirmed result, then optionally shows
    /// its summary (a summary not shown is a workout whose summary the user
    /// never reached, e.g. the app was killed).
    Future<void> complete(
      WidgetTester tester, {
      bool showSummary = true,
    }) async {
      if (h.workout != null) await h.controller.dismiss();
      final enrollment = await h.enroll();
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        release: await h.release(MockBackend.workoutReleaseOneId),
        contentLocale: 'en',
      );
      for (var i = 0; i < 60; i++) {
        h.tick();
      }
      await h.settle();
      expect(h.workout!.phase, WorkoutPhase.completed);
      expect(h.workout!.syncState, WorkoutSyncState.synced);
      if (!showSummary) return;
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpHost(tester, host(h.container));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-summary')), findsOneWidget);
    }

    String userId() =>
        h.container.read(sessionControllerProvider).profile!.userId;

    Future<void> showOffer(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(workoutOffer));
      await tester.pumpAndSettle();
    }

    testWidgets('appears after the third completed workout only, once', (
      tester,
    ) async {
      await complete(tester);
      expect(h.reviewGate.requestCount, 1, reason: 'the review takes #1');
      expect(find.byKey(workoutOffer), findsNothing);

      await complete(tester);
      expect(find.byKey(workoutOffer), findsNothing, reason: 'only 2 done');

      await complete(tester);
      expect(find.byKey(workoutOffer), findsOneWidget);
      expect(
        offers.shown(PaywallOfferKind.afterThirdWorkout, userId()),
        isTrue,
      );
      // Soft: no price on the card, and it names the store's plans only
      // through the paywall it opens.
      expect(find.textContaining('SAR'), findsNothing);

      await complete(tester);
      expect(find.byKey(workoutOffer), findsNothing, reason: 'at most once');
    });

    testWidgets('"Not now" closes it; "see plans" opens the paywall', (
      tester,
    ) async {
      for (var i = 0; i < 3; i++) {
        await complete(tester);
      }
      await showOffer(tester);
      await tester.tap(find.byKey(const Key('paywall-offer-see-plans')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall')), findsOneWidget);
      await tester.tap(find.byKey(const Key('paywall-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall')), findsNothing);
      expect(find.byKey(workoutOffer), findsNothing);

      // A fresh account in the same state: "Not now".
      h.container.read(paywallOfferControllerProvider.notifier).dismiss();
      offers = InMemoryPaywallOfferStore();
      await h.settle();
      h.dispose();
      h = harness();
      await h.container.read(sessionControllerProvider.notifier).signIn();
      for (var i = 0; i < 3; i++) {
        await complete(tester);
      }
      await showOffer(tester);
      await tester.tap(find.byKey(const Key('paywall-offer-dismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(workoutOffer), findsNothing);
      expect(find.byKey(const Key('paywall')), findsNothing);
    });

    testWidgets('survives a restart as "already shown"', (tester) async {
      for (var i = 0; i < 3; i++) {
        await complete(tester);
      }
      expect(find.byKey(workoutOffer), findsOneWidget);

      // The app restarts: a new container over the same backend and the
      // same persisted offer store.
      await h.controller.dismiss();
      await tester.pumpWidget(const SizedBox.shrink());
      final previous = h;
      h = harness(previous: previous);
      previous.dispose();
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await complete(tester);
      expect(find.byKey(workoutOffer), findsNothing);
    });

    testWidgets('is absent while a founders\' grant is active', (tester) async {
      h.backend.premiumGrants = <PremiumGrant>[
        PremiumGrant(
          sourceType: 'promotion',
          sourceReference: 'founders-v1:mock',
          validFrom: DateTime.utc(2026),
          validUntil: DateTime.utc(2100),
        ),
      ];
      for (var i = 0; i < 4; i++) {
        await complete(tester);
        expect(find.byKey(workoutOffer), findsNothing);
      }
      expect(
        offers.shown(PaywallOfferKind.afterThirdWorkout, userId()),
        isFalse,
        reason: 'not spent while the grant holds',
      );
    });

    testWidgets('is absent while a free-access promotion is active', (
      tester,
    ) async {
      h.backend.freeAccessUntil = DateTime.now().toUtc().add(
        const Duration(days: 30),
      );
      for (var i = 0; i < 3; i++) {
        await complete(tester);
      }
      expect(find.byKey(workoutOffer), findsNothing);
    });

    testWidgets('SP1b-D01: the review keeps the summary; the offer waits '
        'for the next one', (tester) async {
      // Two workouts whose summaries were never shown: the review has not
      // asked yet when the third summary appears.
      await complete(tester, showSummary: false);
      await complete(tester, showSummary: false);
      await complete(tester);
      expect(h.reviewGate.requestCount, 1);
      expect(find.byKey(workoutOffer), findsNothing);

      await complete(tester);
      expect(find.byKey(workoutOffer), findsOneWidget);
      expect(h.reviewGate.requestCount, 1);
    });

    testWidgets('SP1b-D01: the reminder offer keeps the summary; the offer '
        'waits for the next one', (tester) async {
      await complete(tester); // review
      await complete(tester);
      // The reminder gate is asked from the second summary on; it takes
      // the third.
      reminder.claimedCalls.add(2);
      await complete(tester);
      expect(find.byKey(workoutOffer), findsNothing);

      await complete(tester);
      expect(find.byKey(workoutOffer), findsOneWidget);
    });

    testWidgets('renders in Arabic RTL', (tester) async {
      for (var i = 0; i < 3; i++) {
        await complete(tester);
      }
      await pumpHost(tester, host(h.container, locale: AzmLocales.arabic));
      await tester.pumpAndSettle();
      expect(find.byKey(workoutOffer), findsOneWidget);
      expect(find.text('أنهيت ثلاثة تمارين'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byKey(workoutOffer))),
        TextDirection.rtl,
      );
    });
  });

  group('rule 4: at the end of onboarding', () {
    late InMemoryPaywallOfferStore offers;

    setUp(() => offers = InMemoryPaywallOfferStore());

    ProviderContainer containerWith(MockBackend backend) {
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
          paywallOfferStoreProvider.overrideWithValue(offers),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
          reminderStoreProvider.overrideWithValue(InMemoryReminderStore()),
          reminderSchedulerProvider.overrideWithValue(
            FakeReminderScheduler(enabled: true),
          ),
        ],
      );
      container
          .read(localeControllerProvider.notifier)
          .select(AzmLocales.english);
      return container;
    }

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> tapNext(WidgetTester tester) =>
        tapVisible(tester, find.byKey(const Key('onboarding-next')));

    Future<void> pumpApp(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
    }

    /// The full stepper, as `onboarding_screen_test.dart` walks it (RP5),
    /// closed with "Go to homepage" so it ends on Home, where the offer
    /// shows.
    Future<void> onboard(WidgetTester tester) async {
      await tapVisible(tester, find.text('Yes'));
      await tapNext(tester);
      await tapVisible(tester, find.byKey(const Key('onboarding-gender-male')));
      await tapNext(tester);
      await tapNext(tester); // Focus areas are optional.
      await tapVisible(tester, find.text('Fat loss'));
      await tapNext(tester);
      await tapVisible(tester, find.text('Beginner'));
      await tapNext(tester);
      await tapNext(tester); // Activity is optional.
      await tapNext(tester); // Weekly goal keeps its 4 days.
      for (final title in <String>[
        'Terms of use',
        'Privacy policy',
        'Health notice',
      ]) {
        await tapVisible(tester, find.widgetWithText(CheckboxListTile, title));
      }
      await tapNext(tester);
      await tapNext(tester); // "GET MY PLAN", then "Generating the plan".
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('onboarding-go-home')));
    }

    String location(ProviderContainer container) => container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;

    testWidgets('a fresh guest never sees it (rule 1)', (tester) async {
      final container = containerWith(MockBackend(onboarded: false));
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).restore();
      await pumpApp(tester, container);

      for (final kind in <String>[
        'ageEligibility',
        'healthNotice',
        'terms',
        'privacy',
      ]) {
        await tapVisible(tester, find.byKey(Key('welcome-consent-$kind')));
      }
      await tapVisible(tester, find.byKey(const Key('welcome-start')));
      await skipGuestOnboardingQuestions(tester);
      await tapVisible(
        tester,
        find.byKey(const Key('onboarding-guest-go-home')),
      );

      expect(location(container), AzmRoutes.homePath);
      expect(container.read(sessionControllerProvider).isGuest, isTrue);
      expect(find.byKey(welcomeOffer), findsNothing);
      expect(find.byKey(const Key('paywall')), findsNothing);
    });

    testWidgets('a new account with no completed workout does not see it', (
      tester,
    ) async {
      final container = containerWith(_HistoryBackend(completed: 0));
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      await onboard(tester);

      expect(location(container), AzmRoutes.homePath);
      expect(find.byKey(welcomeOffer), findsNothing);
    });

    testWidgets('a returning user sees it once, and can close it', (
      tester,
    ) async {
      final container = containerWith(_HistoryBackend(completed: 1));
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      await onboard(tester);

      expect(location(container), AzmRoutes.homePath);
      expect(find.byKey(welcomeOffer), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      final userId = container.read(sessionControllerProvider).profile!.userId;
      expect(offers.shown(PaywallOfferKind.onboardingEnd, userId), isTrue);

      await tapVisible(tester, find.byKey(const Key('paywall-offer-dismiss')));
      expect(find.byKey(welcomeOffer), findsNothing);

      // A second "end of onboarding" never offers again.
      await container
          .read(paywallOfferControllerProvider.notifier)
          .onOnboardingFinished();
      await tester.pumpAndSettle();
      expect(find.byKey(welcomeOffer), findsNothing);
    });

    testWidgets('a returning founder does not see it', (tester) async {
      final backend = _HistoryBackend(completed: 5)
        ..premiumGrants = <PremiumGrant>[
          PremiumGrant(
            sourceType: 'promotion',
            sourceReference: 'founders-v1:mock',
            validFrom: DateTime.utc(2026),
            validUntil: DateTime.utc(2100),
          ),
        ];
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      await onboard(tester);

      expect(location(container), AzmRoutes.homePath);
      expect(find.byKey(welcomeOffer), findsNothing);
    });
  });

  group('free access and ENTITLEMENT_REQUIRED', () {
    late WorkoutHarness h;

    setUp(() => h = WorkoutHarness());
    tearDown(() => h.dispose());

    Future<void> pumpApp(WidgetTester tester) async {
      h.container
          .read(localeControllerProvider.notifier)
          .select(AzmLocales.english);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a free-access promotion unlocks a Premium programme', (
      tester,
    ) async {
      h.backend.freeAccessUntil = DateTime.now().toUtc().add(
        const Duration(days: 30),
      );
      await pumpApp(tester);
      h.container
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.gatedProgramReleaseId));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('program-paywall')), findsNothing);
      expect(find.byKey(const Key('program-enroll')), findsOneWidget);
    });

    testWidgets('an expired promotion locks it again', (tester) async {
      h.backend.freeAccessUntil = DateTime.utc(2026);
      await pumpApp(tester);
      h.container
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.gatedProgramReleaseId));
      await tester.pumpAndSettle();

      // SF2c: the action is a pinned footer, visible without a scroll.
      expect(find.byKey(const Key('program-paywall')), findsOneWidget);
    });

    testWidgets('ENTITLEMENT_REQUIRED from start_workout opens the paywall', (
      tester,
    ) async {
      await h.enroll();
      await pumpApp(tester);
      h.backend.failNext(
        MockOperation.startWorkout,
        AzmErrorCode.entitlementRequired,
      );
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();

      // The paywall opens by itself, instead of the generic error.
      expect(find.byKey(const Key('paywall')), findsOneWidget);
      await tester.tap(find.byKey(const Key('paywall-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall')), findsNothing);

      expect(find.byKey(const Key('player-start-entitlement')), findsOneWidget);
      expect(find.byKey(const Key('player-start-refused')), findsNothing);
      expect(
        find.text(
          "This workout is part of Premium, so it can't be saved without "
          'it. See the plans, or discard it.',
        ),
        findsOneWidget,
      );

      // It does not reopen by itself, but the notice reopens it.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall')), findsNothing);
      await tester.tap(find.byKey(const Key('notice-secondary-action')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall')), findsOneWidget);

      // The player's ticker must stop before the binding checks for timers.
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  });
}
