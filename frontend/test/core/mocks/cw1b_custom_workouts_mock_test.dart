import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/ids/client_ids.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// CW1b: the mock's `save_custom_workout` (rpc-custom-workout 1.0.0 steps
/// 1–5), the owner read and delete (data-access 1.6.0) and
/// `start_custom_workout` (rpc-workout-runtime 1.4.0 steps 1–12), each error
/// of RFC-0008 §C.3/§C.4 included, mirroring pgTAP T-240..T-248.
void main() {
  final now = DateTime.utc(2026, 10, 29, 9);
  late MockBackend backend;

  setUp(() => backend = MockBackend(clock: () => now));

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;
  final pushUp = CustomWorkoutFixtures.exerciseIdOf('push-up')!;
  final squatRelease = CustomWorkoutFixtures.releaseIdOf('bodyweight-squat')!;
  final plankRelease = CustomWorkoutFixtures.releaseIdOf('plank')!;
  const kettlebell = '60000000-0000-4000-8000-000000000028';

  CustomWorkoutItem item(String exerciseId, TargetKind kind, int value) =>
      CustomWorkoutItem(
        sortOrder: 0,
        exerciseId: exerciseId,
        targetKind: kind,
        targetValue: value,
      );

  List<CustomWorkoutItem> twoItems() => <CustomWorkoutItem>[
    item(squat, TargetKind.reps, 12),
    item(plank, TargetKind.duration, 30),
  ];

  Future<CustomWorkout> save(
    String id, {
    int? base,
    String name = 'Legs',
    int rest = 20,
    List<CustomWorkoutItem>? items,
  }) => backend.saveCustomWorkout(
    customWorkoutId: id,
    baseRevision: base,
    name: name,
    restSeconds: rest,
    items: items ?? twoItems(),
  );

  Future<AzmFailure> failure(Future<Object?> call) async {
    try {
      await call;
    } on AzmFailure catch (failure) {
      return failure;
    }
    fail('expected an AzmFailure');
  }

  group('save_custom_workout', () {
    test(
      'T-241: create, replay, same id with other content and no base',
      () async {
        final created = await save('cw-1', name: '  Legs  ');
        expect(created.revision, 1);
        expect(created.replayed, isFalse);
        expect(created.name, 'Legs', reason: 'stored trimmed');
        expect(created.items.map((i) => i.sortOrder), <int>[1, 2]);

        final replay = await save('cw-1');
        expect(replay.replayed, isTrue);
        expect(replay.revision, 1);

        final mismatch = await failure(save('cw-1', name: 'Other'));
        expect(mismatch.code, AzmErrorCode.idempotencyPayloadMismatch);
        expect(mismatch.details['existing_id'], 'cw-1');
      },
    );

    test('T-242: update on base 1, replay, stale base, base for a deleted id, '
        'another user\'s id', () async {
      await save('cw-1');
      final updated = await save(
        'cw-1',
        base: 1,
        items: <CustomWorkoutItem>[item(plank, TargetKind.duration, 45)],
      );
      expect(updated.revision, 2);
      expect(updated.items, hasLength(1));

      final replay = await save(
        'cw-1',
        base: 1,
        items: <CustomWorkoutItem>[item(plank, TargetKind.duration, 45)],
      );
      expect(replay.replayed, isTrue, reason: 'whatever the base says');
      expect(replay.revision, 2);

      final stale = await failure(save('cw-1', base: 1, name: 'New'));
      expect(stale.code, AzmErrorCode.customWorkoutConflict);
      expect(stale.details['current_revision'], 2);

      final missing = await failure(save('cw-gone', base: 3));
      expect(missing.code, AzmErrorCode.customWorkoutNotFound);
      expect(missing.details['custom_workout_id'], 'cw-gone');

      backend.foreignCustomWorkoutIds.add('cw-theirs');
      for (final base in <int?>[null, 1]) {
        final foreign = await failure(save('cw-theirs', base: base));
        expect(foreign.code, AzmErrorCode.idempotencyPayloadMismatch);
        expect(foreign.details, isEmpty, reason: 'CW1a-D02: nothing leaks');
      }
    });

    test('T-243: every payload rule, first failure wins', () async {
      Future<void> expectInvalid(
        Future<Object?> call,
        String field, {
        int? index,
      }) async {
        final f = await failure(call);
        expect(f.code, AzmErrorCode.invalidArgument, reason: field);
        expect(f.details['field'], field);
        if (index != null) expect(f.details['index'], index);
      }

      await expectInvalid(
        save('x', items: const <CustomWorkoutItem>[]),
        'p_items',
      );
      final tooMany = await failure(
        save(
          'x',
          items: List<CustomWorkoutItem>.filled(
            31,
            item(squat, TargetKind.reps, 10),
          ),
        ),
      );
      expect(tooMany.code, AzmErrorCode.payloadTooLarge);
      expect(tooMany.details, <String, Object?>{'limit': 30, 'received': 31});
      await expectInvalid(save('x', name: ''), 'p_name');
      await expectInvalid(save('x', name: 'a' * 51), 'p_name');
      await expectInvalid(save('x', name: 'a\u0007b'), 'p_name');
      await expectInvalid(save('x', rest: 181), 'p_rest_seconds');
      await expectInvalid(save('x', rest: -1), 'p_rest_seconds');
      for (final bad in <CustomWorkoutItem>[
        item(squat, TargetKind.reps, 0),
        item(squat, TargetKind.reps, 101),
        item(plank, TargetKind.duration, 4),
        item(plank, TargetKind.duration, 601),
        item(plank, TargetKind.distance, 100),
      ]) {
        await expectInvalid(
          save(
            'x',
            items: <CustomWorkoutItem>[item(squat, TargetKind.reps, 5), bad],
          ),
          'p_items',
          index: 1,
        );
      }

      final excluded = await failure(
        save(
          'x',
          items: <CustomWorkoutItem>[
            item(squat, TargetKind.reps, 5),
            item(kettlebell, TargetKind.reps, 10),
          ],
        ),
      );
      expect(excluded.code, AzmErrorCode.customExerciseUnavailable);
      expect(excluded.details, <String, Object?>{
        'index': 1,
        'exercise_id': kettlebell,
        'reason': 'not_in_library',
      });

      backend.unlistCustomExercise(plank);
      final unlisted = await failure(save('x'));
      expect(unlisted.code, AzmErrorCode.customExerciseUnavailable);
      expect(unlisted.details['index'], 1);
      expect(backend.customSaveCalls, isNotEmpty);
      expect(await backend.fetchCustomWorkouts(), isEmpty);
    });

    test('T-244: 50 definitions, the 51st create refused, an update at 50 '
        'and a create after a delete accepted', () async {
      for (var index = 0; index < 50; index++) {
        await save('cw-$index');
      }
      final refused = await failure(save('cw-50'));
      expect(refused.code, AzmErrorCode.customWorkoutLimitReached);
      expect(refused.details['limit'], 50);

      final update = await save('cw-0', base: 1, name: 'Edited');
      expect(update.revision, 2);

      await backend.deleteCustomWorkout('cw-1');
      expect((await save('cw-50')).revision, 1);
    });
  });

  group('owner read and delete', () {
    test('newest first, then by id; items in order', () async {
      await save('b-older');
      await save('a-same-time');
      final list = await backend.fetchCustomWorkouts();
      expect(list.map((w) => w.id), <String>['a-same-time', 'b-older']);
      expect(list.first.items.map((i) => i.exerciseId), <String>[squat, plank]);
    });

    test(
      'T-240: delete twice and another user\'s id remove nothing more',
      () async {
        await save('cw-1');
        await backend.deleteCustomWorkout('cw-1');
        await backend.deleteCustomWorkout('cw-1');
        expect(await backend.fetchCustomWorkouts(), isEmpty);
        backend.foreignCustomWorkoutIds.add('cw-theirs');
        await backend.deleteCustomWorkout('cw-theirs');
      },
    );

    test(
      'the library is the 29 listed entries; an unlisted one disappears',
      () async {
        expect(await backend.fetchCustomLibrary(locale: 'ar'), hasLength(29));
        backend.unlistCustomExercise(plank);
        final rows = await backend.fetchCustomLibrary(locale: 'en');
        expect(rows, hasLength(28));
        expect(rows.map((r) => r.exerciseId), isNot(contains(plank)));
      },
    );
  });

  group('start_custom_workout', () {
    List<CustomWorkoutStartItem> items([int squatReps = 12]) =>
        <CustomWorkoutStartItem>[
          CustomWorkoutStartItem(
            exerciseReleaseId: squatRelease,
            targetKind: TargetKind.reps,
            targetValue: squatReps,
          ),
          CustomWorkoutStartItem(
            exerciseReleaseId: plankRelease,
            targetKind: TargetKind.duration,
            targetValue: 30,
          ),
        ];

    Future<StartWorkoutResult> start(
      String clientSessionId, {
      String customWorkoutId = 'cw-1',
      String title = 'Legs',
      int rest = 20,
      List<CustomWorkoutStartItem>? payload,
      DateTime? startedAt,
    }) => backend.startCustomWorkout(
      clientSessionId: clientSessionId,
      customWorkoutId: customWorkoutId,
      title: title,
      restSeconds: rest,
      items: payload ?? items(),
      startedAt: startedAt ?? now,
    );

    test('T-245: a custom session with null release, the exact snapshot and '
        'a plan keyed by sort order', () async {
      await save('cw-1');
      final result = await start('run-1', title: ' Legs ');
      expect(result.created, isTrue);
      expect(result.enrollmentId, isNull);
      expect(result.programDayId, isNull);
      expect(result.workoutReleaseId, isNull);
      expect(result.customWorkoutId, 'cw-1');
      expect(result.customTitle, 'Legs');
      expect(result.exercises.map((row) => row.sortOrder), <int>[1, 2]);
      for (final row in result.exercises) {
        expect(row.workoutItemId, isNull);
        expect(row.substitutionReason, isNull);
        expect(row.exerciseReleaseId, row.prescribedExerciseReleaseId);
        expect(row.prescription.snapshotVersion, 1);
        expect(row.prescription.item.sets, 1);
        expect(row.prescription.item.restSeconds, 20);
        expect(row.prescription.item.targetMax, isNull);
      }
      expect(result.exercises.first.prescription.item.targetMin, 12);
      expect(
        result.exercises.last.prescription.item.targetKind,
        TargetKind.duration,
      );
      final plan = WorkoutPlan.fromSnapshot(result);
      expect(plan.exercises.map((e) => e.workoutItemId), <String>[
        customPlanItemId(1),
        customPlanItemId(2),
      ]);
      expect(plan.hasSnapshot, isTrue);
    });

    test('T-246: replays and the other starts refuse each other', () async {
      await save('cw-1');
      final first = await start('run-1');
      final replay = await start('run-1', title: 'Renamed', rest: 0);
      expect(replay.created, isFalse, reason: 'title and rest not compared');
      expect(replay.sessionId, first.sessionId);

      final other = await failure(start('run-1', payload: items(13)));
      expect(other.code, AzmErrorCode.idempotencyPayloadMismatch);
      expect(other.details['existing_id'], first.sessionId);

      final viaFree = await failure(
        backend.startFreeWorkout(
          clientSessionId: 'run-1',
          workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
          startedAt: now,
        ),
      );
      expect(viaFree.code, AzmErrorCode.idempotencyPayloadMismatch);

      await backend.abandonWorkout(clientSessionId: 'run-1', finishedAt: now);
      await backend.startFreeWorkout(
        clientSessionId: 'free-1',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: now,
      );
      final freeViaCustom = await failure(start('free-1'));
      expect(freeViaCustom.code, AzmErrorCode.idempotencyPayloadMismatch);
    });

    test(
      'T-247: unknown, draft, retired and unlisted releases, with the '
      'offline allowance; a deleted or foreign definition stores null',
      () async {
        Future<void> expectReason(
          List<CustomWorkoutStartItem> payload,
          String reason, {
          DateTime? startedAt,
        }) async {
          final f = await failure(
            start(ClientIds.newId(), payload: payload, startedAt: startedAt),
          );
          expect(f.code, AzmErrorCode.customExerciseUnavailable);
          expect(f.details['reason'], reason);
          expect(f.details['index'], 1);
          expect(
            f.details['exercise_release_id'],
            payload[1].exerciseReleaseId,
          );
        }

        CustomWorkoutStartItem release(String id) => CustomWorkoutStartItem(
          exerciseReleaseId: id,
          targetKind: TargetKind.reps,
          targetValue: 10,
        );

        await expectReason(<CustomWorkoutStartItem>[
          items().first,
          release('no-such-release'),
        ], 'not_found');
        backend.draftCustomReleaseIds.add('draft-release');
        await expectReason(<CustomWorkoutStartItem>[
          items().first,
          release('draft-release'),
        ], 'not_published');

        final retiredAt = now.subtract(const Duration(hours: 1));
        backend.retireCustomRelease(plankRelease, at: retiredAt);
        await expectReason(items(), 'not_published');
        final before = await start(
          'offline-1',
          startedAt: retiredAt.subtract(const Duration(minutes: 5)),
        );
        expect(before.created, isTrue);
        await backend.abandonWorkout(
          clientSessionId: 'offline-1',
          finishedAt: now,
        );

        backend.retireCustomRelease(
          plankRelease,
          at: now.add(const Duration(days: 1)),
        );
        final unlistedAt = now.subtract(const Duration(hours: 2));
        backend.unlistCustomExercise(plank, at: unlistedAt);
        await expectReason(items(), 'not_in_library');
        final earlier = await start(
          'offline-2',
          customWorkoutId: 'cw-deleted',
          startedAt: unlistedAt.subtract(const Duration(hours: 1)),
        );
        expect(earlier.created, isTrue);
        expect(
          earlier.customWorkoutId,
          isNull,
          reason: 'step 10, never an error',
        );
        await backend.abandonWorkout(
          clientSessionId: 'offline-2',
          finishedAt: now,
        );

        backend.foreignCustomWorkoutIds.add('cw-theirs');
        final foreign = await start(
          'offline-3',
          customWorkoutId: 'cw-theirs',
          startedAt: unlistedAt.subtract(const Duration(hours: 1)),
        );
        expect(foreign.customWorkoutId, isNull);
      },
    );

    test(
      'T-248: consents, one active session of any kind, the start window',
      () async {
        await backend.signInAsGuest();
        final noConsent = await failure(start('run-guest'));
        expect(noConsent.code, AzmErrorCode.onboardingIncomplete);
        expect(noConsent.details['missing'], <String>['consents']);
        final documents = await backend.fetchCurrentLegalDocuments(
          locale: 'en',
        );
        await backend.insertConsents(documents.map((d) => d.id).toList());
        final guest = await start('run-guest');
        expect(guest.created, isTrue);

        final active = await failure(start('run-2'));
        expect(active.code, AzmErrorCode.sessionActiveExists);
        expect(active.details['client_session_id'], 'run-guest');
        final freeBlocked = await failure(
          backend.startFreeWorkout(
            clientSessionId: 'free-2',
            workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
            startedAt: now,
          ),
        );
        expect(freeBlocked.code, AzmErrorCode.sessionActiveExists);
        await backend.abandonWorkout(
          clientSessionId: 'run-guest',
          finishedAt: now,
        );

        final old = await failure(
          start('run-old', startedAt: now.subtract(const Duration(days: 15))),
        );
        expect(old.code, AzmErrorCode.timestampOutOfRange);
        final ahead = await failure(
          start('run-ahead', startedAt: now.add(const Duration(minutes: 10))),
        );
        expect(ahead.code, AzmErrorCode.timestampOutOfRange);
      },
    );

    test('a withdrawn health notice refuses a new start', () async {
      backend.addConfirmedAccount('mock@example.test');
      await backend.signInWithPassword(
        email: 'mock@example.test',
        password: 'password-123',
      );
      await backend.changeHealthNoticeConsent(
        clientChangeId: 'c-1',
        change: ConsentChangeKind.withdrawn,
      );
      final f = await failure(start('run-1'));
      expect(f.code, AzmErrorCode.onboardingIncomplete);
      expect(f.details['missing'], <String>['consents']);
    });

    test('step 5: the payload rules', () async {
      Future<void> expectField(Future<Object?> call, String field) async {
        final f = await failure(call);
        expect(f.code, AzmErrorCode.invalidArgument, reason: field);
        expect(f.details['field'], field);
      }

      await expectField(
        start('r', payload: const <CustomWorkoutStartItem>[]),
        'p_items',
      );
      await expectField(start('r', title: '  '), 'p_title');
      await expectField(start('r', rest: 200), 'p_rest_seconds');
      await expectField(start('r', payload: items(0)), 'p_items');
      await expectField(start('', title: 'x'), 'required_parameters');
      final tooMany = await failure(
        start(
          'r',
          payload: List<CustomWorkoutStartItem>.filled(31, items().first),
        ),
      );
      expect(tooMany.code, AzmErrorCode.payloadTooLarge);
    });

    test('T-249/T-251: completion answers no enrolment; deleting the '
        'definition keeps the history title and nulls the link', () async {
      await save('cw-1');
      final result = await start('run-1');
      await backend.recordSetLogs(
        clientSessionId: 'run-1',
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: ClientIds.newId(),
            sessionExerciseId: result.exercises.first.sessionExerciseId,
            roundNumber: 1,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 12,
            performedAt: now,
          ),
        ],
      );
      final completed = await backend.completeWorkout(
        clientSessionId: 'run-1',
        finishedAt: now.add(const Duration(minutes: 3)),
        activeDurationSeconds: 180,
      );
      expect(completed.enrollment, isNull);

      await backend.deleteCustomWorkout('cw-1');
      final history = await backend.fetchSessionHistory();
      final row = history.single;
      expect(row.isCustom, isTrue);
      expect(row.customTitle, 'Legs');
      expect(row.customWorkoutId, isNull);
      expect(row.workoutRelease, isNull);
      expect(row.finishedLocalDate, isNotNull);
    });

    test('the push-up stays a library exercise', () {
      expect(pushUp, isNotNull);
    });
  });

  test('data-export 1.3.0: the custom_workouts section last, and a custom '
      'session titled by its name', () async {
    backend.addConfirmedAccount('mock@example.test');
    await backend.signInWithPassword(
      email: 'mock@example.test',
      password: 'password-123',
    );
    await save('cw-1');
    await backend.startCustomWorkout(
      clientSessionId: 'run-1',
      customWorkoutId: 'cw-1',
      title: 'Legs',
      restSeconds: 20,
      items: <CustomWorkoutStartItem>[
        CustomWorkoutStartItem(
          exerciseReleaseId: squatRelease,
          targetKind: TargetKind.reps,
          targetValue: 12,
        ),
      ],
      startedAt: now,
    );
    expect(dataExportSections.last, 'custom_workouts');
    final page = await backend.exportMyDataPage(
      clientRequestId: 'e-1',
      sections: dataExportSections,
    );
    final definitions = page.body['custom_workouts']! as List<Object?>;
    final definition = definitions.single! as Map<String, Object?>;
    expect(definition['name'], 'Legs');
    final items = (definition['items']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(items.map((i) => i['exercise_key']), <String>[
      'bodyweight-squat',
      'plank',
    ]);
    expect(items.first['target_kind'], 'reps');
    final sessions = (page.body['workout_sessions']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final custom = sessions.firstWhere((row) => row['custom_title'] != null);
    expect(custom['workout_title'], 'Legs');
    expect(custom['custom_workout_id'], 'cw-1');
  });
}
