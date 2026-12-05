import 'dart:convert' show jsonDecode;
import 'dart:io' show File;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workout_test_harness.dart';

/// The actual AZM full-body-a bilingual notes, read without inventing prose.
/// This projects owned content onto the contract mock's detail read, not onto
/// the History row: production History only contains release identity/title.
String dr16OwnedHistoryNotes(Locale locale) {
  final doc = jsonDecode(
    File('../backend/content/program-catalog.v1.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final workout = (doc['workouts'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .singleWhere((w) => w['slug'] == 'full-body-a');
  return ((workout['translations'] as Map<String, dynamic>)[locale.languageCode]
          as Map<String, dynamic>)['notes']
      as String;
}

Future<WorkoutHarness> pumpDr16HistoryPreview(
  WidgetTester tester,
  Locale locale, {
  required String? notes,
}) async {
  final now = DateTime.utc(2026, 10, 20, 9);
  final h = WorkoutHarness(
    clock: ManualWorkoutClock(start: now),
    overrides: <Override>[
      nowProvider.overrideWithValue(now.toLocal()),
      workoutReleaseProvider.overrideWith((ref, id) async {
        final release = await ref
            .watch(backendProvider)
            .fetchWorkoutRelease(
              locale: ref.watch(activeContentLocaleProvider),
              workoutReleaseId: id,
            );
        return release == null
            ? null
            : WorkoutReleaseView.fromJson(<String, dynamic>{
                ...release.toJson(),
                'translations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'title': release.translation!.title,
                    'notes': notes,
                  },
                ],
              });
      }),
    ],
  );
  addTearDown(h.dispose);
  const id = 'dr16-history-intro';
  final start = await h.backend.startFreeWorkout(
    clientSessionId: id,
    workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
    startedAt: now.subtract(const Duration(minutes: 30)),
  );
  final first = start.exercises.reduce(
    (a, b) => a.sortOrder < b.sortOrder ? a : b,
  );
  await h.backend.recordSetLogs(
    clientSessionId: id,
    sets: <SetLogInput>[
      SetLogInput(
        clientSetId: '$id-set',
        sessionExerciseId: first.sessionExerciseId,
        setNumber: 1,
        completionState: SetCompletionState.completed,
        performedAt: now.subtract(const Duration(minutes: 25)),
        reps: 10,
      ),
    ],
  );
  await h.backend.abandonWorkout(
    clientSessionId: id,
    finishedAt: now.subtract(const Duration(minutes: 15)),
    activeDurationSeconds: 540,
  );
  final source = (await h.backend.fetchSessionHistory()).single;
  tester.view.physicalSize = const Size(1275, 2760);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 72, bottom: 102);
  addTearDown(tester.view.reset);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: h.container, child: const AzmApp()),
  );
  await tester.pumpAndSettle();
  final router = h.container.read(routerProvider);
  router.go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
  await tester.pumpAndSettle();
  final row = find.byKey(Key('history-session-${source.id}'));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(router.canPop(), isTrue);
  expect(find.byType(BackButton).hitTestable(), findsOneWidget);
  expect(find.byKey(const Key('workout-preview-footer')), findsOneWidget);
  expect(h.workout, isNull);
  return h;
}
