import 'package:azm_app/core/models/catalog.dart';

/// RX1: a catalog shaped like CNT1's (`backend/content/exercise-catalog.v1.json`)
/// for the replace sheet, since the contract mock lists two exercises. The
/// squat and the push-up keep the contract fixtures' ids, so they are the
/// day-2 workout's own exercises.
class Rx1Catalog {
  const Rx1Catalog._();

  static const String squatExerciseId = '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10';
  static const String pushUpExerciseId = '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11';

  static const String wallSit = 'a1000000-0000-4000-8000-000000000003';
  static const String lunge = 'a1000000-0000-4000-8000-000000000004';
  static const String gobletSquat = 'a1000000-0000-4000-8000-000000000005';
  static const String inclinePushUp = 'a1000000-0000-4000-8000-000000000006';
  static const String declinePushUp = 'a1000000-0000-4000-8000-000000000007';
  static const String plank = 'a1000000-0000-4000-8000-000000000008';
  static const String curl = 'a1000000-0000-4000-8000-000000000009';
  static const String calfRaise = 'a1000000-0000-4000-8000-000000000010';

  static ExerciseReleaseSummary exercise({
    required String id,
    required String exerciseId,
    required String slug,
    required String difficulty,
    required String name,
    required List<String> primary,
    List<String> secondary = const <String>[],
    Map<String, String> equipment = const <String, String>{},
    List<String> alternatives = const <String>[],
    bool hold = false,
  }) {
    return ExerciseReleaseSummary.fromJson(<String, dynamic>{
      'id': id,
      'exercise_id': exerciseId,
      'release_number': 1,
      'difficulty': difficulty,
      // HLD1: the stored flag of data-access 1.11.0 (D-058).
      'hold': hold,
      'exercise': <String, dynamic>{'slug': slug},
      'translations': <Map<String, dynamic>>[
        <String, dynamic>{'name': name, 'summary': '$name summary'},
      ],
      'muscles': <Map<String, dynamic>>[
        for (final code in primary)
          <String, dynamic>{
            'role': 'primary',
            'muscle_group': <String, dynamic>{'code': code},
          },
        for (final code in secondary)
          <String, dynamic>{
            'role': 'secondary',
            'muscle_group': <String, dynamic>{'code': code},
          },
      ],
      'equipment': <Map<String, dynamic>>[
        for (final entry in equipment.entries)
          <String, dynamic>{
            'requirement': entry.value,
            'equipment': <String, dynamic>{'code': entry.key},
          },
      ],
      'media': const <Map<String, dynamic>>[],
      if (alternatives.isNotEmpty)
        'alternatives': <Map<String, dynamic>>[
          for (final (index, alternative) in alternatives.indexed)
            <String, dynamic>{
              'sort_order': index + 1,
              'alternative_exercise_id': alternative,
            },
        ],
    });
  }

  /// In the catalog's order. [arabic] names the rows in Arabic.
  static List<ExerciseReleaseSummary> rows({bool arabic = false}) {
    String n(String en, String ar) => arabic ? ar : en;
    return <ExerciseReleaseSummary>[
      exercise(
        id: '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01',
        exerciseId: squatExerciseId,
        slug: 'bodyweight-squat',
        difficulty: 'beginner',
        name: n('Bodyweight squat', 'سكوات بوزن الجسم'),
        primary: <String>['quadriceps'],
        secondary: <String>['glutes'],
      ),
      exercise(
        id: '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02',
        exerciseId: pushUpExerciseId,
        slug: 'push-up',
        difficulty: 'beginner',
        name: n('Push-up', 'تمرين الضغط'),
        primary: <String>['chest'],
        secondary: <String>['triceps'],
      ),
      exercise(
        id: wallSit,
        exerciseId: 'b1000000-0000-4000-8000-000000000003',
        slug: 'wall-sit',
        difficulty: 'beginner',
        name: n('Wall sit', 'الجلوس على الحائط'),
        primary: <String>['quadriceps'],
        hold: true,
      ),
      exercise(
        id: lunge,
        exerciseId: 'b1000000-0000-4000-8000-000000000004',
        slug: 'forward-lunge',
        difficulty: 'beginner',
        name: n('Forward lunge', 'الطعن الأمامي'),
        primary: <String>['quadriceps'],
        secondary: <String>['glutes'],
      ),
      exercise(
        id: gobletSquat,
        exerciseId: 'b1000000-0000-4000-8000-000000000005',
        slug: 'dumbbell-goblet-squat',
        difficulty: 'intermediate',
        name: n('Dumbbell goblet squat', 'سكوات الكأس بالدمبل'),
        primary: <String>['quadriceps'],
        equipment: <String, String>{'dumbbells': 'required'},
      ),
      exercise(
        id: inclinePushUp,
        exerciseId: 'b1000000-0000-4000-8000-000000000006',
        slug: 'incline-push-up',
        difficulty: 'beginner',
        name: n('Incline push-up', 'الضغط المائل'),
        primary: <String>['chest'],
      ),
      exercise(
        id: declinePushUp,
        exerciseId: 'b1000000-0000-4000-8000-000000000007',
        slug: 'decline-push-up',
        difficulty: 'intermediate',
        name: n('Decline push-up', 'الضغط المنحدر'),
        primary: <String>['chest'],
        secondary: <String>['shoulders'],
      ),
      exercise(
        id: plank,
        exerciseId: 'b1000000-0000-4000-8000-000000000008',
        slug: 'plank',
        difficulty: 'beginner',
        name: n('Plank', 'البلانك'),
        primary: <String>['core'],
        equipment: <String, String>{'mat': 'optional'},
        hold: true,
      ),
      exercise(
        id: curl,
        exerciseId: 'b1000000-0000-4000-8000-000000000009',
        slug: 'dumbbell-biceps-curl',
        difficulty: 'beginner',
        name: n('Dumbbell biceps curl', 'ثني الذراعين بالدمبل'),
        primary: <String>['biceps'],
        equipment: <String, String>{'dumbbells': 'required'},
      ),
      exercise(
        id: calfRaise,
        exerciseId: 'b1000000-0000-4000-8000-000000000010',
        slug: 'calf-raise',
        difficulty: 'beginner',
        name: n('Calf raise', 'رفع السمانة'),
        primary: <String>['calves'],
      ),
    ];
  }
}
