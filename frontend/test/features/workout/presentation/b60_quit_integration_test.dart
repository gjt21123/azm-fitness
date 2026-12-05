import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

// Real player routes with bundled fonts; no image generation or comparator bypass.
void main() {
  setUpAll(loadAzmGoldenFonts);
  late WorkoutHarness h;
  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> tap(WidgetTester tester, String key) async {
    final action = find.byKey(Key(key));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  Future<void> start(
    WidgetTester tester,
    Locale locale,
    int count,
    bool rest,
  ) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await h.startDayTwo();
    await h.controller.skipSet();
    if (count > 0) {
      await h.controller.logSet(reps: 10);
      h.controller.skipRest();
      await h.controller.logSet(reps: 10);
      if (!rest) h.controller.skipRest();
    } else if (rest) {
      await h.controller.logSet(reps: 10);
    }
    expect(h.workout!.currentStep!.isRest, rest);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    h.container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final ar = locale.languageCode == 'ar';
    for (final rest in [false, true]) {
      testWidgets(
        'B60 six anchors and height response ${locale.languageCode} rest=$rest',
        (tester) async {
          const ratio = 476 / 160;
          tester.view.devicePixelRatio = ratio;
          tester.view.physicalSize = const Size(1264, 2736);
          addTearDown(tester.view.reset);
          await start(tester, locale, 1, rest);
          await tap(tester, 'player-abandon');
          for (final inset in [0.0, 72.0]) {
            tester.view.viewPadding = FakeViewPadding(bottom: inset);
            tester.view.padding = FakeViewPadding(bottom: inset);
            for (final delta in [-100.0, 0.0, 100.0]) {
              tester.view.physicalSize = Size(1264, 2736 + delta * ratio);
              await tester.pumpAndSettle();
              for (final (key, anchor, slope) in [
                ('quit-overlay-disc', 860, 221 / 297),
                ('quit-overlay-done', 1171, 221 / 297),
                ('quit-overlay-headline', 1354, 221 / 297),
                ('quit-continue', 1999, 1.0),
                ('quit-restart', 2237, 1.0),
              ]) {
                final rect = tester.getRect(find.byKey(Key(key)));
                expect(
                  rect.top * ratio,
                  closeTo(anchor + delta * slope * ratio, 2),
                  reason: '$key delta=$delta inset=$inset',
                );
                expect(rect.center.dx * ratio, closeTo(632, 1));
              }
              final later = find.byKey(const Key('quit-later'));
              final laterRect = tester.getRect(later);
              expect(
                laterRect.center.dy * ratio,
                closeTo(2565.5 + delta * ratio, 2),
                reason:
                    'quit-later center delta=$delta inset=$inset rest=$rest',
              );
              expect(laterRect.height, greaterThanOrEqualTo(48));
              expect(later.hitTestable(), findsOneWidget);
              expect(
                laterRect.bottom,
                lessThanOrEqualTo((2736 + delta * ratio - inset) / ratio),
              );
            }
          }
          expect(tester.takeException(), isNull);
          await tap(tester, 'quit-continue');
          await h.settle();
          h.dispose();
        },
      );
    }

    for (final count in [0, 1]) {
      for (final rest in [false, true]) {
        testWidgets(
          'B60 real state/actions ${locale.languageCode} count=$count rest=$rest',
          (tester) async {
            tester.view.physicalSize = const Size(425, 944);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            await start(tester, locale, count, rest);
            final step = h.workout!.session.stepIndex;
            final elapsed = h.workout!.stepElapsedSeconds;
            final session = h.workout!.session.clientSessionId;
            Future<void> open() async {
              await tap(tester, 'player-abandon');
              expect(h.workout!.session.isPaused, isTrue);
              expect(h.workout!.session.stepIndex, step);
              expect(
                find.byKey(
                  Key(rest ? 'player-rest' : 'player-work'),
                  skipOffstage: false,
                ),
                findsOneWidget,
              );
              expect(
                find.byKey(
                  Key(rest ? 'player-work' : 'player-rest'),
                  skipOffstage: false,
                ),
                findsNothing,
              );
              expect(
                find.text(
                  count == 0
                      ? (ar ? 'لم تُنجز أي تمرين بعد' : 'No exercises done yet')
                      : (ar ? 'أنجزت تمرينًا واحدًا!' : '1 exercise done!'),
                  findRichText: true,
                ),
                findsOneWidget,
              );
              final headline = tester.widget<Text>(
                find.byKey(const Key('quit-overlay-headline')),
              );
              final l10n = AppL10n.of(
                tester.element(find.byKey(const Key('quit-overlay'))),
              );
              expect(
                headline.data,
                count == 0 ? l10n.dr8QuitStartHeadline : l10n.rp3bQuitMotivate,
              );
              expect(
                Directionality.of(
                  tester.element(find.byKey(const Key('quit-overlay'))),
                ),
                ar ? TextDirection.rtl : TextDirection.ltr,
              );
              h.clock.advance(const Duration(seconds: 5));
              await tester.pump(const Duration(seconds: 5));
              expect(h.workout!.stepElapsedSeconds, elapsed);
            }

            void resumed() {
              expect(h.workout!.session.isPaused, isFalse);
              expect(h.workout!.session.stepIndex, step);
              expect(h.workout!.session.clientSessionId, session);
              expect(h.workout!.stepElapsedSeconds, elapsed);
            }

            await open();
            await tap(tester, 'quit-continue');
            resumed();
            await open();
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            resumed();
            await open();
            await tap(tester, 'quit-later');
            await tap(tester, 'quit-reasons-back');
            resumed();
            await open();
            await tap(tester, 'quit-later');
            await tap(tester, 'feedback-quit-just_looking');
            expect(find.byKey(const Key('workout-resume')), findsOneWidget);
            expect(h.workout!.session.isPaused, isTrue);
            await tap(tester, 'workout-resume');
            resumed();
            await open();
            final restart = h.workout!.plan.restartStepFor(step);
            await tap(tester, 'quit-restart');
            expect(h.workout!.session.stepIndex, restart);
            expect(h.workout!.session.clientSessionId, session);
            expect(h.workout!.session.isPaused, isFalse);
            expect(tester.takeException(), isNull);
            await h.settle();
            h.dispose();
          },
        );
      }
    }
    for (final size in [const Size(360, 640), const Size(425, 944)]) {
      testWidgets('B60 200% scrolling ${locale.languageCode} $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.viewPadding = const FakeViewPadding(bottom: 34);
        tester.view.padding = const FakeViewPadding(bottom: 34);
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await start(tester, locale, 1, true);
        await tap(tester, 'player-abandon');
        for (final key in ['quit-continue', 'quit-restart', 'quit-later']) {
          final action = find.byKey(Key(key));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
          expect(
            tester.getBottomRight(action).dy,
            lessThanOrEqualTo(size.height - 34),
          );
        }
        expect(tester.takeException(), isNull);
        await tap(tester, 'quit-continue');
        expect(h.workout!.currentStep!.isRest, isTrue);
        expect(h.workout!.session.isPaused, isFalse);
        await h.settle();
        h.dispose();
      });
    }
  }
}
