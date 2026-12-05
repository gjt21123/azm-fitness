import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// SR2b on the device: an imperial profile logs a set in pounds, the app is
/// killed with `am force-stop`, and the restored workout shows the same pound
/// value while what is stored and sent stays kilograms. Real
/// SharedPreferences store, real clock, the shipped 10 s "get ready"; contract
/// mocks (the real-server comparison is a separate run, see the handoff).
///
///   Phase A: flutter test integration_test/sr2b_player_units_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// UX1 (SF3-A3 finding): the set is the dumbbell shoulder press of the
/// Premium `dumbbell-upper` free workout, the one mock release whose exercise
/// carries a load. Since SF3-A3 a bodyweight move (the day-2 push-up this
/// test used before) shows no load stepper, so it can no longer carry the
/// pound math. Each phase's mock gets the same Premium grant, because the
/// replayed `start_free_workout` judges the entitlement at `now()`.
///
/// Phase A (Arabic RTL): `الحمل (رطل)`, 25 lb logged on set 1, the stored
/// document and the logged line check, writes held back as a phone offline
/// would see them (as in SF3 and SR4) so phase B's fresh mock receives the
/// replay.
/// Phase B (English LTR): restores, the replay delivers 11.34 kg to
/// `record_set_logs`, "Previous" brings the set back reading 25 lb, and
/// logging it untouched sends the same 11.34 on the same client id (answered
/// `updated`: the re-log has a new `performed_at`).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const store = SharedPreferencesWorkoutSessionStore();
  const loadValue = Key('player-load-value');

  /// 25 lb is 11.3398 kg, stored as 11.34.
  const poundsEntered = 25;
  const kgStored = 11.34;

  Future<ProviderContainer> boot(MockBackend backend, Locale locale) async {
    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'ux1-sr2b-device',
        validFrom: DateTime.now().toUtc().subtract(const Duration(days: 1)),
      ),
    ];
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
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
        // No `getReadySecondsProvider` override: the shipped 10 s.
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    // The profile is the server's: a fresh mock is metric until it is told.
    final profile = (await backend.fetchProfile())!;
    await backend.upsertProfilePreferences(
      locale: profile.locale,
      timezone: profile.timezone,
      unitSystem: UnitSystem.imperial,
      fitnessLevel: profile.fitnessLevel ?? FitnessLevel.beginner,
      trainingDaysPerWeek: profile.trainingDaysPerWeek ?? 3,
      preferredSessionDurationSeconds:
          profile.preferredSessionDurationSeconds ?? 1800,
    );
    await container.read(sessionControllerProvider.notifier).refreshProfile();
    return container;
  }

  String loadText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(loadValue)).data!;

  testWidgets('phase A: log 25 lb, stored as kg', (tester) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    final container = await boot(_HeldBackRuntime(), AzmLocales.arabic);
    addTearDown(container.dispose);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container
        .read(routerProvider)
        .go(
          AzmRoutes.freeWorkoutPreviewLocation(
            FreeWorkoutFixtures.dumbbellUpperReleaseId,
          ),
        );
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await tester.pump();
    await tapReliably(
      tester,
      find.byKey(const Key('player-start-now')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    // No warm-up: step 0 is the loaded exercise's set 1.
    expect(workout().session.isFree, isTrue);
    expect(workout().session.stepIndex, 0);
    expect(workout().currentExercise!.exercise!.hasExternalLoad, isTrue);
    mark('SR2B-A-LOADED exercise=${workout().currentExercise!.displayName}');

    expect(find.text('الحمل (رطل)'), findsOneWidget);
    expect(find.text('الحمل (كجم)'), findsNothing);
    expect(loadText(tester), '0');
    final increase = find.byKey(const Key('player-load-increase'));
    await tester.ensureVisible(increase);
    await tester.pumpAndSettle();
    for (var i = 0; i < poundsEntered; i++) {
      await tester.tap(increase);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
    expect(loadText(tester), '$poundsEntered');
    mark('SR2B-A-STEPPER lb=${loadText(tester)} dir=rtl');

    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().phase == WorkoutPhase.activeRest,
    );
    final logged = workout().session.setLogs.last;
    expect(logged.loadKg, kgStored);
    expect(find.textContaining('$poundsEntered رطل'), findsOneWidget);
    expect(find.textContaining('كجم'), findsNothing);
    mark('SR2B-A-LOGGED kg=${logged.loadKg} line=$poundsEntered رطل');

    expect(workout().session.pendingSetLogs, isNotEmpty, reason: 'held back');
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final stored = await store.load();
    final storedLog = stored!.setLogs.firstWhere((log) => log.reps != null);
    expect(storedLog.loadKg, kgStored, reason: 'the document is kg');
    mark(
      'SR2B-A-READY-FOR-KILL stored loadKg=${storedLog.loadKg} '
      'id=${storedLog.clientSetId.substring(0, 8)}',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: restored, the same 25 lb, kg on the wire', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    final backend = _RecordingMock();
    final container = await boot(backend, AzmLocales.english);
    addTearDown(container.dispose);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await controller.restore();
    final stored = workout().session.setLogs.firstWhere(
      (log) => log.reps != null,
    );
    expect(stored.loadKg, kgStored);
    mark('SR2B-B-RESTORED stored loadKg=${stored.loadKg}');

    await pumpUntil(
      tester,
      () => workout().isSynced,
      reason: 'the queued replay lands',
    );
    final sent = backend.received.firstWhere((set) => set.reps != null);
    expect(sent.loadKg, kgStored, reason: 'record_set_logs receives kg');
    mark('SR2B-B-SENT record_set_logs loadKg=${sent.loadKg}');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('player-resume')),
      until: () => workout().phase != WorkoutPhase.paused,
    );
    // A rest resumes as it was; a set gets the shipped 10 s "get ready".
    if (workout().phase == WorkoutPhase.preparing) {
      await tapReliably(
        tester,
        find.byKey(const Key('player-start-now')),
        until: () => workout().phase != WorkoutPhase.preparing,
      );
    }
    if (workout().currentStep!.isRest) {
      await tapReliably(
        tester,
        find.byKey(const Key('player-skip-rest')),
        until: () => !workout().currentStep!.isRest,
      );
    }
    await tapReliably(
      tester,
      find.byKey(const Key('player-previous')),
      until: () =>
          find.byKey(const Key('player-editing-logged')).evaluate().isNotEmpty,
    );
    expect(find.text('Load (lb)'), findsOneWidget);
    expect(loadText(tester), '$poundsEntered', reason: 'the same lb value');
    mark('SR2B-B-SAME-LB shown=${loadText(tester)} unit=lb');

    // Logging it untouched sends the kg exactly as it was.
    final stepBefore = workout().session.stepIndex;
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().session.stepIndex != stepBefore,
    );
    await pumpUntil(
      tester,
      () =>
          workout().isSynced &&
          workout().session.setLogs
                  .firstWhere((log) => log.reps != null)
                  .outcome !=
              SetLogOutcome.created,
      reason: 'the re-log is answered, not the replay created',
    );
    final relogged = workout().session.setLogs.firstWhere(
      (log) => log.reps != null,
    );
    expect(relogged.loadKg, kgStored);
    // The same client id, so the server answers an update (the re-log carries
    // a new performed_at), never a second set; and the load on the wire is
    // still the exact stored 11.34.
    expect(relogged.outcome, SetLogOutcome.updated);
    final resent = backend.received.last;
    expect(resent.clientSetId, relogged.clientSetId);
    expect(resent.loadKg, kgStored);
    mark(
      'SR2B-B-RELOGGED loadKg=${resent.loadKg} '
      'outcome=${relogged.outcome!.name}',
    );
    await tester.pump(const Duration(seconds: 2));

    await store.clear();
    mark('SR2B-B-DONE');
  });
}

class _RecordingMock extends MockBackend {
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

/// The contract mock with its runtime writes held back, as a phone without a
/// connection would see them (the SF3 and SR4 device tests' model).
class _HeldBackRuntime extends MockBackend {
  static const AzmFailure _offline = AzmFailure(kind: AzmErrorKind.network);

  @override
  Future<StartWorkoutResult> startFreeWorkout({
    required String clientSessionId,
    required String workoutReleaseId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) async => throw _offline;

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) async => throw _offline;
}
