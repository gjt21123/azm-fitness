import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_body_metrics.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR8 (PAR2 rows p102, p103, p107–p111, p114–p116; D-060 Q2/Q4): the
/// result page, its weight and BMI sheets, the quit overlay and the quit
/// reasons, and the Report's top, at the reference's capture width of
/// 425 dp (1264 × 2736 px at density 476), in Arabic RTL and English LTR.
/// Rendered on Windows (`flutter.yml` golden policy); no PNG is committed
/// from the cloud session.
void main() {
  setUpAll(loadAzmGoldenFonts);

  const physical = Size(1264, 2736);
  const ratio = 476 / 160;

  Future<void> shot(Finder finder, String name) =>
      expectLater(finder, matchesGoldenFile('goldens/dr8_${name}_425.png'));

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR8 workout flow at 425 dp ($l)', () {
      late WorkoutHarness h;
      setUp(() => h = WorkoutHarness());
      tearDown(() => h.dispose());

      Future<void> start(WidgetTester tester) async {
        tester.view.physicalSize = physical;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        await h.enroll();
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
        await tap(tester, 'workout-start');
      }

      Future<void> second(WidgetTester tester, int seconds) async {
        for (var i = 0; i < seconds; i++) {
          h.clock.advance(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pump();
      }

      Future<void> finish(WidgetTester tester) async {
        await second(tester, 60);
        for (var i = 0; i < 12; i++) {
          final step = h.workout?.currentStep;
          if (step == null || !h.workout!.isRunning) break;
          if (step.isRest) {
            h.controller.skipRest();
          } else {
            await h.controller.skipExercise();
          }
          await tester.pumpAndSettle();
        }
        await h.settle();
        await tester.pumpAndSettle();
      }

      testWidgets('p102 quit overlay, nothing done yet', (tester) async {
        await start(tester);
        await tap(tester, 'player-abandon');
        await shot(find.byType(AzmApp), 'quit_overlay_zero_$l');
        await h.settle();
      });

      testWidgets('p102 quit overlay after one exercise', (tester) async {
        tester.view.physicalSize = physical;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        await h.startDayTwo();
        await h.controller
            .skipSet(); // Warm-up; the next exercise has two sets.
        expect(h.workout!.currentExerciseSets, hasLength(2));
        await h.controller.logSet(reps: 10);
        h.controller.skipRest();
        await h.controller.logSet(reps: 10);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: const AzmApp(),
          ),
        );
        h.container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();
        await tap(tester, 'player-abandon');
        expect(
          find.text(
            l == 'ar' ? 'أنجزت تمرينًا واحدًا!' : '1 exercise done!',
            findRichText: true,
          ),
          findsOneWidget,
        );
        await shot(find.byType(AzmApp), 'quit_overlay_one_$l');
        expect(h.workout!.currentStep!.isRest, isTrue);
        await tap(tester, 'quit-continue');
        await tap(tester, 'player-skip-rest');
        expect(h.workout!.currentStep!.isWork, isTrue);
        final activeStep = h.workout!.session.stepIndex;
        await tap(tester, 'player-abandon');
        expect(
          find.text(
            l == 'ar' ? 'أنجزت تمرينًا واحدًا!' : '1 exercise done!',
            findRichText: true,
          ),
          findsOneWidget,
        );
        void checkLayout({double heightDelta = 0}) {
          for (final (key, y) in [
            ('quit-overlay-disc', 860),
            ('quit-overlay-done', 1171),
            ('quit-overlay-headline', 1354),
          ]) {
            final rect = tester.getRect(find.byKey(Key(key)));
            expect(
              rect.top * ratio,
              closeTo(y + heightDelta * .744 * ratio, 2),
              reason: key,
            );
            expect(rect.center.dx * ratio, closeTo(632, 1), reason: key);
          }
          for (final (key, y) in [
            ('quit-continue', 1999),
            ('quit-restart', 2237),
          ]) {
            final button = find.byKey(Key(key));
            expect(
              tester.getTopLeft(button).dy * ratio,
              closeTo(y + heightDelta * ratio, 2),
            );
            expect(button.hitTestable(), findsOneWidget);
          }
        }

        checkLayout();
        await shot(find.byType(AzmApp), 'quit_overlay_active_one_$l');
        for (final delta in [-100.0, 100.0]) {
          tester.view.physicalSize = Size(
            physical.width,
            physical.height + delta * ratio,
          );
          await tester.pumpAndSettle();
          checkLayout(heightDelta: delta);
        }
        tester.view.physicalSize = physical;
        // With a bottom inset, the same physical action anchors still fit.
        tester.view.viewPadding = const FakeViewPadding(bottom: 72);
        tester.view.padding = const FakeViewPadding(bottom: 72);
        await tester.pumpAndSettle();
        checkLayout();
        await tap(tester, 'quit-continue');
        expect(h.workout!.session.stepIndex, activeStep);
        expect(h.workout!.session.isPaused, isFalse);
        h.controller.pause();
        await h.settle();
      });

      testWidgets('p103 quit reasons, three first', (tester) async {
        await start(tester);
        await tap(tester, 'player-abandon');
        await tap(tester, 'quit-later');
        await shot(find.byType(AzmApp), 'quit_reasons_$l');
        await h.settle();
      });

      testWidgets('p103 quit reasons, all six', (tester) async {
        await start(tester);
        await tap(tester, 'player-abandon');
        await tap(tester, 'quit-later');
        await tap(tester, 'feedback-quit-more');
        await shot(find.byType(AzmApp), 'quit_reasons_more_$l');
        await h.settle();
      });

      testWidgets('p107 result at first paint', (tester) async {
        await start(tester);
        await finish(tester);
        await shot(find.byType(AzmApp), 'result_$l');
      });

      testWidgets('p107 result, the info sheet', (tester) async {
        await start(tester);
        await finish(tester);
        await tap(tester, 'summary-synced');
        await shot(find.byType(AzmApp), 'result_info_$l');
      });

      testWidgets('p108 weight sheet from the result', (tester) async {
        await start(tester);
        await finish(tester);
        await tap(tester, 'summary-weight-field');
        await shot(find.byType(AzmApp), 'weight_sheet_$l');
      });

      testWidgets('p109 BMI sheet from the result', (tester) async {
        await start(tester);
        await finish(tester);
        await tap(tester, 'summary-height-enter');
        await shot(find.byType(AzmApp), 'bmi_sheet_$l');
      });

      testWidgets('p110 BMI sheet with its help', (tester) async {
        await start(tester);
        await finish(tester);
        await tap(tester, 'summary-height-enter');
        await tap(tester, 'bmi-sheet-help');
        await shot(find.byType(AzmApp), 'bmi_help_$l');
      });
    });

    group('DR8 Report at 425 dp ($l)', () {
      final now = DateTime(2026, 10, 20, 12);

      Future<void> pumpReport(WidgetTester tester) async {
        final scope = ProviderContainer(
          overrides: <Override>[
            appConfigProvider.overrideWithValue(
              const AppConfig(
                backendMode: BackendMode.mock,
                supabaseUrl: '',
                supabasePublishableKey: '',
              ),
            ),
            mockBackendProvider.overrideWithValue(
              MockBackend(clock: () => now.toUtc()),
            ),
            nowProvider.overrideWithValue(now),
            bodyMetricsSourceProvider.overrideWithValue(
              FakeBodyMetricsSource(heightCm: 175),
            ),
          ],
        );
        addTearDown(scope.dispose);
        scope.read(localeControllerProvider.notifier).select(locale);
        await scope.read(sessionControllerProvider.notifier).signIn();
        tester.view.physicalSize = physical;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          UncontrolledProviderScope(container: scope, child: const AzmApp()),
        );
        await tester.pumpAndSettle();
        scope.read(routerProvider).go(AzmRoutes.progressPath);
        await tester.pumpAndSettle();
      }

      testWidgets('p114 Report top', (tester) async {
        await pumpReport(tester);
        await shot(find.byType(AzmApp), 'report_$l');
      });

      testWidgets('p116 weight sheet from the Report', (tester) async {
        await pumpReport(tester);
        await tap(tester, 'report-weight-log');
        await shot(find.byType(AzmApp), 'report_weight_sheet_$l');
      });
    });
  }
}
