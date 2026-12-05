import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/application/workout_substitutions.dart';
import 'package:azm_app/features/workout/data/exercise_reaction_store.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP3 (D-043): the reference-parity workout flow through the real router
/// and the contract mocks — preview with drag order and the info sheet,
/// get ready, the exercise and rest screens, the blue quit overlay, the
/// sound dialog and the thumbs, the voice coach, the result page with the
/// calorie estimate, weight and BMI, and the workout settings — in English
/// LTR and Arabic RTL.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    double textScale = 1,
  }) async {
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

  /// DR8 (D-060 Q4): the calorie note sits in the hero's info sheet; opens
  /// it, checks [note] and closes it.
  Future<void> expectInfoNote(WidgetTester tester, String note) async {
    final saved = find.byKey(const Key('summary-synced'));
    final button = saved.evaluate().isNotEmpty
        ? saved
        : find.byKey(const Key('summary-info'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('summary-info-sheet')), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('summary-info-sheet'))))
        .pop();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key, {String? list}) async {
    final finder = find.byKey(Key(key));
    if (list != null) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(Key(list)),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Scrolls the summary back up until [key] is built again.
  Future<void> revealAbove(WidgetTester tester, String key) async {
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      -200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> startDayTwo(WidgetTester tester, {Locale? locale}) async {
    await h.enroll();
    await pumpApp(tester, locale: locale ?? AzmLocales.english);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tap(tester, 'workout-start');
  }

  group('preview (d023, d024, d132)', () {
    testWidgets('the hero, the header line and one row per exercise with '
        'its target', (tester) async {
      await h.enroll();
      await pumpApp(tester);
      go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();

      // PF1 (p022): a programme day is "Day N" in the programme's order.
      expect(find.text('Day 2'), findsOneWidget);
      // RP3b (p093): the stats line replaces d023's header line.
      expect(find.text('3 exercises'), findsOneWidget);
      expect(find.text('15 min'), findsOneWidget);
      expect(find.text('Bodyweight Squat'), findsWidgets);
      expect(find.text('01:00'), findsOneWidget, reason: 'the timed target');
      expect(find.text('×8–12 · 2 sets', skipOffstage: false), findsOneWidget);
      expect(find.byKey(const Key('workout-start')), findsOneWidget);
      h.dispose();
    });

    testWidgets('a row opens the info sheet, which walks the workout with '
        'n/N and closes', (tester) async {
      await h.enroll();
      await pumpApp(tester);
      go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();

      await tap(
        tester,
        'workout-preview-item-c1000000-0000-4000-8000-000000000042',
        list: 'workout-preview',
      );
      expect(
        find.byKey(const Key('player-instructions-sheet')),
        findsOneWidget,
      );
      expect(find.text('2/5'), findsOneWidget);
      expect(find.text('Push-up'), findsWidgets);
      expect(find.text('Start in a plank on your palms.'), findsOneWidget);
      await tap(tester, 'exercise-info-next');
      expect(find.text('3/5'), findsOneWidget);
      await tap(tester, 'player-instructions-close');
      expect(find.byKey(const Key('player-instructions-sheet')), findsNothing);
      h.dispose();
    });

    testWidgets('the handles reorder inside a block, and the start plays '
        'that order', (tester) async {
      final semantics = tester.ensureSemantics();
      await h.enroll();
      await pumpApp(tester);
      go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      const plank = 'c1000000-0000-4000-8000-000000000044';
      final handle = find.byKey(const Key('workout-preview-handle-$plank'));
      await tester.scrollUntilVisible(
        handle,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-preview')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      // A screen reader gets "Move up" / "Move down" on the handle.
      final node = tester.getSemantics(
        find.descendant(of: handle, matching: find.byType(Semantics)).first,
      );
      expect(node.getSemanticsData().customSemanticsActionIds, isNotEmpty);
      // A finger drags the handle up by one 106 dp row.
      final gesture = await tester.startGesture(tester.getCenter(handle));
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        h.container.read(previewOrderProvider(MockBackend.workoutReleaseTwoId)),
        contains(plank),
      );
      final ids = h.container.read(
        previewOrderProvider(MockBackend.workoutReleaseTwoId),
      );
      expect(
        ids.indexOf(plank),
        lessThan(ids.indexOf('c1000000-0000-4000-8000-000000000043')),
      );
      await tap(tester, 'workout-start');
      final plan = h.workout!.plan;
      expect(plan.exercises[plan.steps[5].exerciseIndex].workoutItemId, plank);
      semantics.dispose();
      await h.settle();
      h.dispose();
    });
  });

  group('player (d031, d034, d035, d120, d121)', () {
    testWidgets('get ready: READY TO GO!, the exercise, the ring and the '
        'skip arrow', (tester) async {
      h.dispose();
      h = WorkoutHarness(getReadySeconds: 15);
      await startDayTwo(tester);
      expect(location(), workoutPlayerLocation);
      expect(find.text('READY TO GO!'), findsOneWidget);
      expect(find.text('Bodyweight Squat'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(h.voice.spoken, <String>[
        'Ready to go! Start with Bodyweight squat.',
      ]);
      await second(tester, 12);
      expect(find.text('3'), findsOneWidget);
      await tap(tester, 'player-start-now');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(find.byKey(const Key('player-pause-resume')), findsOneWidget);
      expect(find.text('01:00'), findsOneWidget);
      await h.settle();
      h.dispose();
    });

    testWidgets('a timed set: 00:59 counting, PAUSE then RESUME', (
      tester,
    ) async {
      await startDayTwo(tester);
      await second(tester);
      expect(find.text('00:59'), findsOneWidget);
      // RP3b (p097): the pill is a glyph; its label is spoken.
      expect(find.byTooltip('PAUSE'), findsOneWidget);
      await tap(tester, 'player-pause-resume');
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(find.byTooltip('RESUME'), findsOneWidget);
      await tap(tester, 'player-resume');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      await h.settle();
      h.dispose();
    });

    testWidgets('a reps set: ×8 between −/+, DONE logs it, then the blue '
        'rest with NEXT and SKIP', (tester) async {
      await startDayTwo(tester);
      await second(tester, 60);
      expect(find.text('Push-up'), findsOneWidget);
      expect(find.text('Set 1/2'), findsOneWidget);
      expect(find.text('×'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('player-primary-value'))).data,
        '8',
      );
      await tap(tester, 'player-primary-increase');
      await tap(tester, 'player-log-set');
      expect(h.workout!.session.setLogs.last.reps, 9);

      expect(find.byKey(const Key('player-rest')), findsOneWidget);
      expect(find.text('NEXT 2/7'), findsOneWidget);
      expect(find.text('REST'), findsOneWidget);
      expect(find.text('00:45'), findsOneWidget);
      expect(find.text('+20 s'), findsOneWidget);
      expect(find.text('SKIP'), findsOneWidget);
      // PF3 (C13): the next exercise follows one second into the rest.
      expect(h.voice.spoken.last, 'Rest for 45 seconds.');
      await tap(tester, 'player-extend-rest');
      expect(find.text('01:05'), findsOneWidget);
      await tap(tester, 'player-skip-rest');
      expect(find.text('Set 2/2'), findsOneWidget);
      await h.settle();
      h.dispose();
    });

    testWidgets('Previous and Skip under the pill; Skip asks once sets are '
        'done', (tester) async {
      await startDayTwo(tester);
      final previous = find.byKey(const Key('player-previous'));
      expect(
        tester.widget<IconButton>(previous).onPressed,
        isNull,
        reason: 'nothing before the first set',
      );
      await tap(tester, 'player-skip-exercise');
      expect(find.text('Push-up'), findsOneWidget);
      await tap(tester, 'player-previous');
      expect(find.text('Bodyweight Squat'), findsOneWidget);
      await h.settle();
      h.dispose();
    });

    testWidgets('the thumbs toggle and stay on the device', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-like');
      expect(h.reactionStore.value.values.single, ExerciseReaction.like);
      await tap(tester, 'player-dislike');
      expect(h.reactionStore.value.values.single, ExerciseReaction.dislike);
      await tap(tester, 'player-dislike');
      expect(h.reactionStore.value, isEmpty);
      await h.settle();
      h.dispose();
    });

    testWidgets('the sound dialog switches the voice guide and the tones', (
      tester,
    ) async {
      await startDayTwo(tester);
      // RP3b (p095): the gear's sheet holds "Sound options".
      await tap(tester, 'player-settings');
      await tap(tester, 'workout-settings-sheet-sound');
      expect(find.text('Sound options'), findsWidgets);
      await tap(tester, 'sound-voice-switch');
      await tap(tester, 'sound-effects-switch');
      await tap(tester, 'sound-options-ok');
      await tap(tester, 'workout-settings-sheet-done');
      expect(h.settingsStore.value?.voiceEnabled, isFalse);
      expect(h.sounds.value, isFalse);
      final spoken = h.voice.spoken.length;
      await tap(tester, 'player-skip-exercise');
      expect(h.voice.spoken.length, spoken, reason: 'the voice guide is off');
      await h.settle();
      h.dispose();
    });

    testWidgets('PF3 (p120): Mute silences and restores the switches; the '
        'volumes are stored', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-settings');
      await tap(tester, 'workout-settings-sheet-sound');
      expect(find.byKey(const Key('sound-options-sheet')), findsOneWidget);
      Switch switchOf(String key) =>
          tester.widget<Switch>(find.byKey(Key(key)));
      expect(switchOf('sound-mute-switch').value, isFalse);
      await tap(tester, 'sound-mute-switch');
      expect(h.settingsStore.value?.muteAll, isTrue);
      expect(switchOf('sound-voice-switch').value, isFalse);
      expect(switchOf('sound-effects-switch').value, isFalse);
      expect(
        tester
            .widget<Slider>(find.byKey(const Key('sound-voice-volume')))
            .onChanged,
        isNull,
      );
      // The stored switches are untouched, so Mute off restores them.
      expect(h.settingsStore.value?.voiceEnabled, isTrue);
      expect(h.sounds.value ?? true, isTrue);
      final spoken = h.voice.spoken.length;
      await tap(tester, 'sound-options-ok');
      await tap(tester, 'workout-settings-sheet-done');
      await tap(tester, 'player-skip-exercise');
      expect(h.voice.spoken.length, spoken, reason: 'muted');
      await tap(tester, 'player-settings');
      await tap(tester, 'workout-settings-sheet-sound');
      await tap(tester, 'sound-mute-switch');
      expect(switchOf('sound-voice-switch').value, isTrue);
      expect(switchOf('sound-effects-switch').value, isTrue);
      // A slider moves its own volume only.
      await tester.drag(
        find.byKey(const Key('sound-effects-volume')),
        Offset(
          Directionality.of(
                    tester.element(
                      find.byKey(const Key('sound-effects-volume')),
                    ),
                  ) ==
                  TextDirection.rtl
              ? 400
              : -400,
          0,
        ),
      );
      await tester.pumpAndSettle();
      expect(h.settingsStore.value?.effectsVolume, 0);
      expect(h.settingsStore.value?.voiceVolume, 1);
      await tap(tester, 'sound-options-ok');
      await h.settle();
      h.dispose();
    });

    testWidgets('"?" opens the info sheet and pauses the set while it is '
        'open (QA-23)', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-instructions');
      expect(
        find.byKey(const Key('player-instructions-sheet')),
        findsOneWidget,
      );
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(find.byKey(const Key('exercise-info-position')), findsNothing);
      await tap(tester, 'player-instructions-close');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      await h.settle();
      h.dispose();
    });
  });

  group('quit overlay (d127, F13; RP3b p102, p103)', () {
    testWidgets('Back pauses and opens the light overlay; Continue goes '
        'back to the workout; "Do it later" opens the blue reasons', (
      tester,
    ) async {
      await startDayTwo(tester);
      await tap(tester, 'player-abandon');
      expect(find.byKey(const Key('quit-overlay')), findsOneWidget);
      expect(h.workout!.phase, WorkoutPhase.paused);
      await tap(tester, 'quit-continue');
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(location(), workoutPlayerLocation);
      await tap(tester, 'player-abandon');
      await tap(tester, 'quit-later');
      expect(find.text('Quit'), findsWidgets);
      expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
      await h.settle();
      h.dispose();
    });

    testWidgets('a reason leaves the workout for later; a later "Quit" ends '
        'it with that reason', (tester) async {
      await startDayTwo(tester);
      await tap(tester, 'player-abandon');
      await tap(tester, 'quit-later');
      await tap(tester, 'feedback-quit-too_hard');
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(location(), workoutPreviewLocation(Fixture.dayTwo));
      await h.controller.abandon();
      await h.settle();
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      expect(
        h.workout!.session.feedback?.quitReason,
        SessionQuitReason.tooHard,
      );
      h.dispose();
    });
  });

  group('result page (d052, d056, d057, d059)', () {
    Future<void> finishWorkout(WidgetTester tester) async {
      await startDayTwo(tester);
      await second(tester, 60);
      await tap(tester, 'player-log-set');
      await h.controller.abandon();
      await h.settle();
      await tester.pumpAndSettle();
    }

    Future<void> completeOneLongSet(WidgetTester tester) async {
      await startDayTwo(tester);
      // 25 minutes on the warm-up clock would be unusual; log the warm-up
      // and skip the rest to the end so the active time is known.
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

    testWidgets('exercises, "—" calories without a weight, and the time', (
      tester,
    ) async {
      await completeOneLongSet(tester);
      expect(location(), workoutSummaryLocation);
      expect(find.text("Nice, you've completed the workout!"), findsOneWidget);
      expect(find.text('Exercises'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('summary-exercises'))).data,
        '1',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('summary-calories'))).data,
        '—',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('summary-time'))).data,
        '01:00',
      );
      await expectInfoNote(
        tester,
        'Add your weight below to see a calorie estimate.',
      );
      h.dispose();
    });

    testWidgets('PF2: the weight opens the ruler sheet (p108) and shows the '
        '≈ estimate; the height opens the BMI sheet (p109, p110)', (
      tester,
    ) async {
      await completeOneLongSet(tester);
      await tap(tester, 'summary-weight-field', list: 'workout-summary');
      expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('body-metric-value'))).data,
        '75.0',
        reason: 'p108: 75.0 kg without a weight (BOD1a-F01, PF5)',
      );
      await tap(tester, 'body-metric-save');
      // BEP1c: a permanent account with the health notice stores it in its
      // account (one row for the day), not on the phone.
      expect(h.backend.bodyMeasurementRows.single.weightKg, 75);
      expect(h.bodyMetricsStore.value, isNull);
      await revealAbove(tester, 'summary-calories');
      // (3.8 − 1) × 75 × 60 / 3600 = 3.5 → 4
      expect(
        tester.widget<Text>(find.byKey(const Key('summary-calories'))).data,
        '≈ 4',
      );
      await expectInfoNote(
        tester,
        'Calories are an estimate (≈) from your active time and your '
        'weight, not a measurement.',
      );
      // RP3b (p111): no height yet, so the pill asks for it.
      await tap(tester, 'summary-height-enter', list: 'workout-summary');
      expect(find.byKey(const Key('bmi-sheet')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('bmi-sheet-weight'))).data,
        '75.0',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('bmi-sheet-height'))).data,
        '175',
      );
      expect(find.byKey(const Key('measure-ruler')), findsNWidgets(2));
      await tap(tester, 'bmi-sheet-help');
      expect(find.byKey(const Key('bmi-sheet-help-text')), findsOneWidget);
      await tap(tester, 'bmi-sheet-help');
      expect(find.byKey(const Key('bmi-sheet-help-text')), findsNothing);
      // ft: the height reads in feet and inches; the value stays 175 cm.
      await tap(tester, 'bmi-height-unit-1');
      expect(
        tester.widget<Text>(find.byKey(const Key('bmi-sheet-height'))).data,
        '5 ft 9 in',
      );
      await tap(tester, 'body-metric-save');
      expect(find.byKey(const Key('bmi-sheet')), findsNothing);
      // 75 / 1.75² = 24.5
      expect(
        tester.widget<Text>(find.byKey(const Key('summary-bmi-value'))).data,
        '24.5',
      );
      expect(find.text('Healthy weight'), findsOneWidget);
      h.dispose();
    });

    testWidgets('PF2: Cancel on the weight sheet keeps nothing', (
      tester,
    ) async {
      await completeOneLongSet(tester);
      await tap(tester, 'summary-weight-field', list: 'workout-summary');
      await tap(tester, 'body-metric-cancel');
      expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
      expect(h.backend.bodyMeasurementRows, isEmpty);
      expect(h.bodyMetricsStore.value, isNull);
      h.dispose();
    });

    testWidgets('LB shows the weight in pounds; the stored value stays kg', (
      tester,
    ) async {
      // Entered on this phone before BEP1c: copied to the account once (Q-6).
      h.bodyMetricsStore.value = const BodyMetrics(weightKg: 76.3);
      await completeOneLongSet(tester);
      await tap(tester, 'summary-weight-field', list: 'workout-summary');
      expect(
        tester.widget<Text>(find.byKey(const Key('body-metric-value'))).data,
        '76.3',
      );
      await tap(tester, 'body-metric-save');
      expect(find.text('76.3 kg'), findsOneWidget);
      await tap(tester, 'summary-unit-imperial', list: 'workout-summary');
      expect(find.text('168.2 lb'), findsOneWidget);
      expect(h.backend.bodyMeasurementRows.single.weightKg, 76.3);
      expect(h.bodyMetricsStore.value, isNull);
      h.dispose();
    });

    testWidgets('the feel faces: too easy first (p107), the choice in yellow', (
      tester,
    ) async {
      await completeOneLongSet(tester);
      final hard = tester.getCenter(
        find.byKey(const Key('feedback-feel-too_hard')),
      );
      final easy = tester.getCenter(
        find.byKey(const Key('feedback-feel-too_easy')),
      );
      expect(easy.dx, lessThan(hard.dx), reason: 'p107 order, LTR');
      expect(find.byKey(const Key('feedback-feel-subtitle')), findsOneWidget);
      await tap(tester, 'feedback-feel-too_hard', list: 'workout-summary');
      expect(h.workout!.session.feedback?.feel, SessionFeel.tooHard);
      await tester.ensureVisible(
        find.byKey(const Key('feedback-feel-thanks'), skipOffstage: false),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('feedback-feel-thanks')), findsOneWidget);
      expect(find.byKey(const Key('feedback-feel-subtitle')), findsNothing);
      h.dispose();
    });

    testWidgets('an abandoned workout is not "completed" and has no feel', (
      tester,
    ) async {
      await finishWorkout(tester);
      // The zero-set quit sheet would open for a zero-set end; one set was
      // logged, so this is an explicit abandon with no sheet.
      expect(find.text('Workout ended early'), findsWidgets);
      expect(find.byKey(const Key('feedback-feel')), findsNothing);
      h.dispose();
    });
  });

  group('Arabic RTL and large text', () {
    testWidgets('the player mirrors and speaks Arabic', (tester) async {
      await startDayTwo(tester, locale: AzmLocales.arabic);
      final player = find.byKey(const Key('workout-player'));
      expect(Directionality.of(tester.element(player)), TextDirection.rtl);
      expect(find.byTooltip('إيقاف مؤقت'), findsOneWidget);
      final back = tester.getCenter(find.byKey(const Key('player-abandon')));
      final sound = tester.getCenter(find.byKey(const Key('player-settings')));
      expect(
        back.dx,
        greaterThan(sound.dx),
        reason: 'back at the start (right)',
      );
      expect(h.voice.languages.last, 'ar-SA');
      await second(tester, 60);
      expect(find.byTooltip('تم'), findsOneWidget);
      final previous = tester.getCenter(
        find.byKey(const Key('player-previous')),
      );
      final skip = tester.getCenter(
        find.byKey(const Key('player-skip-exercise')),
      );
      expect(previous.dx, greaterThan(skip.dx));
      await h.settle();
      h.dispose();
    });

    testWidgets('the rest screen and the result page at 200 % text do not '
        'overflow', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 420 / 160;
      addTearDown(tester.view.reset);
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.arabic, textScale: 2);
      go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      await tap(tester, 'workout-start');
      await second(tester, 60);
      await tap(tester, 'player-log-set');
      expect(find.byKey(const Key('player-rest')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.controller.abandon();
      await h.settle();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-summary')), findsOneWidget);
      expect(tester.takeException(), isNull);
      h.dispose();
    });
  });

  group('workout settings (d079–d082)', () {
    testWidgets('the settings row opens the screen; rest and countdown are '
        'set with the 1.8.0 sheets (RP3b p036, p037)', (tester) async {
      await pumpApp(tester);
      go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      await tap(tester, 'settings-workout');
      expect(find.text('Workout settings'), findsOneWidget);
      expect(find.text('25 secs'), findsOneWidget);
      expect(find.text('15 secs'), findsOneWidget);

      await tap(tester, 'workout-settings-rest');
      expect(find.byKey(const Key('rest-timer-sheet')), findsOneWidget);
      await tap(tester, 'rest-timer-custom');
      await tester.drag(
        find.byKey(const Key('rest-timer-wheel')),
        const Offset(0, -124),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'rest-timer-done');
      expect(find.text('35 secs'), findsOneWidget);
      expect(h.settingsStore.value?.restSeconds, 35);

      await tap(tester, 'workout-settings-countdown');
      expect(find.byKey(const Key('get-ready-sheet')), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('get-ready-wheel')),
        const Offset(0, 62 * 20),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'get-ready-done');
      // LG1 (REA4 C4): the wheel now runs down to 3 s.
      expect(find.text('3 secs'), findsOneWidget);
      expect(
        h.container.read(workoutSettingsControllerProvider).getReadySeconds,
        3,
      );
      h.dispose();
    });

    for (final locale in AzmLocales.supported) {
      testWidgets('PF3 (p118/p135, ${locale.languageCode}): the reference '
          'rows in order, Music on/off, Restart progress, no keep-screen-on', (
        tester,
      ) async {
        await pumpApp(tester, locale: locale);
        go(AzmRoutes.profilePath);
        await tester.pumpAndSettle();
        await tap(tester, 'settings-workout');
        final page = find.byKey(const Key('workout-settings'));
        expect(
          Directionality.of(tester.element(page)),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        final keys = <String>[
          'workout-settings-gender',
          'workout-settings-music',
          'workout-settings-rest',
          'workout-settings-countdown',
          'workout-settings-sound',
          'workout-settings-restart-progress',
        ];
        final tops = <double>[
          for (final key in keys) tester.getTopLeft(find.byKey(Key(key))).dy,
        ];
        expect(tops, orderedEquals(<double>[...tops]..sort()));
        expect(
          find.byKey(const Key('workout-settings-keep-screen-on')),
          findsNothing,
        );
        final on = locale.languageCode == 'ar' ? 'مفعّل' : 'On';
        final off = locale.languageCode == 'ar' ? 'متوقف' : 'Off';
        final music = find.byKey(const Key('workout-settings-music'));
        expect(find.descendant(of: music, matching: find.text(on)), findsOne);
        await tap(tester, 'workout-settings-music');
        expect(find.byKey(const Key('workout-music-sheet')), findsOneWidget);
        await tap(tester, 'workout-music-switch');
        await tap(tester, 'workout-music-sheet-done');
        expect(find.descendant(of: music, matching: find.text(off)), findsOne);
        expect(h.music.calls, isEmpty, reason: 'nothing played');

        await tap(tester, 'workout-settings-countdown');
        expect(find.byKey(const Key('get-ready-subtitle')), findsOneWidget);
        await tap(tester, 'get-ready-done');

        await tap(tester, 'workout-settings-restart-progress');
        expect(find.byKey(const Key('restart-progress-sheet')), findsOneWidget);
        await tap(tester, 'restart-progress-cancel');
        expect(tester.takeException(), isNull);
        h.dispose();
      });
    }

    testWidgets('"Keep screen on" off releases the wake lock in the player', (
      tester,
    ) async {
      await startDayTwo(tester);
      expect(h.wake.isOn, isTrue);
      await h.container
          .read(workoutSettingsControllerProvider.notifier)
          .setKeepScreenOn(false);
      await tester.pumpAndSettle();
      expect(h.wake.isOn, isFalse);
      await h.settle();
      h.dispose();
    });
  });
}
