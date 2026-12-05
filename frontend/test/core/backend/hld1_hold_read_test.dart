import 'dart:convert';

import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/domain/exercise_replacement.dart';
import 'package:flutter_test/flutter_test.dart';

/// HLD1 (D-058, data-access 1.11.0): every `exercise_releases` read selects
/// the stored `hold`, the model decodes it as a non-null boolean, and
/// `isHoldExercise` reads it with no slug list behind it.
void main() {
  group('every exercise_releases read selects hold', () {
    test('the catalog list, with and without filters', () {
      for (final query in <CatalogQuery>[
        const CatalogQuery(locale: 'en'),
        const CatalogQuery(
          locale: 'ar',
          search: 'plank',
          muscleCode: 'core',
          equipmentCode: 'mat',
        ),
      ]) {
        expect(
          SupabaseBackend.catalogSelect(query),
          startsWith('id,exercise_id,release_number,difficulty,per_side,hold,'),
        );
      }
    });

    test('the detail read and each named alternative', () {
      const select = SupabaseBackend.exerciseDetailSelect;
      expect(
        select,
        startsWith('id,exercise_id,release_number,difficulty,hold,'),
      );
      expect(
        select,
        contains(
          'releases:exercise_releases!exercise_releases_exercise_id_fkey('
          'id,exercise_id,release_number,difficulty,hold,',
        ),
      );
    });

    test('the workout item embed and its alternatives', () {
      const select = SupabaseBackend.workoutReleaseSelect;
      expect(
        select,
        contains(
          'exercise:exercise_releases(id,exercise_id,release_number,'
          'difficulty,per_side,hold,',
        ),
      );
      expect(
        select,
        contains(
          'exercise_releases_exercise_id_fkey(id,exercise_id,'
          'release_number,difficulty,hold,',
        ),
      );
    });

    test('the custom library read', () {
      expect(
        SupabaseBackend.customLibrarySelect,
        contains('id,exercise_id,release_number,difficulty,per_side,hold,'),
      );
    });

    test('no exercise_releases embed is left without it', () {
      final selects = <String>[
        SupabaseBackend.catalogSelect(const CatalogQuery(locale: 'en')),
        SupabaseBackend.exerciseDetailSelect,
        SupabaseBackend.workoutReleaseSelect,
        SupabaseBackend.customLibrarySelect,
      ];
      // The columns of an `exercise_releases(` embed, up to its first
      // aliased embed (`translations:` and the like).
      final embed = RegExp(r'exercise_releases(?:![a-z_]+)?\(([^:]*)');
      var embeds = 0;
      for (final select in selects) {
        for (final match in embed.allMatches(select)) {
          embeds++;
          expect(match.group(1)!.split(','), contains('hold'), reason: select);
        }
      }
      // Detail alternatives, workout item and its alternatives, library.
      expect(embeds, 4);
    });
  });

  group('decoding', () {
    Map<String, dynamic> row({Object? hold, bool withKey = true}) =>
        <String, dynamic>{
          'id': 'r-1',
          'exercise_id': 'e-1',
          'release_number': 1,
          'difficulty': 'beginner',
          if (withKey) 'hold': hold,
          'exercise': <String, dynamic>{'slug': 'wall-sit'},
        };

    test('true and false decode as sent', () {
      expect(ExerciseReleaseSummary.fromJson(row(hold: true)).hold, isTrue);
      expect(ExerciseReleaseSummary.fromJson(row(hold: false)).hold, isFalse);
    });

    test('an absent key is the column default, false', () {
      expect(
        ExerciseReleaseSummary.fromJson(row(withKey: false)).hold,
        isFalse,
      );
    });

    test('the flag survives a JSON round trip', () {
      final release = ExerciseReleaseSummary.fromJson(row(hold: true));
      final again = ExerciseReleaseSummary.fromJson(
        jsonDecode(jsonEncode(release.toJson())) as Map<String, dynamic>,
      );
      expect(again.hold, isTrue);
    });
  });

  group('isHoldExercise reads the flag alone', () {
    ExerciseReleaseSummary release(String slug, bool hold) =>
        ExerciseReleaseSummary(
          id: 'r-$slug',
          exerciseId: 'e-$slug',
          releaseNumber: 1,
          difficulty: ExerciseDifficulty.beginner,
          exercise: SlugRef(slug: slug),
          hold: hold,
        );

    test('a former interim slug is counted when its release says so', () {
      expect(isHoldExercise(release('wall-sit', false)), isFalse);
      expect(isHoldExercise(release('plank', false)), isFalse);
    });

    test('a slug never on the interim list is held when flagged', () {
      // `pelvic-floor-contraction`-style rows came after the list (CNT7).
      expect(isHoldExercise(release('dead-hang', true)), isTrue);
    });

    test('the replace rule follows the flag', () {
      const item = ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.reps,
        targetMin: 12,
        targetMax: 12,
        sets: 2,
        restSeconds: 30,
      );
      final converted = convertReplacedTarget(
        item,
        planned: release('bodyweight-squat', false),
        replacement: release('dead-hang', true),
      );
      expect(converted.targetKind, TargetKind.duration);
      expect(converted.targetMin, 25);
      expect(
        convertReplacedTarget(
          item,
          planned: release('bodyweight-squat', false),
          replacement: release('plank', false),
        ),
        item,
      );
    });
  });

  group('the mock answers as data-access 1.11.0', () {
    test('every contract fixture release states hold', () {
      for (final source in <String>[
        ContractFixtures.exerciseReleaseArabicJson,
        ContractFixtures.exerciseReleaseEnglishJson,
        ContractFixtures.exerciseReleaseDetailArabicJson,
        ContractFixtures.exerciseReleaseDetailEnglishJson,
      ]) {
        final json = jsonDecode(source) as Map<String, dynamic>;
        expect(json['hold'], isFalse);
        for (final alternative
            in (json['alternatives'] as List<dynamic>? ?? const <dynamic>[])) {
          final releases =
              ((alternative as Map<String, dynamic>)['alternative']
                      as Map<String, dynamic>)['releases']
                  as List<dynamic>;
          for (final r in releases) {
            expect((r as Map<String, dynamic>)['hold'], isFalse);
          }
        }
      }
    });

    test('the mock library holds are the release flags', () async {
      final entries = await MockBackend().fetchCustomLibrary(locale: 'ar');
      final plank = entries.firstWhere((e) => e.slug == 'plank');
      final squat = entries.firstWhere(
        (e) => e.slug != 'plank' && !e.release.hold,
      );
      expect(isHoldExercise(plank.release), isTrue);
      expect(isHoldExercise(squat.release), isFalse);
    });
  });
}
