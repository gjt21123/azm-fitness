import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/domain/exercise_replacement.dart';
import 'package:azm_app/features/workout/presentation/workout_labels.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';

/// RX2 (REA4 C39/C40) and PF1's pure rules: the 2/2/1 buckets, the past
/// choices ranked by use, LG1's reps ↔ time helper, the title-case names,
/// "You may like" and the programme level.
void main() {
  ExerciseReleaseSummary row(
    String slug,
    String difficulty, {
    List<String> primary = const <String>['quadriceps'],
    bool hold = false,
  }) => Rx1Catalog.exercise(
    id: 'r-$slug',
    exerciseId: 'e-$slug',
    slug: slug,
    difficulty: difficulty,
    name: slug,
    primary: primary,
    hold: hold,
  );

  List<String> slugs(Iterable<ExerciseReleaseSummary> rows) =>
      rows.map((e) => e.exercise.slug).toList();

  final current = row('current', 'intermediate');
  final catalog = <ExerciseReleaseSummary>[
    current,
    row('same-1', 'intermediate'),
    row('same-2', 'intermediate'),
    row('same-3', 'intermediate'),
    row('easy-1', 'beginner'),
    row('easy-2', 'beginner'),
    row('easy-3', 'beginner'),
    row('hard-1', 'advanced'),
    row('hard-2', 'advanced'),
  ];

  group('C39 buckets', () {
    test('two at the same level, two easier, then one harder', () {
      final picks = recommendReplacements(current, catalog);
      expect(slugs(picks.map((p) => p.exercise)), <String>[
        'same-1',
        'same-2',
        'easy-1',
        'easy-2',
        'hard-1',
      ]);
      expect(picks.map((p) => p.kind), <ReplaceRecommendation>[
        ReplaceRecommendation.similar,
        ReplaceRecommendation.similar,
        ReplaceRecommendation.easier,
        ReplaceRecommendation.easier,
        ReplaceRecommendation.harder,
      ]);
    });

    test('a beginner exercise has no easier bucket', () {
      final picks = recommendReplacements(catalog[4], catalog);
      expect(
        picks.map((p) => p.kind),
        isNot(contains(ReplaceRecommendation.easier)),
      );
      expect(picks.last.kind, ReplaceRecommendation.harder);
      expect(picks.last.exercise.exercise.slug, 'current');
    });

    test('within a bucket the most used past choice comes first', () {
      final picks = recommendReplacements(
        current,
        catalog,
        pastCounts: const <String, int>{'e-same-3': 2, 'e-easy-3': 1},
      );
      expect(slugs(picks.map((p) => p.exercise)), <String>[
        'same-3',
        'same-1',
        'easy-3',
        'easy-1',
        'hard-1',
      ]);
    });
  });

  group('C39 past choices', () {
    final t0 = DateTime.utc(2026, 10, 1);

    test('recording counts per planned exercise; the planned one is never '
        'counted', () {
      var history = <String, List<ReplaceChoice>>{};
      history = recordReplaceChoice(
        history,
        plannedExerciseId: 'e-current',
        chosen: 'e-same-3',
        at: t0,
      );
      history = recordReplaceChoice(
        history,
        plannedExerciseId: 'e-current',
        chosen: 'e-same-3',
        at: t0.add(const Duration(days: 1)),
      );
      final unchanged = recordReplaceChoice(
        history,
        plannedExerciseId: 'e-current',
        chosen: 'e-current',
        at: t0,
      );
      expect(identical(unchanged, history), isTrue);
      expect(pastReplaceCounts(history, 'e-current'), <String, int>{
        'e-same-3': 2,
      });
      expect(pastReplaceCounts(history, 'e-other'), isEmpty);
    });

    test('ranked by count then recency; excluded, missing and current '
        'rows left out; at most five', () {
      final history = <String, List<ReplaceChoice>>{
        'e-current': <ReplaceChoice>[
          ReplaceChoice(exerciseId: 'e-easy-3', count: 1, lastUsed: t0),
          ReplaceChoice(
            exerciseId: 'e-hard-2',
            count: 1,
            lastUsed: t0.add(const Duration(days: 2)),
          ),
          ReplaceChoice(exerciseId: 'e-same-3', count: 4, lastUsed: t0),
          ReplaceChoice(exerciseId: 'e-same-1', count: 9, lastUsed: t0),
          ReplaceChoice(exerciseId: 'e-gone', count: 7, lastUsed: t0),
          ReplaceChoice(exerciseId: 'e-easy-1', count: 1, lastUsed: t0),
          ReplaceChoice(exerciseId: 'e-easy-2', count: 1, lastUsed: t0),
          ReplaceChoice(exerciseId: 'e-hard-1', count: 1, lastUsed: t0),
        ],
      };
      final past = pastReplacementChoices(
        current,
        catalog[1],
        catalog,
        history,
        exclude: const <String>{'e-same-1'},
      );
      expect(slugs(past), <String>[
        'same-3',
        'hard-2',
        'easy-3',
        'easy-1',
        'easy-2',
      ]);
    });

    test('the store document round-trips and a corrupt one reads empty', () {
      final history = <String, List<ReplaceChoice>>{
        'e-current': <ReplaceChoice>[
          ReplaceChoice(exerciseId: 'e-same-3', count: 3, lastUsed: t0),
        ],
      };
      final decoded = decodeReplaceHistory(encodeReplaceHistory(history));
      expect(decoded['e-current']!.single.exerciseId, 'e-same-3');
      expect(decoded['e-current']!.single.count, 3);
      expect(decoded['e-current']!.single.lastUsed, t0);
      expect(decodeReplaceHistory('not json'), isEmpty);
      expect(
        decodeReplaceHistory('{"e":[{"exercise_id":"x","count":0}]}'),
        isEmpty,
      );
    });

    test('the controller records and persists; sign-out clears it', () async {
      final backend = MockBackend();
      final store = InMemoryReplaceHistoryStore();
      final container = ProviderContainer(
        overrides: <Override>[
          backendProvider.overrideWithValue(backend),
          replaceHistoryStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(
        replaceHistoryControllerProvider.notifier,
      )..now = () => t0;
      await controller.record(plannedExerciseId: 'e-a', chosen: 'e-b');
      expect(store.value['e-a']!.single.count, 1);
      expect(
        container.read(replaceHistoryControllerProvider)['e-a'],
        isNotNull,
      );
      await backend.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(replaceHistoryControllerProvider), isEmpty);
      expect(store.value, isEmpty);
    });
  });

  group('C40 unit on replace (LG1 constants)', () {
    test('reps to seconds: 2 s a rep, a multiple of 5, within 10–120', () {
      expect(secondsForReps(1), 10);
      expect(secondsForReps(12), 25);
      expect(secondsForReps(15), 30);
      expect(secondsForReps(100), 120);
      expect(secondsForReps(4, secondsPerRep: 4), 20);
    });

    test('seconds to reps: rounded halves within 4–16', () {
      expect(repsForSeconds(30), 15);
      expect(repsForSeconds(5), 4);
      expect(repsForSeconds(60), 16);
    });

    ItemSnapshot item(TargetKind kind, num value) => ItemSnapshot(
      sortOrder: 1,
      targetKind: kind,
      targetMin: value,
      targetMax: value,
      sets: 2,
      restSeconds: 30,
    );

    test('a counted slot given a hold becomes seconds; a hold slot given a '
        'counted exercise becomes reps; otherwise unchanged', () {
      final squat = row('bodyweight-squat', 'beginner');
      final plank = row('plank', 'beginner', hold: true);
      final toHold = convertReplacedTarget(
        item(TargetKind.reps, 12),
        planned: squat,
        replacement: plank,
      );
      expect(toHold.targetKind, TargetKind.duration);
      expect(toHold.targetMin, 25);
      expect(toHold.sets, 2);
      final toReps = convertReplacedTarget(
        item(TargetKind.duration, 30),
        planned: plank,
        replacement: squat,
      );
      expect(toReps.targetKind, TargetKind.reps);
      expect(toReps.targetMin, 15);
      final same = item(TargetKind.duration, 45);
      expect(
        convertReplacedTarget(same, planned: squat, replacement: squat),
        same,
      );
      expect(isHoldExercise(plank), isTrue);
      expect(isHoldExercise(squat), isFalse);
    });
  });

  group('PF1 labels and lists', () {
    test('English names in title case; the rest kept as written', () {
      expect(displayExerciseName('Bodyweight squat'), 'Bodyweight Squat');
      expect(displayExerciseName('Push-up'), 'Push-up');
      expect(displayExerciseName('Dumbbell RDL'), 'Dumbbell RDL');
      expect(displayExerciseName('سكوات بوزن الجسم'), 'سكوات بوزن الجسم');
    });

    test('the programme level', () {
      expect(programLevel('beginner'), ExerciseDifficulty.beginner);
      expect(programLevel('advanced'), ExerciseDifficulty.advanced);
      expect(programLevel('elite'), isNull);
    });

    FreeWorkoutListing listing(
      String id,
      WorkoutFocus focus, {
      WorkoutArea? area,
    }) => FreeWorkoutListing(
      workoutId: id,
      focus: focus,
      difficulty: ExerciseDifficulty.beginner,
      sortOrder: 1,
      slug: id,
      workoutReleaseId: 'r-$id',
      estimatedDurationSeconds: 600,
      title: id,
      area: area,
    );

    test('"You may like": the same area first, then the same focus, never '
        'itself, at most six', () {
      final abs = WorkoutArea.values.first;
      final self = listing('self', WorkoutFocus.core, area: abs);
      final rows = <FreeWorkoutListing>[
        self,
        listing('focus-1', WorkoutFocus.core),
        listing('area-1', WorkoutFocus.fullBody, area: abs),
        listing('other', WorkoutFocus.lowerBody),
        for (var i = 2; i < 9; i++) listing('focus-$i', WorkoutFocus.core),
      ];
      final related = relatedFreeWorkouts(self, rows);
      expect(related.map((r) => r.workoutId).toList(), <String>[
        'area-1',
        'focus-1',
        'focus-2',
        'focus-3',
        'focus-4',
        'focus-5',
      ]);
    });
  });
}
