import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// SR2b against the development project (the S18 rule: mock logic versus the
/// real server) with one synthetic user, English LTR, imperial: start the
/// Premium `dumbbell-upper` free workout, log the first set of its first
/// loaded exercise at 25 lb and end the workout. The server must hold
/// `load_kg = 11.34` for it, its totals must equal what the device computed,
/// and the summary must show them in lb.
///
/// UX1 (SF3-A3 finding): this test used `home-start` day 1's squat, which is
/// bodyweight and has shown no load stepper since SF3-A3. Every free
/// programme and free listing on the server is bodyweight; the loaded ones
/// (`dumbbell-upper`, `dumbbell-lower`, `kettlebell-conditioning`) are
/// Premium, so the host also gives the synthetic user a Premium grant by SQL
/// before the run (a `promotion` row in `user_entitlement_grants`; the client
/// cannot grant itself one).
///
///   flutter test integration_test/sr2b_player_units_live_test.dart \
///     -d emulator-5554 --no-uninstall \
///     --dart-define-from-file=config/development.json \
///     --dart-define=AZM_E2E_EMAIL=... --dart-define=AZM_E2E_PASSWORD=...
///
/// The user and the grant are created by SQL before the run and deleted
/// afterwards; the host then reads the stored set from the database.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const loadedSlug = 'dumbbell-upper';
  const poundsEntered = 25;
  const kgStored = 11.34;

  testWidgets('imperial set: 25 lb on screen, 11.34 kg on the server', (
    tester,
  ) async {
    final env = E2eEnv.fromEnvironment();
    const store = SharedPreferencesWorkoutSessionStore();
    await store.clear();
    final container = await bootstrapForE2e();
    addTearDown(container.dispose);
    await signInAndOnboard(container, env);
    final AzmBackend backend = container.read(backendProvider);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    // The profile is the server's: set imperial the way Settings does.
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
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    expect(container.read(unitSystemProvider), UnitSystem.imperial);
    mark('SR2B-LIVE profile unit_system=imperial');

    final listings = await backend.fetchFreeWorkoutListings(locale: 'en');
    final loaded = listings.singleWhere((row) => row.slug == loadedSlug);
    mark(
      'SR2B-LIVE listing $loadedSlug release=${loaded.workoutReleaseId} '
      'entitlement=${loaded.entitlementKey}',
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container
        .read(routerProvider)
        .go(AzmRoutes.freeWorkoutPreviewLocation(loaded.workoutReleaseId));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () =>
          find.byKey(const Key('workout-player')).evaluate().isNotEmpty,
    );
    await pumpUntil(
      tester,
      () => workout().session.startSynced,
      reason: 'start_free_workout answers (a missing grant is refused here)',
    );
    expect(workout().session.isFree, isTrue);

    // Skip any warm-up or bodyweight move up to the first loaded set.
    for (
      var i = 0;
      i < 10 && find.byKey(const Key('player-load-value')).evaluate().isEmpty;
      i++
    ) {
      final before = workout().session.stepIndex;
      await tapReliably(
        tester,
        find.byKey(const Key('player-skip-exercise')),
        until: () => workout().session.stepIndex != before,
      );
    }
    expect(workout().currentExercise!.exercise!.hasExternalLoad, isTrue);
    expect(find.text('Load (lb)'), findsOneWidget);
    mark('SR2B-LIVE loaded exercise=${workout().currentExercise!.displayName}');
    await setStepper(tester, 'player-load', poundsEntered);
    mark(
      'SR2B-LIVE stepper lb=${tester.widget<Text>(find.byKey(const Key('player-load-value'))).data}',
    );
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().session.setLogs.any((log) => log.reps != null),
    );
    final logged = workout().session.setLogs.firstWhere(
      (log) => log.reps != null,
    );
    expect(logged.loadKg, kgStored);
    await pumpUntil(
      tester,
      () =>
          workout().session.setLogs
              .firstWhere((log) => log.reps != null)
              .outcome !=
          null,
      reason: 'record_set_logs answers for the loaded set',
    );
    mark(
      'SR2B-LIVE logged reps=${logged.reps} loadKg=${logged.loadKg} '
      'outcome=${workout().session.setLogs.firstWhere((l) => l.reps != null).outcome?.name}',
    );

    // Finish the workout (the rest of it skipped): `complete_workout` returns
    // the server's totals, and the summary reads them.
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    while (workout().isRunning) {
      await controller.skipExercise();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await pumpUntil(
      tester,
      () =>
          workout().phase == WorkoutPhase.completed &&
          workout().isSynced &&
          workout().hasServerTotals,
      reason: 'complete_workout reaches the server and its totals return',
    );
    container.read(routerProvider).go(workoutSummaryLocation);
    await tester.pumpAndSettle();

    final server = workout().totals;
    final device = workout().session.localTotals;
    // numeric(.,2) on the server against a double on the device: equal to the
    // cent (11.34 x 6 is 68.04 there, 68.03999999999999 here).
    expect(server.totalVolumeKg, closeTo(device.totalVolumeKg, 0.005));
    final expectedLb = UnitConversion.formatLoad(
      server.totalVolumeKg,
      UnitSystem.imperial,
    );
    expect(find.text('$expectedLb lb total volume'), findsOneWidget);
    expect(find.textContaining(' kg'), findsNothing);
    mark(
      'SR2B-LIVE summary server volumeKg=${server.totalVolumeKg} '
      'device volumeKg=${device.totalVolumeKg} shown="$expectedLb lb total volume"',
    );
    await tester.pump(const Duration(seconds: 2));

    await store.clear();
    mark('SR2B-LIVE DONE');
  });
}
