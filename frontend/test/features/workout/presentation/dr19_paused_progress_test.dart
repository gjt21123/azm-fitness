import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr19_paused_flow.dart';
import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

void main() {
  for (final locale in AzmLocales.supported) {
    final ar = locale.languageCode == 'ar';
    final pause = ar ? 'إيقاف مؤقت' : 'PAUSE';
    final resume = ar ? 'استئناف' : 'RESUME';
    for (final narrow in [false, true]) {
      testWidgets('${locale.languageCode}: elapsed pause/resume '
          '${narrow ? "360dp 200%" : "425dp"}', (tester) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        final semantics = tester.ensureSemantics();

        await startDr19TimedFlow(
          tester,
          h,
          locale,
          width: narrow ? AzmGoldenWidth.narrow : AzmGoldenWidth.capture,
          textScale: narrow ? 2 : 1,
        );
        expect(h.workout!.phase, WorkoutPhase.activeWork);
        expect(h.workout!.stepElapsedSeconds, 0);
        expect(dr19Fill(tester), 0);
        await advanceDr19(tester, h, 18);
        final duration = h.workout!.currentStepDurationSeconds!;
        expect(dr19Fill(tester), closeTo(18 / duration, 0.00001));
        await tapDr19Action(tester, pause);
        final elapsed = h.workout!.stepElapsedSeconds;
        final active = h.workout!.activeSeconds;
        final fill = dr19Fill(tester);
        expect(elapsed, 18);
        expect(h.workout!.phase, WorkoutPhase.paused);
        final node = tester.getSemantics(find.bySemanticsLabel(resume));
        expect(
          node,
          matchesSemantics(
            label: resume,
            value: ar ? 'اكتمل 30% من هذه المجموعة' : '30% of this set done',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
        final size = tester.getSize(find.byKey(const Key('player-resume')));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        final fillBox = tester.widget<FractionallySizedBox>(
          find.byKey(const Key('player-pill-fill')),
        );
        expect(fillBox.alignment, AlignmentDirectional.centerStart);
        final blue = find.descendant(
          of: find.byKey(const Key('player-pill-fill')),
          matching: find.byType(ColoredBox),
        );
        expect(tester.widget<ColoredBox>(blue).color, AzmTokens.action);
        final blueRect = tester.getRect(blue);
        final pillRect = tester.getRect(find.byKey(const Key('player-resume')));
        expect(blueRect.width, closeTo(pillRect.width * fill, 0.01));
        expect(blueRect.height, closeTo(pillRect.height, 0.01));
        expect(
          ar ? blueRect.right : blueRect.left,
          closeTo(ar ? pillRect.right : pillRect.left, 0.01),
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('player-resume')),
            matching: find.byIcon(Icons.play_arrow),
          ),
          findsOneWidget,
        );
        await advanceDr19(tester, h, 90);
        expect(h.workout!.stepElapsedSeconds, elapsed);
        expect(h.workout!.activeSeconds, active);
        expect(dr19Fill(tester), fill);
        await tapDr19Action(tester, resume);
        await advanceDr19(tester, h, 7);
        expect(h.workout!.stepElapsedSeconds, elapsed + 7);
        expect(h.workout!.activeSeconds, active + 7);
        expect(dr19Fill(tester), closeTo(25 / duration, 0.00001));
        expect(tester.takeException(), isNull);
        await h.settle();
        h.dispose();
        semantics.dispose();
      });
    }

    testWidgets(
      '${locale.languageCode}: persisted nonzero pause restores safely',
      (tester) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        final semantics = tester.ensureSemantics();

        await startDr19TimedFlow(tester, h, locale);
        await advanceDr19(tester, h, 18);
        await tapDr19Action(tester, pause);
        final track = find.byKey(const Key('player-progress'));
        final fill = find.descendant(
          of: track,
          matching: find.byType(FractionallySizedBox),
        );
        final slots = h.workout!.plan.workStepCount;
        void expectMediaWidth(double current) {
          expect(
            tester.getSize(fill).width,
            closeTo(tester.getSize(track).width * current / slots, .01),
          );
        }

        expectMediaWidth(.30);
        await h.controller.persistNow();
        await h.settle();
        await tester.pumpWidget(const SizedBox());
        final restored = WorkoutHarness.restarted(h);
        addTearDown(restored.dispose);
        h.dispose();
        restored.clock.advance(const Duration(minutes: 5));
        await restored.controller.restore();
        restored.container
            .read(localeControllerProvider.notifier)
            .select(locale);
        await restored.container
            .read(sessionControllerProvider.notifier)
            .signIn();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: restored.container,
            child: const AzmApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(restored.workout!.phase, WorkoutPhase.paused);
        expect(restored.workout!.stepElapsedSeconds, 18);
        expectMediaWidth(.30);
        expect(dr19Fill(tester), closeTo(0.3, 0.00001));
        await advanceDr19(tester, restored, 10);
        expect(restored.workout!.stepElapsedSeconds, 18);
        expectMediaWidth(.30);
        await tapDr19Action(tester, resume);
        await advanceDr19(tester, restored, 5);
        expect(restored.workout!.stepElapsedSeconds, 23);
        expectMediaWidth(.38);
        expect(dr19Fill(tester), closeTo(23 / 60, 0.00001));
        await restored.settle();
        restored.dispose();
        semantics.dispose();
      },
    );
  }
}
