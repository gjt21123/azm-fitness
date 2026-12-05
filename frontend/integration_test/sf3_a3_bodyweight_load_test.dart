import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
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

/// SF3-A3 on the device (emulator-5580): a bodyweight set hides the load
/// stepper and sends no load, and a loaded set shows it and sends what was
/// entered, in Arabic RTL then English LTR. Contract mocks (the real-server
/// comparison of `record_set_logs` is a separate, non-UI run — see the
/// handoff's `docs/handoffs/evidence/sf3-a3/`).
///
///   flutter test integration_test/sf3_a3_bodyweight_load_test.dart \
///     -d emulator-5580 --no-uninstall
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const store = SharedPreferencesWorkoutSessionStore();

  Future<ProviderContainer> boot(MockBackend backend, Locale locale) async {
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
        workoutSessionStoreProvider.overrideWithValue(store),
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
        // The shipped 10 s "get ready" countdown is SR1's own feature, not
        // this session's concern: skipping it keeps `workout-start`'s tap
        // landing directly on `activeWork` instead of a `preparing` screen
        // that still carries the same key transiently.
        getReadySecondsProvider.overrideWithValue(0),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    return container;
  }

  testWidgets('Arabic: push-up (bodyweight) hides the load stepper and '
      'sends no load', (tester) async {
    await store.clear();
    final backend = MockBackend();
    final container = await boot(backend, AzmLocales.arabic);
    addTearDown(container.dispose);
    await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container
        .read(routerProvider)
        .go(workoutPreviewLocation('d1000000-0000-4000-8000-000000000002'));
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('player-skip-exercise')),
      until: () => workout().session.stepIndex == 1,
    );
    mark(
      'SF3A3-AR-BODYWEIGHT-SET exercise=${workout().currentExercise!.displayName}',
    );

    expect(find.byKey(const Key('player-load-value')), findsNothing);
    expect(find.text('الحمل (كجم)'), findsNothing);
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().session.setLogs.isNotEmpty,
    );
    final logged = workout().session.setLogs.last;
    expect(logged.loadKg, isNull);
    mark('SF3A3-AR-LOGGED reps=${logged.reps} loadKg=${logged.loadKg}');
  });

  testWidgets('English: a dumbbell shoulder press (loaded) shows the load '
      'stepper and sends what is entered', (tester) async {
    await store.clear();
    final backend = MockBackend();
    final container = await boot(backend, AzmLocales.english);
    addTearDown(container.dispose);
    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'sf3-a3-device',
        validFrom: DateTime.now().toUtc().subtract(const Duration(days: 1)),
      ),
    ];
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
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    mark(
      'SF3A3-EN-LOADED-SET exercise=${workout().currentExercise!.displayName}',
    );

    expect(find.byKey(const Key('player-load-value')), findsOneWidget);
    expect(find.text('Load (kg)'), findsOneWidget);
    await setStepper(tester, 'player-load', 7);
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().session.setLogs.isNotEmpty,
    );
    final logged = workout().session.setLogs.last;
    expect(logged.loadKg, 7);
    mark('SF3A3-EN-LOGGED reps=${logged.reps} loadKg=${logged.loadKg}');
    await store.clear();
  });
}
