import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/domain/exercise_replacement.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/rx1_catalog.dart';
import '../support/workout_test_harness.dart';

/// PF1 with RX2 (PARITY-AUDIT p022–p026, p029, p075, p093, p137): the
/// programme-day preview ("Day N", minutes · exercises · level, inline
/// Start, ⋮), its pinned Start once scrolled, the ⋮ menu, the edit plan
/// (handles, grey −/+, accent ⇄), the info sheet with Replace and −/+, the
/// replace sheet with "Easier" and "Your past choices", and a free preview
/// folded to three rows with "You may like". Arabic RTL and English LTR at
/// a 360 × 780 dp phone (the preview also at 200 %). Rendered on Windows
/// (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const pushUpItem = 'c1000000-0000-4000-8000-000000000042';

  late WorkoutHarness h;

  Override catalog() => replaceCatalogProvider.overrideWith(
    (ref, locale) async => Rx1Catalog.rows(arabic: locale == 'ar'),
  );

  /// One training block, the shape that folds (`p075`).
  Override flatReleases() =>
      workoutReleaseProvider.overrideWith((ref, id) async {
        final view = await ref
            .watch(backendProvider)
            .fetchWorkoutRelease(
              locale: ref.watch(activeContentLocaleProvider),
              workoutReleaseId: id,
            );
        if (view == null) return null;
        final items = <WorkoutItemView>[
          for (final block in view.orderedBlocks) ...block.orderedItems,
        ];
        return WorkoutReleaseView(
          id: view.id,
          releaseNumber: view.releaseNumber,
          estimatedDurationSeconds: view.estimatedDurationSeconds,
          translations: view.translations,
          blocks: <WorkoutBlockView>[
            WorkoutBlockView(
              id: 'flat',
              sortOrder: 1,
              blockKind: BlockKind.straight,
              rounds: 1,
              restBetweenRoundsSeconds: 0,
              items: <WorkoutItemView>[
                for (final (index, item) in items.indexed)
                  WorkoutItemView(
                    id: item.id,
                    sortOrder: index + 1,
                    exerciseReleaseId: item.exerciseReleaseId,
                    targetKind: item.targetKind,
                    targetMin: item.targetMin,
                    targetMax: item.targetMax,
                    sets: item.sets,
                    restSeconds: item.restSeconds,
                    tempo: item.tempo,
                    exercise: item.exercise,
                  ),
              ],
            ),
          ],
        );
      });

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> day(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale, textScale: textScale);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/pf1_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('PF1 ($l)', () {
      setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
      tearDown(() => h.dispose());

      for (final scale in <int>[100, 200]) {
        testWidgets('programme-day preview ($scale %)', (tester) async {
          await day(tester, locale, textScale: scale / 100);
          await shot('preview_${l}_$scale');
        });
      }

      testWidgets('preview scrolled, Start pinned', (tester) async {
        await day(tester, locale);
        await tester.drag(
          find.byKey(const Key('workout-preview')),
          const Offset(0, -700),
        );
        await tester.pumpAndSettle();
        await shot('preview_pinned_${l}_100');
      });

      testWidgets('the ⋮ menu', (tester) async {
        await day(tester, locale);
        // On the hero, as 1.8.0 shows it (`p025`): no scroll first.
        await tester.tap(find.byKey(const Key('workout-preview-more')));
        await tester.pumpAndSettle();
        await shot('menu_${l}_100');
      });

      testWidgets('edit plan', (tester) async {
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        await tap(tester, 'workout-edit-increase-$pushUpItem');
        await shot('edit_${l}_100');
      });

      testWidgets('info sheet from the edit plan', (tester) async {
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        // The row's top start, clear of its −/+ in the middle.
        final row = find.byKey(const Key('workout-edit-item-$warmUpItem'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getTopLeft(row) + const Offset(20, 20));
        await tester.pumpAndSettle();
        await tap(tester, 'exercise-info-increase');
        // Back to the sheet's top: the name and "Replace".
        await tester.drag(
          find.byKey(const Key('player-instructions-sheet')),
          const Offset(0, 300),
        );
        await tester.pumpAndSettle();
        await shot('info_sheet_${l}_100');
      });

      testWidgets('replace sheet with past choices', (tester) async {
        h.replaceHistoryStore.value = <String, List<ReplaceChoice>>{
          Rx1Catalog.squatExerciseId: <ReplaceChoice>[
            ReplaceChoice(
              exerciseId: Rx1Catalog.rows()
                  .firstWhere((e) => e.id == Rx1Catalog.plank)
                  .exerciseId,
              count: 3,
              lastUsed: DateTime.utc(2026, 10, 20),
            ),
          ],
        };
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await tester.drag(
          find.byKey(const Key('replace-sheet')),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        await shot('replace_past_${l}_100');
      });
    });

    group('PF1 free ($l)', () {
      setUp(
        () => h = WorkoutHarness(
          overrides: <Override>[catalog(), flatReleases()],
        ),
      );
      tearDown(() => h.dispose());

      testWidgets('free preview folded, "You may like"', (tester) async {
        await pumpApp(tester, locale);
        go(
          AzmRoutes.freeWorkoutPreviewLocation(
            FreeWorkoutFixtures.fullBodyAReleaseId,
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('workout-preview')),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        await shot('free_folded_${l}_100');
      });
    });
  }
}
