import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/application/workout_substitutions.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// The mock backend, recording the `p_substitutions` of every start call.
class _RecordingBackend extends MockBackend {
  _RecordingBackend({super.clock});

  final List<List<WorkoutSubstitution>> starts = <List<WorkoutSubstitution>>[];

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    starts.add(substitutions);
    return super.startWorkout(
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      startedAt: startedAt,
      substitutions: substitutions,
    );
  }

  @override
  Future<StartWorkoutResult> startFreeWorkout({
    required String clientSessionId,
    required String workoutReleaseId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    starts.add(substitutions);
    return super.startFreeWorkout(
      clientSessionId: clientSessionId,
      workoutReleaseId: workoutReleaseId,
      startedAt: startedAt,
      substitutions: substitutions,
    );
  }
}

/// SF2c (DEF-07): named alternatives and preview substitution.
void main() {
  const squatRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
  const pushUpRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02';
  const pushUpExercise = '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11';
  // Day 2's warm-up item prescribes the squat, whose alternative is the
  // push-up.
  const warmupItem = 'c1000000-0000-4000-8000-000000000041';

  ExerciseReleaseSummary detail(String raw) =>
      ExerciseReleaseSummary.fromJson(ContractFixtures.decode(raw));

  group('named alternatives (data-access 1.2.3)', () {
    test('the detail fixture names its alternative in both locales', () {
      final ar = detail(ContractFixtures.exerciseReleaseDetailArabicJson);
      final en = detail(ContractFixtures.exerciseReleaseDetailEnglishJson);
      expect(ar.namedAlternatives.single.id, pushUpRelease);
      expect(ar.namedAlternatives.single.displayName, 'تمرين الضغط');
      expect(en.namedAlternatives.single.displayName, 'Push-up');
      expect(en.namedAlternatives.single.exerciseId, pushUpExercise);
      // The alternative is a full catalog row with the player's fields.
      expect(en.namedAlternatives.single.translation!.instructionSteps, [
        'Start in a plank on your palms.',
        'Lower your chest towards the floor.',
        'Press back to the start.',
      ]);
    });

    test('an alternative with no published release is not named, and the '
        'rows come back in sort_order', () {
      final model = ExerciseReleaseSummary.fromJson(<String, dynamic>{
        ...ContractFixtures.decode(
          ContractFixtures.exerciseReleaseDetailEnglishJson,
        ),
        'alternatives': <dynamic>[
          <String, dynamic>{
            'sort_order': 2,
            'alternative_exercise_id': pushUpExercise,
            'alternative': <String, dynamic>{
              'slug': 'push-up',
              'releases': <dynamic>[
                ContractFixtures.decode(
                  ContractFixtures.secondExerciseReleaseEnglishJson,
                ),
              ],
            },
          },
          <String, dynamic>{
            'sort_order': 1,
            'alternative_exercise_id': '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e12',
            'alternative': <String, dynamic>{
              'slug': 'retired-only',
              'releases': <dynamic>[],
            },
          },
          <String, dynamic>{
            'sort_order': 3,
            'alternative_exercise_id': '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e13',
          },
        ],
      });
      expect(model.alternatives, hasLength(3));
      expect(model.namedAlternatives.map((r) => r.id), <String>[pushUpRelease]);
    });

    test('the workout read embeds each item exercise alternatives with the '
        'two foreign-key hints', () {
      const select = SupabaseBackend.workoutReleaseSelect;
      expect(
        select,
        contains(
          'alternative:exercises!exercise_alternatives_alternative_exercise_id_fkey(slug,',
        ),
      );
      expect(
        select,
        contains(
          'releases:exercise_releases!exercise_releases_exercise_id_fkey(',
        ),
      );
    });

    test('mock workout items carry the named alternatives', () async {
      final h = WorkoutHarness();
      addTearDown(h.dispose);
      for (final (locale, name) in <(String, String)>[
        ('en', 'Push-up'),
        ('ar', 'تمرين الضغط'),
      ]) {
        final release = await h.release(
          MockBackend.workoutReleaseTwoId,
          locale: locale,
        );
        final item = release.orderedBlocks.first.orderedItems.single;
        expect(item.id, warmupItem);
        expect(item.exercise!.namedAlternatives.single.displayName, name);
      }
    });
  });

  group('mock start RPCs (rpc-workout-runtime 1.2.0 step 8)', () {
    late WorkoutHarness h;
    setUp(() => h = WorkoutHarness());
    tearDown(() => h.dispose());

    test(
      'a substitution resolves to the alternative published release',
      () async {
        final enrollment = await h.enroll();
        final result = await h.backend.startWorkout(
          clientSessionId: 'a0000000-0000-4000-8000-0000000000c1',
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          startedAt: h.clock.now(),
          substitutions: const <WorkoutSubstitution>[
            WorkoutSubstitution(
              workoutItemId: warmupItem,
              exerciseId: pushUpExercise,
            ),
          ],
        );
        final row = result.exercises.firstWhere(
          (e) => e.workoutItemId == warmupItem,
        );
        expect(row.prescribedExerciseReleaseId, squatRelease);
        expect(row.exerciseReleaseId, pushUpRelease);
        expect(row.substitutionReason, 'user_choice');
        expect(
          result.exercises.where((e) => e.isSubstituted),
          hasLength(1),
          reason: 'only the named item is substituted',
        );
      },
    );

    test('a free start takes the same substitution', () async {
      final result = await h.backend.startFreeWorkout(
        clientSessionId: 'a0000000-0000-4000-8000-0000000000c2',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: h.clock.now(),
        substitutions: const <WorkoutSubstitution>[
          WorkoutSubstitution(
            workoutItemId: warmupItem,
            exerciseId: pushUpExercise,
          ),
        ],
      );
      expect(
        result.exercises
            .firstWhere((e) => e.workoutItemId == warmupItem)
            .exerciseReleaseId,
        pushUpRelease,
      );
    });

    test('an exercise that is not the item alternative is '
        'SUBSTITUTION_INVALID with its index', () async {
      final enrollment = await h.enroll();
      // The push-up item (…042) lists no alternative at all.
      await expectLater(
        h.backend.startWorkout(
          clientSessionId: 'a0000000-0000-4000-8000-0000000000c3',
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          startedAt: h.clock.now(),
          substitutions: const <WorkoutSubstitution>[
            WorkoutSubstitution(
              workoutItemId: warmupItem,
              exerciseId: pushUpExercise,
            ),
            WorkoutSubstitution(
              workoutItemId: 'c1000000-0000-4000-8000-000000000042',
              exerciseId: '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10',
            ),
          ],
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.substitutionInvalid)
              .having((f) => f.details['index'], 'index', 1),
        ),
      );
    });
  });

  group('controller', () {
    late _RecordingBackend backend;
    late WorkoutHarness h;

    setUp(() {
      final clock = ManualWorkoutClock();
      backend = _RecordingBackend(clock: clock.now);
      h = WorkoutHarness(backend: backend, clock: clock);
    });
    tearDown(() => h.dispose());

    Future<ExerciseReleaseSummary> pushUp() async {
      final release = await h.release(MockBackend.workoutReleaseTwoId);
      return release
          .orderedBlocks
          .first
          .orderedItems
          .single
          .exercise!
          .namedAlternatives
          .single;
    }

    test('the plan plays the alternative at once and start_workout carries '
        'it; the snapshot agrees', () async {
      final enrollment = await h.enroll();
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
        substitutions: <String, ExerciseReleaseSummary>{
          warmupItem: await pushUp(),
        },
      );
      final first = h.workout!.currentExercise!;
      expect(first.workoutItemId, warmupItem);
      expect(first.displayName, 'Push-up');
      expect(first.exerciseReleaseId, pushUpRelease);
      expect(first.prescribedExerciseReleaseId, squatRelease);

      await h.settle();
      expect(backend.starts.single.single.toJson(), <String, Object?>{
        'workout_item_id': warmupItem,
        'exercise_id': pushUpExercise,
        'reason': 'user_choice',
      });
      final synced = h.workout!;
      expect(synced.session.startSynced, isTrue);
      expect(synced.currentExercise!.exerciseReleaseId, pushUpRelease);
      expect(synced.currentExercise!.sessionExerciseId, isNotNull);
      expect(synced.currentExercise!.displayName, 'Push-up');
    });

    test('an offline start keeps the substitution through a kill and the '
        'replay sends it again', () async {
      final enrollment = await h.enroll();
      backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
        substitutions: <String, ExerciseReleaseSummary>{
          warmupItem: await pushUp(),
        },
      );
      await h.settle();
      expect(h.workout!.isOffline, isTrue);
      expect(h.workout!.session.startSynced, isFalse);
      h.dispose(); // `am force-stop`: only the stored document survives.

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      expect(restarted.workout!.plan.exercises.first.displayName, 'Push-up');
      await restarted.settle();
      expect(restarted.workout!.session.startSynced, isTrue);
      expect(
        backend.starts,
        hasLength(2),
        reason: 'the attempt and the replay',
      );
      for (final sent in backend.starts) {
        expect(sent.single.exerciseId, pushUpExercise);
      }
      final server = await backend.fetchSessionByClientId(
        restarted.workout!.clientSessionId,
      );
      expect(server, isNotNull);
      expect(
        restarted.workout!.plan.exercises.first.exerciseReleaseId,
        pushUpRelease,
      );
    });

    test(
      'a free start sends the substitution through start_free_workout',
      () async {
        await h.controller.startFree(
          release: await h.release(FreeWorkoutFixtures.fullBodyAReleaseId),
          contentLocale: 'en',
          substitutions: <String, ExerciseReleaseSummary>{
            warmupItem: await pushUp(),
          },
        );
        await h.settle();
        expect(backend.starts.single.single.workoutItemId, warmupItem);
        expect(h.workout!.currentExercise!.exerciseReleaseId, pushUpRelease);
      },
    );

    test('no choice sends no substitution', () async {
      await h.startDayTwo();
      await h.settle();
      expect(backend.starts.single, isEmpty);
    });

    test(
      'SUBSTITUTION_INVALID is a final refusal with its localized code',
      () async {
        final enrollment = await h.enroll();
        backend.failNext(
          MockOperation.startWorkout,
          AzmErrorCode.substitutionInvalid,
          details: const <String, Object?>{'index': 0},
        );
        await h.controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: await h.release(MockBackend.workoutReleaseTwoId),
          contentLocale: 'en',
          substitutions: <String, ExerciseReleaseSummary>{
            warmupItem: await pushUp(),
          },
        );
        await h.settle();
        final refused = h.workout!;
        expect(refused.startRefused, isTrue);
        expect(refused.failure!.code, AzmErrorCode.substitutionInvalid);
        await h.controller.discardRefusedStart();
        expect(h.workout, isNull);
      },
    );

    test('switching the content language renames the alternative', () async {
      final enrollment = await h.enroll();
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
        substitutions: <String, ExerciseReleaseSummary>{
          warmupItem: await pushUp(),
        },
      );
      await h.settle();
      await h.controller.relocalize('ar');
      expect(h.workout!.currentExercise!.displayName, 'تمرين الضغط');
    });

    test('substitutionsOf ignores unsubstituted items', () async {
      await h.startDayTwo();
      expect(substitutionsOf(h.workout!.plan), isEmpty);
    });
  });

  group('preview (UI-10)', () {
    late _RecordingBackend backend;
    late WorkoutHarness h;

    setUp(() {
      final clock = ManualWorkoutClock();
      backend = _RecordingBackend(clock: clock.now);
      h = WorkoutHarness(backend: backend, clock: clock);
    });
    tearDown(() => h.dispose());

    Future<void> pumpPreview(WidgetTester tester, Locale locale) async {
      await h.enroll();
      h.container.read(localeControllerProvider.notifier).select(locale);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      // RP3b (p093): the taller sheet header puts the rows lower; bring the
      // warm-up row on screen.
      await tester.ensureVisible(
        find.byKey(const Key('workout-preview-item-$warmupItem')),
      );
      await tester.pumpAndSettle();
    }

    /// PF1: ⇄ opens the RX1 replace sheet; the push-up is found by name.
    Future<void> choosePushUp(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('replace-sheet')), findsOneWidget);
      // The sheet opens on the squat's area; the push-up is chest.
      await tester.tap(find.byKey(const Key('replace-clear')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('replace-search')), 'push');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('replace-all-$pushUpRelease')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('replace-sheet')), findsNothing);
    }

    for (final (locale, swap, pushUp, insteadOf, direction)
        in <(Locale, String, String, String, TextDirection)>[
          (
            AzmLocales.english,
            'Replace exercise',
            'Push-up',
            'Instead of Bodyweight squat',
            TextDirection.ltr,
          ),
          (
            AzmLocales.arabic,
            'استبدال التمرين',
            'تمرين الضغط',
            'بدلًا من سكوات بوزن الجسم',
            TextDirection.rtl,
          ),
        ]) {
      testWidgets('a named alternative chosen from ⇄ stays a substitution: '
          'named, says what it replaces and starts as the alternative '
          '(${locale.languageCode})', (tester) async {
        await pumpPreview(tester, locale);
        final button = find.byKey(
          const Key('workout-preview-substitute-$warmupItem'),
        );
        expect(button, findsOneWidget);
        expect(find.byTooltip(swap), findsWidgets);
        // PF1 (p022): ⇄ on every row, alternatives or not.
        expect(
          find.byKey(
            const Key(
              'workout-preview-substitute-c1000000-0000-4000-8000-000000000042',
            ),
            skipOffstage: false,
          ),
          findsOneWidget,
        );
        expect(Directionality.of(tester.element(button)), direction);

        await choosePushUp(tester, button);

        final row = find.byKey(const Key('workout-preview-item-$warmupItem'));
        expect(
          find.descendant(of: row, matching: find.text(pushUp)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.text(insteadOf)),
          findsOneWidget,
        );
        // PF1-D04: the SF2c path, not a device-only replacement.
        expect(
          find.byKey(const Key('workout-preview-substituted-$warmupItem')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('workout-start')));
        await tester.pumpAndSettle();
        await h.settle();
        expect(h.workout!.currentExercise!.displayName, pushUp);
        expect(backend.starts.single.single.exerciseId, pushUpExercise);
        h.dispose();
      });
    }

    testWidgets('QA2-F24: the replace rows are a radio group to a screen '
        'reader', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpPreview(tester, AzmLocales.english);
      final button = find.byKey(
        const Key('workout-preview-substitute-$warmupItem'),
      );
      await choosePushUp(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(
          find.byKey(const Key('replace-planned-$squatRelease')),
        ),
        isSemantics(
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          isChecked: false,
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
      h.dispose();
    });

    testWidgets('choosing the planned exercise again restores the item', (
      tester,
    ) async {
      await pumpPreview(tester, AzmLocales.english);
      final button = find.byKey(
        const Key('workout-preview-substitute-$warmupItem'),
      );
      await choosePushUp(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Planned'), findsOneWidget);
      await tester.tap(find.byKey(const Key('replace-planned-$squatRelease')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workout-preview-substituted-$warmupItem')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      await h.settle();
      expect(backend.starts.single, isEmpty);
      h.dispose();
    });

    testWidgets('a running workout offers no swap', (tester) async {
      await pumpPreview(tester, AzmLocales.english);
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('workout-preview-substitute-$warmupItem')),
        findsNothing,
      );
      h.dispose();
    });
  });

  testWidgets('the exercise detail opens the named alternative', (
    tester,
  ) async {
    final h = WorkoutHarness();
    addTearDown(h.dispose);
    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.exercisesPath}/$squatRelease');
    await tester.pumpAndSettle();
    final alternative = find.byKey(
      const Key('exercise-alternative-$pushUpRelease'),
    );
    await tester.scrollUntilVisible(
      alternative,
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('exercise-detail')),
        matching: find.byType(Scrollable),
      ),
    );
    // Centre it so the shell's bottom bar cannot sit over it (RP5 adopted
    // the reference bar, RP1-D07).
    await Scrollable.ensureVisible(tester.element(alternative), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(alternative);
    await tester.pumpAndSettle();
    // Pushed over the squat's detail: the push-up's own instructions show.
    expect(find.text('Push-up'), findsWidgets);
    expect(find.text('Bodyweight squat'), findsNothing);
    // The push-up lists no alternative; the squat's page is offstage.
    expect(alternative, findsNothing);
    h.dispose();
  });
}
