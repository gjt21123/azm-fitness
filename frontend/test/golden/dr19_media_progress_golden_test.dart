import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:azm_app/core/ui/azm_progress.dart';

import '../support/dr19_media_progress_harness.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

// Six Windows-only comparisons: synthetic flat 20-slot plan, restored through
// the actual controller. These compare bar ratios, not reference media/content.
// PR13's paused control-pill harness remains independent.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    for (final scenario in [
      (name: 'first_mid', index: 0, elapsed: 15, paused: false),
      (name: 'first_p097', index: 0, elapsed: 25, paused: false),
      (name: 'second_p100', index: 1, elapsed: 9, paused: true),
    ]) {
      testWidgets('DR19 media ${scenario.name} ${locale.languageCode} 425dp', (
        tester,
      ) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        final snapshot = mediaWorkout(
          index: scenario.index,
          elapsed: scenario.elapsed,
          phase: WorkoutPhase.paused,
        ).session;
        await h.store.save(
          snapshot.copyWith(contentLocale: locale.languageCode),
        );
        await h.controller.restore();
        if (!scenario.paused) h.controller.resume();
        await pumpMediaApp(tester, h, locale, preview: false);
        expect(h.workout!.plan.workStepCount, 20);
        expect(h.workout!.stepElapsedSeconds, scenario.elapsed);
        expect(
          h.workout!.phase,
          scenario.paused ? WorkoutPhase.paused : WorkoutPhase.activeWork,
        );
        final bar = find.byKey(const Key('player-progress'));
        final progress = tester.widget<AzmSegmentedProgressBar>(bar);
        final expected =
            (scenario.index + (scenario.elapsed * 100 ~/ 30) / 100) / 20;
        final fill = find.descendant(
          of: bar,
          matching: find.byType(FractionallySizedBox),
        );
        final trackRect = tester.getRect(bar);
        final fillRect = tester.getRect(fill);
        expect(trackRect.height, 3);
        expect(fillRect.width, closeTo(trackRect.width * expected, .01));
        expect(progress.completed, scenario.index);
        expect(
          locale.languageCode == 'ar' ? fillRect.right : fillRect.left,
          closeTo(
            locale.languageCode == 'ar' ? trackRect.right : trackRect.left,
            .01,
          ),
        );
        // Linux can verify all restored scenarios without generating PNGs.
        // Windows must run the default comparisons, review and rerun.
        if (!const bool.fromEnvironment('DR19_LAYOUT_ONLY')) {
          await expectLater(
            find.byType(AzmApp),
            matchesGoldenFile(
              'goldens/dr19_media_${scenario.name}_${locale.languageCode}_425.png',
            ),
          );
        }
        await h.settle();
        h.dispose();
      });
    }
  }
}
