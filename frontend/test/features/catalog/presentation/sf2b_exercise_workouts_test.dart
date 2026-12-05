import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../support/workout_test_harness.dart';

/// SF2b, DEF-08 (D-028): the exercise detail's "workouts with this exercise"
/// action, in both locales, through the whole app on the mocks: success with
/// each destination, empty, and error with retry.
void main() {
  const squat = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> openDetail(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go('${AzmRoutes.exercisesPath}/$squat');
    await tester.pumpAndSettle();
    final action = find.byKey(const Key('exercise-workouts-action'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  // The rows `push`, so the top route is the last imperative match, not
  // the base URI.
  String location() {
    final configuration = h.container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration;
    final last = configuration.last;
    return (last is ImperativeRouteMatch ? last.matches.uri : configuration.uri)
        .toString();
  }

  Finder row(String workoutReleaseId) =>
      find.byKey(Key('exercise-workout-$workoutReleaseId'));

  testWidgets('enrolled (English): every workout, each with its destination', (
    tester,
  ) async {
    await h.enroll();
    await openDetail(tester, AzmLocales.english);

    expect(find.byKey(const Key('exercise-workouts-sheet')), findsOneWidget);
    expect(find.text('Workouts with this exercise'), findsWidgets);
    expect(
      find.descendant(
        of: row(MockBackend.workoutReleaseOneId),
        matching: find.text('Warm-up start'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row(MockBackend.workoutReleaseOneId),
        matching: find.text('2 min · In your program'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row(MockBackend.workoutReleaseTwoId),
        matching: find.text('15 min · In your program'),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      row(FreeWorkoutFixtures.premiumReleaseId),
      100,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      find.descendant(
        of: row(FreeWorkoutFixtures.premiumReleaseId),
        matching: find.byIcon(Icons.lock_outline),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      row(MockBackend.workoutReleaseOneId),
      -100,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    await tester.tap(row(MockBackend.workoutReleaseOneId));
    await tester.pumpAndSettle();
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
    expect(find.byKey(const Key('exercise-workouts-sheet')), findsNothing);
  });

  testWidgets('not enrolled (Arabic RTL): a programme workout opens the '
      'programme, a free one its free preview', (tester) async {
    await openDetail(tester, AzmLocales.arabic);

    final sheet = find.byKey(const Key('exercise-workouts-sheet'));
    expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
    expect(find.text('التمارين التي تحوي هذه الحركة'), findsWidgets);
    expect(
      find.descendant(
        of: row(MockBackend.workoutReleaseOneId),
        matching: find.text('بداية الإحماء'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row(MockBackend.workoutReleaseOneId),
        matching: find.text('دقيقتان · ضمن برنامج'),
      ),
      findsOneWidget,
    );
    await tester.tap(row(MockBackend.workoutReleaseOneId));
    await tester.pumpAndSettle();
    expect(
      location(),
      programDetailLocation(MockBackend.knownProgramReleaseId),
    );

    h.container.read(routerProvider).go('${AzmRoutes.exercisesPath}/$squat');
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('exercise-workouts-action')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exercise-workouts-action')));
    await tester.pumpAndSettle();
    final free = row(FreeWorkoutFixtures.fullBodyAReleaseId);
    await tester.scrollUntilVisible(
      free,
      100,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      find.descendant(of: free, matching: find.textContaining('تمرين جاهز')),
      findsOneWidget,
    );
    await tester.tap(free);
    await tester.pumpAndSettle();
    expect(
      location(),
      AzmRoutes.freeWorkoutPreviewLocation(
        FreeWorkoutFixtures.fullBodyAReleaseId,
      ),
    );
  });

  testWidgets('an error offers retry, then the list loads', (tester) async {
    h.backend.failNextWithKind(
      MockOperation.fetchWorkoutsWithExercise,
      AzmErrorKind.network,
    );
    await openDetail(tester, AzmLocales.english);
    expect(find.byKey(const Key('exercise-workouts-error')), findsOneWidget);
    expect(find.text('The workouts could not be loaded.'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exercise-workouts-error')), findsNothing);
    expect(row(MockBackend.workoutReleaseOneId), findsOneWidget);
  });

  testWidgets('an exercise in no workout says so', (tester) async {
    h.dispose();
    h = WorkoutHarness(
      overrides: <Override>[
        workoutsWithExerciseProvider.overrideWith(
          (ref, id) async => const <ExerciseWorkoutView>[],
        ),
      ],
    );
    await openDetail(tester, AzmLocales.arabic);
    expect(find.byKey(const Key('exercise-workouts-empty')), findsOneWidget);
    expect(find.text('لا يوجد تمرين يحوي هذه الحركة بعد.'), findsOneWidget);
  });

  testWidgets('QA2-F17/F26: loading shows a named spinner', (tester) async {
    final handle = tester.ensureSemantics();
    final pending = Completer<List<ExerciseWorkoutView>>();
    h.dispose();
    h = WorkoutHarness(
      overrides: <Override>[
        workoutsWithExerciseProvider.overrideWith((ref, id) => pending.future),
      ],
    );
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go('${AzmRoutes.exercisesPath}/$squat');
    await tester.pumpAndSettle();
    final action = find.byKey(const Key('exercise-workouts-action'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('exercise-workouts-loading')), findsOneWidget);
    expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
    pending.complete(const <ExerciseWorkoutView>[]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exercise-workouts-empty')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('QA2-F26: a server error offers retry', (tester) async {
    h.backend.failNextWithKind(
      MockOperation.fetchWorkoutsWithExercise,
      AzmErrorKind.server,
    );
    await openDetail(tester, AzmLocales.english);
    expect(find.byKey(const Key('exercise-workouts-error')), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(row(MockBackend.workoutReleaseOneId), findsOneWidget);
  });
}
