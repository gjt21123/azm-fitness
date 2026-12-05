import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// SR2 (G-23): the progress screen for a caller whose profile is imperial —
/// the total load in lb with its lb label — in Arabic RTL and English LTR at
/// 100% text scale (the load tile sits below the 200% crop). The metric render is `s16_progress_data_*`,
/// which this session leaves byte-identical.
void main() {
  setUpAll(loadAzmGoldenFonts);

  // The history shell's calendar reads `nowProvider` for its visible month
  // and "today" cell (see the SDG handoff: it used to call `DateTime.now()`
  // directly, so the eight `s16_history_*` goldens drifted on every
  // date/month rollover). Pinning it here — and driving `seededBackend`'s
  // clock and `startedAt` off the same instant instead of the real system
  // clock — makes all eight reproducible regardless of the day the suite
  // actually runs on.
  final goldenNow = DateTime(2026, 9, 8, 12);

  ProviderContainer signedInContainer(Locale locale, {MockBackend? backend}) {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(
          backend ?? MockBackend(clock: () => goldenNow),
        ),
        nowProvider.overrideWithValue(goldenNow),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  /// Enrolls and completes day 1 directly against the mock backend, the
  /// same seeding `progress_screens_test.dart` uses, so the golden shows
  /// real non-zero totals/streak/program-progress/history data. The mock's
  /// own clock is pinned to [goldenNow] too, so the session lands on the
  /// same calendar day the calendar highlights as "today" no matter when
  /// the suite runs.
  Future<MockBackend> seededBackend() async {
    final backend = MockBackend(clock: () => goldenNow);
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: Fixture.clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final startedAt = goldenNow.subtract(const Duration(hours: 1));
    final started = await backend.startWorkout(
      clientSessionId: 'golden-session',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: startedAt,
    );
    await backend.recordSetLogs(
      clientSessionId: 'golden-session',
      sets: <SetLogInput>[
        SetLogInput(
          clientSetId: 'golden-set-1',
          sessionExerciseId: started.exercises.first.sessionExerciseId,
          setNumber: 1,
          completionState: SetCompletionState.completed,
          reps: 10,
          loadKg: 20,
          performedAt: startedAt,
        ),
      ],
    );
    await backend.completeWorkout(
      clientSessionId: 'golden-session',
      finishedAt: startedAt.add(const Duration(minutes: 10)),
      activeDurationSeconds: 300,
    );
    return backend;
  }

  Future<void> pumpAtScale(
    WidgetTester tester,
    Widget app,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: app,
      ),
    );
  }

  for (final scale in <double>[1.0]) {
    const scaleLabel = '100';

    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('progress, imperial, one completed workout ($localeLabel, '
          '$scaleLabel%)', (tester) async {
        final backend = await seededBackend();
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
        final container = signedInContainer(locale, backend: backend);
        addTearDown(container.dispose);
        await container.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        await tester.pumpAndSettle();
        container.read(routerProvider).go(AzmRoutes.progressPath);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('progress-content')),
          matchesGoldenFile(
            'goldens/sr2_progress_imperial_${localeLabel}_$scaleLabel.png',
          ),
        );
      });
    }
  }
}
