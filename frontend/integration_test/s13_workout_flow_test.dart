import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart' show setStepper;

/// S13 on the `azm_api35` emulator: the real app, the real SharedPreferences
/// store and the real clock, against the contract mocks (the only backend a
/// mock build can sign into on a device, since the confirmation token is
/// test-only and the deep-link source is inert on mocks).
///
/// The pauses are for the host to take screenshots; they are not waits the
/// flow needs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const dayOne = 'd1000000-0000-4000-8000-000000000001';
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const hold = Duration(seconds: 4);

  testWidgets('program schedule and workout player on the device', (
    tester,
  ) async {
    const store = SharedPreferencesWorkoutSessionStore();
    await store.clear();

    final backend = MockBackend();
    final container = ProviderContainer(
      overrides: <Override>[
        // SR1: written before the "get ready" countdown; its timings start on
        // the first set (sr1_get_ready_test.dart covers the countdown).
        getReadySecondsProvider.overrideWithValue(0),
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        // No `todayProvider` pin: since S18 the mock stamps `started_on`
        // with its own (real) clock, so a pin to the old fixture date made
        // day 1 "upcoming" and Home never showed today's workout (the s13
        // failure SF3b recorded). Both now read the device's date.
        mockBackendProvider.overrideWithValue(backend),
      ],
    );
    addTearDown(container.dispose);

    String location() => container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .toString();

    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();
    await container.read(activeWorkoutControllerProvider.notifier).restore();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    // UI-04, no enrollment, Arabic RTL: SF2 (DEF-14) shows the suggested
    // program instead of "no program yet".
    await _revealSuggested(tester);
    expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byKey(const Key('home')))),
      TextDirection.rtl,
    );
    await tester.pump(hold);

    // UI-07/08: browse, enroll.
    container.read(routerProvider).go(AzmRoutes.programsPath);
    await tester.pumpAndSettle();
    expect(find.text('بداية من المنزل'), findsOneWidget);
    await tester.pump(hold);
    await tester.tap(find.text('بداية من المنزل'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('program-enroll')));
    await tester.pumpAndSettle();
    // RP2 (d097): "Go" enrols and opens day 1.
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);

    // UI-09: the schedule, day 1 today (the plan's day circle names it).
    container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('program-schedule')), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            (widget.properties.label?.startsWith('الأسبوع 1 · اليوم 1') ??
                false),
      ),
      findsOneWidget,
    );
    await tester.pump(hold);

    // UI-04 with today's workout.
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    await tester.pump(hold);

    // UI-10: preview of the richer day, offline start.
    container.read(routerProvider).go('${AzmRoutes.workoutPath}?day=$dayTwo');
    await tester.pumpAndSettle();
    expect(find.text('اليوم 2'), findsOneWidget);
    await tester.pump(hold);
    backend.failNextWithKind(MockOperation.startWorkout, AzmErrorKind.network);
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    // UI-11 offline, Arabic.
    expect(find.byKey(const Key('workout-player')), findsOneWidget);
    expect(find.byKey(const Key('player-offline')), findsOneWidget);
    expect(find.text('سكوات بوزن الجسم'), findsOneWidget);
    await tester.pump(hold);
    await tester.tap(find.text('أعد المزامنة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-offline')), findsNothing);

    // Switch to English LTR while the timed warm-up runs on the real clock.
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await tester.pumpAndSettle();
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('workout-player'))),
      ),
      TextDirection.ltr,
    );
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    await tester.pump(hold);

    // Pause, then resume; the countdown must not move while paused.
    await tester.tap(find.byKey(const Key('player-pause-resume')));
    await tester.pumpAndSettle();
    final pausedAt = container.read(activeWorkoutControllerProvider)!;
    await tester.pump(const Duration(seconds: 3));
    expect(
      container.read(activeWorkoutControllerProvider)!.activeSeconds,
      pausedAt.activeSeconds,
    );
    await tester.pump(hold);
    await tester.tap(find.byKey(const Key('player-resume')));
    await tester.pumpAndSettle();

    // Let the 60-second warm-up finish on the real monotonic clock.
    await tester.pump(const Duration(seconds: 62));
    await tester.pumpAndSettle();
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('Set 1/2'), findsOneWidget);

    // Log a set with load, rest, skip rest, then "Skip" the exercise (RP3:
    // the reference player skips exercises, not sets; it asks first because
    // set 1 is logged).
    await setStepper(tester, 'player-primary', 10);
    await setStepper(tester, 'player-load', 5);
    await tester.tap(find.byKey(const Key('player-log-set')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-rest')), findsOneWidget);
    await tester.pump(hold);
    await tester.tap(find.byKey(const Key('player-skip-rest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-skip-exercise')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    final logged = container.read(activeWorkoutControllerProvider)!;
    expect(logged.session.setLogs, hasLength(3));
    expect(logged.session.pendingSetLogs, isEmpty);

    // Persistence through the real plugin: a fresh controller over the same
    // SharedPreferences store restores the session paused, with its ids.
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final second = ProviderContainer(
      overrides: <Override>[
        // SR1: written before the "get ready" countdown; its timings start on
        // the first set (sr1_get_ready_test.dart covers the countdown).
        getReadySecondsProvider.overrideWithValue(0),
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
      ],
    );
    await second.read(activeWorkoutControllerProvider.notifier).restore();
    final restored = second.read(activeWorkoutControllerProvider)!;
    expect(restored.phase, WorkoutPhase.paused);
    expect(restored.session.clientSessionId, logged.session.clientSessionId);
    expect(restored.session.setLogs, hasLength(3));
    expect(restored.session.stepIndex, logged.session.stepIndex);
    second.dispose();

    // UI-12: end early, synced summary, dismiss.
    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    // RP3b (p102): the light overlay first; "Do it later" opens the reasons.
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    // FB2a: the optional quit-reason sheet (RFC-0004 §D.2); skip it.
    await tester.ensureVisible(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    expect(
      location(),
      '${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}',
    );
    expect(find.text('Workout ended early'), findsOneWidget);
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    await tester.pump(hold);
    await tester.tap(find.byKey(const Key('summary-done')));
    await tester.pumpAndSettle();
    expect(location(), AzmRoutes.homePath);
    expect(await store.load(), isNull);

    // Day 1 completes on its own: one 60-second warm-up, then the summary
    // with server totals and the completed day on Home.
    container.read(routerProvider).go('${AzmRoutes.workoutPath}?day=$dayOne');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 62));
    await tester.pumpAndSettle();
    expect(find.text("Nice, you've completed the workout!"), findsOneWidget);
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('1 set completed'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('1 set completed'), findsOneWidget);
    await tester.pump(hold);
    await tester.tap(find.byKey(const Key('summary-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-today-done')), findsOneWidget);
    await tester.pump(hold);
  });
}

/// DR4 (D-060 Q8): the suggested programme now follows body focus, below
/// the first screen; scroll Home's lazy list until it is built.
Future<void> _revealSuggested(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('home-suggested-program')),
    300,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('home')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}
