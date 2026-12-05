import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/custom_workouts/application/custom_workout_builder.dart';
import 'package:azm_app/features/home/presentation/home_week.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// CW1b-2 (RFC-0008 §C.6, §I.2 criteria 1 (run), 3 and 4) on the contract
/// mock: the plan equals the shared vectors, a custom run starts online and
/// offline, its stored document carries the start payload and survives a
/// kill, every replay sends the same items through `start_custom_workout`,
/// `CUSTOM_EXERCISE_UNAVAILABLE` is final, D-033 holds, history keeps the
/// title of a deleted definition, and REA4 C42's name rules.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;
  final jumpingJack = CustomWorkoutFixtures.exerciseIdOf('jumping-jack')!;

  Future<Map<String, CustomLibraryEntry>> library({
    String locale = 'en',
  }) async {
    final entries = await h.backend.fetchCustomLibrary(locale: locale);
    return <String, CustomLibraryEntry>{
      for (final entry in entries) entry.exerciseId: entry,
    };
  }

  CustomWorkout definition({
    String id = 'cw-1',
    String name = 'Morning',
    int rest = 20,
    List<(String, TargetKind, int)>? items,
  }) => CustomWorkout(
    id: id,
    name: name,
    restSeconds: rest,
    revision: 1,
    updatedAt: DateTime.utc(2026, 10, 29, 8),
    items: <CustomWorkoutItem>[
      for (final (index, (exerciseId, kind, value))
          in (items ??
                  <(String, TargetKind, int)>[
                    (jumpingJack, TargetKind.duration, 30),
                    (squat, TargetKind.reps, 12),
                    (plank, TargetKind.duration, 20),
                  ])
              .indexed)
        CustomWorkoutItem(
          sortOrder: index + 1,
          exerciseId: exerciseId,
          targetKind: kind,
          targetValue: value,
        ),
    ],
  );

  Future<CustomWorkout> saved({String name = 'Morning'}) async {
    final draft = definition(name: name);
    final result = await h.backend.saveCustomWorkout(
      customWorkoutId: draft.id,
      baseRevision: null,
      name: draft.name,
      restSeconds: draft.restSeconds,
      items: draft.items,
    );
    return result;
  }

  Future<void> startCustom(
    CustomWorkout workout, {
    String locale = 'en',
  }) async {
    await h.controller.startCustom(
      definition: workout,
      library: await library(locale: locale),
      contentLocale: locale,
    );
  }

  Future<void> skipToTheEnd(WorkoutHarness harness) async {
    while (harness.workout!.isRunning) {
      if (harness.workout!.currentStep!.isRest) {
        harness.controller.skipRest();
      } else {
        await harness.controller.skipSet();
      }
    }
    await harness.settle();
  }

  group('WorkoutPlan.fromCustom (custom-snapshot-vectors.v1.json 1.0.0)', () {
    final vectors = jsonDecode(
      File('../contracts/backend/custom-snapshot-vectors.v1.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;

    for (final raw in (vectors['cases'] as List<dynamic>)) {
      final vector = raw as Map<String, dynamic>;
      test(
        '${vector['name']}: the device plan is the server snapshot',
        () async {
          final byExercise = await library();
          final items = (vector['items'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
          final workout = CustomWorkout(
            id: 'v',
            name: 'Vector',
            restSeconds: vector['rest_seconds'] as int,
            revision: 1,
            updatedAt: DateTime.utc(2026),
            items: <CustomWorkoutItem>[
              for (final (index, item) in items.indexed)
                CustomWorkoutItem(
                  sortOrder: index + 1,
                  exerciseId: CustomWorkoutFixtures.exerciseIdOf(
                    item['exercise'] as String,
                  )!,
                  targetKind: customTargetKindFromWire(item['target_kind']),
                  targetValue: item['target_value'] as int,
                ),
            ],
          );
          final plan = WorkoutPlan.fromCustom(workout, library: byExercise);
          final expected = (vector['expected'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
          expect(plan.exercises, hasLength(expected.length));
          expect(plan.workoutReleaseId, customPlanReleaseId);
          expect(plan.title, 'Vector');
          for (final (index, row) in expected.indexed) {
            final exercise = plan.exercises[index];
            final release = CustomWorkoutFixtures.releaseIdOf(
              items[index]['exercise'] as String,
            );
            expect(exercise.sortOrder, row['sort_order']);
            expect(exercise.workoutItemId, customPlanItemId(index + 1));
            expect(exercise.exerciseReleaseId, release);
            expect(exercise.prescribedExerciseReleaseId, release);
            expect(exercise.substitutionReason, row['substitution_reason']);
            final prescription = row['prescription'] as Map<String, dynamic>;
            expect(exercise.prescription.toJson(), <String, dynamic>{
              'snapshot_version': prescription['snapshot_version'],
              'block': prescription['block'],
              'item': prescription['item'],
            }, reason: '`origin` is the only key the 1.x model does not keep');
          }
          // One straight block, one set each, the rest between exercises and
          // none after the last.
          final rest = vector['rest_seconds'] as int;
          expect(plan.workStepCount, items.length);
          expect(
            plan.steps.where((step) => step.isRest).length,
            rest > 0 ? items.length - 1 : 0,
          );
          // The start payload is the vector's items, resolved.
          expect(
            plan.customStartItems.map((item) => item.toJson()).toList(),
            <Map<String, dynamic>>[
              for (final item in items)
                <String, dynamic>{
                  'exercise_release_id': CustomWorkoutFixtures.releaseIdOf(
                    item['exercise'] as String,
                  ),
                  'target_kind': item['target_kind'],
                  'target_value': item['target_value'],
                },
            ],
          );
        },
      );
    }

    test('an item outside the library cannot be planned', () async {
      final byExercise = await library()
        ..remove(plank);
      expect(
        () => WorkoutPlan.fromCustom(definition(), library: byExercise),
        throwsStateError,
      );
    });

    test('the server snapshot attaches row by row on sort_order', () async {
      final workout = await saved();
      await startCustom(workout);
      await h.controller.flush();
      final plan = h.workout!.plan;
      expect(plan.hasSnapshot, isTrue);
      expect(plan.exercises.map((e) => e.workoutItemId), <String>[
        'custom:1',
        'custom:2',
        'custom:3',
      ]);
    });
  });

  group('start and replay', () {
    test('a custom start is usable before the server answers and syncs '
        'through start_custom_workout with the played items', () async {
      final workout = await saved();
      await startCustom(workout);
      final before = h.workout!;
      expect(before.session.isCustom, isTrue);
      expect(before.session.customTitle, 'Morning');
      expect(before.session.customWorkoutId, workout.id);
      expect(before.session.customRestSeconds, 20);
      expect(before.phase, WorkoutPhase.activeWork);
      expect(before.plan.title, 'Morning');

      await h.controller.flush();
      final after = h.workout!;
      expect(after.session.startSynced, isTrue);
      expect(after.syncState, WorkoutSyncState.synced);
      expect(h.backend.customStartCalls, hasLength(1));
      expect(
        h.backend.customStartCalls.single.map((i) => i.toJson()).toList(),
        before.session.customItems.map((i) => i.toJson()).toList(),
      );
      final server = await h.backend.fetchSessionByClientId(
        after.clientSessionId,
      );
      expect(server!.isCustom, isTrue);
      expect(server.customTitle, 'Morning');
      expect(server.customWorkoutId, workout.id);
    });

    test('time mode is a play choice: the payload keeps the targets', () async {
      h.dispose();
      h = WorkoutHarness(
        overrides: <Override>[workoutTimeModeProvider.overrideWithValue(true)],
      );
      final workout = await saved();
      await startCustom(workout);
      expect(h.workout!.plan.isTimeMode, isTrue);
      await h.controller.flush();
      expect(
        h.backend.customStartCalls.single.map((i) => i.targetKind),
        <TargetKind>[TargetKind.duration, TargetKind.reps, TargetKind.duration],
      );
      expect(h.backend.customStartCalls.single.map((i) => i.targetValue), <int>[
        30,
        12,
        20,
      ]);
    });

    test('an offline start is kept, the player runs, and the retry replays '
        'start_custom_workout with the same client id and items', () async {
      final workout = await saved();
      h.backend.failNextWithKind(
        MockOperation.startCustomWorkout,
        AzmErrorKind.network,
      );
      await startCustom(workout);
      await h.settle();
      expect(h.workout!.isOffline, isTrue);
      expect(h.workout!.startRefused, isFalse);
      final clientSessionId = h.workout!.clientSessionId;

      await h.controller.logSet(durationSeconds: 30);
      await h.controller.retrySync();
      final synced = h.workout!;
      expect(synced.clientSessionId, clientSessionId);
      expect(synced.session.startSynced, isTrue);
      expect(synced.session.pendingSetLogs, isEmpty);
      // The mock records a call once it passes the forced network
      // failure: the replay sends the items stored at the start.
      expect(h.backend.customStartCalls, hasLength(1));
      expect(
        h.backend.customStartCalls.single.map((i) => i.toJson()).toList(),
        synced.session.customItems.map((i) => i.toJson()).toList(),
      );
    });

    test('a custom run survives a kill: restored paused, replayed through '
        'start_custom_workout, completed and in history', () async {
      final workout = await saved();
      h.backend.failNextWithKind(
        MockOperation.startCustomWorkout,
        AzmErrorKind.network,
      );
      await startCustom(workout);
      await h.settle();
      await h.controller.logSet(durationSeconds: 30);
      await h.settle();
      final clientSessionId = h.workout!.clientSessionId;
      final stored = (await h.store.load())!.toJson();
      expect(stored['schema_version'], 1);
      expect(stored['custom_title'], 'Morning');
      expect(stored['custom_workout_id'], workout.id);
      expect(stored['custom_rest_seconds'], 20);
      expect(stored['custom_items'], hasLength(3));
      h.dispose(); // `am force-stop`: nothing in memory survives.

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      final restored = restarted.workout!;
      expect(restored.resumedFromStorage, isTrue);
      expect(restored.phase, WorkoutPhase.paused);
      expect(restored.session.isCustom, isTrue);
      expect(restored.clientSessionId, clientSessionId);

      await restarted.settle();
      expect(restarted.workout!.session.startSynced, isTrue);
      expect(restarted.backend.customStartCalls, isNotEmpty);

      restarted.controller.resume();
      await skipToTheEnd(restarted);
      expect(restarted.workout!.phase, WorkoutPhase.completed);
      expect(restarted.workout!.isSynced, isTrue);
      expect(restarted.workout!.programCompleted, isFalse);

      final history = await restarted.backend.fetchSessionHistory();
      final row = history.singleWhere(
        (s) => s.clientSessionId == clientSessionId,
      );
      expect(row.isCustom, isTrue);
      expect(row.customTitle, 'Morning');
      expect(row.status, WorkoutSessionStatus.completed);
      expect(lastCompletedByCustomWorkout(history).keys, <String>[workout.id]);
    });

    test('CUSTOM_EXERCISE_UNAVAILABLE during a replay is final and the '
        'document can be discarded', () async {
      final workout = await saved();
      h.backend.failNextWithKind(
        MockOperation.startCustomWorkout,
        AzmErrorKind.network,
      );
      await startCustom(workout);
      await h.settle();
      // The plank's release is unknown to the server by the time the replay
      // lands (a draft, `not_published`), whatever its start time.
      h.backend.draftCustomReleaseIds.add(
        CustomWorkoutFixtures.releaseIdOf('plank')!,
      );
      await h.controller.retrySync();
      final refused = h.workout!;
      expect(refused.startRefused, isTrue);
      expect(refused.failure!.code, AzmErrorCode.customExerciseUnavailable);
      expect(refused.failure!.details['index'], 2);

      await h.controller.discardRefusedStart();
      expect(h.workout, isNull);
      expect(await h.store.load(), isNull);
    });

    test('an exercise unlisted after an offline start still lands (the '
        'started-before allowance)', () async {
      final workout = await saved();
      h.backend.failNextWithKind(
        MockOperation.startCustomWorkout,
        AzmErrorKind.network,
      );
      await startCustom(workout);
      await h.settle();
      h.clock.advance(const Duration(minutes: 1));
      h.backend.unlistCustomExercise(plank);
      await h.controller.retrySync();
      expect(h.workout!.session.startSynced, isTrue);
      expect(h.workout!.startRefused, isFalse);
    });

    test('D-033: a custom run with zero completed sets ends abandoned and '
        'counts nowhere', () async {
      final workout = await saved();
      await startCustom(workout);
      await h.controller.flush();
      await skipToTheEnd(h);
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      final server = await h.backend.fetchSessionByClientId(
        h.workout!.clientSessionId,
      );
      expect(server!.status, WorkoutSessionStatus.abandoned);
      final totals = await h.backend.fetchMetricsTotals();
      expect(totals.sessionsCompleted, 0);
      final history = await h.backend.fetchSessionHistory();
      expect(lastCompletedByCustomWorkout(history), isEmpty);
    });

    test('a deleted definition keeps its history title and the run is '
        'stored without an id', () async {
      final workout = await saved();
      await h.backend.deleteCustomWorkout(workout.id);
      await startCustom(workout);
      await h.controller.logSet(durationSeconds: 30);
      await skipToTheEnd(h);
      expect(h.workout!.phase, WorkoutPhase.completed);
      final row = (await h.backend.fetchSessionHistory()).single;
      expect(row.isCustom, isTrue);
      expect(row.customWorkoutId, isNull);
      expect(row.customTitle, 'Morning');
      expect(row.isFree, isTrue, reason: 'check isCustom first');
    });

    test('a content-language switch renames the exercises from the custom '
        'library; the title is the user\'s', () async {
      final workout = await saved();
      await startCustom(workout);
      await h.controller.flush();
      final englishName = h.workout!.plan.exercises[1].displayName;
      await h.controller.relocalize('ar');
      final plan = h.workout!.plan;
      expect(h.workout!.session.contentLocale, 'ar');
      expect(plan.exercises[1].displayName, isNot(englishName));
      expect(plan.title, 'Morning');
      expect(plan.hasSnapshot, isTrue);
    });
  });

  group('stored document', () {
    test('a custom document round-trips with its additive keys', () async {
      final workout = await saved();
      await startCustom(workout);
      final session = h.workout!.session;
      final copy = LocalWorkoutSession.fromJson(
        jsonDecode(jsonEncode(session.toJson())) as Map<String, dynamic>,
      );
      expect(copy.isCustom, isTrue);
      expect(copy.customWorkoutId, session.customWorkoutId);
      expect(copy.customTitle, session.customTitle);
      expect(copy.customRestSeconds, session.customRestSeconds);
      expect(
        copy.customItems.map((i) => i.toJson()).toList(),
        session.customItems.map((i) => i.toJson()).toList(),
      );
      expect(copy.plan.workoutReleaseId, customPlanReleaseId);
      // copyWith keeps them.
      expect(copy.copyWith(stepIndex: 1).customTitle, 'Morning');
    });

    test('a programme or free document writes no custom key, and an older '
        'document without them restores as before', () async {
      await h.startDayTwo();
      final json = h.workout!.session.toJson();
      for (final key in <String>[
        'custom_workout_id',
        'custom_title',
        'custom_rest_seconds',
        'custom_items',
      ]) {
        expect(json.containsKey(key), isFalse, reason: key);
      }
      final restored = LocalWorkoutSession.fromJson(json);
      expect(restored.isCustom, isFalse);
      expect(restored.isFree, isFalse);
      expect(restored.customItems, isEmpty);
    });
  });

  group('REA4 C42 names', () {
    String template(int n) => 'Custom workout $n';

    test('the default name is numbered with the lowest free number, '
        'ignoring case and spaces', () {
      expect(
        defaultCustomWorkoutName(const <String>[], template),
        'Custom workout 1',
      );
      expect(
        defaultCustomWorkoutName(<String>[
          ' custom WORKOUT 1 ',
          'Custom workout 2',
          'Custom workout 4',
        ], template),
        'Custom workout 3',
      );
      expect(
        defaultCustomWorkoutName(<String>[
          'تمرين مخصص 1',
        ], (n) => 'تمرين مخصص $n'),
        'تمرين مخصص 2',
      );
    });

    test('a name is taken by another definition, never by itself', () {
      final workouts = <CustomWorkout>[
        definition(id: 'a', name: 'Legs Day'),
        definition(id: 'b', name: 'تمرين الصباح'),
      ];
      expect(customNameTaken('legs  day', workouts), isTrue);
      expect(customNameTaken(' Legs Day ', workouts, ownId: 'a'), isFalse);
      expect(customNameTaken('Legs Day', workouts, ownId: 'b'), isTrue);
      expect(customNameTaken('تمرين الصباح', workouts), isTrue);
      expect(customNameTaken('Arms', workouts), isFalse);
      // The server's own limits are unchanged.
      expect(CustomWorkoutLimits.maxNameLength, 50);
      expect(CustomWorkoutLimits.maxItems, 30);
      expect(CustomWorkoutLimits.maxWorkouts, 50);
    });

    test('Last time is matched by custom_workout_id', () {
      WorkoutSessionSummary row(String id, String? custom, String? day) =>
          WorkoutSessionSummary(
            id: id,
            clientSessionId: 'c-$id',
            planDayId: null,
            status: day == null
                ? WorkoutSessionStatus.abandoned
                : WorkoutSessionStatus.completed,
            startedAt: DateTime.utc(2026, 10, 20),
            finishedLocalDate: day,
            customWorkoutId: custom,
            customTitle: 'Mine',
          );
      final last = lastCompletedByCustomWorkout(<WorkoutSessionSummary>[
        row('1', 'w', '2026-10-20'),
        row('2', 'w', '2026-10-27'),
        row('3', 'x', null),
        row('4', null, '2026-10-28'),
      ]);
      expect(last.keys, <String>['w']);
      expect(last['w'], DateTime(2026, 10, 27));
    });
  });
}
