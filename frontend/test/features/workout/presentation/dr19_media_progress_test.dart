import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/ui/azm_progress.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/player_media_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr19_media_progress_harness.dart';
import '../../../support/workout_test_harness.dart';

void main() {
  test(
    'reference flat items: integer percent, bounds and phase eligibility',
    () {
      expect(playerMediaStepFraction(mediaWorkout()), 0);
      expect(playerMediaStepFraction(mediaWorkout(elapsed: 15)), .5);
      expect(playerMediaStepFraction(mediaWorkout(elapsed: 25)), .83);
      // p097 key image says 00:05, XML says 00:02: different captured instants.
      expect(.83 / 20 * 600, 24.9);
      final second = mediaWorkout(
        index: 1,
        elapsed: 9,
        phase: WorkoutPhase.paused,
      );
      expect(
        (second.completedWorkSteps + playerMediaStepFraction(second)) /
            20 *
            600,
        39,
      );
      expect(playerMediaStepFraction(mediaWorkout(elapsed: -3)), 0);
      expect(playerMediaStepFraction(mediaWorkout(elapsed: 100)), 1);
      expect(
        playerMediaStepFraction(
          mediaWorkout(plan: referenceMediaPlan(duration: 0)),
        ),
        0,
      );
      expect(
        playerMediaStepFraction(
          mediaWorkout(elapsed: 15, phase: WorkoutPhase.preparing),
        ),
        0,
      );
      expect(
        playerMediaStepFraction(
          mediaWorkout(plan: referenceMediaPlan(count: 0)),
        ),
        0,
      );
      expect(playerMediaStepFraction(mediaWorkout(index: 20)), 0);
      expect(
        playerMediaStepFraction(
          mediaWorkout(elapsed: 15, phase: WorkoutPhase.completed),
        ),
        0,
      );
    },
  );

  for (final locale in AzmLocales.supported) {
    testWidgets(
      '${locale.languageCode}: real timed media progress freezes and resumes; counts stay whole',
      (tester) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        final semantics = tester.ensureSemantics();
        await h.enroll();
        await pumpMediaApp(tester, h, locale);
        await mediaTap(tester, find.byKey(const Key('workout-start')));
        final total = h.workout!.plan.workStepCount;
        AzmSegmentedProgressBar bar() =>
            tester.widget(find.byKey(const Key('player-progress')));
        Rect fill() => tester.getRect(
          find.descendant(
            of: find.byKey(const Key('player-progress')),
            matching: find.byType(FractionallySizedBox),
          ),
        );
        void expectPaint(double fraction) {
          final track = tester.getRect(
            find.byKey(const Key('player-progress')),
          );
          expect(track.height, 3);
          expect(fill().width, closeTo(track.width * fraction, .01));
          expect(
            locale.languageCode == 'ar' ? fill().right : fill().left,
            closeTo(
              locale.languageCode == 'ar' ? track.right : track.left,
              .01,
            ),
          );
        }

        expect(bar().completed, 0);
        expectPaint(0);
        await mediaSeconds(tester, h, 30);
        expect(bar().current, .5);
        expectPaint(.5 / total);
        expect(h.workout!.session.setLogs, isEmpty);
        expect(bar().completed, 0);
        expect(
          tester.getSemantics(find.byKey(const Key('player-progress'))).value,
          '0 / $total',
        );
        await mediaTap(
          tester,
          find.bySemanticsLabel(
            locale.languageCode == 'ar' ? 'إيقاف مؤقت' : 'PAUSE',
          ),
        );
        final saved = (await h.store.load())!.toJson();
        final saves = h.store.saves;
        final active = h.workout!.activeSeconds;
        await mediaSeconds(tester, h, 90);
        expectPaint(.5 / total);
        expect(h.workout!.stepElapsedSeconds, 30);
        expect(h.workout!.activeSeconds, active);
        expect((await h.store.load())!.toJson(), saved);
        expect(
          h.store.saves,
          saves,
          reason: 'painting while paused writes nothing',
        );
        await mediaTap(
          tester,
          find.bySemanticsLabel(
            locale.languageCode == 'ar' ? 'استئناف' : 'RESUME',
          ),
        );
        await mediaSeconds(tester, h, 20);
        expect(bar().current, .83);
        expectPaint(.83 / total);
        await mediaSeconds(tester, h, 10);
        await h.settle();
        await tester.pumpAndSettle();
        expect(bar().completed, 1);
        expect(bar().current, 0, reason: 'second exercise is untimed reps');
        expect(h.workout!.session.setLogs, hasLength(1));
        await mediaSeconds(tester, h, 9);
        expect(
          bar().current,
          0,
          reason: 'elapsed wall time does not fill reps',
        );
        expectPaint(1 / total);
        // The second exercise can use its existing Time mode, without changing
        // its two-set/round denominator or its actual completed-set count.
        await mediaTap(tester, find.byKey(const Key('player-mode-chip')));
        await mediaTap(tester, find.byKey(const Key('workout-mode-time')));
        await mediaTap(tester, find.byKey(const Key('workout-mode-confirm')));
        final duration = h.workout!.currentStepDurationSeconds!;
        await mediaSeconds(tester, h, 9);
        final fraction =
            (h.workout!.stepElapsedSeconds * 100 ~/ duration) / 100;
        expect(bar().completed, 1);
        expect(bar().current, fraction);
        expect(h.workout!.session.setLogs, hasLength(1));
        expectPaint((1 + fraction) / total);

        // Skip both push-up sets, then return to the last one. The bar
        // follows the current work slot even when later logs already exist.
        await mediaTap(tester, find.byKey(const Key('player-skip-exercise')));
        expect(h.workout!.session.stepIndex, 5);
        expectPaint(3 / total);
        final logsAfterSkip = h.workout!.session.setLogs.length;
        await mediaTap(tester, find.byKey(const Key('player-previous')));
        expect(h.workout!.session.stepIndex, 3);
        expectPaint(2 / total);
        expect(h.workout!.session.setLogs, hasLength(logsAfterSkip));
        expect(tester.takeException(), isNull);
        await h.settle();
        h.dispose();
        semantics.dispose();
      },
    );
  }

  test('AZM slots include each set/round; rests add no fraction', () async {
    final h = WorkoutHarness();
    addTearDown(h.dispose);
    await h.startDayTwo();
    await h.settle();
    final plan = h.workout!.plan;
    expect(plan.workStepCount, greaterThan(plan.exercises.length));
    final rest = plan.steps.indexWhere((s) => s.isRest);
    expect(
      playerMediaStepFraction(
        mediaWorkout(
          plan: plan,
          index: rest,
          elapsed: 20,
          phase: WorkoutPhase.activeRest,
        ),
      ),
      0,
    );
    expect(
      playerMediaStepFraction(
        mediaWorkout(
          plan: plan,
          index: rest,
          elapsed: 20,
          phase: WorkoutPhase.paused,
        ),
      ),
      0,
    );
    final timedCircuit = plan.steps.indexWhere(
      (s) => s.isWork && s.isTimed && s.roundNumber == 2,
    );
    expect(timedCircuit, greaterThan(0));
    final current = mediaWorkout(plan: plan, index: timedCircuit, elapsed: 9);
    expect(playerMediaStepFraction(current), .3);
    final workBefore = plan.steps
        .take(timedCircuit)
        .where((s) => s.isWork)
        .length;
    expect(current.completedWorkSteps, workBefore);
    // Position is independent from logs: no synthetic completed exercises.
    expect(current.session.setLogs, isEmpty);
    final previous = mediaWorkout(plan: plan);
    expect(previous.completedWorkSteps, 0);
    expect(playerMediaStepFraction(previous), 0);
  });
}
