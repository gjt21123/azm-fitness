import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/application/workout_substitutions.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';
import '../../../support/workout_test_harness.dart';

/// PF1 (PARITY-AUDIT p022–p026, p029, p032, p075, p093, p104, p137, p138)
/// with RX2 (REA4 C39): the preview's "Day N", stats order and level, the
/// inline Start pinned once scrolled, ⋮ "Edit plan", ⇄ on every row, the
/// collapsible introduction, the three-row fold, "You may like", the
/// Continue/Restart order; the edit plan's handles, row → info sheet with
/// Replace and −/+; the replace sheet's past choices. Through the real
/// router on the contract mocks, English LTR and Arabic RTL.
void main() {
  late WorkoutHarness h;

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const pushUpItem = 'c1000000-0000-4000-8000-000000000042';

  Override catalog() => replaceCatalogProvider.overrideWith(
    (ref, locale) async => Rx1Catalog.rows(arabic: locale == 'ar'),
  );

  /// The free workouts' template has sections; this flattens it into one
  /// training block, the shape that folds (`p075`).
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

  setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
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

  Future<void> openDay(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(Key(value));

  /// Scrolls the preview until [key] is built and on screen.
  Future<void> reveal(WidgetTester tester, String value) async {
    await tester.scrollUntilVisible(
      key(value),
      150,
      scrollable: find
          .descendant(
            of: key('workout-preview'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  group('preview', () {
    testWidgets('Day N; minutes then exercises (DR5: the programme and the '
        'level behind ⓘ); Start inline, pinned once scrolled', (tester) async {
      await openDay(tester);
      expect(find.text('Day 2'), findsOneWidget);
      expect(key('workout-preview-subtitle'), findsNothing);
      expect(key('workout-preview-level'), findsNothing);
      expect(find.text('Start'), findsOneWidget);
      final minutes = tester.getCenter(find.text('15 min'));
      final exercises = tester.getCenter(find.text('3 exercises'));
      expect(minutes.dx, lessThan(exercises.dx));
      // p022: Start sits under the stats, not in a footer.
      expect(key('workout-preview-footer'), findsNothing);
      expect(
        tester.getTopLeft(key('workout-start')).dy,
        lessThan(tester.getTopLeft(find.text('Exercises')).dy),
      );

      await tester.drag(key('workout-preview'), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(key('workout-preview-footer'), findsOneWidget);
      expect(
        find.descendant(
          of: key('workout-preview-footer'),
          matching: key('workout-start'),
        ),
        findsOneWidget,
      );
      await tester.drag(key('workout-preview'), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(key('workout-preview-footer'), findsNothing);
      expect(key('workout-start'), findsOneWidget);
    });

    testWidgets('⋮ opens the menu; "Edit plan" opens the edit page', (
      tester,
    ) async {
      await openDay(tester);
      await tap(tester, 'workout-preview-more');
      expect(find.text('Edit plan'), findsOneWidget);
      await tap(tester, 'workout-preview-edit-plan');
      expect(key('workout-edit'), findsOneWidget);
      expect(find.text('Edit plan'), findsOneWidget);
    });

    testWidgets('⇄ is on every row and opens the replace sheet', (
      tester,
    ) async {
      await openDay(tester);
      for (final item in <String>[warmUpItem, pushUpItem]) {
        expect(
          find.byKey(
            Key('workout-preview-substitute-$item'),
            skipOffstage: false,
          ),
          findsOneWidget,
        );
      }
      await reveal(tester, 'workout-preview-substitute-$pushUpItem');
      await tap(tester, 'workout-preview-substitute-$pushUpItem');
      expect(key('replace-sheet'), findsOneWidget);
      expect(find.text('Current: Push-up'), findsOneWidget);
    });

    testWidgets('a workout left for later puts Continue at the start and '
        'Restart at the end, in both directions', (tester) async {
      await openDay(tester);
      await tap(tester, 'workout-start');
      go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(key('workout-resume')).dx,
        lessThan(tester.getCenter(key('workout-restart')).dx),
      );
      h.container
          .read(localeControllerProvider.notifier)
          .select(AzmLocales.arabic);
      await tester.pumpAndSettle();
      expect(find.text('اليوم 2'), findsOneWidget);
      expect(
        tester.getCenter(key('workout-resume')).dx,
        greaterThan(tester.getCenter(key('workout-restart')).dx),
      );
      await h.settle();
      h.dispose();
    });

    testWidgets("DR5 (D-060 Q4): a programme day's notes are behind ⓘ, "
        'not inline', (tester) async {
      await openDay(tester);
      expect(key('workout-preview-intro'), findsNothing);
      expect(find.text('Two blocks plus a short circuit.'), findsNothing);
      await tap(tester, 'workout-preview-about');
      expect(find.text('Two blocks plus a short circuit.'), findsOneWidget);
      expect(find.text('Beginner'), findsOneWidget);
    });

    testWidgets('Arabic: RTL, «اليوم 2», «ابدأ», the ⋮ menu in Arabic', (
      tester,
    ) async {
      await openDay(tester, locale: AzmLocales.arabic);
      expect(
        Directionality.of(tester.element(key('workout-preview'))),
        TextDirection.rtl,
      );
      expect(find.text('اليوم 2'), findsOneWidget);
      expect(find.text('ابدأ'), findsOneWidget);
      await tap(tester, 'workout-preview-more');
      expect(find.text('تعديل الخطة'), findsOneWidget);
    });
  });

  group('free preview', () {
    setUp(() {
      h.dispose();
      h = WorkoutHarness(overrides: <Override>[catalog(), flatReleases()]);
    });

    Future<void> openFree(WidgetTester tester) async {
      await pumpApp(tester, AzmLocales.english);
      go(
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.fullBodyAReleaseId,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a list without sections folds to three rows; Show all and '
        'Show less', (tester) async {
      await openFree(tester);
      expect(find.text('Full body A'), findsOneWidget);
      // p093: the listing's level.
      expect(find.text('Beginner'), findsOneWidget);
      Finder rows() => find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'workout-preview-item-',
            ),
        skipOffstage: false,
      );
      expect(rows(), findsNWidgets(3));
      await reveal(tester, 'workout-preview-show-all');
      await tap(tester, 'workout-preview-show-all');
      expect(rows(), findsNWidgets(5));
      expect(find.text('Show less'), findsOneWidget);
      await reveal(tester, 'workout-preview-show-all');
      await tap(tester, 'workout-preview-show-all');
      expect(rows(), findsNWidgets(3));
    });

    testWidgets('"You may like" lists the same focus and opens one', (
      tester,
    ) async {
      await openFree(tester);
      final related = key('workout-preview-related-full-body-b');
      await reveal(tester, 'workout-preview-related-full-body-b');
      // Clear of the pinned Start.
      await tester.drag(key('workout-preview'), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(find.text('You may like'), findsOneWidget);
      expect(key('workout-preview-related-full-body-a'), findsNothing);
      await tester.tap(related);
      await tester.pumpAndSettle();
      expect(find.text('Full body B'), findsWidgets);
    });
  });

  group('edit plan', () {
    Future<void> openEdit(WidgetTester tester, {Locale? locale}) async {
      await openDay(tester, locale: locale ?? AzmLocales.english);
      await tap(tester, 'workout-preview-edit');
    }

    testWidgets('handles, grey −/+ squares and the accent ⇄ on each row', (
      tester,
    ) async {
      await openEdit(tester);
      expect(find.text('Edit plan'), findsOneWidget);
      expect(key('workout-edit-handle-$warmUpItem'), findsOneWidget);
      final plus = tester.getSize(key('workout-edit-increase-$warmUpItem'));
      expect(plus.width, greaterThanOrEqualTo(48), reason: 'tap target');
      final replace = tester.widget<IconButton>(
        key('workout-edit-replace-$warmUpItem'),
      );
      final icon = replace.icon as Icon;
      expect(icon.color, isNot(isNull));
    });

    testWidgets('a row opens the info sheet: −/+ change the plan at once, '
        'Replace opens the replace sheet', (tester) async {
      await openEdit(tester);
      final before = tester
          .widget<Text>(key('workout-edit-value-$warmUpItem'))
          .data;
      await tap(tester, 'workout-edit-item-$warmUpItem');
      expect(key('player-instructions-sheet'), findsOneWidget);
      expect(key('exercise-info-replace'), findsOneWidget);
      await tap(tester, 'exercise-info-increase');
      final after = tester.widget<Text>(key('exercise-info-target')).data;
      expect(after, isNot(before));
      expect(h.editsStore.value.values.single, isNotEmpty);

      await tap(tester, 'exercise-info-replace');
      expect(key('replace-sheet'), findsOneWidget);
      await tap(tester, 'replace-recommended-${Rx1Catalog.lunge}');
      expect(key('replace-sheet'), findsNothing);
      expect(find.text('Forward Lunge'), findsWidgets);
      await tap(tester, 'player-instructions-close');
      expect(
        tester.widget<Text>(key('workout-edit-value-$warmUpItem')).data,
        after,
      );
      expect(key('workout-edit-replaced-$warmUpItem'), findsOneWidget);
    });

    testWidgets('the handles move a row with TalkBack actions', (tester) async {
      final semantics = tester.ensureSemantics();
      await openEdit(tester);
      const plank = 'c1000000-0000-4000-8000-000000000044';
      const previous = 'c1000000-0000-4000-8000-000000000043';
      final handle = find.byKey(const Key('workout-edit-handle-$plank'));
      await tester.scrollUntilVisible(
        handle,
        200,
        scrollable: find
            .descendant(
              of: key('workout-edit'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      final node = tester.getSemantics(
        find.descendant(of: handle, matching: find.byType(Semantics)).first,
      );
      expect(node.getSemanticsData().customSemanticsActionIds, isNotEmpty);
      // "Move up", as TalkBack's action menu runs it.
      final actions = tester
          .widget<Semantics>(
            find.descendant(of: handle, matching: find.byType(Semantics)).first,
          )
          .properties
          .customSemanticsActions!;
      actions.values.first();
      await tester.pumpAndSettle();
      final ids = h.container.read(
        previewOrderProvider(MockBackend.workoutReleaseTwoId),
      );
      expect(ids.indexOf(plank), lessThan(ids.indexOf(previous)));
      semantics.dispose();
    });
  });

  group('replace sheet (RX2)', () {
    testWidgets('a choice is counted and comes back under "Your past '
        'choices"', (tester) async {
      await openDay(tester);
      await tap(tester, 'workout-preview-edit');
      await tap(tester, 'workout-edit-replace-$warmUpItem');
      expect(find.byKey(const Key('replace-past-title')), findsNothing);
      // The plank is no recommendation for the squat.
      await tap(tester, 'replace-clear');
      await tester.enterText(key('replace-search'), 'plank');
      await tester.pumpAndSettle();
      await tap(tester, 'replace-all-${Rx1Catalog.plank}');
      expect(
        h.replaceHistoryStore.value[Rx1Catalog.squatExerciseId]!.single.count,
        1,
      );

      // The plank is in the slot now, so it is not offered again.
      await tap(tester, 'workout-edit-replace-$warmUpItem');
      expect(key('replace-past-title'), findsNothing);
      await tap(tester, 'replace-planned-5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01');
      await tap(tester, 'workout-edit-replace-$warmUpItem');
      final past = key('replace-past-${Rx1Catalog.plank}');
      await tester.drag(key('replace-sheet'), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(key('replace-past-title'), findsOneWidget);
      expect(find.text('Your past choices'), findsOneWidget);
      expect(past, findsOneWidget);
      expect(find.text('Chosen once'), findsOneWidget);
    });
  });

  group('accessibility', () {
    for (final locale in <Locale>[AzmLocales.english, AzmLocales.arabic]) {
      testWidgets('preview, menu, edit plan and the editing info sheet meet '
          'the guidelines (${locale.languageCode})', (tester) async {
        final semantics = tester.ensureSemantics();
        Future<void> check() async {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }

        await openDay(tester, locale: locale);
        await check();
        await tap(tester, 'workout-preview-more');
        await check();
        await tap(tester, 'workout-preview-edit-plan');
        await check();
        await tap(tester, 'workout-edit-item-$warmUpItem');
        await check();
        semantics.dispose();
      });
    }
  });
}
