import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/custom_workouts/application/custom_workout_builder.dart';
import 'package:azm_app/features/custom_workouts/application/custom_workouts_controller.dart';
import 'package:azm_app/features/custom_workouts/data/custom_workouts_store.dart';
import 'package:azm_app/features/custom_workouts/domain/custom_library_filter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// CW1b: the save state machine (create, replay, conflict, not found, limit,
/// unavailable, network), the draft, the default name, the soft hints, the
/// library filter and search, the device copy and the list's offline
/// fallback (RFC-0008 §C.6, §D, §G "Client").
void main() {
  final now = DateTime.utc(2026, 10, 29, 9);
  late MockBackend backend;
  late List<CustomLibraryEntry> library;

  setUp(() async {
    backend = MockBackend(clock: () => now);
    library = await backend.fetchCustomLibrary(locale: 'en');
  });

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;
  final jumpingJack = CustomWorkoutFixtures.exerciseIdOf('jumping-jack')!;

  CustomDraftItem row(int key, String exerciseId, TargetKind kind, int value) =>
      CustomDraftItem(
        key: key,
        exerciseId: exerciseId,
        targetKind: kind,
        targetValue: value,
      );

  CustomWorkoutDraft draftWith(List<CustomDraftItem> items) =>
      CustomWorkoutDraft.create(
        id: 'cw-1',
        name: 'My workout 1',
      ).copyWith(items: items);

  group('save state machine', () {
    test('create, then a retry of the same draft is a replay', () async {
      final draft = draftWith(<CustomDraftItem>[
        row(0, squat, TargetKind.reps, 10),
      ]);
      final first = await saveCustomDraft(backend, draft);
      expect(first, isA<CustomSaveSucceeded>());
      final saved = (first as CustomSaveSucceeded).workout;
      expect(saved.revision, 1);
      final retry = await saveCustomDraft(backend, draft);
      expect((retry as CustomSaveSucceeded).workout.replayed, isTrue);
      expect(backend.customSaveCalls, <(String, int?)>[
        ('cw-1', null),
        ('cw-1', null),
      ]);
    });

    test('a stale base is a conflict carrying the current revision; keep '
        'mine re-sends on it', () async {
      final draft = draftWith(<CustomDraftItem>[
        row(0, squat, TargetKind.reps, 10),
      ]);
      final saved = (await saveCustomDraft(
        backend,
        draft,
      ) as CustomSaveSucceeded).workout;
      final editing = CustomWorkoutDraft.fromWorkout(
        saved,
        listed: null,
      ).copyWith(name: 'Mine');
      backend.editCustomWorkoutElsewhere('cw-1', name: 'Theirs');
      final outcome = await saveCustomDraft(backend, editing);
      expect(outcome, isA<CustomSaveConflict>());
      expect((outcome as CustomSaveConflict).currentRevision, 2);
      final keepMine = await saveCustomDraft(
        backend,
        editing.copyWith(baseRevision: outcome.currentRevision),
      );
      final result = (keepMine as CustomSaveSucceeded).workout;
      expect(result.revision, 3);
      expect(result.name, 'Mine');
    });

    test(
      'deleted on another device is not found; save as new creates',
      () async {
        final draft = draftWith(<CustomDraftItem>[
          row(0, squat, TargetKind.reps, 10),
        ]);
        final saved = (await saveCustomDraft(
          backend,
          draft,
        ) as CustomSaveSucceeded).workout;
        backend.deleteCustomWorkoutElsewhere('cw-1');
        final editing = CustomWorkoutDraft.fromWorkout(
          saved,
          listed: null,
        ).copyWith(name: 'Edited');
        expect(
          await saveCustomDraft(backend, editing),
          isA<CustomSaveDeletedElsewhere>(),
        );
        final asNew = await saveCustomDraft(
          backend,
          editing.copyWith(id: 'cw-2', clearBaseRevision: true),
        );
        expect((asNew as CustomSaveSucceeded).workout.id, 'cw-2');
      },
    );

    test('an unlisted exercise is unavailable at its index', () async {
      backend.unlistCustomExercise(plank);
      final outcome = await saveCustomDraft(
        backend,
        draftWith(<CustomDraftItem>[
          row(0, squat, TargetKind.reps, 10),
          row(1, plank, TargetKind.duration, 30),
        ]),
      );
      expect((outcome as CustomSaveUnavailable).index, 1);
    });

    test('the 50 limit and a network failure', () async {
      for (var index = 0; index < 50; index++) {
        backend.putCustomWorkout(
          CustomWorkout(
            id: 'other-$index',
            name: 'W $index',
            restSeconds: 20,
            revision: 1,
            updatedAt: now,
            items: const <CustomWorkoutItem>[],
          ),
        );
      }
      final draft = draftWith(<CustomDraftItem>[
        row(0, squat, TargetKind.reps, 10),
      ]);
      expect(
        await saveCustomDraft(backend, draft),
        isA<CustomSaveLimitReached>(),
      );
      backend.failNextWithKind(
        MockOperation.saveCustomWorkout,
        AzmErrorKind.network,
      );
      final failed = await saveCustomDraft(backend, draft);
      expect((failed as CustomSaveFailed).failure.kind, AzmErrorKind.network);
    });
  });

  group('draft', () {
    test(
      'can save only with a valid name, 1–30 items and none unavailable',
      () {
        final empty = CustomWorkoutDraft.create(id: 'x', name: 'A');
        expect(empty.isNew, isTrue);
        expect(empty.restSeconds, 20);
        expect(empty.canSave, isFalse);
        final one = empty.copyWith(
          items: <CustomDraftItem>[row(0, squat, TargetKind.reps, 10)],
        );
        expect(one.canSave, isTrue);
        expect(one.copyWith(name: '  ').canSave, isFalse);
        expect(
          one
              .copyWith(
                items: <CustomDraftItem>[
                  row(
                    0,
                    squat,
                    TargetKind.reps,
                    10,
                  ).copyWith(unavailable: true),
                ],
              )
              .canSave,
          isFalse,
        );
        expect(
          one
              .copyWith(
                items: List<CustomDraftItem>.generate(
                  31,
                  (i) => row(i, squat, TargetKind.reps, 10),
                ),
              )
              .canSave,
          isFalse,
        );
      },
    );

    test('a loaded definition marks items outside the library', () {
      final workout = CustomWorkout(
        id: 'w',
        name: 'W',
        restSeconds: 30,
        revision: 4,
        updatedAt: now,
        items: <CustomWorkoutItem>[
          CustomWorkoutItem(
            sortOrder: 1,
            exerciseId: squat,
            targetKind: TargetKind.reps,
            targetValue: 10,
          ),
          const CustomWorkoutItem(
            sortOrder: 2,
            exerciseId: 'gone',
            targetKind: TargetKind.duration,
            targetValue: 20,
          ),
        ],
      );
      final draft = CustomWorkoutDraft.fromWorkout(
        workout,
        listed: <String>{squat},
      );
      expect(draft.baseRevision, 4);
      expect(draft.items.map((i) => i.unavailable), <bool>[false, true]);
      expect(draft.nextKey, 2);
      expect(draft.toItems().map((i) => i.sortOrder), <int>[1, 2]);
    });

    test('same content ignores keys and surrounding spaces', () {
      final a = draftWith(<CustomDraftItem>[
        row(0, squat, TargetKind.reps, 10),
      ]);
      final b = draftWith(<CustomDraftItem>[row(7, squat, TargetKind.reps, 10)])
          .copyWith(name: ' My workout 1 ');
      expect(a.sameContentAs(b), isTrue);
      expect(
        a.sameContentAs(
          draftWith(<CustomDraftItem>[row(0, squat, TargetKind.reps, 11)]),
        ),
        isFalse,
      );
      expect(a.sameContentAs(a.copyWith(restSeconds: 25)), isFalse);
    });

    test('the default name takes the lowest free number', () {
      String template(int n) => 'My workout $n';
      expect(
        defaultCustomWorkoutName(const <String>[], template),
        'My workout 1',
      );
      expect(
        defaultCustomWorkoutName(<String>[
          'My workout 1',
          'My workout 3',
        ], template),
        'My workout 2',
      );
    });

    test('hints: a warm-up first, and over 45 minutes', () {
      final noWarmup = draftWith(<CustomDraftItem>[
        row(0, squat, TargetKind.reps, 10),
      ]);
      expect(CustomBuilderHints.of(noWarmup, library).addWarmup, isTrue);
      final warm = draftWith(<CustomDraftItem>[
        row(0, jumpingJack, TargetKind.duration, 30),
        row(1, squat, TargetKind.reps, 10),
      ]);
      expect(CustomBuilderHints.of(warm, library).addWarmup, isFalse);
      expect(
        CustomBuilderHints.of(noWarmup, <CustomLibraryEntry>[
          for (final entry in library)
            if (entry.kind != CustomLibraryKind.warmup) entry,
        ]).addWarmup,
        isFalse,
        reason: 'shown only once warm-up entries exist',
      );
      expect(CustomBuilderHints.of(noWarmup, library).long, isFalse);
      final long = draftWith(
        List<CustomDraftItem>.generate(
          6,
          (i) => row(i, plank, TargetKind.duration, 600),
        ),
      );
      expect(CustomBuilderHints.of(long, library).long, isTrue);
    });
  });

  group('filter and search', () {
    test('within a section any choice, across sections all', () {
      final legsOrGlutes = filterCustomLibrary(
        library,
        filter: const CustomLibraryFilter(
          areas: <CustomArea>{CustomArea.legs, CustomArea.glutes},
        ),
      );
      expect(
        legsOrGlutes.every(
          (e) => e.area == CustomArea.legs || e.area == CustomArea.glutes,
        ),
        isTrue,
      );
      // CL1a: the stored areas of content 2.0.0 (high knees and jump rope
      // are full body, the reverse lunge is legs).
      expect(legsOrGlutes, hasLength(8 + 2));
      final freeLegs = filterCustomLibrary(
        library,
        filter: const CustomLibraryFilter(
          areas: <CustomArea>{CustomArea.legs},
          equipment: <String>{customNoEquipment},
        ),
      );
      expect(freeLegs, hasLength(6));
      final dumbbellOrBand = filterCustomLibrary(
        library,
        filter: const CustomLibraryFilter(
          equipment: <String>{'dumbbells', 'resistance_band'},
        ),
      );
      expect(dumbbellOrBand, isNotEmpty);
      expect(dumbbellOrBand.any((e) => e.isEquipmentFree), isFalse);
      final warmups = filterCustomLibrary(
        library,
        filter: const CustomLibraryFilter(
          kinds: <CustomLibraryKind>{CustomLibraryKind.warmup},
          difficulties: <ExerciseDifficulty>{ExerciseDifficulty.beginner},
        ),
      );
      expect(warmups.map((e) => e.slug), contains('jumping-jack'));
    });

    test('areas and types offered are only those with entries', () {
      expect(customAreasIn(library), CustomArea.values);
      expect(customKindsIn(library), <CustomLibraryKind>[
        CustomLibraryKind.warmup,
        CustomLibraryKind.training,
      ]);
      expect(
        customEquipmentIn(library),
        containsAll(<String>['mat', 'dumbbells']),
      );
    });

    test('search folds case and Arabic forms', () async {
      expect(
        filterCustomLibrary(library, query: 'SQUAT').map((e) => e.slug),
        containsAll(<String>['bodyweight-squat', 'dumbbell-goblet-squat']),
      );
      final arabic = await backend.fetchCustomLibrary(locale: 'ar');
      final plankAr = arabic.firstWhere((e) => e.slug == 'plank');
      expect(
        filterCustomLibrary(arabic, query: plankAr.release.displayName),
        contains(plankAr),
      );
      expect(filterCustomLibrary(library, query: 'zzz'), isEmpty);
    });

    test('sections: ranked by rank, then all by name', () {
      final recommended = recommendedCustomEntries(library);
      expect(recommended.map((e) => e.recommendedRank), <int>[
        1,
        2,
        3,
        4,
        5,
        6,
      ]);
      final all = allCustomEntriesByName(library);
      expect(all, hasLength(29));
      final names = all
          .map((e) => e.release.displayName.toLowerCase())
          .toList();
      expect(names, <String>[...names]..sort());
    });
  });

  group('device copy', () {
    test('round-trips the list and the library; a corrupt value reads as '
        'nothing', () async {
      final store = InMemoryCustomWorkoutsStore();
      expect(await store.readWorkouts(), isNull);
      await store.writeWorkouts(<CustomWorkout>[
        CustomWorkout(
          id: 'w',
          name: 'تمريني',
          restSeconds: 20,
          revision: 1,
          updatedAt: now,
          items: <CustomWorkoutItem>[
            CustomWorkoutItem(
              sortOrder: 1,
              exerciseId: squat,
              targetKind: TargetKind.reps,
              targetValue: 10,
            ),
          ],
        ),
      ]);
      await store.writeLibrary('en', library);
      expect((await store.readWorkouts())!.single.name, 'تمريني');
      final cached = (await store.readLibrary('en'))!;
      expect(cached, hasLength(29));
      expect(cached.first.area, library.first.area);
      expect(await store.readLibrary('ar'), isNull);
      await store.writeSafetyAcknowledged();
      expect(await store.readSafetyAcknowledged(), isTrue);
      await store.clear();
      expect(await store.readWorkouts(), isNull);
      expect(await store.readSafetyAcknowledged(), isFalse);

      expect(decodeCustomWorkouts('{not json'), isNull);
      expect(decodeCustomLibrary('[{"x": 1}]'), isNull);
    });
  });

  group('list controller', () {
    ProviderContainer containerWith(InMemoryCustomWorkoutsStore store) {
      final container = ProviderContainer(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(
            const AppConfig(
              backendMode: BackendMode.mock,
              supabaseUrl: '',
              supabasePublishableKey: '',
            ),
          ),
          mockBackendProvider.overrideWithValue(backend),
          customWorkoutsStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test(
      'reads the server, keeps a copy, and shows the copy offline',
      () async {
        final store = InMemoryCustomWorkoutsStore();
        await backend.saveCustomWorkout(
          customWorkoutId: 'w-1',
          baseRevision: null,
          name: 'Legs',
          restSeconds: 20,
          items: <CustomWorkoutItem>[
            CustomWorkoutItem(
              sortOrder: 1,
              exerciseId: squat,
              targetKind: TargetKind.reps,
              targetValue: 10,
            ),
          ],
        );
        final online = containerWith(store);
        final view = await online.read(customWorkoutsControllerProvider.future);
        expect(view.offline, isFalse);
        expect(view.workouts.single.name, 'Legs');
        expect((await store.readWorkouts())!.single.id, 'w-1');

        backend.failNextWithKind(
          MockOperation.fetchCustomWorkouts,
          AzmErrorKind.network,
        );
        final offline = containerWith(store);
        final cached = await offline.read(
          customWorkoutsControllerProvider.future,
        );
        expect(cached.offline, isTrue);
        expect(cached.workouts.single.name, 'Legs');
      },
    );

    test('offline with no copy, or a server error, is an error', () async {
      backend.failNextWithKind(
        MockOperation.fetchCustomWorkouts,
        AzmErrorKind.network,
      );
      final container = containerWith(InMemoryCustomWorkoutsStore());
      await expectLater(
        container.read(customWorkoutsControllerProvider.future),
        throwsA(isA<AzmFailure>()),
      );
      backend.failNextWithKind(
        MockOperation.fetchCustomWorkouts,
        AzmErrorKind.server,
      );
      final store = InMemoryCustomWorkoutsStore()
        ..workouts = encodeCustomWorkouts(const <CustomWorkout>[]);
      await expectLater(
        containerWith(store).read(customWorkoutsControllerProvider.future),
        throwsA(isA<AzmFailure>()),
      );
    });

    test('a save and a delete update the list and the copy', () async {
      final store = InMemoryCustomWorkoutsStore();
      final container = containerWith(store);
      await container.read(customWorkoutsControllerProvider.future);
      final notifier = container.read(
        customWorkoutsControllerProvider.notifier,
      );
      final saved = await backend.saveCustomWorkout(
        customWorkoutId: 'w-1',
        baseRevision: null,
        name: 'Legs',
        restSeconds: 20,
        items: <CustomWorkoutItem>[
          CustomWorkoutItem(
            sortOrder: 1,
            exerciseId: squat,
            targetKind: TargetKind.reps,
            targetValue: 10,
          ),
        ],
      );
      await notifier.applySaved(saved);
      expect(
        container.read(customWorkoutsControllerProvider).value!.workouts,
        hasLength(1),
      );
      await notifier.delete('w-1');
      expect(
        container.read(customWorkoutsControllerProvider).value!.workouts,
        isEmpty,
      );
      expect(await store.readWorkouts(), isEmpty);
      expect(await backend.fetchCustomWorkouts(), isEmpty);
    });

    test('the library falls back to its copy offline, flagged', () async {
      final store = InMemoryCustomWorkoutsStore();
      final online = containerWith(store);
      expect(
        (await online.read(customLibraryProvider('en').future)).offline,
        isFalse,
      );
      backend.failNextWithKind(
        MockOperation.fetchCustomLibrary,
        AzmErrorKind.network,
      );
      final offline = containerWith(store);
      final view = await offline.read(customLibraryProvider('en').future);
      expect(view.offline, isTrue);
      expect(view.entries, hasLength(29));
      expect(view.byExerciseId(squat)?.slug, 'bodyweight-squat');
    });

    test('the safety sheet is acknowledged once', () async {
      final store = InMemoryCustomWorkoutsStore();
      final container = containerWith(store);
      final notifier = container.read(
        customWorkoutsControllerProvider.notifier,
      );
      expect(await notifier.safetyAcknowledged(), isFalse);
      await notifier.acknowledgeSafety();
      expect(await notifier.safetyAcknowledged(), isTrue);
    });
  });
}
