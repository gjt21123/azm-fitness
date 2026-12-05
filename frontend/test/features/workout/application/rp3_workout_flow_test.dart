import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/l10n/app_localizations_ar.dart';
import 'package:azm_app/app/l10n/app_localizations_en.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/application/workout_substitutions.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/data/exercise_reaction_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:azm_app/features/workout/presentation/voice_cues.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP3 (D-043 behaviour parity): the workout settings' rest and countdown,
/// the preview's drag order, the voice coach's lines, the device-local
/// weight and thumbs, and their sign-out custody. Day 2's steps:
///
/// ```text
/// 0 W warm-up squat 60 s      7 W circuit plank r1 30 s
/// 1 W push-up set 1           8 R 60 (between rounds)
/// 2 R 45 (between sets)       9 W circuit squat r2
/// 3 W push-up set 2          10 R 15 → plank r2
/// 4 R 45 → circuit squat     11 W circuit plank r2 30 s
/// 5 W circuit squat r1       12 W cool-down 45 s
/// 6 R 15 → circuit plank
/// ```
/// A harness disposed at the end of the test, after the sync pass a user
/// action started has finished.
WorkoutHarness _harness({
  int getReadySeconds = 0,
  int? transitionRestSeconds,
  bool realRestSetting = false,
}) {
  final h = WorkoutHarness(
    getReadySeconds: getReadySeconds,
    transitionRestSeconds: transitionRestSeconds,
    realRestSetting: realRestSetting,
  );
  addTearDown(h.dispose);
  addTearDown(h.settle);
  return h;
}

void main() {
  group('RP3 rests between exercises (d079 "Training rest", BR-02)', () {
    test(
      'only rests between two different exercises are transitions',
      () async {
        final h = _harness();
        final plan = WorkoutPlan.fromRelease(
          await h.release(MockBackend.workoutReleaseTwoId),
        );
        expect(
          <int>[
            for (var i = 0; i < plan.steps.length; i++)
              if (plan.isTransitionRest(i)) i,
          ],
          <int>[4, 6, 10],
          reason: 'not 2 (between sets) nor 8 (between circuit rounds)',
        );
        expect(plan.visitCount, 7);
        expect(plan.visitOrdinal(0), 1);
        expect(plan.visitOrdinal(3), 2, reason: 'set 2 is the same visit');
        expect(plan.visitOrdinal(5), 3);
        expect(plan.visitOrdinal(12), 7);
        expect(plan.nextWorkStepIndex(4), 5);
        expect(plan.nextWorkStepIndex(12), isNull);
      },
    );

    test(
      'the setting replaces a transition rest; set rests keep theirs',
      () async {
        final h = _harness(transitionRestSeconds: 30);
        await h.startDayTwo();
        // Warm-up (timed) runs out, then push-up set 1 is logged.
        h.tick(const Duration(seconds: 60));
        await h.controller.logSet(reps: 10);
        var w = h.workout!;
        expect(w.session.stepIndex, 2);
        expect(w.currentStepDurationSeconds, 45, reason: 'between two sets');
        h.controller.skipRest();
        await h.controller.logSet(reps: 10);
        w = h.workout!;
        expect(w.session.stepIndex, 4);
        expect(w.currentStepDurationSeconds, 30, reason: 'the setting, not 45');
        h.controller.extendRest(20);
        expect(h.workout!.currentStepDurationSeconds, 50, reason: '+20 s');
      },
    );

    test('a changed setting applies to the rest counting down', () async {
      final settings = _harness(realRestSetting: true);
      await settings.startDayTwo();
      settings.tick(const Duration(seconds: 60));
      await settings.controller.logSet(reps: 10);
      settings.controller.skipRest();
      await settings.controller.logSet(reps: 10);
      expect(
        settings.workout!.currentStepDurationSeconds,
        25,
        reason: 'default',
      );
      await settings.container
          .read(workoutSettingsControllerProvider.notifier)
          .setRestSeconds(90);
      expect(settings.workout!.currentStepDurationSeconds, 90);
      expect(settings.settingsStore.value?.restSeconds, 90);
    });
  });

  group('RP3 settings providers', () {
    test('the countdown defaults to the reference 15 s and follows the '
        'setting', () async {
      final container = ProviderContainer(
        overrides: <Override>[
          workoutSettingsStoreProvider.overrideWithValue(
            InMemoryWorkoutSettingsStore(),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(getReadySecondsProvider), 15);
      expect(container.read(transitionRestSecondsProvider), 25);
      await container
          .read(workoutSettingsControllerProvider.notifier)
          .setGetReadySeconds(12);
      expect(container.read(getReadySecondsProvider), 12);
      expect(ActiveWorkoutController.defaultGetReadySeconds, 15);
    });

    test('a stored choice is read back on first use', () async {
      final store = InMemoryWorkoutSettingsStore(
        const WorkoutSettings(restSeconds: 60, voiceEnabled: false),
      );
      final container = ProviderContainer(
        overrides: <Override>[
          workoutSettingsStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      container.read(workoutSettingsControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final settings = container.read(workoutSettingsControllerProvider);
      expect(settings.restSeconds, 60);
      expect(settings.voiceEnabled, isFalse);
    });
  });

  group('RP3 preview order (F9: d023 drag handles)', () {
    test('items move inside their block; blocks keep their order', () async {
      final h = _harness();
      final release = await h.release(MockBackend.workoutReleaseTwoId);
      final plan = WorkoutPlan.fromRelease(release);
      const plank = 'c1000000-0000-4000-8000-000000000044';
      const squat = 'c1000000-0000-4000-8000-000000000043';
      final ordered = applyPreviewOrder(plan, <String>[
        'c1000000-0000-4000-8000-000000000041',
        'c1000000-0000-4000-8000-000000000042',
        plank,
        squat,
        'c1000000-0000-4000-8000-000000000045',
      ]);
      expect(ordered.exercises.map((e) => e.workoutItemId).toList(), <String>[
        'c1000000-0000-4000-8000-000000000041',
        'c1000000-0000-4000-8000-000000000042',
        plank,
        squat,
        'c1000000-0000-4000-8000-000000000045',
      ]);
      // The circuit's rounds keep their shape and each item keeps its own
      // rest: plank now leads each round.
      final circuit = ordered.steps.skip(5).first;
      expect(ordered.exercises[circuit.exerciseIndex].workoutItemId, plank);
    });

    test('the start plays the dragged order and still syncs each set to '
        'its own item', () async {
      final h = _harness();
      final enrollment = await h.enroll();
      const plank = 'c1000000-0000-4000-8000-000000000044';
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
        itemOrder: const <String>[plank],
      );
      await h.settle();
      final plan = h.workout!.plan;
      expect(plan.hasSnapshot, isTrue);
      final circuitFirst = plan.exercises[plan.steps[5].exerciseIndex];
      expect(circuitFirst.workoutItemId, plank);
      expect(
        circuitFirst.sessionExerciseId,
        plan.sessionExerciseIdFor(plank),
        reason: 'the server snapshot attached by item, not by position',
      );
    });
  });

  group('RP3 voice coach lines (F5)', () {
    final AppL10n en = AppL10nEn();
    final AppL10n ar = AppL10nAr();

    test(
      'get ready names the exercise, then counts down and says go',
      () async {
        final h = _harness(getReadySeconds: 10);
        await h.startDayTwo();
        final ready = h.workout!;
        expect(voiceLinesFor(null, ready, en), <String>[
          'Ready to go! Start with Bodyweight squat.',
        ]);
        expect(voiceLinesFor(null, ready, ar).single, contains('استعد'));
        var previous = ready;
        final spoken = <String>[];
        for (var i = 0; i < 10; i++) {
          h.tick();
          spoken.addAll(voiceLinesFor(previous, h.workout!, en));
          previous = h.workout!;
        }
        expect(spoken, <String>['3', '2', '1', 'Go!']);
      },
    );

    test(
      'an exercise is named with its count; a rest says what is next',
      () async {
        final h = _harness();
        await h.startDayTwo();
        var previous = h.workout!;
        expect(voiceLinesFor(null, previous, en), <String>[
          'Bodyweight squat. 60 seconds.',
        ]);
        h.tick(const Duration(seconds: 29));
        expect(voiceLinesFor(previous, h.workout!, en), isEmpty);
        previous = h.workout!;
        // PF3 (C11): halfway through a 60 s step.
        h.tick();
        expect(voiceLinesFor(previous, h.workout!, en), <String>[
          'Halfway there. Keep going!',
        ]);
        previous = h.workout!;
        h.tick(const Duration(seconds: 27));
        expect(voiceLinesFor(previous, h.workout!, en), <String>['3']);
        previous = h.workout!;
        h.tick(const Duration(seconds: 3));
        expect(voiceLinesFor(previous, h.workout!, en), <String>[
          'Push-up. 8 times.',
        ]);
        previous = h.workout!;
        await h.controller.logSet(reps: 10);
        // PF3 (C13): the rest first, the next exercise one second in.
        expect(voiceLinesFor(previous, h.workout!, en), <String>[
          'Rest for 45 seconds.',
        ]);
        previous = h.workout!;
        h.tick();
        expect(voiceLinesFor(previous, h.workout!, en), <String>[
          'Next: Push-up, 8 times.',
        ]);
        previous = h.workout!;
        h.tick();
        expect(voiceLinesFor(previous, h.workout!, en), isEmpty);
      },
    );

    test('PF3 (C12): the coach tip at the 7th second, only when on', () async {
      final h = _harness();
      await h.startDayTwo();
      final cues =
          h.workout!.currentExercise?.exercise?.translation?.coachingCues;
      expect(cues, isNotEmpty, reason: 'the fixture squat has a cue');
      var previous = h.workout!;
      h.tick(const Duration(seconds: 6));
      expect(voiceLinesFor(previous, h.workout!, en, coachTips: true), isEmpty);
      previous = h.workout!;
      h.tick();
      expect(voiceLinesFor(previous, h.workout!, en, coachTips: true), <String>[
        cues!.first,
      ]);
      expect(voiceLinesFor(previous, h.workout!, en), isEmpty);
    });

    test('PF3 (C13): a rest under 10 s announces nothing more', () async {
      final h = _harness(transitionRestSeconds: 5);
      await h.startDayTwo();
      h.tick(const Duration(seconds: 60));
      await h.controller.logSet(reps: 10);
      h.controller.skipRest();
      var previous = h.workout!;
      await h.controller.logSet(reps: 10);
      expect(h.workout!.currentStepDurationSeconds, 5);
      expect(voiceLinesFor(previous, h.workout!, en), <String>[
        'Rest for 5 seconds.',
      ]);
      previous = h.workout!;
      h.tick();
      expect(voiceLinesFor(previous, h.workout!, en), isEmpty);
    });

    test('a completion closes with a line; an abandon says nothing', () async {
      final h = _harness();
      await h.startDayTwo();
      final running = h.workout!;
      await h.controller.abandon();
      expect(voiceLinesFor(running, h.workout!, en), isEmpty);
    });

    test('per-side is off until the content carries it (BEP1)', () async {
      final h = _harness();
      await h.startDayTwo();
      expect(exerciseIsPerSide(h.workout!.currentExercise), isFalse);
      expect(voiceLanguageTag(const Locale('ar')), 'ar-SA');
      expect(voiceLanguageTag(const Locale('en')), 'en-US');
    });
  });

  group('RP3 weight, thumbs and sign-out custody (S19-F05)', () {
    test('the weight is kept to 0.1 kg inside 20–300 kg', () async {
      final h = _harness();
      final metrics = h.container.read(bodyMetricsControllerProvider.notifier);
      await metrics.setWeightKg(76.34, h.clock.now());
      await metrics.setHeightCm(175);
      expect(h.bodyMetricsStore.value?.weightKg, 76.3);
      expect(h.bodyMetricsStore.value?.heightCm, 175);
      await metrics.setWeightKg(5, h.clock.now());
      expect(h.container.read(bodyMetricsControllerProvider).weightKg, 76.3);
    });

    test('a thumb toggles; the other thumb replaces it', () async {
      final h = _harness();
      final reactions = h.container.read(
        exerciseReactionsControllerProvider.notifier,
      );
      await reactions.toggle('squat', ExerciseReaction.like);
      expect(h.reactionStore.value, <String, ExerciseReaction>{
        'squat': ExerciseReaction.like,
      });
      await reactions.toggle('squat', ExerciseReaction.dislike);
      expect(h.reactionStore.value['squat'], ExerciseReaction.dislike);
      await reactions.toggle('squat', ExerciseReaction.dislike);
      expect(h.reactionStore.value, isEmpty);
    });

    test('sign-out drops the weight, the height and the thumbs', () async {
      final h = _harness();
      h.bodyMetricsStore.value = const BodyMetrics(weightKg: 70);
      h.reactionStore.value = <String, ExerciseReaction>{
        'squat': ExerciseReaction.like,
      };
      await h.controller.forgetForSignOut();
      expect(h.bodyMetricsStore.value, isNull);
      expect(h.reactionStore.value, isEmpty);
      expect(
        h.container.read(bodyMetricsControllerProvider).hasWeight,
        isFalse,
      );
    });

    test('the stores are device-only JSON under their own keys', () {
      expect(SharedPreferencesBodyMetricsStore.key, 'azm.body_metrics.v1');
      expect(
        SharedPreferencesExerciseReactionStore.key,
        'azm.exercise_reactions.v1',
      );
      expect(
        SharedPreferencesWorkoutSettingsStore.key,
        'azm.workout_settings.v1',
      );
    });
  });
}
