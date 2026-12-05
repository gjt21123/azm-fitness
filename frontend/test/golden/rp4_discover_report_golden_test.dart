import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/discover_test_helpers.dart';
import '../support/fake_body_metrics.dart';
import '../support/golden_harness.dart';

/// RP4 (D-043) and RP4b (D-048, 1.8.0): Discover, Report, History and the
/// weight sheet in both locales (Discover and Report also at 200 % text),
/// the area page and search. Rendered on Windows (golden policy in
/// `.github/workflows/flutter.yml`).
void main() {
  setUpAll(loadAzmGoldenFonts);

  final goldenNow = DateTime(2026, 10, 20, 12);

  Future<MockBackend> seededBackend() async {
    final backend = MockBackend(clock: () => goldenNow.toUtc());
    final starts = <Duration>[
      const Duration(days: 2, hours: 2),
      const Duration(days: 1, hours: 2),
      const Duration(hours: 2),
    ];
    for (var i = 0; i < starts.length; i++) {
      final startedAt = goldenNow.subtract(starts[i]).toUtc();
      await backend.startFreeWorkout(
        clientSessionId: 'rp4-golden-$i',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: startedAt,
      );
      await backend.completeWorkout(
        clientSessionId: 'rp4-golden-$i',
        finishedAt: startedAt.add(const Duration(minutes: 17)),
        activeDurationSeconds: 960,
      );
    }
    return backend;
  }

  ProviderContainer container(
    Locale locale,
    MockBackend backend, {
    List<Override> extra = const <Override>[],
  }) {
    final result = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        nowProvider.overrideWithValue(goldenNow),
        bodyMetricsSourceProvider.overrideWithValue(
          FakeBodyMetricsSource(
            weights: <WeightEntry>[
              WeightEntry(day: DateTime(2026, 10, 15), kg: 77.4),
              WeightEntry(day: DateTime(2026, 10, 17), kg: 76.9),
              WeightEntry(day: DateTime(2026, 10, 20), kg: 76.3),
            ],
            heightCm: 175,
          ),
        ),
        ...extra,
      ],
    );
    result.read(localeControllerProvider.notifier).select(locale);
    return result;
  }

  Future<ProviderContainer> pumpAt(
    WidgetTester tester,
    Locale locale,
    String location, {
    double scale = 1,
    List<Override> extra = const <Override>[],
  }) async {
    final scope = container(locale, await seededBackend(), extra: extra);
    addTearDown(scope.dispose);
    await scope.read(sessionControllerProvider.notifier).signIn();
    tester.view.physicalSize = const Size(1080, 5400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: UncontrolledProviderScope(
          container: scope,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    scope.read(routerProvider).go(location);
    await tester.pumpAndSettle();
    return scope;
  }

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';
    for (final locale in AzmLocales.supported) {
      final lang = locale.languageCode;

      testWidgets('discover ($lang, $scaleLabel%)', (tester) async {
        await pumpAt(tester, locale, AzmRoutes.exercisesPath, scale: scale);
        await expectLater(
          find.byType(Scaffold).last,
          matchesGoldenFile('goldens/rp4_discover_${lang}_$scaleLabel.png'),
        );
      });

      testWidgets('report with weight and BMI ($lang, $scaleLabel%)', (
        tester,
      ) async {
        await pumpAt(tester, locale, AzmRoutes.progressPath, scale: scale);
        await expectLater(
          find.byType(Scaffold).last,
          matchesGoldenFile('goldens/rp4_report_${lang}_$scaleLabel.png'),
        );
      });
    }
  }

  for (final locale in AzmLocales.supported) {
    final lang = locale.languageCode;

    testWidgets('history with the weekly summary ($lang)', (tester) async {
      await pumpAt(
        tester,
        locale,
        '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
      );
      await expectLater(
        find.byType(Scaffold).last,
        matchesGoldenFile('goldens/rp4_history_${lang}_100.png'),
      );
    });

    testWidgets('weight sheet ($lang)', (tester) async {
      await pumpAt(tester, locale, AzmRoutes.progressPath);
      await tester.tap(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp4_weight_sheet_${lang}_100.png'),
      );
    });
  }

  testWidgets('discover body focus with the CNT1 areas (en)', (tester) async {
    FreeWorkoutListing row(String slug, WorkoutFocus focus, String title) =>
        FreeWorkoutListing(
          workoutId: 'w-$slug',
          focus: focus,
          difficulty: ExerciseDifficulty.beginner,
          sortOrder: 1,
          slug: slug,
          area: testAreaOfSlug(slug),
          workoutReleaseId: 'r-$slug',
          estimatedDurationSeconds: 600,
          title: title,
        );
    await pumpAt(
      tester,
      AzmLocales.english,
      AzmRoutes.exercisesPath,
      extra: <Override>[
        freeWorkoutListingsProvider.overrideWith(
          (ref, locale) async => <FreeWorkoutListing>[
            row('abs-beginner', WorkoutFocus.core, 'Abs beginner'),
            row('chest-beginner', WorkoutFocus.upperBody, 'Chest beginner'),
            row('arm-beginner', WorkoutFocus.upperBody, 'Arm beginner'),
            row('leg-beginner', WorkoutFocus.lowerBody, 'Leg beginner'),
            row(
              'shoulder-back-beginner',
              WorkoutFocus.upperBody,
              'Shoulder & back beginner',
            ),
          ],
        ),
      ],
    );
    await scrollDiscoverTo(
      tester,
      find.byKey(const Key('discover-body-focus')),
    );
    await expectLater(
      find.byKey(const Key('discover-body-focus')),
      matchesGoldenFile('goldens/rp4_discover_areas_en_100.png'),
    );
  });

  // RP4b (D-048, 1.8.0 p092 and p015): the area page and search.
  for (final locale in AzmLocales.supported) {
    final lang = locale.languageCode;

    testWidgets('area page (p092, $lang)', (tester) async {
      FreeWorkoutListing row(String slug, ExerciseDifficulty level) =>
          FreeWorkoutListing(
            workoutId: 'w-$slug',
            focus: WorkoutFocus.core,
            difficulty: level,
            sortOrder: 1,
            slug: slug,
            area: testAreaOfSlug(slug),
            workoutReleaseId: 'r-$slug',
            estimatedDurationSeconds: 600,
            title: 'Abs ${level.name}',
          );
      await pumpAt(
        tester,
        locale,
        '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}?area=abs',
        extra: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => <FreeWorkoutListing>[
              row('abs-beginner', ExerciseDifficulty.beginner),
              row('abs-intermediate', ExerciseDifficulty.intermediate),
              row('abs-advanced', ExerciseDifficulty.advanced),
            ],
          ),
        ],
      );
      await expectLater(
        find.byType(Scaffold).last,
        matchesGoldenFile('goldens/rp4b_area_page_${lang}_100.png'),
      );
    });
  }

  testWidgets('search without a match (p015, en)', (tester) async {
    await pumpAt(tester, AzmLocales.english, AzmRoutes.exercisesPath);
    await tester.tap(find.byKey(const Key('discover-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('discover-search-field')),
      'zzzz',
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/rp4b_search_empty_en_100.png'),
    );
  });
}
