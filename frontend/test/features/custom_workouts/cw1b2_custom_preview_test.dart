import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/custom_workouts/application/custom_workouts_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// CW1b-2 (RFC-0008 §D.10, §B.3; REA4 C42) through the real router on the
/// contract mock, in English and Arabic: the custom preview's states
/// (loading, error, missing, offline, unavailable, success), Start into the
/// player, Edit into the builder, the history row's chip and deleted case,
/// the player's final refusal, the summary, and the numbered default name
/// and duplicate-name message.
void main() {
  late WorkoutHarness h;

  /// Pinned so a completed run and the history read share one local day.
  final now = DateTime.utc(2026, 10, 29, 9);

  setUp(() => h = WorkoutHarness(backend: MockBackend(clock: () => now)));
  tearDown(() => h.dispose());

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;

  CustomWorkout stored(String id, String name) => CustomWorkout(
    id: id,
    name: name,
    restSeconds: 20,
    revision: 1,
    updatedAt: DateTime.utc(2026, 10, 29, 8),
    items: <CustomWorkoutItem>[
      CustomWorkoutItem(
        sortOrder: 1,
        exerciseId: squat,
        targetKind: TargetKind.reps,
        targetValue: 12,
      ),
      CustomWorkoutItem(
        sortOrder: 2,
        exerciseId: plank,
        targetKind: TargetKind.duration,
        targetValue: 30,
      ),
    ],
  );

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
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

  Future<void> openPreview(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    await pumpApp(tester, locale: locale);
    go(AzmRoutes.customWorkoutsPath);
    await tester.pumpAndSettle();
    await tap(tester, 'custom-card-w-1');
  }

  group('preview', () {
    testWidgets('the card opens the preview: name, the not-reviewed line, '
        'the stats, one Training section and the rows', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
      expect(find.byKey(const Key('custom-preview-title')), findsOneWidget);
      expect(find.text('Legs'), findsWidgets);
      expect(
        find.text('Built by you · not reviewed by a coach'),
        findsOneWidget,
      );
      expect(find.text('2 exercises'), findsOneWidget);
      // 12 × 3 + 30 + (20 + 10) = 96 s → 2 min.
      expect(find.text('2 min'), findsOneWidget);
      expect(
        find.byKey(const Key('custom-preview-section-training')),
        findsOneWidget,
      );
      expect(find.text('Bodyweight Squat'), findsOneWidget);
      expect(find.text('×12'), findsOneWidget);
      expect(find.text('00:30'), findsOneWidget);
      expect(find.byKey(const Key('custom-preview-edit')), findsOneWidget);
      final start = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('workout-start')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(start.onPressed, isNotNull);
    });

    testWidgets('a row opens the exercise info sheet', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      await tap(tester, 'custom-preview-item-1');
      expect(find.text('Plank'), findsWidgets);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('Start runs the custom workout in the player and the run '
        'syncs through start_custom_workout', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      await tap(tester, 'workout-start');
      final workout = h.container.read(activeWorkoutControllerProvider)!;
      expect(workout.session.isCustom, isTrue);
      expect(workout.session.customWorkoutId, 'w-1');
      expect(workout.plan.title, 'Legs');
      expect(find.byKey(const Key('workout-preview')), findsNothing);
      await h.settle();
      await tester.pumpAndSettle();
      expect(h.backend.customStartCalls, hasLength(1));
      expect(h.backend.customStartCalls.single.map((i) => i.targetValue), <int>[
        12,
        30,
      ]);
      // The player's ticker belongs to the container.
      h.dispose();
    });

    testWidgets('a workout in flight shows Restart and Continue on its own '
        'preview', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      await tap(tester, 'workout-start');
      go(AzmRoutes.customWorkoutPreviewLocation('w-1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-restart')), findsOneWidget);
      expect(find.byKey(const Key('workout-resume')), findsOneWidget);
      // The player's ticker belongs to the container.
      h.dispose();
    });

    testWidgets('Edit opens the builder on the definition', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      await tap(tester, 'custom-preview-edit');
      expect(find.byKey(const Key('custom-builder')), findsOneWidget);
      expect(find.text('Legs'), findsOneWidget);
    });

    testWidgets('an exercise that left the library is marked and Start is '
        'disabled', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      h.backend.unlistCustomExercise(plank, at: DateTime.utc(2026));
      await openPreview(tester);
      expect(
        find.byKey(const Key('custom-preview-unavailable-1')),
        findsOneWidget,
      );
      expect(find.text('No longer available'), findsOneWidget);
      expect(
        find.text(
          'Remove the exercises marked “No longer available” to start.',
        ),
        findsOneWidget,
      );
      final start = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('workout-start')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(start.onPressed, isNull);
    });

    testWidgets('a missing definition says it was deleted', (tester) async {
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutPreviewLocation('gone'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-preview-missing')), findsOneWidget);
      expect(find.text('This workout was deleted.'), findsOneWidget);
    });

    testWidgets('loading, then error with retry', (tester) async {
      final backend = _GatedBackend(clock: () => now);
      h.dispose();
      h = WorkoutHarness(backend: backend);
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      backend.libraryGate = Completer<void>();
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutPreviewLocation('w-1'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('custom-preview-loading')), findsOneWidget);
      backend.failNextWithKind(
        MockOperation.fetchCustomLibrary,
        AzmErrorKind.server,
      );
      backend.libraryGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-preview-error')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
    });

    testWidgets('offline: the device copy shows, Edit is hidden and Start '
        'stays enabled', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      // The list and the library were read once, so the device has both.
      h.backend.failNextWithKind(
        MockOperation.fetchCustomWorkouts,
        AzmErrorKind.network,
      );
      h.backend.failNextWithKind(
        MockOperation.fetchCustomLibrary,
        AzmErrorKind.network,
      );
      h.container.invalidate(customWorkoutsControllerProvider);
      h.container.invalidate(customLibraryProvider('en'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
      expect(find.byKey(const Key('custom-preview-edit')), findsNothing);
      final start = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('workout-start')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(start.onPressed, isNotNull);
    });

    testWidgets('Arabic preview: RTL, Arabic names, the line and the '
        'section', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'تمرين الساقين'));
      await openPreview(tester, locale: AzmLocales.arabic);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('custom-preview'))),
        ),
        TextDirection.rtl,
      );
      expect(find.text('من تصميمك · لم يراجعه مدرب'), findsOneWidget);
      expect(find.text('سكوات بوزن الجسم'), findsOneWidget);
      expect(find.text('التمرين'), findsOneWidget);
      expect(find.text('ابدأ'), findsOneWidget);
    });
  });

  group('history', () {
    Future<void> runAndComplete(String clientSessionId, String id) async {
      final library = await h.backend.fetchCustomLibrary(locale: 'en');
      final release = <String, String>{
        for (final entry in library) entry.exerciseId: entry.release.id,
      };
      await h.backend.startCustomWorkout(
        clientSessionId: clientSessionId,
        customWorkoutId: id,
        title: 'Legs',
        restSeconds: 20,
        items: <CustomWorkoutStartItem>[
          CustomWorkoutStartItem(
            exerciseReleaseId: release[squat]!,
            targetKind: TargetKind.reps,
            targetValue: 12,
          ),
        ],
        startedAt: now.subtract(const Duration(minutes: 30)),
      );
      await h.backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now.subtract(const Duration(minutes: 10)),
        activeDurationSeconds: 600,
      );
    }

    Future<void> openHistory(WidgetTester tester, Locale locale) async {
      await pumpApp(tester, locale: locale);
      go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
    }

    testWidgets('a custom row has its title and the Custom chip, and opens '
        'its preview', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await runAndComplete('cw-run', 'w-1');
      await openHistory(tester, AzmLocales.english);
      final row = (await h.backend.fetchSessionHistory()).single;
      expect(row.isCustom, isTrue);
      expect(find.byKey(Key('history-custom-chip-${row.id}')), findsOneWidget);
      expect(find.byKey(Key('history-free-chip-${row.id}')), findsNothing);
      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Legs'), findsOneWidget);
      await tap(tester, 'history-session-${row.id}');
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
    });

    testWidgets('a deleted definition keeps the row and says so on tap', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await runAndComplete('cw-run', 'w-1');
      h.backend.deleteCustomWorkoutElsewhere('w-1');
      await openHistory(tester, AzmLocales.english);
      final row = (await h.backend.fetchSessionHistory()).single;
      expect(row.customWorkoutId, isNull);
      expect(find.text('Legs'), findsOneWidget);
      await tap(tester, 'history-session-${row.id}');
      expect(
        find.byKey(Key('history-custom-deleted-${row.id}')),
        findsOneWidget,
      );
      expect(find.text('This workout was deleted.'), findsOneWidget);
      expect(find.byKey(const Key('custom-preview')), findsNothing);
    });

    testWidgets('the Arabic row says «مخصص»', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await runAndComplete('cw-run', 'w-1');
      await openHistory(tester, AzmLocales.arabic);
      expect(find.text('مخصص'), findsOneWidget);
    });

    testWidgets('the list card shows "Last time" for a completed run', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await runAndComplete('cw-run', 'w-1');
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-card-last-w-1')), findsOneWidget);
      expect(find.text('Last time: Oct 29'), findsOneWidget);
    });
  });

  group('player and summary', () {
    testWidgets('a replay refused with CUSTOM_EXERCISE_UNAVAILABLE says so '
        'and offers the discard', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      h.backend.failNextWithKind(
        MockOperation.startCustomWorkout,
        AzmErrorKind.network,
      );
      await openPreview(tester);
      await tap(tester, 'workout-start');
      h.backend.draftCustomReleaseIds.add(
        CustomWorkoutFixtures.releaseIdOf('plank')!,
      );
      await h.container
          .read(activeWorkoutControllerProvider.notifier)
          .retrySync();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-start-refused')), findsOneWidget);
      expect(
        find.textContaining('An exercise in this custom workout is no longer'),
        findsOneWidget,
      );
      // The player's ticker belongs to the container.
      h.dispose();
    });

    testWidgets('the summary of a custom run offers no free-workout list', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openPreview(tester);
      await tap(tester, 'workout-start');
      final controller = h.container.read(
        activeWorkoutControllerProvider.notifier,
      );
      await controller.logSet(reps: 12);
      while (h.container.read(activeWorkoutControllerProvider)!.isRunning) {
        final workout = h.container.read(activeWorkoutControllerProvider)!;
        if (workout.currentStep!.isRest) {
          controller.skipRest();
        } else {
          await controller.skipSet();
        }
      }
      await h.settle();
      go(workoutSummaryLocation);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-summary')), findsOneWidget);
      expect(find.byKey(const Key('summary-more-workouts')), findsNothing);
      expect(find.text('Legs'), findsWidgets);
      // The player's ticker belongs to the container.
      h.dispose();
    });
  });

  group('REA4 C42 names', () {
    testWidgets('a new workout is named "Custom workout N"', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Custom workout 1'));
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      await tap(tester, 'custom-create');
      await tap(tester, 'custom-add-close');
      expect(find.text('Custom workout 2'), findsOneWidget);
    });

    testWidgets('Arabic default name «تمرين مخصص 1»', (tester) async {
      await pumpApp(tester, locale: AzmLocales.arabic);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      await tap(tester, 'custom-create');
      await tap(tester, 'custom-add-close');
      expect(find.text('تمرين مخصص 1'), findsOneWidget);
    });

    testWidgets('renaming to another workout\'s name is refused with a '
        'message; saving a taken name is refused too', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      h.backend.putCustomWorkout(stored('w-2', 'Arms'));
      await h.customWorkoutsStore.writeSafetyAcknowledged();
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutEditLocation('w-2'));
      await tester.pumpAndSettle();
      await tap(tester, 'custom-builder-rename');
      await tester.enterText(find.byType(TextField), ' legs ');
      await tap(tester, 'custom-rename-save');
      expect(find.byKey(const Key('custom-name-taken')), findsOneWidget);
      expect(
        find.text(
          'You already have a workout named “legs”. Choose another name.',
        ),
        findsOneWidget,
      );
      expect(find.text('Arms'), findsOneWidget);

      // Another device renamed w-1 to this workout's name meanwhile.
      h.backend.editCustomWorkoutElsewhere('w-1', name: 'Arms');
      await h.container
          .read(customWorkoutsControllerProvider.notifier)
          .refresh();
      await tester.pumpAndSettle();
      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-rest-done');
      final calls = h.backend.customSaveCalls.length;
      await tap(tester, 'custom-builder-save');
      expect(find.byKey(const Key('custom-name-taken')), findsOneWidget);
      expect(h.backend.customSaveCalls, hasLength(calls));
    });
  });
}

/// The mock with a gate on the library read, so the loading state shows.
class _GatedBackend extends MockBackend {
  _GatedBackend({super.clock});

  Completer<void>? libraryGate;

  @override
  Future<List<CustomLibraryEntry>> fetchCustomLibrary({
    required String locale,
  }) async {
    await libraryGate?.future;
    return super.fetchCustomLibrary(locale: locale);
  }
}
