import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/catalog/domain/placeholder_media.dart';
import 'package:azm_app/features/custom_workouts/domain/custom_library_filter.dart';
import 'package:azm_app/features/workout/domain/exercise_replacement.dart';
import 'package:flutter_test/flutter_test.dart';

/// CL1a (RFC-0009 §I, D-056): the library over data-access 1.8.0 — the
/// stored area and both defaults, the normalised search, the 24 generic
/// placeholders with the neutral fallback, slot-first media resolution —
/// plus the folded PF1-F02 (`hold`) and the CNT3a note (snapshot v3).
void main() {
  group('search normalisation (data-access 1.8.0)', () {
    test('the contract rule: case, tashkil, tatweel, hamza, ya, ta marbuta, '
        'whitespace', () {
      expect(normalizeCatalogSearch('  PLANK  Hold '), 'plank hold');
      expect(normalizeCatalogSearch('تَمَارِينُ   البَطْن'), 'تمارين البطن');
      expect(normalizeCatalogSearch('تمـــارين'), 'تمارين');
      expect(normalizeCatalogSearch('أإآ'), 'ااا');
      expect(normalizeCatalogSearch('على'), 'علي');
      expect(normalizeCatalogSearch('قوة'), 'قوه');
      expect(normalizeCatalogSearch('ٰx'), 'x');
    });

    test('the catalog query strips LIKE metacharacters, then normalises', () {
      expect(
        const CatalogQuery(
          locale: 'ar',
          search: ' %القُوَّة_* ',
        ).normalizedSearch,
        'القوه',
      );
      expect(
        const CatalogQuery(locale: 'en', search: ' %_* ').normalizedSearch,
        isNull,
      );
    });

    test('the real catalog read filters search_text', () {
      // The select is unchanged apart from per_side; the filter moves to
      // `search_text` (see SupabaseBackend.fetchExerciseReleases).
      expect(SupabaseBackend.searchPattern('تمارين البطن'), '"*تمارين البطن*"');
    });

    test('the mock catalog search folds diacritics and hamza forms', () async {
      final backend = MockBackend();
      Future<List<String>> slugs(String search) async =>
          (await backend.fetchExerciseReleases(
                CatalogQuery(locale: 'ar', search: search),
              )).releases
              .map((release) => release.exercise.slug)
              .toList(growable: false);
      expect(await slugs('الضَّغْط'), <String>['push-up']);
      // «أساسي» in both summaries, typed without the hamza.
      expect(await slugs('اساسيّ'), hasLength(2));
    });
  });

  group('the library over data-access 1.8.0', () {
    Future<List<CustomLibraryEntry>> library(String locale) =>
        MockBackend().fetchCustomLibrary(locale: locale);

    CustomLibraryEntry bySlug(List<CustomLibraryEntry> entries, String slug) =>
        entries.firstWhere((entry) => entry.slug == slug);

    test('the stored library_area wins over the muscle derivation', () async {
      final entries = await library('en');
      // Primary `glutes` would derive glutes; content 2.0.0 stores `leg`.
      expect(bySlug(entries, 'reverse-lunge').area, CustomArea.legs);
      // Primary `quadriceps` would derive legs; stored `full_body` = no tile.
      expect(bySlug(entries, 'high-knees').area, isNull);
      expect(bySlug(entries, 'jump-rope-basic-bounce').area, isNull);
      expect(bySlug(entries, 'glute-bridge').area, CustomArea.glutes);
    });

    test('a row without library_area falls back to the 1.6.0 rule; an '
        'unknown value has no tile', () {
      Map<String, dynamic> row(Object? area) => <String, dynamic>{
        'exercise_id': CustomWorkoutFixtures.exerciseId(6),
        'library_kind': 'training',
        'library_area': ?area,
        'default_target_kind': 'reps',
        'default_target': 10,
        'recommended_rank': null,
        'exercise': <String, dynamic>{
          'slug': 'reverse-lunge',
          'releases': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': CustomWorkoutFixtures.releaseId(6),
              'difficulty': 'beginner',
              'translations': <Map<String, dynamic>>[
                <String, dynamic>{'name': 'Reverse lunge', 'summary': null},
              ],
              'muscles': <Map<String, dynamic>>[
                <String, dynamic>{
                  'role': 'primary',
                  'muscle_group': <String, dynamic>{
                    'code': 'glutes',
                    'sort_order': 7,
                  },
                },
              ],
              'equipment': <Map<String, dynamic>>[],
              'media': <Map<String, dynamic>>[],
            },
          ],
        },
      };
      expect(CustomLibraryEntry.fromJson(row(null))!.area, CustomArea.glutes);
      expect(CustomLibraryEntry.fromJson(row('arm'))!.area, CustomArea.arm);
      expect(CustomLibraryEntry.fromJson(row('full_body'))!.area, isNull);
      expect(CustomLibraryEntry.fromJson(row('forearm'))!.area, isNull);
      final plain = CustomLibraryEntry.fromJson(row(null))!;
      expect(plain.defaultReps, isNull);
      expect(plain.defaultFor(TargetKind.duration), 20);
      expect(plain.isPerSide, isFalse);
      expect(plain.searchText, 'reverse lunge');
    });

    test('the seven tiles map to exercise_area wire values', () {
      expect(CustomArea.values.map((area) => area.wireValue), <String>[
        'abs',
        'chest',
        'back',
        'arm',
        'leg',
        'glute',
        'shoulder',
      ]);
      expect(CustomArea.fromWire('leg'), CustomArea.legs);
      expect(CustomArea.fromWire('glute'), CustomArea.glutes);
      expect(CustomArea.fromWire('legs'), isNull);
      expect(CustomArea.fromWire('full_body'), isNull);
    });

    test('both defaults feed the reps/time switch (p140)', () async {
      final entries = await library('en');
      final plank = bySlug(entries, 'plank');
      expect(plank.defaultFor(TargetKind.duration), 20);
      expect(plank.defaultFor(TargetKind.reps), 10);
      final calfRaise = bySlug(entries, 'calf-raise');
      expect(calfRaise.defaultFor(TargetKind.reps), 15);
      expect(calfRaise.defaultFor(TargetKind.duration), 30);
    });

    test('per_side, media_key and the cache round trip', () async {
      final entries = await library('ar');
      final deadBug = bySlug(entries, 'dead-bug');
      expect(deadBug.isPerSide, isTrue);
      expect(bySlug(entries, 'plank').isPerSide, isFalse);
      expect(deadBug.release.exercise.mediaKey, 'ex-0014');
      final cached = CustomLibraryEntry.fromCache(deadBug.toCache());
      expect(cached.isPerSide, isTrue);
      expect(cached.area, CustomArea.abs);
      expect(cached.defaultReps, 10);
      expect(cached.defaultSeconds, 30);
      expect(cached.release.exercise.mediaKey, 'ex-0014');
      expect(cached.searchText, deadBug.searchText);
    });

    test(
      'search matches aliases and ignores diacritics and hamza forms',
      () async {
        final ar = await library('ar');
        List<String> hits(List<CustomLibraryEntry> entries, String query) =>
            filterCustomLibrary(
              entries,
              query: query,
            ).map((entry) => entry.slug).toList(growable: false);
        // `قرفصاء` is only an alias of the bodyweight squat.
        expect(hits(ar, 'قرفصاء'), <String>['bodyweight-squat']);
        // The name is «تمرين الضغط»; the alias «ضغط» reaches more push-ups.
        expect(hits(ar, 'الضَّغْط'), contains('push-up'));
        // «أرجحة» (with hamza) is an alias of the excluded swing only.
        expect(hits(ar, 'ارجحه'), isEmpty);
        final en = await library('en');
        expect(hits(en, 'RDL'), <String>['dumbbell-romanian-deadlift']);
        expect(hits(en, '  Star   jumps '), <String>['jumping-jack']);
      },
    );

    test(
      'the area filter reads the stored area; full body is "all" only',
      () async {
        final entries = await library('en');
        final legs = filterCustomLibrary(
          entries,
          filter: const CustomLibraryFilter(
            areas: <CustomArea>{CustomArea.legs},
          ),
        );
        expect(legs.map((entry) => entry.slug), isNot(contains('high-knees')));
        expect(legs.map((entry) => entry.slug), contains('reverse-lunge'));
        expect(legs, hasLength(8));
        expect(customAreasIn(entries), CustomArea.values);
      },
    );
  });

  group('placeholders (RFC-0009 §F)', () {
    test('per-slug, then generic, then the neutral figure', () {
      expect(
        bundledPlaceholderAsset('placeholder_plank'),
        'assets/exercise_media/placeholder_plank.svg',
      );
      expect(
        bundledPlaceholderAsset('placeholder_abs_stretch'),
        'assets/placeholders/placeholder_abs_stretch.svg',
      );
      expect(
        bundledPlaceholderAsset('placeholder_full_body_warmup'),
        'assets/placeholders/placeholder_full_body_warmup.svg',
      );
      expect(
        bundledPlaceholderAsset('placeholder_forearm_training'),
        kNeutralPlaceholderAsset,
      );
      expect(bundledPlaceholderAsset(null), isNull);
    });

    test('8 areas x 3 kinds = 24 generic figures', () {
      expect(kGenericPlaceholderAssets, hasLength(24));
      for (final area in <String>[
        'abs',
        'chest',
        'back',
        'arm',
        'shoulder',
        'leg',
        'glute',
        'full_body',
      ]) {
        for (final kind in <String>['training', 'warmup', 'stretch']) {
          expect(
            kGenericPlaceholderAssets['placeholder_${area}_$kind'],
            'assets/placeholders/placeholder_${area}_$kind.svg',
          );
        }
      }
    });
  });

  group('media slots (data-access 1.8.0)', () {
    const placeholder = ExerciseMedia(
      mediaRole: MediaRole.primaryImage,
      asset: MediaAsset(
        storageProvider: MediaStorageProvider.bundledPlaceholder,
        placeholderKey: 'placeholder_abs_training',
        mediaKind: MediaKind.image,
      ),
    );
    const release = ExerciseReleaseSummary(
      id: 'r',
      exerciseId: 'e',
      releaseNumber: 2,
      difficulty: ExerciseDifficulty.beginner,
      exercise: SlugRef(slug: 'crunch', mediaKey: 'ex-1001'),
      media: <ExerciseMedia>[placeholder],
    );
    ExerciseMediaSlot slot(
      ModelVariant variant,
      MediaRole role, {
      MediaKind kind = MediaKind.image,
    }) => ExerciseMediaSlot(
      modelVariant: variant,
      mediaRole: role,
      asset: MediaAsset(
        storageProvider: MediaStorageProvider.supabaseStorage,
        objectPath:
            'exercises/ex-1001/${variant.name}/${role.name}-v01.'
            '${kind == MediaKind.video ? 'mp4' : 'webp'}',
        mediaKind: kind,
      ),
    );

    test('no slot: the release placeholder', () {
      expect(resolveExerciseImage(release), same(placeholder));
    });

    test("the viewer's variant, then neutral, then the placeholder", () {
      final slots = <ExerciseMediaSlot>[
        slot(ModelVariant.neutral, MediaRole.primaryImage),
        slot(ModelVariant.female, MediaRole.poster),
        slot(
          ModelVariant.female,
          MediaRole.primaryVideo,
          kind: MediaKind.video,
        ),
      ];
      expect(
        resolveExerciseImage(
          release,
          slots: slots,
          variant: ModelVariant.female,
        )!.asset.objectPath,
        'exercises/ex-1001/female/poster-v01.webp',
      );
      expect(
        resolveExerciseImage(
          release,
          slots: slots,
          variant: ModelVariant.male,
        )!.asset.objectPath,
        'exercises/ex-1001/neutral/primaryImage-v01.webp',
      );
      expect(
        resolveExerciseImage(
          release,
          slots: <ExerciseMediaSlot>[
            slot(
              ModelVariant.neutral,
              MediaRole.primaryVideo,
              kind: MediaKind.video,
            ),
          ],
        ),
        same(placeholder),
        reason: 'a video slot is not a still',
      );
    });

    test('the slot read decodes, poster and unknown values included', () {
      final decoded = ExerciseMediaSlot.fromJson(<String, dynamic>{
        'model_variant': 'female',
        'media_role': 'poster',
        'asset': <String, dynamic>{
          'storage_provider': 'supabase_storage',
          'object_path': 'exercises/ex-0001/female/poster-v01.webp',
          'placeholder_key': null,
          'media_kind': 'image',
          'mime_type': 'image/webp',
        },
      });
      expect(decoded.modelVariant, ModelVariant.female);
      expect(decoded.mediaRole, MediaRole.poster);
      final future = ExerciseMediaSlot.fromJson(<String, dynamic>{
        'model_variant': 'child',
        'media_role': 'loop',
        'asset': <String, dynamic>{
          'storage_provider': 'supabase_storage',
          'object_path': 'x',
          'media_kind': 'image',
        },
      });
      expect(future.modelVariant, ModelVariant.unknown);
      expect(future.mediaRole, MediaRole.unknown);
      expect(
        SupabaseBackend.exerciseMediaSlotsSelect,
        'model_variant,media_role,asset:media_assets(storage_provider,'
        'object_path,placeholder_key,media_kind,mime_type)',
      );
    });

    test('the mock answers [] until a slot is bound', () async {
      final backend = MockBackend();
      expect(await backend.fetchExerciseMediaSlots(exerciseId: 'e'), isEmpty);
      backend.exerciseMediaSlots['e'] = <ExerciseMediaSlot>[
        slot(ModelVariant.neutral, MediaRole.primaryImage),
      ];
      expect(
        await backend.fetchExerciseMediaSlots(exerciseId: 'e'),
        hasLength(1),
      );
    });
  });

  group('the library select (data-access 1.8.0)', () {
    test('reads the stored area, both defaults, media_key, per_side and '
        'search_text', () {
      const select = SupabaseBackend.customLibrarySelect;
      for (final column in <String>[
        'library_area',
        'default_reps',
        'default_duration_seconds',
        'exercise:exercises(slug,media_key,',
        'difficulty,per_side,',
        'coaching_cues,search_text)',
      ]) {
        expect(select, contains(column));
      }
      expect(
        SupabaseBackend.workoutReleaseSelect,
        contains('tempo,per_side,target_rpe,'),
      );
    });
  });

  group('PF1-F02 hold', () {
    ExerciseReleaseSummary exercise(String slug, {bool hold = false}) =>
        ExerciseReleaseSummary(
          id: 'r-$slug',
          exerciseId: 'e-$slug',
          releaseNumber: 1,
          difficulty: ExerciseDifficulty.beginner,
          exercise: SlugRef(slug: slug),
          hold: hold,
        );

    test('the release flag alone decides (HLD1, D-058)', () {
      expect(isHoldExercise(exercise('plank', hold: false)), isFalse);
      expect(isHoldExercise(exercise('push-up', hold: true)), isTrue);
      // No slug list any more: a missing flag is the column default.
      expect(isHoldExercise(exercise('plank')), isFalse);
    });

    test('the mock library carries content 2.0.0 hold flags', () async {
      final entries = await MockBackend().fetchCustomLibrary(locale: 'en');
      final held = <String>{
        for (final entry in entries)
          if (entry.release.hold) entry.slug,
      };
      expect(held, <String>{
        'plank',
        'wall-sit',
        'side-plank',
        'superman-hold',
      });
    });
  });

  group('snapshot version 3 (rpc-workout-runtime 1.5.0)', () {
    Map<String, dynamic> row(int version, {Map<String, dynamic>? extra}) =>
        <String, dynamic>{
          'snapshot_version': version,
          'block': <String, dynamic>{
            'sort_order': 1,
            'kind': 'straight',
            'rounds': 1,
            'rest_between_rounds_seconds': 0,
          },
          'item': <String, dynamic>{
            'sort_order': 1,
            'target_kind': 'reps',
            'target_min': 10,
            'target_max': null,
            'sets': 3,
            'rest_seconds': 45,
            'tempo': null,
            ...?extra,
          },
        };

    test('version 3 decodes per_side and target_rpe', () {
      final snapshot = PrescriptionSnapshot.fromJson(
        row(3, extra: <String, dynamic>{'per_side': true, 'target_rpe': 8}),
      );
      expect(snapshot.snapshotVersion, 3);
      expect(snapshot.item.perSide, isTrue);
      expect(snapshot.item.targetRpe, 8);
      final again = PrescriptionSnapshot.fromJson(snapshot.toJson());
      expect(again.item.perSide, isTrue);
      expect(again.item.targetRpe, 8);
    });

    test('versions 1 and 2 read as per_side false and no RPE', () {
      for (final version in <int>[1, 2]) {
        final snapshot = PrescriptionSnapshot.fromJson(row(version));
        expect(snapshot.item.perSide, isFalse);
        expect(snapshot.item.targetRpe, isNull);
      }
    });

    test('a replacement keeps per_side and the RPE', () {
      const item = ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.reps,
        targetMin: 10,
        targetMax: 10,
        sets: 2,
        restSeconds: 30,
        perSide: true,
        targetRpe: 7,
      );
      ExerciseReleaseSummary exercise(String slug, {bool hold = false}) =>
          ExerciseReleaseSummary(
            id: 'r-$slug',
            exerciseId: 'e-$slug',
            releaseNumber: 1,
            difficulty: ExerciseDifficulty.beginner,
            exercise: SlugRef(slug: slug),
            hold: hold,
          );
      final converted = convertReplacedTarget(
        item,
        planned: exercise('reverse-lunge', hold: false),
        replacement: exercise('side-plank', hold: true),
      );
      expect(converted.targetKind, TargetKind.duration);
      expect(converted.perSide, isTrue);
      expect(converted.targetRpe, 7);
    });
  });
}
