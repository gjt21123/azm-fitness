import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/exercise_screens.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// UI-10, UI-11 and UI-12 through the real router and the contract mocks, in
/// English LTR and Arabic RTL: preview, start, countdown, set logging, rest,
/// pause, offline, abandon, summary and every sync state.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
    if (locale != null) {
      h.container.read(localeControllerProvider.notifier).select(locale);
    }
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  Future<void> openPreview(WidgetTester tester, String dayId) async {
    h.container.read(routerProvider).go(workoutPreviewLocation(dayId));
    await tester.pumpAndSettle();
  }

  /// One second of the player's clock: the manual clock moves and the
  /// periodic timer fires under the test binding.
  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  /// SD3b's dark work/rest cards push their own actions below the fold on
  /// the fixed test viewport, so the player and summary screens need the
  /// same scroll-into-view helper `exercise_screens_test.dart` already uses
  /// for the catalog. `scrollable` is scoped to the screen's own `ListView`
  /// (not the default "any `Scrollable`" lookup), and `.first` picks the
  /// `ListView`'s own, always the first `Scrollable` found in a top-down
  /// descendant search, should a descendant ever carry one of its own.
  Future<void> scrollTo(
    WidgetTester tester,
    Finder finder, {
    String listKey = 'workout-player',
  }) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(Key(listKey)),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // `scrollUntilVisible` stops as soon as the target is merely "onstage"
    // (within the sliver's cache extent), which can still leave it a few
    // pixels short of the actual visible viewport — `ensureVisible` can now
    // find it (it is onstage) and nudges it fully into view.
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  /// The number a player stepper shows (SF3b): `player-primary` or
  /// `player-load`.
  String stepperValue(WidgetTester tester, String prefix) =>
      tester.widget<Text>(find.byKey(Key('$prefix-value'))).data!;

  /// Taps a player stepper's −/+ until it shows [target].
  Future<void> setStepper(
    WidgetTester tester,
    String prefix,
    num target,
  ) async {
    for (var i = 0; i < 200; i++) {
      final current = num.parse(stepperValue(tester, prefix));
      if (current == target) return;
      final button = find.byKey(
        Key('$prefix-${current < target ? 'increase' : 'decrease'}'),
      );
      await scrollTo(tester, button);
      await tester.tap(button);
      await tester.pump();
    }
    fail('$prefix never reached $target');
  }

  testWidgets('preview shows the blocks and starts the player (English LTR)', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayTwo);

    expect(find.text('Day 2'), findsOneWidget);
    // RP3b (p093): the stats line; (p022) the warm-up, training and
    // cool-down sections, with a circuit's caption.
    expect(find.text('3 exercises'), findsOneWidget);
    expect(find.text('15 min'), findsOneWidget);
    expect(find.text('Warm-up'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Training'), 200);
    expect(find.text('Training'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Circuit'), 200);
    expect(find.text('Circuit'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Cool-down'), 200);
    expect(find.text('Cool-down'), findsOneWidget);
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('workout-preview'))),
      ),
      TextDirection.ltr,
    );

    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    expect(location(), workoutPlayerLocation);
    // RP3 (d120): the name in capitals and the `mm:ss` timer; a one-set
    // exercise has no set line, and the player shows no active time.
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.textContaining('Set 1'), findsNothing);

    await second(tester, 3);
    expect(find.text('00:57'), findsOneWidget);
    expect(h.workout!.activeSeconds, 3, reason: 'active time');
    h.dispose();
  });

  testWidgets('SF2 + RP3: a preview row opens the info sheet (d130), whose '
      'link opens the detail; Back returns', (tester) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayTwo);
    final release = await h.release(MockBackend.workoutReleaseTwoId);
    final item = release.orderedBlocks.first.orderedItems.first;

    final row = find.byKey(Key('workout-preview-item-${item.id}'));
    expect(row, findsOneWidget);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-instructions-sheet')), findsOneWidget);
    final link = find.byKey(const Key('exercise-info-detail'));
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();

    // `push`ed over the preview: go_router keeps the base location in
    // `currentConfiguration`, with the detail on top of it.
    final detail = find.byType(ExerciseDetailScreen);
    expect(detail, findsOneWidget);
    expect(
      tester.widget<ExerciseDetailScreen>(detail).exerciseReleaseId,
      item.exerciseReleaseId,
    );
    expect(find.byKey(const Key('exercise-detail')), findsOneWidget);
    expect(find.text('Bodyweight squat'), findsWidgets);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(location(), workoutPreviewLocation(Fixture.dayTwo));
    h.dispose();
  });

  testWidgets('the player renders RTL in Arabic with localized labels', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.arabic);
    await openPreview(tester, Fixture.dayTwo);

    expect(find.text('اليوم 2'), findsOneWidget);
    expect(find.text('الإحماء'), findsOneWidget);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    final player = find.byKey(const Key('workout-player'));
    expect(Directionality.of(tester.element(player)), TextDirection.rtl);
    expect(find.text('سكوات بوزن الجسم'), findsOneWidget);
    expect(find.byTooltip('إيقاف مؤقت'), findsOneWidget);
    expect(find.text('Bodyweight Squat'), findsNothing);

    // Timed step done: the reps step of the push-up with Arabic inputs.
    await second(tester, 60);
    await tester.pumpAndSettle();
    expect(find.text('تمرين الضغط'), findsOneWidget);
    expect(find.text('المجموعة 1/2'), findsOneWidget);
    expect(find.byTooltip('تم'), findsOneWidget);
    h.dispose();
  });

  testWidgets('logging, resting, skipping and pausing', (tester) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayTwo);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    await second(tester, 60);
    await tester.pumpAndSettle();

    // Push-up, reps 8-12, two sets with 45 s rest.
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('Set 1/2'), findsOneWidget);
    // SF3b: steppers prefilled with the target, no keyboard. Push-up is
    // bodyweight (SF3-A3), so there is no load stepper here.
    expect(stepperValue(tester, 'player-primary'), '8');
    expect(find.byKey(const Key('player-load-value')), findsNothing);
    await setStepper(tester, 'player-primary', 10);
    // SD3b's dark work card (media well, target line, countdown, the set
    // form) is taller than the fixed test viewport and sits inside a
    // `Sliver`, so a widget this far below the fold is not yet "onstage"
    // for `ensureVisible` to even locate — `scrollTo` (`scrollUntilVisible`
    // scoped to this screen's own `ListView`) scrolls incrementally and
    // re-checks after each step instead.
    await scrollTo(tester, find.byKey(const Key('player-log-set')));
    await tester.tap(find.byKey(const Key('player-log-set')));
    await tester.pumpAndSettle();
    expect(h.workout!.session.setLogs.last.reps, 10);
    expect(h.workout!.session.setLogs.last.loadKg, isNull);

    // RP3 (d035): the blue rest with what comes next.
    expect(find.byKey(const Key('player-rest')), findsOneWidget);
    expect(find.text('00:45'), findsOneWidget);
    expect(find.text('NEXT 2/7'), findsOneWidget);
    expect(find.text('Push-up'), findsOneWidget);
    await second(tester, 5);
    expect(find.text('00:40'), findsOneWidget);

    // Back pauses: the countdown freezes behind the quit overlay (F13), and
    // its arrow goes back to the rest.
    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.paused);
    h.clock.advance(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    expect(h.workout!.stepRemainingSeconds, 40);
    await tester.tap(find.byKey(const Key('quit-continue')));
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.activeRest);

    await scrollTo(tester, find.byKey(const Key('player-skip-rest')));
    await tester.tap(find.byKey(const Key('player-skip-rest')));
    await tester.pumpAndSettle();
    expect(find.text('Set 2/2'), findsOneWidget);

    // "Skip" records the rest of the exercise as skipped (SR4); one set is
    // logged, so it asks first.
    await tester.tap(find.byKey(const Key('player-skip-exercise')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    expect(h.workout!.session.setLogs.last.isCompleted, isFalse);

    // DEF-17: there is no text input anywhere in the player.
    expect(find.byKey(const Key('player-work')), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    h.dispose();
  });

  testWidgets('WKO-15: instructions sheet shows steps and cues (English LTR)', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayTwo);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    // Bodyweight squat's detail fixture carries both steps and a cue.
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('player-instructions')));
    await tester.tap(find.byKey(const Key('player-instructions')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('player-instructions-sheet')), findsOneWidget);
    // DR20: genuine prose stays shared; cues open through the Tips control.
    expect(find.text('Instructions'), findsOneWidget);
    expect(
      find.text('Stand with your feet shoulder-width apart.'),
      findsOneWidget,
    );
    expect(find.text('Sit your hips back and down.'), findsOneWidget);
    expect(find.text('Drive through your heels to stand up.'), findsOneWidget);
    expect(find.text('Tips'), findsNothing);
    expect(find.text('Keep your chest up'), findsNothing);
    await scrollTo(tester, find.byKey(const Key('exercise-info-tips')));
    await tester.tap(find.byKey(const Key('exercise-info-tips')));
    await tester.pumpAndSettle();
    expect(find.text('Tips'), findsOneWidget);
    expect(find.text('Keep your chest up'), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-instructions-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-instructions-sheet')), findsNothing);
    expect(find.byKey(const Key('workout-player')), findsOneWidget);
    h.dispose();
  });

  testWidgets(
    'WKO-15: instructions sheet omits the cues heading when the release '
    'carries none (Arabic RTL)',
    (tester) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.arabic);
      await openPreview(tester, Fixture.dayTwo);
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();

      // Push-up's detail fixture has steps but an empty coaching_cues list.
      await second(tester, 60);
      await tester.pumpAndSettle();
      expect(find.text('تمرين الضغط'), findsOneWidget);
      await scrollTo(tester, find.byKey(const Key('player-instructions')));
      await tester.tap(find.byKey(const Key('player-instructions')));
      await tester.pumpAndSettle();

      final sheet = find.byKey(const Key('player-instructions-sheet'));
      expect(sheet, findsOneWidget);
      expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
      expect(find.text('التعليمات'), findsOneWidget);
      expect(find.text('ابدأ بوضع اللوح على راحتيك.'), findsOneWidget);
      expect(find.text('نصائح'), findsNothing);

      await tester.tap(find.byKey(const Key('player-instructions-close')));
      await tester.pumpAndSettle();
      h.dispose();
    },
  );

  testWidgets(
    'QA-23: a timed step pauses while the instructions sheet is open and '
    'resumes when it closes',
    (tester) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);
      await openPreview(tester, Fixture.dayTwo);
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();

      // Bodyweight squat, the 60 s timed warm-up, carries instructions.
      expect(find.text('01:00'), findsOneWidget);
      await second(tester, 3);
      expect(h.workout!.stepRemainingSeconds, 57);
      expect(h.workout!.phase, WorkoutPhase.activeWork);

      await scrollTo(tester, find.byKey(const Key('player-instructions')));
      await tester.tap(find.byKey(const Key('player-instructions')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('player-instructions-sheet')),
        findsOneWidget,
      );
      expect(h.workout!.phase, WorkoutPhase.paused);

      // The countdown does not move while the sheet covers it.
      await second(tester, 5);
      expect(h.workout!.stepRemainingSeconds, 57);

      await tester.tap(find.byKey(const Key('player-instructions-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-instructions-sheet')), findsNothing);
      expect(h.workout!.phase, WorkoutPhase.activeWork);

      // It resumes exactly where it left off.
      await second(tester, 2);
      expect(h.workout!.stepRemainingSeconds, 55);
      h.dispose();
    },
  );

  testWidgets(
    'QA-23: opening instructions while already paused leaves it paused '
    'after closing',
    (tester) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);
      await openPreview(tester, Fixture.dayTwo);
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('player-pause-resume')));
      await tester.pumpAndSettle();
      expect(h.workout!.phase, WorkoutPhase.paused);

      await scrollTo(tester, find.byKey(const Key('player-instructions')));
      await tester.tap(find.byKey(const Key('player-instructions')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('player-instructions-sheet')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('player-instructions-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-instructions-sheet')), findsNothing);
      // Closing the sheet never resumes a workout the user had already
      // paused themselves.
      expect(h.workout!.phase, WorkoutPhase.paused);
      h.dispose();
    },
  );

  testWidgets('offline start shows the offline state and syncs on retry', (
    tester,
  ) async {
    await h.enroll();
    h.backend.failNextWithKind(
      MockOperation.startWorkout,
      AzmErrorKind.network,
    );
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayOne);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('player-offline')), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(h.workout!.session.startSynced, isFalse);

    await tester.tap(find.text('Retry sync'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-offline')), findsNothing);
    // DEF-11/SF1: the player no longer shows a "Synced" badge once sync
    // completes (sync state now stays on the completion summary only), so
    // the banner renders nothing once the offline notice clears.
    expect(find.text('Synced'), findsNothing);
    expect(h.workout!.session.startSynced, isTrue);
    h.dispose();
  });

  testWidgets('a server error code is surfaced as its localized message', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.arabic);
    await openPreview(tester, Fixture.dayTwo);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    h.backend.failNext(
      MockOperation.recordSetLogs,
      AzmErrorCode.sessionNotFound,
    );
    await second(tester, 60);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('player-sync-failed')), findsOneWidget);
    expect(
      find.textContaining('لم يتم العثور على هذا التمرين.'),
      findsOneWidget,
    );
    expect(find.textContaining('SESSION_NOT_FOUND'), findsNothing);
    h.dispose();
  });

  testWidgets('Back opens the quit overlay; a reason leaves the workout '
      'resumable from Home and its preview (RP3b p102–p104)', (tester) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayTwo);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quit-overlay')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
    // DR8: no time is behind "More" (three reasons first).
    await tester.tap(find.byKey(const Key('feedback-quit-more')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('feedback-quit-no_time')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-quit-no_time')));
    await tester.pumpAndSettle();

    expect(location(), workoutPreviewLocation(Fixture.dayTwo));
    expect(h.workout!.phase, WorkoutPhase.paused);
    h.container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-active-workout')), findsOneWidget);
    await tester.tap(find.text('Resume workout'));
    await tester.pumpAndSettle();
    expect(location(), workoutPlayerLocation);
    expect(find.byKey(const Key('player-resume')), findsOneWidget);
    h.dispose();
  });

  testWidgets('ending early goes to a synced summary that can be dismissed', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayTwo);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    await second(tester, 60);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    // RP3b (p102): the light overlay first.
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
    // FB2a: the optional quit-reason sheet (RFC-0004 §D.2); skip it.
    await tester.ensureVisible(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();

    expect(location(), workoutSummaryLocation);
    expect(find.text('Workout ended early'), findsOneWidget);
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('summary-time'))).data,
      '01:00',
    );
    await scrollTo(
      tester,
      find.text('1 set completed'),
      listKey: 'workout-summary',
    );
    expect(find.text('1 set completed'), findsOneWidget);

    await scrollTo(
      tester,
      find.byKey(const Key('summary-done')),
      listKey: 'workout-summary',
    );
    await tester.tap(find.byKey(const Key('summary-done')));
    await tester.pumpAndSettle();
    // PF2 (p112): Next opens History.
    expect(location(), AzmRoutes.historyAfterWorkoutLocation());
    expect(h.workout, isNull);
    expect(h.store.isEmpty, isTrue);
    h.dispose();
  });

  testWidgets('a completion that cannot reach the server stays pending', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, Fixture.dayOne);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    h.backend.failNextWithKind(
      MockOperation.completeWorkout,
      AzmErrorKind.network,
    );
    await second(tester, 60); // the single timed set completes the workout
    await tester.pumpAndSettle();

    expect(location(), workoutSummaryLocation);
    expect(find.text("Nice, you've completed the workout!"), findsOneWidget);
    expect(find.byKey(const Key('summary-sync-failed')), findsOneWidget);
    expect(find.byKey(const Key('summary-done')), findsNothing);
    await scrollTo(
      tester,
      find.text('Totals are from this device until the server confirms.'),
      listKey: 'workout-summary',
    );
    expect(
      find.text('Totals are from this device until the server confirms.'),
      findsOneWidget,
    );

    // Keeping it for later shows the pending card on Home, not a new start.
    await scrollTo(
      tester,
      find.byKey(const Key('summary-keep')),
      listKey: 'workout-summary',
    );
    await tester.tap(find.byKey(const Key('summary-keep')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-pending-sync')), findsOneWidget);
    // SD3's TRN-01 Home header/search/weekly-goal card can push this card's
    // action below the fold on a small test surface.
    await tester.ensureVisible(find.text('Workout summary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workout summary'));
    await tester.pumpAndSettle();

    await scrollTo(
      tester,
      find.byKey(const Key('summary-retry')),
      listKey: 'workout-summary',
    );
    await tester.tap(find.byKey(const Key('summary-retry')));
    await tester.pumpAndSettle();
    await scrollTo(
      tester,
      find.byKey(const Key('summary-done')),
      listKey: 'workout-summary',
    );
    expect(find.byKey(const Key('summary-done')), findsOneWidget);
    // FB2a: "How did that feel?" sits between the sync line and the
    // actions, so the sync line is scrolled back into view.
    await tester.scrollUntilVisible(
      find.byKey(const Key('summary-synced')),
      -200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    expect(h.workout!.hasServerTotals, isTrue);
    h.dispose();
  });

  testWidgets('the player resumes a stored session paused after a restart', (
    tester,
  ) async {
    await h.startDayTwo();
    await h.controller.flush();
    h.tick(const Duration(seconds: 60));
    await h.controller.persistNow();

    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore();
    restarted.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await restarted.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: restarted.container,
        child: const AzmApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      restarted.container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString(),
      workoutPlayerLocation,
      reason: 'launch offers the stored workout first',
    );
    expect(find.byKey(const Key('player-resume')), findsOneWidget);
    expect(find.textContaining('Resumed where you stopped'), findsOneWidget);
    expect(find.text('Push-up'), findsOneWidget);
    restarted.dispose();
    h.dispose();
  });

  testWidgets('the player and summary have honest empty states', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.english);
    h.container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
    expect(find.text('No workout is running.'), findsOneWidget);
    h.container.read(routerProvider).go(workoutSummaryLocation);
    await tester.pumpAndSettle();
    expect(find.text('No workout is running.'), findsOneWidget);
    await tester.tap(find.text('Go to Today'));
    await tester.pumpAndSettle();
    expect(location(), AzmRoutes.homePath);
    h.dispose();
  });

  testWidgets('the preview refuses a day outside the program', (tester) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await openPreview(tester, 'd1000000-0000-4000-8000-000000000099');
    expect(
      find.text('That training day is not part of your program.'),
      findsOneWidget,
    );
    h.dispose();
  });

  Future<void> startDayTwo(WidgetTester tester, Locale locale) async {
    await h.enroll();
    await pumpApp(tester, locale: locale);
    await openPreview(tester, Fixture.dayTwo);
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'SF3: a large 3-2-1, then a rest with the next set, +20 s and previous '
    '(English LTR)',
    (tester) async {
      await startDayTwo(tester, AzmLocales.english);

      // The last three seconds of the timed warm-up are one large digit.
      await second(tester, 56);
      expect(find.byKey(const Key('player-countdown-final')), findsNothing);
      expect(find.text('00:04'), findsOneWidget);
      await second(tester);
      expect(find.byKey(const Key('player-countdown-final')), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      await second(tester, 3);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-countdown-final')), findsNothing);
      expect(
        h.cues.played.where((cue) => cue == WorkoutCue.countdown),
        hasLength(3),
      );

      // Push-up set 1 at its target, then the rest shows what comes next.
      await scrollTo(tester, find.byKey(const Key('player-log-set')));
      await tester.tap(find.byKey(const Key('player-log-set')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-rest-next')), findsOneWidget);
      expect(find.text('NEXT 2/7'), findsOneWidget);
      expect(find.text('Push-up'), findsOneWidget);
      expect(find.text('Set 2/2'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('player-rest-next-target')))
            .data,
        '×8–12',
      );

      // "+20 s" lengthens this rest only.
      expect(find.text('00:45'), findsOneWidget);
      await scrollTo(tester, find.byKey(const Key('player-extend-rest')));
      await tester.tap(find.byKey(const Key('player-extend-rest')));
      await tester.pumpAndSettle();
      expect(find.text('01:05'), findsOneWidget);
      expect(find.text('Rest extended by 20 s'), findsOneWidget);

      // "Previous" (under the next set: the reference's rest has none)
      // returns to the logged set, prefilled with what was logged.
      await scrollTo(tester, find.byKey(const Key('player-skip-rest')));
      await tester.tap(find.byKey(const Key('player-skip-rest')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('player-previous')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-work')), findsOneWidget);
      expect(find.text('Set 1/2'), findsOneWidget);
      expect(find.byKey(const Key('player-editing-logged')), findsOneWidget);
      expect(stepperValue(tester, 'player-primary'), '8');
      await setStepper(tester, 'player-primary', 11);
      await scrollTo(tester, find.byKey(const Key('player-log-set')));
      await tester.tap(find.byKey(const Key('player-log-set')));
      await tester.pumpAndSettle();
      final pushUps = h.workout!.session.setLogs
          .where((log) => log.reps != null)
          .toList();
      expect(pushUps, hasLength(1), reason: 'replaced, not duplicated');
      expect(pushUps.single.reps, 11);
      expect(find.text('00:45'), findsOneWidget, reason: 'a fresh rest');
      h.dispose();
    },
  );

  testWidgets(
    'SF3b: holding + repeats and stops at max(3 × target, 100); load 0 is '
    'sent as no load (English LTR)',
    (tester) async {
      await startDayTwo(tester, AzmLocales.english);

      // RP3 (d120): the timed warm-up counts down with no stepper; it logs
      // itself at zero (BR-03).
      expect(find.byKey(const Key('player-primary-value')), findsNothing);
      expect(find.byKey(const Key('player-load-value')), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      await second(tester, 60);
      await tester.pumpAndSettle();

      // Push-up, 8–12 reps: the range is 0..100.
      final increase = find.byKey(const Key('player-primary-increase'));
      await scrollTo(tester, increase);
      final gesture = await tester.startGesture(tester.getCenter(increase));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(stepperValue(tester, 'player-primary'), '9', reason: 'one step');
      await tester.pump(const Duration(milliseconds: 100));
      expect(stepperValue(tester, 'player-primary'), '10');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await gesture.up();
      await tester.pump();
      expect(stepperValue(tester, 'player-primary'), '100', reason: 'A2');
      expect(tester.widget<IconButton>(increase).onPressed, isNull);

      // Releasing stops the repeat.
      await tester.tap(find.byKey(const Key('player-primary-decrease')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(stepperValue(tester, 'player-primary'), '99');

      // Push-up is bodyweight (SF3-A3): no load stepper at all, so the set
      // logs with no load regardless. The stepper's own show/hide and
      // 0-means-no-load rules are proven on a loaded exercise by
      // `sf3_a3_bodyweight_load_test.dart`.
      expect(find.byKey(const Key('player-load-value')), findsNothing);

      await scrollTo(tester, find.byKey(const Key('player-log-set')));
      await tester.tap(find.byKey(const Key('player-log-set')));
      await tester.pumpAndSettle();
      final logged = h.workout!.session.setLogs.last;
      expect(logged.reps, 99);
      expect(logged.loadKg, isNull);
      h.dispose();
    },
  );

  testWidgets('SF3b: the steppers in Arabic RTL, mirrored and labelled', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await startDayTwo(tester, AzmLocales.arabic);
    await second(tester, 60);
    await tester.pumpAndSettle();

    final increase = find.byKey(const Key('player-primary-increase'));
    final decrease = find.byKey(const Key('player-primary-decrease'));
    await scrollTo(tester, find.byKey(const Key('player-primary-value')));
    expect(Directionality.of(tester.element(increase)), TextDirection.rtl);
    expect(
      tester.getCenter(decrease).dx,
      greaterThan(tester.getCenter(increase).dx),
      reason: 'RTL puts − at the start (right)',
    );
    // Push-up is bodyweight (SF3-A3): no load stepper to find or label here;
    // `sf3_a3_bodyweight_load_test.dart` covers the Arabic load labels on a
    // loaded exercise.
    expect(find.byKey(const Key('player-load-value')), findsNothing);
    expect(find.bySemanticsLabel('زيادة التكرارات'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(const Key('player-primary-value'))),
      matchesSemantics(
        label: 'التكرارات',
        value: '8',
        increasedValue: '9',
        decreasedValue: '7',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    semantics.dispose();
    h.dispose();
  });

  testWidgets('SF3: the rest card in Arabic RTL', (tester) async {
    await startDayTwo(tester, AzmLocales.arabic);
    await second(tester, 60);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('player-log-set')));
    await tester.tap(find.byKey(const Key('player-log-set')));
    await tester.pumpAndSettle();

    final next = find.byKey(const Key('player-rest-next'));
    expect(next, findsOneWidget);
    expect(Directionality.of(tester.element(next)), TextDirection.rtl);
    expect(find.text('التالي 2/7'), findsOneWidget);
    expect(find.text('تمرين الضغط'), findsOneWidget);
    expect(find.text('+20 ث'), findsOneWidget);
    expect(find.text('تخطَّ'), findsOneWidget);
    expect(find.text('راحة'), findsOneWidget);
    h.dispose();
  });

  testWidgets('A1: the screen stays on while a workout runs, off at the end', (
    tester,
  ) async {
    await startDayTwo(tester, AzmLocales.english);
    expect(h.wake.isOn, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(h.wake.isOn, isFalse, reason: 'released in the background');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(h.wake.isOn, isTrue);

    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    // FB2a: the optional quit-reason sheet (RFC-0004 §D.2); skip it.
    await tester.ensureVisible(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    expect(location(), workoutSummaryLocation);
    expect(h.wake.isOn, isFalse, reason: 'released when the workout ends');
    h.dispose();
  });

  testWidgets('D-027: the sound-effects switch in Settings persists the '
      'choice', (tester) async {
    await pumpApp(tester, locale: AzmLocales.english);
    h.container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    // RP5b (p117 → p126): Settings → Voice Options (TTS) → Sound options,
    // RP3's dialog with the voice guide and the cue tones.
    await tester.tap(find.byKey(const Key('settings-voice')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-sound-options')));
    await tester.pumpAndSettle();
    final sounds = find.byKey(const Key('sound-effects-switch'));
    expect(tester.widget<Switch>(sounds).value, isTrue);

    await tester.tap(sounds);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(sounds).value, isFalse);
    expect(h.container.read(soundEnabledControllerProvider), isFalse);
    expect(h.sounds.value, isFalse);
    h.dispose();
  });
}
