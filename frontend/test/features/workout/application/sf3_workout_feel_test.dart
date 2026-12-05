import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';

import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/data/sound_preference_store.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SF3 (D-027, WKO-17): the cues each transition plays, "+20 s" on the
/// current rest only and across a restart, "Previous" without a duplicate
/// set (across blocks since SR4), the session document's compatibility both ways, and the
/// Sounds switch.
///
/// Day 2 of the fixture: a 60 s timed warm-up squat (warm-up block), then
/// push-up 2 × 8–12 with 45 s rest (main block), then the circuit.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  // A sync a user action started may still be in flight when a test ends.
  tearDown(() async {
    await h.settle();
    h.dispose();
  });

  /// Into the first push-up rest: warm-up done, set 1 logged.
  Future<void> toFirstRest() async {
    await h.startDayTwo();
    await h.controller.flush();
    h.tick(const Duration(seconds: 60));
    await h.controller.logSet(reps: 10);
    expect(h.workout!.phase, WorkoutPhase.activeRest);
    expect(h.workout!.stepRemainingSeconds, 45);
  }

  group('extendRest', () {
    test('adds to the current rest only and resets on the next step', () async {
      await toFirstRest();
      h.tick(const Duration(seconds: 5));
      h.controller.extendRest(20);
      expect(h.workout!.stepRemainingSeconds, 60);
      expect(h.workout!.session.restExtensionSeconds, 20);
      h.controller.extendRest(20);
      expect(h.workout!.stepRemainingSeconds, 80);

      // The extended rest runs out at its new length, not the planned one.
      h.tick(const Duration(seconds: 79));
      expect(h.workout!.phase, WorkoutPhase.activeRest);
      h.tick();
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(h.workout!.session.restExtensionSeconds, 0);

      // The next rest starts from its own planned length: no preference.
      await h.controller.logSet(reps: 9);
      expect(h.workout!.phase, WorkoutPhase.activeRest);
      expect(h.workout!.stepRemainingSeconds, 45);
      expect(h.workout!.session.restExtensionSeconds, 0);
    });

    test('is refused on a work step and capped on a rest', () async {
      await h.startDayTwo();
      h.controller.extendRest(20);
      expect(h.workout!.session.restExtensionSeconds, 0);
      expect(h.workout!.stepRemainingSeconds, 60, reason: 'timed work step');

      h.tick(const Duration(seconds: 60));
      await h.controller.logSet(reps: 10);
      h.controller.extendRest(0);
      h.controller.extendRest(-20);
      expect(h.workout!.session.restExtensionSeconds, 0);
      for (var i = 0; i < 100; i++) {
        h.controller.extendRest(20);
      }
      expect(
        h.workout!.session.restExtensionSeconds,
        ActiveWorkoutController.maxRestExtensionSeconds,
      );
    });

    test('works while paused and survives a restart mid-rest', () async {
      await toFirstRest();
      h.tick(const Duration(seconds: 10));
      h.controller.extendRest(20);
      // 45 + 20 - 10 = 55 left; five more seconds run before the kill.
      h.tick(const Duration(seconds: 5));
      await h.controller.persistNow();
      expect(h.workout!.stepRemainingSeconds, 50);

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      final restored = restarted.workout!;
      expect(restored.phase, WorkoutPhase.paused);
      expect(restored.session.restExtensionSeconds, 20);
      expect(restored.stepRemainingSeconds, 50);

      restarted.controller.extendRest(20);
      expect(restarted.workout!.stepRemainingSeconds, 70);
      restarted.controller.resume();
      restarted.tick(const Duration(seconds: 70));
      expect(restarted.workout!.phase, WorkoutPhase.activeWork);
      expect(restarted.workout!.currentStep!.setNumber, 2);
    });
  });

  group('previous', () {
    test('returns from a rest to the set just logged; re-logging replaces it '
        'with the same client id (`updated`)', () async {
      await toFirstRest();
      await h.controller.flush();
      final logged = h.workout!.session.setLogs.last;
      expect(logged.reps, 10);
      expect(h.workout!.previousStepIndex, 1);

      h.controller.previous();
      final back = h.workout!;
      expect(back.phase, WorkoutPhase.activeWork);
      expect(back.session.stepIndex, 1);
      expect(back.currentStepLog!.clientSetId, logged.clientSetId);
      expect(back.session.setLogs, hasLength(2), reason: 'nothing deleted');

      await h.controller.logSet(reps: 12);
      await h.controller.flush();
      final after = h.workout!.session.setLogs;
      expect(after, hasLength(2), reason: 'no duplicate set');
      final relogged = after.firstWhere(
        (log) => log.clientSetId == logged.clientSetId,
      );
      expect(relogged.reps, 12);
      expect(relogged.outcome, SetLogOutcome.updated);
      expect(h.workout!.phase, WorkoutPhase.activeRest);
    });

    test(
      'crosses into the previous block (SR4) and not while paused',
      () async {
        await h.startDayTwo();
        expect(h.workout!.previousStepIndex, isNull, reason: 'first step');
        h.tick(const Duration(seconds: 60));
        // Push-up set 1 is the first step of the main block. SF3 stopped
        // there; since SR4 "Previous" reaches the warm-up in the block before.
        expect(h.workout!.currentStep!.setNumber, 1);
        expect(h.workout!.previousStepIndex, 0);
        h.controller.previous();
        expect(h.workout!.session.stepIndex, 0);
        h.tick(const Duration(seconds: 60));
        expect(h.workout!.session.stepIndex, 1);

        await h.controller.logSet(reps: 10);
        h.controller.pause();
        expect(h.workout!.previousStepIndex, isNull);
        h.controller.previous();
        expect(h.workout!.phase, WorkoutPhase.paused);
      },
    );

    test('totals count a re-logged set once', () async {
      await toFirstRest();
      h.controller.previous();
      await h.controller.logSet(reps: 11);
      h.controller.skipRest();
      await h.controller.logSet(reps: 9);
      await h.controller.abandon();
      final totals = h.workout!.totals;
      expect(h.workout!.hasServerTotals, isFalse);
      expect(totals.completedSets, 3);
      expect(totals.totalReps, 11 + 9);
    });
  });

  group('cues', () {
    test('each transition plays its cue', () async {
      await toFirstRest();
      // The warm-up ran as one 60 s tick, so no 3-2-1 here.
      expect(h.cues.played, <WorkoutCue>[
        WorkoutCue.setStart, // workout start, timed warm-up
        WorkoutCue.setStart, // timed set done, push-up set 1 (no rest)
        WorkoutCue.restStart, // push-up set 1 logged
      ]);

      // A rest that runs out ticks 3-2-1 once per second, then "go".
      h.cues.played.clear();
      for (var i = 0; i < 45; i++) {
        h.tick();
      }
      expect(h.cues.played, <WorkoutCue>[
        WorkoutCue.countdown,
        WorkoutCue.countdown,
        WorkoutCue.countdown,
        WorkoutCue.go,
      ]);

      // A skipped rest is a plain set start; previous is one too.
      h.cues.played.clear();
      await h.controller.logSet(reps: 9);
      h.controller.skipRest();
      expect(h.cues.played, <WorkoutCue>[
        WorkoutCue.restStart,
        WorkoutCue.setStart,
      ]);
    });

    test(
      'the tones are loaded at start and on restore, before a cue',
      () async {
        await h.startDayTwo();
        expect(h.cues.prepared, 1);
        await h.controller.persistNow();
        final restarted = WorkoutHarness.restarted(h);
        addTearDown(restarted.dispose);
        await restarted.controller.restore();
        expect(restarted.cues.prepared, 1);
        expect(restarted.cues.played, isEmpty, reason: 'restore is silent');
      },
    );

    test('a persist in the last seconds never repeats a tick', () async {
      await h.startDayTwo();
      h.tick(const Duration(seconds: 56));
      h.cues.played.clear();
      h.tick(); // 3 left
      await h.controller.persistNow();
      h.tick(Duration.zero);
      await h.controller.persistNow();
      h.tick(Duration.zero);
      expect(h.cues.played, <WorkoutCue>[WorkoutCue.countdown]);
    });

    test('irregular timer samples still signal each of 3, 2, 1 once', () async {
      // The ticker samples every 250 ms; on the device a 1 s period skipped
      // a whole second under jitter. Samples inside one second are ignored.
      await h.startDayTwo();
      h.tick(const Duration(milliseconds: 56600));
      h.cues.played.clear();
      final remaining = <int?>[];
      for (final ms in <int>[500, 250, 250, 400, 250, 300, 450, 250, 250]) {
        h.tick(Duration(milliseconds: ms));
        remaining.add(h.workout!.stepRemainingSeconds);
      }
      expect(h.cues.played, <WorkoutCue>[
        WorkoutCue.countdown,
        WorkoutCue.countdown,
        WorkoutCue.countdown,
      ]);
      expect(remaining.toSet(), containsAll(<int>[3, 2, 1]));
    });

    test('completing plays the completion cue; abandoning does not', () async {
      await h.startDayTwo();
      var guard = 0;
      while (h.workout!.isRunning && guard++ < 50) {
        final step = h.workout!.currentStep!;
        if (step.isRest) {
          h.controller.skipRest();
        } else if (step.isTimed) {
          h.tick(Duration(seconds: step.durationSeconds!));
        } else {
          await h.controller.logSet(reps: 8);
        }
      }
      expect(h.cues.played.last, WorkoutCue.complete);
      expect(
        h.cues.played.where((cue) => cue == WorkoutCue.complete),
        hasLength(1),
      );

      final other = WorkoutHarness();
      addTearDown(other.dispose);
      await other.startDayTwo();
      await other.controller.abandon();
      expect(other.cues.played, isNot(contains(WorkoutCue.complete)));
    });
  });

  group('session document', () {
    test(
      'a version-1 document written before SF3 loads with no extension',
      () async {
        await toFirstRest();
        final json = jsonDecode(
          jsonEncode(h.workout!.session.toJson()),
        ) as Map<String, dynamic>..remove('rest_extension_seconds');
        expect(json['schema_version'], 1);
        final loaded = LocalWorkoutSession.fromJson(json);
        expect(loaded.restExtensionSeconds, 0);
        expect(loaded.stepIndex, h.workout!.session.stepIndex);
      },
    );

    test('an extended document round-trips and stays version 1', () async {
      await toFirstRest();
      h.controller.extendRest(40);
      final json = jsonDecode(
        jsonEncode(h.workout!.session.toJson()),
      ) as Map<String, dynamic>;
      expect(json['schema_version'], 1);
      expect(json['rest_extension_seconds'], 40);
      final loaded = LocalWorkoutSession.fromJson(json);
      expect(loaded.restExtensionSeconds, 40);
      expect(jsonEncode(loaded.toJson()), jsonEncode(json));
    });
  });

  group('sound preference', () {
    ProviderContainer containerWith(InMemorySoundPreferenceStore store) {
      final container = ProviderContainer(
        overrides: <Override>[
          soundPreferenceStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('is on by default and persists a choice', () async {
      final store = InMemorySoundPreferenceStore();
      final container = containerWith(store);
      expect(container.read(soundEnabledControllerProvider), isTrue);
      await container
          .read(soundEnabledControllerProvider.notifier)
          .select(false);
      expect(container.read(soundEnabledControllerProvider), isFalse);
      expect(store.value, isFalse);
    });

    test('restores the stored choice on first use', () async {
      final container = containerWith(InMemorySoundPreferenceStore(false));
      container.read(soundEnabledControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(soundEnabledControllerProvider), isFalse);
    });

    test('a choice made before the read lands wins over it', () async {
      final container = containerWith(InMemorySoundPreferenceStore(false));
      container.read(soundEnabledControllerProvider);
      await container
          .read(soundEnabledControllerProvider.notifier)
          .select(true);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(soundEnabledControllerProvider), isTrue);
    });

    test('the audio context is valid: media stream, ducking, ambient', () {
      // Built under asserts: an invalid iOS option combination fails here,
      // as it failed every tone on the device before it was fixed.
      final context = DeviceWorkoutCuePlayer.audioContext;
      expect(context.android.usageType, AndroidUsageType.media);
      expect(context.android.contentType, AndroidContentType.sonification);
      expect(
        context.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
      expect(context.iOS.category, AVAudioSessionCategory.ambient);
    });

    test('silences the tones, not the haptics', () {
      var enabled = true;
      final played = <String>[];
      final player = DeviceWorkoutCuePlayer(
        (_) => enabled ? 1.0 : null,
        haptic: (cue) async => played.add('haptic:${cue.name}'),
        tone: (cue, volume) async => played.add('tone:${cue.asset}'),
      );
      player.play(WorkoutCue.setStart);
      enabled = false;
      player.play(WorkoutCue.go);
      expect(played, <String>[
        'haptic:setStart',
        'tone:set_start.wav',
        'haptic:go',
      ]);
    });
  });
}
