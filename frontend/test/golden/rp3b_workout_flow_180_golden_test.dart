import 'dart:async';
import 'dart:convert';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:azm_app/features/workout/presentation/workout_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// RP3b (D-048): the 1.8.0 surfaces of the workout flow, in Arabic RTL and
/// English LTR at a 360 × 780 dp phone (100 %; the overlay and the player
/// also at 200 %): the preview with sections, the edit page, the settings,
/// rest and mode sheets, the player's control bar and mode chip, the rest
/// screen with "Edit rest time", the light quit overlay, the preview of a
/// workout left for later, the result page, the next-workout sheet and the
/// workout settings' Gender page; PF3 adds the sound options and get-ready
/// sheets and the Restart-progress sheet (DOC9-F06). Rendered on Windows (`flutter.yml` golden
/// policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
    AzmGoldenWidth width = AzmGoldenWidth.narrow,
  }) async {
    useAzmGoldenWidth(tester, width);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/rp3b_$name.png'),
  );

  Future<void> preview(WidgetTester tester, Locale locale) async {
    await h.enroll();
    await pumpApp(tester, locale);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
  }

  Future<void> start(
    WidgetTester tester,
    Locale locale, {
    double scale = 1,
    AzmGoldenWidth width = AzmGoldenWidth.narrow,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale, textScale: scale, width: width);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tap(tester, 'workout-start');
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('RP3b ($l)', () {
      setUp(() => h = WorkoutHarness());
      tearDown(() => h.dispose());

      testWidgets('preview with sections', (tester) async {
        await preview(tester, locale);
        await shot('preview_${l}_100');
      });

      testWidgets('edit page with one change', (tester) async {
        await preview(tester, locale);
        await tap(tester, 'workout-preview-edit');
        await tap(
          tester,
          'workout-edit-decrease-c1000000-0000-4000-8000-000000000041',
        );
        await shot('edit_${l}_100');
      });

      testWidgets('settings sheet', (tester) async {
        await preview(tester, locale);
        await tap(tester, 'workout-preview-settings');
        await shot('settings_sheet_${l}_100');
      });

      testWidgets('sound options sheet (PF3, p120)', (tester) async {
        await preview(tester, locale);
        await tap(tester, 'workout-preview-settings');
        await tap(tester, 'workout-settings-sheet-sound');
        await shot('sound_options_${l}_100');
      });

      testWidgets('get-ready sheet with its subtitle (PF3, p037)', (
        tester,
      ) async {
        await preview(tester, locale);
        await tap(tester, 'workout-preview-settings');
        await tap(tester, 'workout-settings-sheet-get-ready');
        await shot('get_ready_sheet_${l}_100');
      });

      testWidgets('rest timer sheet, custom', (tester) async {
        await preview(tester, locale);
        await tap(tester, 'workout-preview-settings');
        await tap(tester, 'workout-settings-sheet-rest');
        await tap(tester, 'rest-timer-custom');
        await shot('rest_sheet_${l}_100');
      });

      for (final scale in <double>[1, 2]) {
        final s = scale == 1 ? '100' : '200';
        testWidgets('player, timed set half done ($s %)', (tester) async {
          await start(tester, locale, scale: scale);
          await second(tester, 30);
          await shot('player_timed_${l}_$s');
          await h.settle();
          h.dispose();
        });

        testWidgets('quit overlay ($s %)', (tester) async {
          await start(tester, locale, scale: scale);
          await tap(tester, 'player-abandon');
          await shot('quit_overlay_${l}_$s');
          await h.settle();
          h.dispose();
        });
      }

      testWidgets('player, reps set with the mode chip', (tester) async {
        await start(tester, locale);
        await second(tester, 60);
        await shot('player_reps_${l}_100');
        await h.settle();
        h.dispose();
      });

      testWidgets('choose mode sheet', (tester) async {
        await start(tester, locale);
        await second(tester, 60);
        await tap(tester, 'player-mode-chip');
        await shot('mode_sheet_${l}_100');
        await h.settle();
        h.dispose();
      });

      testWidgets('rest with "Edit rest time"', (tester) async {
        await start(tester, locale);
        await second(tester, 60);
        await tap(tester, 'player-log-set');
        await shot('rest_${l}_100');
        await h.settle();
        h.dispose();
      });

      testWidgets('preview of a workout left for later', (tester) async {
        await start(tester, locale);
        await tap(tester, 'player-abandon');
        await tap(tester, 'quit-later');
        // DR8: no time is behind "More" (three reasons first).
        await tap(tester, 'feedback-quit-more');
        await tap(tester, 'feedback-quit-no_time');
        await shot('preview_later_${l}_100');
        await h.settle();
        await h.settle();
        h.dispose();
      });

      testWidgets('result with "Just right" and the height pill', (
        tester,
      ) async {
        await start(tester, locale);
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
        await shot('result_${l}_100');
      });

      for (final width in AzmGoldenWidth.values) {
        testWidgets('p135 workout settings at ${width.name}', (tester) async {
          await pumpApp(tester, locale, width: width);
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          unawaited(openWorkoutSettings(navigator.context));
          await tester.pumpAndSettle();
          final row = find.byKey(const Key('workout-settings-rest'));
          final l10n = AppL10n.of(tester.element(row));
          Finder restValue(int seconds) => find.descendant(
            of: row,
            matching: find.text(l10n.rp3SecondsValue(seconds)),
          );
          expect(restValue(25), findsOneWidget);
          final suffix = width == AzmGoldenWidth.narrow ? '100' : '425';
          await shot('workout_settings_${l}_$suffix');
          await tap(tester, 'workout-settings-rest-info');
          expect(find.byKey(const Key('rest-timer-sheet')), findsNothing);
          await shot('rest_help_${l}_$suffix');
          await tap(tester, 'workout-settings-rest-help-done');
          expect(restValue(25), findsOneWidget);

          await h.container
              .read(workoutSettingsControllerProvider.notifier)
              .setRestSeconds(30);
          await tester.pumpAndSettle();
          expect(restValue(30), findsOneWidget);
          if (width == AzmGoldenWidth.narrow) {
            await tap(tester, 'workout-settings-gender');
            await shot('workout_profile_${l}_100');
          }
        });
      }

      // DOC9-F06: the Restart-progress sheet, from Workout settings (PF3).
      testWidgets('restart progress sheet', (tester) async {
        await pumpApp(tester, locale);
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        unawaited(openWorkoutSettings(navigator.context));
        await tester.pumpAndSettle();
        await tap(tester, 'workout-settings-restart-progress');
        await shot('restart_progress_sheet_${l}_100');
      });
    });

    group('RP3b next workout time ($l)', () {
      setUp(() {
        h = WorkoutHarness(
          overrides: <Override>[
            reminderStoreProvider.overrideWithValue(
              InMemoryReminderStore(jsonEncode(ReminderDocument().toJson())),
            ),
            reminderSchedulerProvider.overrideWithValue(
              FakeReminderScheduler(enabled: true),
            ),
          ],
        );
      });
      tearDown(() => h.dispose());

      for (final width in AzmGoldenWidth.values) {
        testWidgets('the sheet after the first workout at ${width.name}', (
          tester,
        ) async {
          await start(tester, locale, width: width);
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
          expect(
            h.container.read(remindersControllerProvider).status,
            RemindersStatus.ready,
          );
          expect(find.byKey(const Key('next-workout-hour')), findsOneWidget);
          expect(find.byKey(const Key('next-workout-done')), findsOneWidget);
          final suffix = width == AzmGoldenWidth.narrow ? '100' : '425';
          await shot('next_workout_${l}_$suffix');
        });
      }
    });
  }
}
