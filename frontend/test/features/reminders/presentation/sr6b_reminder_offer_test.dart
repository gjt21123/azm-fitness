import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/reminder_triggers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/application/paywall_offer_controller.dart';
import 'package:azm_app/features/paywall/data/paywall_offer_store.dart';
import 'package:azm_app/features/reminders/application/reminder_offer_controller.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../support/reminder_test_support.dart';
import '../../../support/workout_test_harness.dart';

/// SR6b: RFC-0002 criterion 5 on the real summary, with SP1b-D01's order
/// (review > reminder offer > paywall offer) and the real gate wiring.
void main() {
  const reminderOffer = Key('reminder-offer');
  const paywallOffer = Key('paywall-offer-afterThirdWorkout');
  const explainStub = Key('explain-stub');

  /// The app installs the reminder triggers from the router provider; the
  /// harness has no router, so the tests install them the same way.
  final triggers = Provider<void>(watchReminderTriggers);

  late WorkoutHarness h;
  late InMemoryReminderStore reminderStore;
  late FakeReminderScheduler scheduler;
  late InMemoryPaywallOfferStore paywallOffers;

  List<Override> overrides() {
    ensureTimeZones();
    return <Override>[
      reminderStoreProvider.overrideWithValue(reminderStore),
      reminderSchedulerProvider.overrideWithValue(scheduler),
      reminderNowProvider.overrideWithValue(() => reminderTestNow),
      reminderWallClockProvider.overrideWithValue(TzWallClock('Asia/Riyadh')),
      paywallOfferStoreProvider.overrideWithValue(paywallOffers),
    ];
  }

  setUp(() async {
    reminderStore = InMemoryReminderStore();
    scheduler = FakeReminderScheduler();
    paywallOffers = InMemoryPaywallOfferStore();
    h = WorkoutHarness(overrides: overrides());
    await h.container.read(sessionControllerProvider.notifier).signIn();
  });
  tearDown(() async {
    await h.settle();
    h.dispose();
  });

  Widget host(ProviderContainer container, {Locale? locale}) {
    final router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (context, state) => const WorkoutSummaryScreen(),
        ),
        GoRoute(
          path:
              '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderExplainPath}',
          builder: (context, state) => const Scaffold(key: explainStub),
        ),
        GoRoute(
          path: AzmRoutes.homePath,
          builder: (context, state) => const Scaffold(),
        ),
      ],
    );
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        locale: locale ?? AzmLocales.english,
        supportedLocales: AzmLocales.supported,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
  }

  Future<void> start() async {
    // Read inside the test body: futures started in `setUp` would run in
    // another zone than the widget tester's fake-async one.
    h.container.read(triggers);
    if (h.workout != null) await h.controller.dismiss();
    final enrollment = await h.enroll();
    await h.controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      release: await h.release(MockBackend.workoutReleaseOneId),
      contentLocale: 'en',
    );
  }

  Future<void> showSummary(WidgetTester tester, {Locale? locale}) async {
    // FB2a: "How did that feel?" sits above the offer, so the summary is
    // pumped on a surface tall enough for the offer to be built.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(host(h.container, locale: locale));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-summary')), findsOneWidget);
  }

  /// Completes day one to a server-confirmed result and shows its summary.
  Future<void> complete(WidgetTester tester, {Locale? locale}) async {
    await start();
    for (var i = 0; i < 60; i++) {
      h.tick();
    }
    await h.settle();
    expect(h.workout!.phase, WorkoutPhase.completed);
    expect(h.workout!.syncState, WorkoutSyncState.synced);
    await showSummary(tester, locale: locale);
  }

  Future<void> scrollTo(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
  }

  ReminderDocument stored() =>
      decodeReminderDocument(reminderStore.raw).document;

  testWidgets('from the second confirmed completed workout, once per install', (
    tester,
  ) async {
    await complete(tester);
    expect(h.reviewGate.requestCount, 1, reason: 'the review takes #1');
    expect(find.byKey(reminderOffer), findsNothing);

    await complete(tester);
    expect(find.byKey(reminderOffer), findsOneWidget);
    expect(find.byKey(paywallOffer), findsNothing, reason: 'one per summary');
    expect(stored().offerShown, isTrue, reason: 'marked when it appears');
    expect(stored().completedWorkouts, 2);

    // #3: the reminder offer is spent, so the paywall offer (rule 3) gets
    // the summary it deferred to.
    await complete(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(find.byKey(paywallOffer), findsOneWidget);

    await complete(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(stored().completedWorkouts, 4);
  });

  testWidgets('"Not now" closes it and it never comes back, even after a '
      'restart', (tester) async {
    await complete(tester);
    await complete(tester);
    await scrollTo(tester, reminderOffer);
    expect(find.text('A reminder for your next workout'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reminder-offer-dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(reminderOffer), findsNothing);
    expect(find.byKey(const Key('workout-summary')), findsOneWidget);

    // The app restarts over the same device store.
    await h.controller.dismiss();
    await tester.pumpWidget(const SizedBox.shrink());
    final previous = h;
    h = WorkoutHarness.restarted(previous);
    previous.dispose();
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await complete(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(scheduler.requestCount, 0, reason: 'never prompts by itself');
  });

  testWidgets('"Pick a time" leaves the summary for the explanation', (
    tester,
  ) async {
    await complete(tester);
    await complete(tester);
    await scrollTo(tester, reminderOffer);
    await tester.tap(find.byKey(const Key('reminder-offer-pick-time')));
    await tester.pumpAndSettle();
    expect(find.byKey(explainStub), findsOneWidget);
    expect(h.workout, isNull, reason: 'the confirmed workout is closed');
    expect(h.container.read(reminderOfferControllerProvider), isNull);
    expect(scheduler.requestCount, 0, reason: 'the OS asks only from ONB-13');
  });

  testWidgets('an abandoned workout never counts and never shows it', (
    tester,
  ) async {
    await complete(tester);
    await start();
    h.tick();
    await h.controller.abandon();
    await h.settle();
    expect(h.workout!.phase, WorkoutPhase.abandoned);
    await showSummary(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(stored().completedWorkouts, 1);
    expect(stored().offerShown, isFalse);

    await complete(tester);
    expect(find.byKey(reminderOffer), findsOneWidget);
  });

  testWidgets('the review keeps its summary; the offer waits for the next', (
    tester,
  ) async {
    // Two confirmed workouts whose summaries were never shown (the app was
    // killed): the review has not asked when the third summary appears.
    for (var i = 0; i < 2; i++) {
      await start();
      for (var t = 0; t < 60; t++) {
        h.tick();
      }
      await h.settle();
    }
    await complete(tester);
    expect(h.reviewGate.requestCount, 1);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(stored().offerShown, isFalse);

    await complete(tester);
    expect(find.byKey(reminderOffer), findsOneWidget);
    expect(find.byKey(paywallOffer), findsNothing);
  });

  testWidgets('someone who already has a reminder gets no offer', (
    tester,
  ) async {
    reminderStore.raw = storedReminders(<Reminder>[
      Reminder(id: 'r1', minuteOfDay: 18 * 60, weekdays: <int>[1, 3, 5]),
    ]);
    await complete(tester);
    await complete(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(stored().offerShown, isFalse);
  });

  testWidgets('an unreadable reminder store fails closed', (tester) async {
    reminderStore.raw = '{"version": 1, "reminders": "broken"}';
    await complete(tester);
    await complete(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    expect(reminderStore.raw, '{"version": 1, "reminders": "broken"}');
  });

  testWidgets('a "shown" flag that cannot be saved means no offer', (
    tester,
  ) async {
    await complete(tester);
    reminderStore.failure = StateError('disk full');
    await complete(tester);
    expect(find.byKey(reminderOffer), findsNothing);
    // The paywall offer still waits for #3 (rule 3), unaffected.
    expect(find.byKey(paywallOffer), findsNothing);
  });

  testWidgets('Arabic RTL: the card reads right to left', (tester) async {
    await complete(tester, locale: AzmLocales.arabic);
    await complete(tester, locale: AzmLocales.arabic);
    await scrollTo(tester, reminderOffer);
    expect(find.text('تذكير بتمرينك القادم'), findsOneWidget);
    expect(find.text('تحديد الوقت'), findsOneWidget);
    final card = tester.getRect(find.byKey(reminderOffer));
    final icon = tester.getRect(
      find.descendant(
        of: find.byKey(reminderOffer),
        matching: find.byIcon(Icons.notifications_active_outlined),
      ),
    );
    expect(icon.center.dx, greaterThan(card.center.dx), reason: 'RTL start');
    expect(
      tester.getSize(find.byKey(const Key('reminder-offer-dismiss'))).height,
      greaterThanOrEqualTo(48),
    );
  });

  test('the paywall gate is the reminder offer controller', () {
    expect(
      h.container.read(postWorkoutReminderOfferGateProvider),
      same(h.container.read(reminderOfferControllerProvider.notifier)),
    );
  });
}
