import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/workout/domain/exercise_replacement.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';

/// RX1-D01..D03: the replace sheet's derived "similar" / "harder" rule, its
/// filter and its search over the catalog.
void main() {
  final catalog = Rx1Catalog.rows();
  ExerciseReleaseSummary bySlug(String slug) =>
      catalog.firstWhere((e) => e.exercise.slug == slug);
  List<String> slugs(Iterable<ExerciseReleaseSummary> rows) => <String>[
    for (final row in rows) row.exercise.slug,
  ];

  group('areas', () {
    test('muscle groups map onto 1.8.0 areas, plus full body', () {
      expect(ReplaceArea.ofMuscle('core'), ReplaceArea.abs);
      expect(ReplaceArea.ofMuscle('biceps'), ReplaceArea.arm);
      expect(ReplaceArea.ofMuscle('triceps'), ReplaceArea.arm);
      expect(ReplaceArea.ofMuscle('hamstrings'), ReplaceArea.legs);
      expect(ReplaceArea.ofMuscle('calves'), ReplaceArea.legs);
      expect(ReplaceArea.ofMuscle('glutes'), ReplaceArea.glutes);
      expect(ReplaceArea.ofMuscle('shoulders'), ReplaceArea.shoulders);
      expect(ReplaceArea.ofMuscle('full_body'), ReplaceArea.fullBody);
      expect(ReplaceArea.ofMuscle('a_new_code'), isNull);
    });

    test('the area follows the primary muscles; with none primary, all', () {
      expect(areasOf(bySlug('bodyweight-squat')), <ReplaceArea>{
        ReplaceArea.legs,
      });
      final unmarked = Rx1Catalog.exercise(
        id: 'x',
        exerciseId: 'x',
        slug: 'x',
        difficulty: 'beginner',
        name: 'X',
        primary: const <String>[],
        secondary: const <String>['chest', 'triceps'],
      );
      expect(areasOf(unmarked), <ReplaceArea>{
        ReplaceArea.chest,
        ReplaceArea.arm,
      });
    });
  });

  group('recommendations', () {
    test('similar shares a primary muscle at the same or a lower level; '
        'harder is the next level', () {
      final picks = recommendReplacements(bySlug('bodyweight-squat'), catalog);
      expect(slugs(picks.map((p) => p.exercise)), <String>[
        'wall-sit',
        'forward-lunge',
        'dumbbell-goblet-squat',
      ]);
      expect(picks.map((p) => p.kind), <ReplaceRecommendation>[
        ReplaceRecommendation.similar,
        ReplaceRecommendation.similar,
        ReplaceRecommendation.harder,
      ]);
    });

    test('the current exercise is never offered', () {
      final picks = recommendReplacements(bySlug('push-up'), catalog);
      expect(slugs(picks.map((p) => p.exercise)), <String>[
        'incline-push-up',
        'decline-push-up',
      ]);
    });

    test('with no exercise sharing a primary muscle, the same area', () {
      final picks = recommendReplacements(bySlug('calf-raise'), catalog);
      expect(slugs(picks.map((p) => p.exercise)), <String>[
        'bodyweight-squat',
        'wall-sit',
        'dumbbell-goblet-squat',
      ]);
    });

    test('named alternatives come first within a level', () {
      final squat = Rx1Catalog.exercise(
        id: '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01',
        exerciseId: Rx1Catalog.squatExerciseId,
        slug: 'bodyweight-squat',
        difficulty: 'beginner',
        name: 'Bodyweight squat',
        primary: const <String>['quadriceps'],
        alternatives: const <String>['b1000000-0000-4000-8000-000000000004'],
      );
      final picks = recommendReplacements(squat, catalog);
      expect(slugs(picks.take(2).map((p) => p.exercise)), <String>[
        'forward-lunge',
        'wall-sit',
      ]);
    });

    test('exercises needing no new equipment come first', () {
      final lunges = <ExerciseReleaseSummary>[
        bySlug('bodyweight-squat'),
        Rx1Catalog.exercise(
          id: 'k',
          exerciseId: 'k',
          slug: 'kettlebell-squat',
          difficulty: 'beginner',
          name: 'Kettlebell squat',
          primary: const <String>['quadriceps'],
          equipment: const <String, String>{'kettlebell': 'required'},
        ),
        bySlug('wall-sit'),
      ];
      final picks = recommendReplacements(lunges.first, lunges);
      expect(slugs(picks.map((p) => p.exercise)), <String>[
        'wall-sit',
        'kettlebell-squat',
      ]);
    });

    test('nothing in the area, or an unknown level, recommends nothing', () {
      expect(
        recommendReplacements(bySlug('dumbbell-biceps-curl'), catalog),
        isEmpty,
      );
      final unknown = Rx1Catalog.exercise(
        id: 'u',
        exerciseId: 'u',
        slug: 'u',
        difficulty: 'elite',
        name: 'U',
        primary: const <String>['quadriceps'],
      );
      expect(unknown.difficulty, ExerciseDifficulty.unknown);
      expect(recommendReplacements(unknown, catalog), isEmpty);
      expect(
        slugs(
          recommendReplacements(bySlug('wall-sit'), <ExerciseReleaseSummary>[
            ...catalog,
            unknown,
          ]).map((p) => p.exercise),
        ),
        isNot(contains('u')),
      );
    });
  });

  group('filter and search', () {
    test('the sheet opens on the current exercise\'s area', () {
      expect(
        initialReplaceFilter(bySlug('push-up')),
        const ReplaceFilter(area: ReplaceArea.chest),
      );
      final none = Rx1Catalog.exercise(
        id: 'n',
        exerciseId: 'n',
        slug: 'n',
        difficulty: 'beginner',
        name: 'N',
        primary: const <String>[],
      );
      expect(initialReplaceFilter(none).isActive, isFalse);
    });

    test('area, level and equipment narrow the list together', () {
      final squat = bySlug('bodyweight-squat');
      expect(
        slugs(
          replacementCandidates(
            squat,
            catalog,
            filter: const ReplaceFilter(area: ReplaceArea.legs),
          ),
        ),
        <String>[
          'wall-sit',
          'forward-lunge',
          'dumbbell-goblet-squat',
          'calf-raise',
        ],
      );
      expect(
        slugs(
          replacementCandidates(
            squat,
            catalog,
            filter: const ReplaceFilter(
              area: ReplaceArea.legs,
              difficulty: ExerciseDifficulty.intermediate,
            ),
          ),
        ),
        <String>['dumbbell-goblet-squat'],
      );
      expect(
        slugs(
          replacementCandidates(
            squat,
            catalog,
            filter: const ReplaceFilter(equipment: 'dumbbells'),
          ),
        ),
        <String>['dumbbell-goblet-squat', 'dumbbell-biceps-curl'],
      );
      final noKit = replacementCandidates(
        squat,
        catalog,
        filter: const ReplaceFilter(equipment: noEquipmentFilter),
      );
      expect(slugs(noKit), contains('plank'), reason: 'a mat is optional');
      expect(slugs(noKit), isNot(contains('dumbbell-goblet-squat')));
      expect(const ReplaceFilter(area: ReplaceArea.abs).activeCount, 1);
      expect(
        const ReplaceFilter(
          area: ReplaceArea.abs,
          equipment: noEquipmentFilter,
        ).copyWith(area: null),
        const ReplaceFilter(equipment: noEquipmentFilter),
      );
    });

    test('search folds case and Arabic forms, and never lists the current '
        'exercise', () {
      final squat = bySlug('bodyweight-squat');
      expect(
        slugs(replacementCandidates(squat, catalog, search: 'PUSH')),
        <String>['push-up', 'incline-push-up', 'decline-push-up'],
      );
      expect(
        slugs(replacementCandidates(squat, catalog, search: 'squat')),
        <String>['dumbbell-goblet-squat'],
      );
      final arabic = Rx1Catalog.rows(arabic: true);
      expect(
        slugs(
          replacementCandidates(
            arabic.first,
            arabic,
            // The diacritics typed are folded away.
            search: 'الطَّعن',
          ),
        ),
        <String>['forward-lunge'],
      );
      expect(
        slugs(replacementCandidates(arabic.first, arabic, search: 'plank')),
        <String>['plank'],
      );
    });
  });
}
