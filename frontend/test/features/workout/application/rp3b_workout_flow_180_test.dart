import 'dart:convert';

import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/workout_edits_store.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/features/workout/domain/workout_edits.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:azm_app/features/workout/presentation/next_workout_prompt.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP3b (D-048, 1.8.0 deltas): the preview's "Edit" targets and the reps ⇄
/// time mode on top of the prescription, the rest timer's tabs and "Enable
/// rest", restart, the quit reason held for later, and the first-workout
/// "next workout time" gate. Day 2's steps (see `rp3_workout_flow_test`):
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
WorkoutHarness _harness({
  int? transitionRestSeconds,
  bool realRestSetting = false,
  List<Override> overrides = const <Override>[],
}) {
  final h = WorkoutHarness(
    transitionRestSeconds: transitionRestSeconds,
    realRestSetting: realRestSetting,
    overrides: overrides,
  );
  addTearDown(h.dispose);
  addTearDown(h.settle);
  return h;
}

const ItemSnapshot _reps = ItemSnapshot(
  sortOrder: 1,
  targetKind: TargetKind.reps,
  targetMin: 8,
  targetMax: 12,
  sets: 2,
  restSeconds: 45,
);

void main() {
  group('RP3b edit ranges and time mode (domain)', () {
    test('reps move by one, seconds by five on the grid, within range', () {
      final reps = TargetEditRange.forKind(TargetKind.reps)!;
      expect(reps.increase(12), 13);
      expect(reps.decrease(1), 1);
      expect(reps.canDecrease(1), isFalse);
      final seconds = TargetEditRange.forKind(TargetKind.duration)!;
      expect(seconds.increase(30), 35);
      expect(seconds.increase(12), 15, reason: 'snapped to the grid');
      expect(seconds.decrease(12), 10);
      expect(seconds.decrease(10), 10, reason: 'LG1 (C41): 10 s minimum');
      expect(seconds.canDecrease(10), isFalse);
      expect(seconds.increase(600), 600);
      expect(TargetEditRange.forKind(TargetKind.distance), isNull);
    });

    test('the tempo gives the seconds per rep; else 2 s (LG1, C8)', () {
      expect(secondsPerRep('2-0-2-0'), 4);
      expect(secondsPerRep('3-1-1'), 5);
      expect(secondsPerRep('fast'), isNull);
      expect(secondsPerRep(null), isNull);
      expect(
        timeModeSecondsFor(_reps, hasExternalLoad: false),
        25,
        reason: '12 reps × 2 s = 24 s, up to 25',
      );
      expect(
        timeModeSecondsFor(
          effectiveItem(_reps, target: 100),
          hasExternalLoad: false,
        ),
        120,
        reason: 'LG1 (C8): never over 120 s',
      );
      expect(
        timeModeSecondsFor(
          effectiveItem(_reps, target: 3),
          hasExternalLoad: false,
        ),
        10,
        reason: 'never under 10 s',
      );
      expect(
        timeModeSecondsFor(_reps, hasExternalLoad: true),
        isNull,
        reason: 'a loaded set is counted',
      );
      expect(
        timeModeSecondsFor(
          effectiveItem(_reps, timedSeconds: 30),
          hasExternalLoad: false,
        ),
        isNull,
        reason: 'only reps items switch',
      );
    });

    test('time mode wins over an edit; neither keeps the item', () {
      final edited = effectiveItem(_reps, target: 15);
      expect((edited.targetMin, edited.targetMax), (15, 15));
      expect(edited.targetKind, TargetKind.reps);
      final timed = effectiveItem(_reps, target: 15, timedSeconds: 45);
      expect(timed.targetKind, TargetKind.duration);
      expect(timed.targetMin, 45);
      expect(identical(effectiveItem(_reps), _reps), isTrue);
    });

    test('the rest setting: default 25 s, custom, off', () {
      const settings = WorkoutSettings();
      expect(settings.effectiveRestSeconds, 25);
      expect(
        settings.copyWith(restSeconds: 40).effectiveRestSeconds,
        25,
        reason: 'the Default tab',
      );
      expect(
        settings
            .copyWith(restSeconds: 40, restCustom: true)
            .effectiveRestSeconds,
        40,
      );
      expect(settings.copyWith(restEnabled: false).effectiveRestSeconds, 0);
      final legacy = WorkoutSettings.fromJson(<String, dynamic>{
        'rest_seconds': 40,
      });
      expect(legacy.restCustom, isTrue, reason: 'an RP3 change was custom');
      final round = WorkoutSettings.fromJson(
        settings.copyWith(restEnabled: false, timeMode: true).toJson(),
      );
      expect(round.restEnabled, isFalse);
      expect(round.timeMode, isTrue);
    });
  });

  group('RP3b the plan with edits', () {
    test('an edit changes the target and a timed step\'s length, never '
        'the steps or the snapshot', () async {
      final h = _harness();
      final release = await h.release(MockBackend.workoutReleaseTwoId);
      final plan = WorkoutPlan.fromRelease(release);
      final warmUp = plan.exercises.first;
      final pushUp = plan.exercises[1];
      final edited = plan.withEdits(
        targets: <String, num>{
          warmUp.workoutItemId: 30,
          pushUp.workoutItemId: 15,
        },
      );
      expect(edited.steps.length, plan.steps.length);
      expect(edited.steps.first.durationSeconds, 30);
      expect(edited.exercises[1].item.targetMin, 15);
      expect(
        edited.exercises[1].prescribedItem.targetMin,
        plan.exercises[1].item.targetMin,
        reason: 'the snapshot is untouched',
      );
      expect(edited.targetEdits, <String, num>{
        warmUp.workoutItemId: 30,
        pushUp.workoutItemId: 15,
      });
      final back = WorkoutPlan.fromJson(edited.toJson());
      expect(back.targetEdits, edited.targetEdits);
      expect(back.steps.first.durationSeconds, 30);
    });

    test(
      'the start applies the edits; the server snapshot keeps them',
      () async {
        final h = _harness();
        final enrollment = await h.enroll();
        final release = await h.release(MockBackend.workoutReleaseTwoId);
        final warmUp = release.orderedBlocks.first.orderedItems.first;
        await h.controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: release,
          contentLocale: 'en',
          targetEdits: <String, num>{warmUp.id: 20},
        );
        expect(h.workout!.currentStepDurationSeconds, 20);
        await h.settle();
        expect(h.workout!.plan.hasSnapshot, isTrue);
        expect(h.workout!.currentStepDurationSeconds, 20);
        h.tick(const Duration(seconds: 20));
        await h.settle();
        expect(h.workout!.session.stepIndex, 1, reason: 'the edited 20 s ran');
      },
    );

    test('time mode plays the bodyweight reps sets as timed sets, also on '
        'a running workout', () async {
      final h = _harness();
      await h.startDayTwo();
      h.tick(const Duration(seconds: 60));
      final before = h.workout!;
      expect(before.session.stepIndex, 1);
      expect(before.currentStep!.isTimed, isFalse);
      final supports = before.plan.supportsTimeMode;
      await h.container
          .read(workoutSettingsControllerProvider.notifier)
          .setTimeMode(true);
      final after = h.workout!;
      expect(after.session.stepIndex, 1);
      expect(after.plan.steps.length, before.plan.steps.length);
      if (supports) {
        expect(after.currentStep!.isTimed, isTrue);
        expect(after.currentExercise!.item.targetKind, TargetKind.duration);
        expect(h.settingsStore.value?.timeMode, isTrue);
      }
      await h.container
          .read(workoutSettingsControllerProvider.notifier)
          .setTimeMode(false);
      expect(h.workout!.currentStep!.isTimed, isFalse);
    });
  });

  group('RP3b rests (p036 "Enable rest")', () {
    test('rests off skip the rests between exercises only', () async {
      final h = _harness(transitionRestSeconds: 0);
      await h.startDayTwo();
      h.tick(const Duration(seconds: 60));
      await h.controller.logSet(reps: 10);
      expect(h.workout!.session.stepIndex, 2, reason: 'a set rest stays');
      h.controller.skipRest();
      await h.controller.logSet(reps: 10);
      expect(
        h.workout!.session.stepIndex,
        5,
        reason: 'the rest before the circuit (4) is skipped',
      );
    });

    test('the sheet\'s tabs and switch drive the setting', () async {
      final h = _harness(realRestSetting: true);
      final settings = h.container.read(
        workoutSettingsControllerProvider.notifier,
      );
      await settings.setRestSeconds(40);
      expect(h.container.read(transitionRestSecondsProvider), 40);
      await settings.setRestCustom(false);
      expect(h.container.read(transitionRestSecondsProvider), 25);
      await settings.setRestEnabled(false);
      expect(h.container.read(transitionRestSecondsProvider), 0);
      expect(h.settingsStore.value?.restEnabled, isFalse);
    });
  });

  group('RP3b restart and the reason held for later (p102–p104)', () {
    test('restart plays the same session from the first set and keeps the '
        'logged sets', () async {
      final h = _harness();
      await h.startDayTwo();
      h.tick(const Duration(seconds: 60));
      await h.controller.logSet(reps: 10);
      final id = h.workout!.session.clientSessionId;
      h.controller.restart();
      final w = h.workout!;
      expect(w.session.clientSessionId, id);
      expect(w.session.stepIndex, 0);
      expect(w.phase, WorkoutPhase.activeWork);
      expect(w.session.setLogs, isNotEmpty);
    });

    test('a held reason pauses, survives a restart of the app and is the '
        'quit reason of a later "Quit"', () async {
      final h = _harness();
      await h.startDayTwo();
      await h.controller.holdQuitReason(SessionQuitReason.noTime);
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(h.workout!.session.heldQuitReason, SessionQuitReason.noTime);
      final stored = LocalWorkoutSession.fromJson(h.workout!.session.toJson());
      expect(stored.heldQuitReason, SessionQuitReason.noTime);

      await h.controller.abandon();
      expect(h.workout!.session.feedback?.quitReason, SessionQuitReason.noTime);
      expect(h.workout!.session.heldQuitReason, isNull);
    });

    test('continue and restart drop the held reason', () async {
      final h = _harness();
      await h.startDayTwo();
      await h.controller.holdQuitReason(SessionQuitReason.tooHard);
      h.controller.continueWorkout();
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(h.workout!.session.heldQuitReason, isNull);

      await h.controller.holdQuitReason(SessionQuitReason.tooHard);
      h.controller.restart();
      expect(h.workout!.session.heldQuitReason, isNull);
      await h.controller.abandon();
      expect(h.workout!.session.feedback?.quitReason, isNull);
    });
  });

  group('RP3b "Edit" targets on the device', () {
    test('set, reset and the sign-out drop them', () async {
      final h = _harness();
      final edits = h.container.read(workoutEditsControllerProvider.notifier);
      final scope = workoutEditsScope(
        enrollmentId: 'e1',
        workoutReleaseId: 'r1',
      );
      await edits.setTarget(scope, 'i1', 30);
      await edits.setTarget(scope, 'i2', 12);
      expect(
        h.container.read(workoutEditsForScopeProvider(scope)),
        <String, num>{'i1': 30, 'i2': 12},
      );
      expect(h.editsStore.value[scope], <String, num>{'i1': 30, 'i2': 12});
      await edits.setTarget(scope, 'i2', null);
      expect(h.editsStore.value[scope], <String, num>{'i1': 30});
      expect(
        h.container.read(
          workoutEditsForScopeProvider(
            workoutEditsScope(enrollmentId: null, workoutReleaseId: 'r1'),
          ),
        ),
        isEmpty,
        reason: 'a free workout has its own scope',
      );
      await edits.reset(scope);
      expect(h.editsStore.value, isEmpty);

      await edits.setTarget(scope, 'i1', 30);
      await h.controller.forgetForSignOut();
      await Future<void>.delayed(Duration.zero);
      expect(h.container.read(workoutEditsControllerProvider), isEmpty);
      expect(h.editsStore.value, isEmpty);
    });

    test('a corrupt document reads as no edits', () {
      expect(decodeWorkoutEdits('not json'), isEmpty);
      expect(
        decodeWorkoutEdits('{"s":{"i":"x","j":5}}'),
        <String, Map<String, num>>{
          's': <String, num>{'j': 5},
        },
      );
    });
  });

  group('RP3b next workout time (p106)', () {
    WorkoutHarness reminders({int completed = 0, bool offerShown = false}) {
      final store = InMemoryReminderStore(
        jsonEncode(
          ReminderDocument(
            completedWorkouts: completed,
            offerShown: offerShown,
          ).toJson(),
        ),
      );
      return _harness(
        overrides: <Override>[
          reminderStoreProvider.overrideWithValue(store),
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        ],
      );
    }

    test('the first completed workout claims the summary once', () async {
      final h = reminders();
      final prompt = h.container.read(
        nextWorkoutPromptControllerProvider.notifier,
      );
      await h.container.read(remindersControllerProvider.notifier).start();
      expect(await prompt.claim('s1'), isTrue);
      expect(await prompt.claim('s1'), isTrue, reason: 'decided once');
      expect(h.container.read(nextWorkoutPromptControllerProvider), 's1');
      final document = h.container.read(remindersControllerProvider).document;
      expect(document.offerShown, isFalse, reason: "SR6b's flag is its own");
      expect(document.completedWorkouts, 1);
      prompt.dismiss();
      expect(await prompt.claim('s2'), isFalse, reason: 'second workout');
    });

    test('not after a later workout, once offered, or before the '
        'reminders are read', () async {
      Future<bool> claim(WorkoutHarness h, {bool start = true}) async {
        if (start) {
          await h.container.read(remindersControllerProvider.notifier).start();
        }
        return h.container
            .read(nextWorkoutPromptControllerProvider.notifier)
            .claim('s1');
      }

      expect(await claim(reminders(completed: 1)), isFalse);
      expect(await claim(reminders(), start: false), isFalse);
    });
  });
}
