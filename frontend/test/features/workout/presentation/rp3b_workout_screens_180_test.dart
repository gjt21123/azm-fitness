import 'dart:async';
import 'dart:convert';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:azm_app/features/workout/presentation/workout_settings_screen.dart';
import 'package:flutter/material.dart';

import 'dart:ui' show CheckedState;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP3b (D-048): the 1.8.0 deltas of the workout flow through the real
/// router and the contract mocks — the preview's sections, "Edit" and
/// settings icon; the settings, rest and mode sheets; the get-ready "›";
/// the control bar with the filling pill and the mode chip; the rest
/// screen's "Edit rest time"; the two-step quit with the preview's Restart
/// and Continue; the result's hero actions, "Just right" default, height
/// pill and the first-workout reminder sheet; Gender and Birth year in the
/// workout settings.
void main() {
  late WorkoutHarness h;

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const pushUpItem = 'c1000000-0000-4000-8000-000000000042';

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openPreview(WidgetTester tester, {Locale? locale}) async {
    await h.enroll();
    await pumpApp(tester, locale: locale ?? AzmLocales.english);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
  }

  Future<void> startDayTwo(WidgetTester tester, {Locale? locale}) async {
    await openPreview(tester, locale: locale);
    await tap(tester, 'workout-start');
  }

  group('preview (p093, p022, p026)', () {
    testWidgets('sections, the stats, "Edit ›" and the settings icon', (
      tester,
    ) async {
      await openPreview(tester);
      expect(find.text('Exercises'), findsOneWidget);
      expect(find.text('3 exercises'), findsOneWidget);
      expect(find.text('15 min'), findsOneWidget);
      expect(
        find.byKey(const Key('workout-preview-section-warmup')),
        findsOneWidget,
      );
      expect(find.text('Warm-up'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('workout-preview-section-cooldown')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-preview')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Cool-down'), findsOneWidget);
      expect(
        find.byKey(const Key('workout-preview-edit')),
        findsNothing,
        reason: 'scrolled away',
      );
      await tester.drag(
        find.byKey(const Key('workout-preview')),
        const Offset(0, 2000),
      );
      await tester.pumpAndSettle();

      await tap(tester, 'workout-preview-settings');
      expect(find.byKey(const Key('workout-settings-sheet')), findsOneWidget);
      // MUS1: the music card leads the sheet (p095), and PF3 made it taller
      // (transport, repeat, "other apps"), so the timer cards may sit below
      // the fold.
      await tester.scrollUntilVisible(
        find.text('Rest timer'),
        100,
        scrollable: find.descendant(
          of: find.byKey(const Key('workout-settings-sheet')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Rest timer'), findsOneWidget);
      expect(find.text('25 secs'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('15 secs'),
        100,
        scrollable: find.descendant(
          of: find.byKey(const Key('workout-settings-sheet')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('15 secs'), findsOneWidget);
      await tap(tester, 'workout-settings-sheet-done');
      expect(find.byKey(const Key('workout-settings-sheet')), findsNothing);
      h.dispose();
    });

    testWidgets('"Edit" steps a target, the preview shows it, Reset goes '
        'back, and the start plays the edit', (tester) async {
      await openPreview(tester);
      await tap(tester, 'workout-preview-edit');
      expect(find.byKey(const Key('workout-edit')), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('workout-edit-value-$warmUpItem')),
            )
            .data,
        '01:00',
      );
      await tap(tester, 'workout-edit-decrease-$warmUpItem');
      await tap(tester, 'workout-edit-decrease-$warmUpItem');
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('workout-edit-value-$warmUpItem')),
            )
            .data,
        '00:50',
      );
      await tap(tester, 'workout-edit-increase-$pushUpItem');
      final scope = h.editsStore.value.keys.single;
      expect(h.editsStore.value[scope], <String, num>{
        warmUpItem: 50,
        pushUpItem: 13,
      });
      await tap(tester, 'workout-edit-reset');
      expect(h.editsStore.value, isEmpty);
      await tap(tester, 'workout-edit-increase-$warmUpItem');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('workout-preview-target-$warmUpItem')),
            )
            .data,
        '01:05 · Edited',
      );
      await tap(tester, 'workout-start');
      expect(h.workout!.currentStepDurationSeconds, 65);
      await h.settle();
      h.dispose();
    });

    testWidgets('Arabic: the sections and "تعديل" mirror', (tester) async {
      await openPreview(tester, locale: AzmLocales.arabic);
      expect(find.text('الإحماء'), findsOneWidget);
      expect(find.text('تعديل'), findsOneWidget);
      final edit = tester.getCenter(
        find.byKey(const Key('workout-preview-edit')),
      );
      expect(edit.dx, lessThan(400), reason: 'the end side is the left');
      h.dispose();
    });
  });

  group('player (p094, p097, p100, p139, p140)', () {
    testWidgets('get ready shows the ring and "›"', (tester) async {
      h.dispose();
      h = WorkoutHarness(getReadySeconds: 15);
      await startDayTwo(tester);
      expect(find.byIcon(Icons.chevron_right), findsWidgets);
      await tap(tester, 'player-start-now');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      await h.settle();
      h.dispose();
    });

    testWidgets('the pill fills with the time gone and pauses; the gear '
        'opens the settings sheet with the set paused', (tester) async {
      await startDayTwo(tester);
      await second(tester, 30);
      final fill = tester.widget<FractionallySizedBox>(
        find.byKey(const Key('player-pill-fill')),
      );
      expect(fill.widthFactor, closeTo(0.5, 0.02));
      await tap(tester, 'player-pause-resume');
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(find.byKey(const Key('player-resume')), findsOneWidget);
      await tap(tester, 'player-resume');
      expect(h.workout!.phase, WorkoutPhase.activeWork);

      await tap(tester, 'player-settings');
      expect(find.byKey(const Key('workout-settings-sheet')), findsOneWidget);
      expect(h.workout!.phase, WorkoutPhase.paused);
      await tap(tester, 'workout-settings-sheet-close');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      await h.settle();
      h.dispose();
    });

    testWidgets('a reps set: ✓ logs it; the mode chip switches to time '
        'mode', (tester) async {
      await startDayTwo(tester);
      await second(tester, 60);
      expect(find.text('Push-up'), findsOneWidget);
      expect(
        find.byKey(const Key('player-mode-chip'), skipOffstage: false),
        findsOneWidget,
        reason: 'an unloaded push-up supports both modes',
      );
      expect(find.text('Reps', skipOffstage: false), findsOneWidget);
      await tap(tester, 'player-mode-chip');
      expect(find.byKey(const Key('workout-mode-sheet')), findsOneWidget);
      expect(h.workout!.phase, WorkoutPhase.paused);
      await tap(tester, 'workout-mode-time');
      await tap(tester, 'workout-mode-confirm');
      expect(h.settingsStore.value?.timeMode, isTrue);
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(h.workout!.currentStep!.isTimed, isTrue);
      expect(find.text('Time', skipOffstage: false), findsOneWidget);
      expect(find.byKey(const Key('player-pause-resume')), findsOneWidget);
      await h.settle();
      h.dispose();
    });

    testWidgets('rest: "Edit rest time" opens the rest sheet; rests off '
        'are saved', (tester) async {
      await startDayTwo(tester);
      await second(tester, 60);
      await tap(tester, 'player-log-set');
      expect(find.byKey(const Key('player-rest')), findsOneWidget);
      await tap(tester, 'player-edit-rest');
      expect(find.byKey(const Key('rest-timer-sheet')), findsOneWidget);
      expect(h.workout!.phase, WorkoutPhase.paused);
      await tap(tester, 'rest-timer-custom');
      expect(find.byKey(const Key('rest-timer-wheel')), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('rest-timer-wheel')),
        const Offset(0, -62),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'rest-timer-enabled');
      await tap(tester, 'rest-timer-done');
      expect(h.settingsStore.value?.restEnabled, isFalse);
      expect(h.settingsStore.value?.restCustom, isTrue);
      expect(h.settingsStore.value?.restSeconds, 30);
      expect(h.workout!.phase, WorkoutPhase.activeRest);
      await h.settle();
      h.dispose();
    });
  });

  group('quit in steps (p102, p103, p104)', () {
    testWidgets('Back opens the light overlay; Continue resumes', (
      tester,
    ) async {
      await startDayTwo(tester);
      await tap(tester, 'player-abandon');
      expect(find.byKey(const Key('quit-overlay')), findsOneWidget);
      expect(find.text('No exercises done yet'), findsOneWidget);
      // DR8 (PAR2): no praise at 0; a neutral headline.
      expect(find.text("You're doing great! Keep going!"), findsNothing);
      expect(
        find.text("Your workout will be here whenever you're ready."),
        findsOneWidget,
      );
      expect(h.workout!.phase, WorkoutPhase.paused);
      await tap(tester, 'quit-continue');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(location(), workoutPlayerLocation);
      await h.settle();
      h.dispose();
    });

    testWidgets('Restart plays the exercise on screen again from its first '
        'set (D-055 C26), not the workout', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-skip-exercise');
      expect(h.workout!.session.stepIndex, 1);
      await tap(tester, 'player-abandon');
      // PF2-F04 (PI2b): the button names the exercise, not the workout.
      expect(find.text('Restart this exercise'), findsOneWidget);
      expect(find.text('Restart this workout'), findsNothing);
      await tap(tester, 'quit-restart');
      expect(h.workout!.session.stepIndex, 1);
      expect(h.workout!.plan.restartStepFor(1), 1);
      expect(h.workout!.isRunning, isTrue);
      await h.settle();
      h.dispose();
    });

    testWidgets('"Do it later", then a reason: the preview offers Restart '
        'and Continue; Continue resumes', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-abandon');
      await tap(tester, 'quit-later');
      expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
      expect(find.byKey(const Key('player-leave-for-now')), findsNothing);
      await tap(tester, 'feedback-quit-just_looking');
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(h.workout!.session.heldQuitReason, SessionQuitReason.justLooking);
      expect(location(), workoutPreviewLocation(Fixture.dayTwo));
      expect(find.byKey(const Key('workout-restart')), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('0% done'), findsOneWidget);
      await tap(tester, 'workout-resume');
      expect(location(), workoutPlayerLocation);
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(h.workout!.session.heldQuitReason, isNull);
      await h.settle();
      h.dispose();
    });

    testWidgets('"Quit ›" ends the workout (abandon, D-033)', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-abandon');
      await tap(tester, 'quit-later');
      await tap(tester, 'feedback-quit-skip');
      await h.settle();
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      expect(location(), workoutSummaryLocation);
      h.dispose();
    });

    testWidgets('the reasons screen\'s arrow resumes', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-abandon');
      await tap(tester, 'quit-later');
      await tap(tester, 'quit-reasons-back');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      await h.settle();
      h.dispose();
    });
  });

  group('result (p106, p107, p111)', () {
    Future<void> complete(WidgetTester tester) async {
      await startDayTwo(tester);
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

    testWidgets('"Just right" is shown chosen and Next records it; the '
        'height pill and the hero\'s actions', (tester) async {
      await complete(tester);
      expect(h.workout!.phase, WorkoutPhase.completed);
      expect(find.byKey(const Key('summary-back')), findsOneWidget);
      expect(find.byKey(const Key('summary-reminder')), findsOneWidget);
      final justRight = tester.getSemantics(
        find.byKey(const Key('feedback-feel-just_right')),
      );
      expect(justRight.flagsCollection.isChecked, CheckedState.isTrue);
      expect(find.byKey(const Key('feedback-feel-thanks')), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('summary-height-enter')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Tap here to enter your height'), findsOneWidget);
      await tap(tester, 'summary-done');
      await h.settle();
      final feedback = await h.backend.fetchSessionFeedback();
      expect(feedback.map((row) => row.feel), contains('just_right'));
      // PF2 (p112): Next opens History.
      expect(location(), AzmRoutes.historyAfterWorkoutLocation());
      h.dispose();
    });

    testWidgets('the first completed workout opens "Set your next workout '
        'time"; Done saves a daily reminder', (tester) async {
      h.dispose();
      final reminders = InMemoryReminderStore(
        jsonEncode(ReminderDocument().toJson()),
      );
      final scheduler = FakeReminderScheduler(enabled: true);
      h = WorkoutHarness(
        overrides: <Override>[
          reminderStoreProvider.overrideWithValue(reminders),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      await complete(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('next-workout-sheet')), findsOneWidget);
      expect(find.text('Set your next workout time'), findsOneWidget);
      await tap(tester, 'next-workout-done');
      final state = h.container.read(remindersControllerProvider);
      expect(state.reminders, hasLength(1));
      expect(state.reminders.single.minuteOfDay, 21 * 60);
      expect(state.reminders.single.weekdays, <int>[1, 2, 3, 4, 5, 6, 7]);
      expect(scheduler.openSettingsCount, 0, reason: 'never by itself');
      h.dispose();
    });
  });

  group('workout settings (p118, p119)', () {
    testWidgets('Gender opens the page with gender and birth year, kept '
        'on the device', (tester) async {
      await pumpApp(tester);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      unawaited(openWorkoutSettings(navigator.context));
      await tester.pumpAndSettle();
      expect(find.text('Rest timer'), findsOneWidget);
      expect(find.text('Get-ready timer'), findsOneWidget);
      await tap(tester, 'workout-settings-gender');
      expect(find.byKey(const Key('workout-profile')), findsOneWidget);
      await tap(tester, 'workout-profile-gender');
      await tap(tester, 'settings-gender-female');
      await tap(tester, 'settings-dialog-set');
      expect(
        h.container.read(deviceProfileControllerProvider).gender,
        AzmGender.female,
      );
      // MEDIA1: the Exercise model row below also says "Female" (the
      // default follows the gender), so look inside the Gender row.
      expect(
        find.descendant(
          of: find.byKey(const Key('workout-profile-gender')),
          matching: find.text('Female'),
        ),
        findsOneWidget,
      );
      h.dispose();
    });
  });
}
