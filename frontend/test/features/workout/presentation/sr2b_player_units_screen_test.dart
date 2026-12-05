import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// The contract mock, plus a record of every set `record_set_logs` received.
class _RecordingBackend extends MockBackend {
  _RecordingBackend({super.clock});

  final List<SetLogInput> received = <SetLogInput>[];

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) {
    received.addAll(sets);
    return super.recordSetLogs(clientSessionId: clientSessionId, sets: sets);
  }
}

/// SR2b (gap G-23, player half) through the real router and the contract
/// mocks: the load stepper counts in the profile's unit, the set is recorded
/// in kg, and the logged-set line and the summary show the user's unit — in
/// English LTR and Arabic RTL, imperial and metric.
void main() {
  late WorkoutHarness h;
  late _RecordingBackend backend;

  setUp(() {
    final clock = ManualWorkoutClock();
    backend = _RecordingBackend(clock: clock.now);
    h = WorkoutHarness(backend: backend, clock: clock);
  });
  tearDown(() => h.dispose());

  /// The profile's `unit_system` the way Settings writes it.
  Future<void> setUnitSystem(UnitSystem unitSystem) async {
    final profile = (await h.backend.fetchProfile())!;
    await h.backend.upsertProfilePreferences(
      locale: profile.locale,
      timezone: profile.timezone,
      unitSystem: unitSystem,
      fitnessLevel: profile.fitnessLevel ?? FitnessLevel.beginner,
      trainingDaysPerWeek: profile.trainingDaysPerWeek ?? 3,
      preferredSessionDurationSeconds:
          profile.preferredSessionDurationSeconds ?? 1800,
    );
    await h.container.read(sessionControllerProvider.notifier).refreshProfile();
  }

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale,
    UnitSystem unitSystem,
  ) async {
    // The push-up/squat day-2 workout this test used before SF3-A3 is
    // bodyweight and no longer shows a load stepper at all; `dumbbell-upper`
    // is the one free listing the mock gives a genuinely loaded exercise
    // (`MockBackend._freeWorkoutRelease`), so it needs its own Premium grant.
    h.backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'sr2b-test',
        validFrom: h.clock.now().subtract(const Duration(days: 1)),
      ),
    ];
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await setUnitSystem(unitSystem);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  /// The loaded free workout started from its preview: its single item (8-12
  /// reps, with a load stepper) is on screen immediately, with no warm-up to
  /// run out first.
  Future<void> toLoadedSetOne(WidgetTester tester) async {
    h.container
        .read(routerProvider)
        .go(
          AzmRoutes.freeWorkoutPreviewLocation(
            FreeWorkoutFixtures.dumbbellUpperReleaseId,
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    expect(h.workout!.session.stepIndex, 0);
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-player')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await scrollTo(tester, target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  String loadText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('player-load-value'))).data!;

  Future<void> setLoad(WidgetTester tester, num target) async {
    for (var i = 0; i < 400; i++) {
      final current = num.parse(loadText(tester));
      if (current == target) return;
      final button = find.byKey(
        Key('player-load-${current < target ? 'increase' : 'decrease'}'),
      );
      await scrollTo(tester, button);
      await tester.tap(button);
      await tester.pump();
    }
    fail('the load stepper never reached $target');
  }

  /// Scrolls the result page until [finder] is built (RP3: the totals sit
  /// below the hero, the stats and the weight card).
  Future<void> showInSummary(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  /// Ends the workout early and lands on the summary.
  Future<void> endEarly(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    // RP3b (p102): the light overlay first.
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    // FB2a: the optional quit-reason sheet (RFC-0004 §D.2); skip it.
    await tester.ensureVisible(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    expect(
      h.container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString(),
      workoutSummaryLocation,
    );
  }

  testWidgets('imperial, English LTR: the stepper counts in lb, kg is stored '
      'and sent, the logged line and the summary show lb', (tester) async {
    await pumpApp(tester, AzmLocales.english, UnitSystem.imperial);
    await toLoadedSetOne(tester);

    expect(find.text('Load (lb)'), findsOneWidget);
    expect(find.text('Load (kg)'), findsNothing);
    expect(loadText(tester), '0');
    await setLoad(tester, 100);
    expect(loadText(tester), '100');
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('player-load-value'))),
      ),
      TextDirection.ltr,
    );

    await tapKey(tester, 'player-log-set');
    await h.settle();
    // Stored in the local session document, and sent, in kg.
    final log = h.workout!.session.setLogs.last;
    expect(log.reps, 8);
    expect(log.loadKg, 45.36);
    expect(backend.received.last.loadKg, 45.36);

    // RP3: the player no longer lists the logged sets (d034); the result
    // page shows the unit.

    await endEarly(tester);
    // 45.36 kg x 8 reps = 362.88 kg = 800 lb.
    await showInSummary(tester, find.text('800 lb total volume'));
    expect(find.text('800 lb total volume'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('summary-details')),
        matching: find.textContaining(' kg'),
      ),
      findsNothing,
    );
    h.dispose();
  });

  testWidgets('imperial, Arabic RTL: the same, in Arabic', (tester) async {
    await pumpApp(tester, AzmLocales.arabic, UnitSystem.imperial);
    await toLoadedSetOne(tester);

    expect(find.text('الحمل (رطل)'), findsOneWidget);
    expect(find.text('الحمل (كجم)'), findsNothing);
    await setLoad(tester, 100);
    expect(loadText(tester), '100');
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('player-load-value'))),
      ),
      TextDirection.rtl,
    );

    await tapKey(tester, 'player-log-set');
    await h.settle();
    expect(h.workout!.session.setLogs.last.loadKg, 45.36);
    expect(backend.received.last.loadKg, 45.36);

    await endEarly(tester);
    await showInSummary(tester, find.text('الحجم الكلي 800 رطل'));
    expect(find.text('الحجم الكلي 800 رطل'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('summary-details')),
        matching: find.textContaining('كجم'),
      ),
      findsNothing,
    );
    expect(
      Directionality.of(tester.element(find.text('الحجم الكلي 800 رطل'))),
      TextDirection.rtl,
    );
    h.dispose();
  });

  testWidgets('metric, English LTR: kg as before', (tester) async {
    await pumpApp(tester, AzmLocales.english, UnitSystem.metric);
    await toLoadedSetOne(tester);

    expect(find.text('Load (kg)'), findsOneWidget);
    expect(find.text('Load (lb)'), findsNothing);
    await setLoad(tester, 5);
    await tapKey(tester, 'player-log-set');
    await h.settle();
    expect(h.workout!.session.setLogs.last.loadKg, 5);
    expect(backend.received.last.loadKg, 5);

    await endEarly(tester);
    await showInSummary(tester, find.text('40 kg total volume'));
    expect(find.text('40 kg total volume'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('summary-details')),
        matching: find.textContaining(' lb'),
      ),
      findsNothing,
    );
    h.dispose();
  });

  testWidgets('metric, Arabic RTL: kg as before', (tester) async {
    await pumpApp(tester, AzmLocales.arabic, UnitSystem.metric);
    await toLoadedSetOne(tester);

    expect(find.text('الحمل (كجم)'), findsOneWidget);
    await setLoad(tester, 5);
    await tapKey(tester, 'player-log-set');
    await h.settle();
    expect(h.workout!.session.setLogs.last.loadKg, 5);

    await endEarly(tester);
    await showInSummary(tester, find.text('الحجم الكلي 40 كجم'));
    expect(find.text('الحجم الكلي 40 كجم'), findsOneWidget);
    // RP3: the weight card's KG | LB toggle names both units; the totals
    // stay in kilograms.
    expect(
      find.descendant(
        of: find.byKey(const Key('summary-details')),
        matching: find.textContaining('رطل'),
      ),
      findsNothing,
    );
    h.dispose();
  });

  testWidgets('imperial: a load left at 0 sends no load', (tester) async {
    await pumpApp(tester, AzmLocales.english, UnitSystem.imperial);
    await toLoadedSetOne(tester);

    await tapKey(tester, 'player-log-set');
    await h.settle();
    expect(h.workout!.session.setLogs.last.loadKg, isNull);
    expect(backend.received.last.loadKg, isNull);
    h.dispose();
  });

  testWidgets('imperial: a set logged in kg and corrected through "Previous" '
      'without touching the load keeps its exact kg', (tester) async {
    await pumpApp(tester, AzmLocales.english, UnitSystem.imperial);
    await toLoadedSetOne(tester);

    // As if logged earlier on a metric profile: 60 kg is 132.3 lb on screen.
    await h.controller.logSet(reps: 8, loadKg: 60);
    await tester.pumpAndSettle();
    await tapKey(tester, 'player-skip-rest');
    await tapKey(tester, 'player-previous');
    expect(find.byKey(const Key('player-editing-logged')), findsOneWidget);
    expect(loadText(tester), '132.3');

    // Only the reps change; the load goes back as logged, not as 60.01.
    await tapKey(tester, 'player-primary-increase');
    await tapKey(tester, 'player-log-set');
    final log = h.workout!.session.setLogs.firstWhere((l) => l.reps != null);
    expect(log.reps, 9);
    expect(log.loadKg, 60);
    h.dispose();
  });

  testWidgets('imperial: changing the load of a set logged in kg converts '
      'what was entered', (tester) async {
    await pumpApp(tester, AzmLocales.english, UnitSystem.imperial);
    await toLoadedSetOne(tester);

    await h.controller.logSet(reps: 8, loadKg: 60);
    await tester.pumpAndSettle();
    await tapKey(tester, 'player-skip-rest');
    await tapKey(tester, 'player-previous');
    expect(loadText(tester), '132.3');

    await tapKey(tester, 'player-load-increase');
    expect(loadText(tester), '133.3');
    await tapKey(tester, 'player-log-set');
    final log = h.workout!.session.setLogs.firstWhere((l) => l.reps != null);
    expect(log.loadKg, 60.46);
    h.dispose();
  });

  testWidgets('changing the unit while a set is open rebuilds the stepper in '
      'the new unit', (tester) async {
    await pumpApp(tester, AzmLocales.english, UnitSystem.metric);
    await toLoadedSetOne(tester);
    await setLoad(tester, 5);
    expect(find.text('Load (kg)'), findsOneWidget);

    await setUnitSystem(UnitSystem.imperial);
    await tester.pumpAndSettle();
    expect(find.text('Load (lb)'), findsOneWidget);
    expect(loadText(tester), '0');
    expect(h.container.read(unitSystemProvider), UnitSystem.imperial);
    h.dispose();
  });
}
