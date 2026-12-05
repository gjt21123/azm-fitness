import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/plan_adjustment.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/features/workout/presentation/feedback/quit_reason_sheet.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// FB2c through the real router and the contract mocks: RFC-0004 §D.2's
/// follow-ups of the quit sheet. *Too hard* offers "Make the plan easier?" on
/// the summary; *pain* offers it below the safety copy and still sends
/// nothing; *don't know how* shows the instructions hint. Never for a free
/// workout, while adjusting is unavailable, for an enrolment that is not
/// active, or when the plan is already as easy as it goes. Both offers open
/// FB2b's preview one step easier with `p_source = user_choice`, and only
/// after the closing call is queued.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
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

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  Future<void> startDayOne(WidgetTester tester, Locale locale) async {
    await h.enroll();
    await pumpApp(tester, locale);
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayOne));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    await second(tester, 5);
  }

  Future<void> startFree(WidgetTester tester, Locale locale) async {
    // An enrolment exists, so only the free-session rule hides the offer.
    await h.enroll();
    await pumpApp(tester, locale);
    h.container
        .read(routerProvider)
        .go(
          AzmRoutes.freeWorkoutPreviewLocation(
            FreeWorkoutFixtures.fullBodyAReleaseId,
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    await second(tester, 5);
  }

  Future<void> endWorkout(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    // RP3b (1.8.0 p102): the light overlay first; "Do it later" opens the
    // blue reasons (p103).
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
  }

  Future<void> tapInSheet(WidgetTester tester, String key) async {
    // DR8 (PAR1-Q3): the player's quit screen shows three reasons first;
    // the others are behind "More".
    final more = find.byKey(const Key('feedback-quit-more'));
    if (find.byKey(Key(key)).evaluate().isEmpty && more.evaluate().isNotEmpty) {
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    // RP3b (p103, p104): from the player a reason leaves the workout for
    // later with the reason held on the device; a later "Quit" ends it with
    // that reason, which is the path FB2's follow-ups are checked on here.
    final running = h.workout;
    if (running != null &&
        running.isRunning &&
        running.session.heldQuitReason != null) {
      await h.controller.abandon();
      h.container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
    }
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  /// The closing call is queued: the workout no longer runs and its
  /// completion is an abandon.
  void expectClosingQueued() {
    final workout = h.workout!;
    expect(workout.isRunning, isFalse);
    expect(
      workout.phase == WorkoutPhase.abandoned ||
          workout.session.pendingCompletion?.kind == CompletionKind.abandon,
      isTrue,
    );
  }

  Future<void> expectNoOffer(WidgetTester tester) async {
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fb2c-easier-offer')), findsNothing);
    expect(find.byKey(const Key('fb2c-pain-easier-offer')), findsNothing);
    expect(find.byKey(const Key('fb2c-pain-easier')), findsNothing);
  }

  group('too hard', () {
    testWidgets('English: the summary offers an easier plan; Preview opens '
        'the preview at -1 and Apply sends user_choice', (tester) async {
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-too_hard');

      expect(location(), workoutSummaryLocation);
      expectClosingQueued();
      expect(h.backend.feedbackWrites.single['quit_reason'], 'too_hard');
      final offer = find.byKey(const Key('fb2c-easier-offer'));
      await show(tester, offer);
      expect(find.text('Make the plan easier?'), findsOneWidget);
      expect(
        find.text(
          "You'll see the change before it applies, from your next workout.",
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('feedback-quit-dont-know-how-hint')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('fb2c-easier-preview')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
      expect(find.text('Preview: A little easier'), findsOneWidget);
      await tester.tap(find.byKey(const Key('adjust-apply')));
      await tester.pumpAndSettle();
      final call = h.backend.adjustmentCalls.single;
      expect(call['p_level'], -1);
      expect(call['p_source'], 'user_choice');
      expect(find.text('Your plan was updated'), findsOneWidget);
      expect(offer, findsNothing, reason: 'offered once');
      h.dispose();
    });

    testWidgets('Arabic RTL: the offer is localized and mirrored; "Not now" '
        'hides it and sends nothing', (tester) async {
      await startDayOne(tester, AzmLocales.arabic);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-too_hard');

      final offer = find.byKey(const Key('fb2c-easier-offer'));
      await show(tester, offer);
      expect(find.text('هل تريد جعل الخطة أسهل؟'), findsOneWidget);
      expect(
        find.text('سترى التغيير قبل تطبيقه، ويبدأ من التمرين القادم.'),
        findsOneWidget,
      );
      expect(find.text('عرض التغيير'), findsOneWidget);
      expect(Directionality.of(tester.element(offer)), TextDirection.rtl);
      await tester.tap(find.byKey(const Key('fb2c-easier-not-now')));
      await tester.pumpAndSettle();
      expect(offer, findsNothing);
      expect(h.backend.adjustmentCalls, isEmpty);
      h.dispose();
    });

    testWidgets('a zero-set end asks on the summary and then offers it', (
      tester,
    ) async {
      await h.enroll();
      await pumpApp(tester, AzmLocales.english);
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayOne));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      await h.controller.skipSet();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
      await tapInSheet(tester, 'feedback-quit-too_hard');
      expectClosingQueued();
      await show(tester, find.byKey(const Key('fb2c-easier-offer')));
      expect(find.text('Make the plan easier?'), findsOneWidget);
      h.dispose();
    });
  });

  group('pain', () {
    testWidgets('English: the offer sits below the safety copy; choosing it '
        'queues the closing call, opens the preview at -1 and sends no '
        'feedback', (tester) async {
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-pain');

      final safety = find.text(
        'Stop exercising now. If the pain is severe or doesn\'t go away, '
        'see a doctor or physiotherapist.',
      );
      expect(safety, findsOneWidget);
      final offer = find.byKey(const Key('fb2c-pain-easier-offer'));
      expect(offer, findsOneWidget);
      expect(find.text('Make the plan easier?'), findsOneWidget);
      expect(
        tester.getTopLeft(offer).dy,
        greaterThan(tester.getBottomLeft(safety).dy),
        reason: 'below the safety copy',
      );
      expect(find.text('End and preview an easier plan'), findsOneWidget);
      expect(h.workout!.isRunning, isTrue, reason: 'nothing queued yet');

      await tapInSheet(tester, 'fb2c-pain-easier');
      expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
      expect(find.text('Preview: A little easier'), findsOneWidget);
      expectClosingQueued();
      await tester.tap(find.byKey(const Key('adjust-apply')));
      await tester.pumpAndSettle();
      final call = h.backend.adjustmentCalls.single;
      expect(call['p_level'], -1);
      expect(call['p_source'], 'user_choice');

      expect(location(), workoutSummaryLocation);
      await h.controller.flush();
      expect(h.backend.feedbackWrites, isEmpty, reason: 'pain is never sent');
      expect(h.workout!.session.pendingFeedback, isNull);
      expect(h.workout!.session.feedback, isNull, reason: 'nor stored');
      expect(find.byKey(const Key('fb2c-easier-offer')), findsNothing);
      h.dispose();
    });

    testWidgets('Arabic RTL: "End workout" ends without the preview and '
        'sends nothing', (tester) async {
      await startDayOne(tester, AzmLocales.arabic);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-pain');
      final offer = find.byKey(const Key('fb2c-pain-easier-offer'));
      expect(offer, findsOneWidget);
      expect(find.text('هل تريد جعل الخطة أسهل؟'), findsOneWidget);
      expect(find.text('إنهاء وعرض خطة أسهل'), findsOneWidget);
      expect(Directionality.of(tester.element(offer)), TextDirection.rtl);

      await tapInSheet(tester, 'feedback-quit-pain-ok');
      expect(location(), workoutSummaryLocation);
      expect(find.byKey(const Key('adjust-preview')), findsNothing);
      await h.controller.flush();
      expect(h.backend.feedbackWrites, isEmpty);
      expect(h.backend.adjustmentCalls, isEmpty);
      expect(h.workout!.session.feedback, isNull);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjust-preview')), findsNothing);
      h.dispose();
    });

    testWidgets('Cancel on the preview leaves the plan and the summary as '
        'they were', (tester) async {
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-pain');
      await tapInSheet(tester, 'fb2c-pain-easier');
      await tester.tap(find.byKey(const Key('adjust-cancel')));
      await tester.pumpAndSettle();
      expect(location(), workoutSummaryLocation);
      expect(find.byKey(const Key('adjust-preview')), findsNothing);
      expect(h.backend.adjustmentCalls, isEmpty);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('adjust-preview')),
        findsNothing,
        reason: 'opened once',
      );
      h.dispose();
    });

    testWidgets('a zero-set end: pain on the summary opens the preview after '
        'the answer is recorded', (tester) async {
      await h.enroll();
      await pumpApp(tester, AzmLocales.english);
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayOne));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      await h.controller.skipSet();
      await tester.pumpAndSettle();
      await tapInSheet(tester, 'feedback-quit-pain');
      await tapInSheet(tester, 'fb2c-pain-easier');
      expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
      expect(h.workout!.asksQuitReason, isFalse);
      await h.controller.flush();
      expect(h.backend.feedbackWrites, isEmpty);
      h.dispose();
    });

    testWidgets('the closing call is never delayed: offline, the preview '
        'still opens after the abandon is queued', (tester) async {
      await startDayOne(tester, AzmLocales.english);
      h.backend.failNextWithKind(
        MockOperation.abandonWorkout,
        AzmErrorKind.network,
      );
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-pain');
      await tapInSheet(tester, 'fb2c-pain-easier');
      expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
      expect(h.workout!.isRunning, isFalse);
      expect(
        h.workout!.session.pendingCompletion?.kind,
        CompletionKind.abandon,
        reason: 'waits to be retried, never behind the offer',
      );
      h.dispose();
    });
  });

  testWidgets("don't know how (English): the instructions hint, no offer", (
    tester,
  ) async {
    await startDayOne(tester, AzmLocales.english);
    await endWorkout(tester);
    await tapInSheet(tester, 'feedback-quit-dont_know_how');
    final hint = find.byKey(const Key('feedback-quit-dont-know-how-hint'));
    await show(tester, hint);
    expect(
      find.text(
        "Next time, tap the ? next to the exercise name to see how it's done.",
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('fb2c-easier-offer')), findsNothing);
    h.dispose();
  });

  testWidgets("QA2-F15: the don't-know-how hint shows the player's \"?\" "
      'and names it (Arabic, RP3)', (tester) async {
    await startDayOne(tester, AzmLocales.arabic);
    // The player really shows the reference's "?" (d034), with
    // "Instructions" only as its tooltip.
    expect(
      find.descendant(
        of: find.byKey(const Key('player-instructions')),
        matching: find.byIcon(Icons.help_outline),
      ),
      findsOneWidget,
    );
    await endWorkout(tester);
    await tapInSheet(tester, 'feedback-quit-dont_know_how');
    final hint = find.byKey(const Key('feedback-quit-dont-know-how-hint'));
    await show(tester, hint);
    expect(
      find.text(
        'في المرة القادمة، اضغط على علامة ؟ بجانب اسم التمرين لترى طريقة أدائه.',
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: hint, matching: find.byIcon(Icons.help_outline)),
      findsOneWidget,
    );
    h.dispose();
  });

  group('UX2: the quit sheet', () {
    Future<void> zeroSetEnd(WidgetTester tester, Locale locale) async {
      await h.enroll();
      await pumpApp(tester, locale);
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayOne));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      await h.controller.skipSet();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
    }

    testWidgets('QA2-F12: on an already-ended workout, pain closes with '
        '"Done" and offers only the preview', (tester) async {
      await zeroSetEnd(tester, AzmLocales.english);
      await tapInSheet(tester, 'feedback-quit-pain');
      final ok = find.byKey(const Key('feedback-quit-pain-ok'));
      expect(
        find.descendant(of: ok, matching: find.text('Done')),
        findsOneWidget,
      );
      expect(find.text('End workout'), findsNothing);
      expect(find.text('Preview an easier plan'), findsOneWidget);
      expect(find.text('End and preview an easier plan'), findsNothing);
      await tapInSheet(tester, 'feedback-quit-pain-ok');
      expect(find.byKey(const Key('workout-summary')), findsOneWidget);
      h.dispose();
    });

    testWidgets('QA2-F12: Arabic, the ended-workout pain buttons', (
      tester,
    ) async {
      await zeroSetEnd(tester, AzmLocales.arabic);
      await tapInSheet(tester, 'feedback-quit-pain');
      expect(
        find.descendant(
          of: find.byKey(const Key('feedback-quit-pain-ok')),
          matching: find.text('تم'),
        ),
        findsOneWidget,
      );
      expect(find.text('عرض خطة أسهل'), findsOneWidget);
      h.dispose();
    });

    testWidgets('QA2-F12: during a workout, pain still reads "End workout"', (
      tester,
    ) async {
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-pain');
      expect(
        find.descendant(
          of: find.byKey(const Key('feedback-quit-pain-ok')),
          matching: find.text('End workout'),
        ),
        findsOneWidget,
      );
      expect(find.text('End and preview an easier plan'), findsOneWidget);
      h.dispose();
    });

    testWidgets('QA2-F13: the summary torn down while the sheet is open does '
        'not throw', (tester) async {
      await zeroSetEnd(tester, AzmLocales.english);
      await h.controller.dismiss();
      await tester.pump();
      expect(find.byKey(const Key('workout-summary')), findsNothing);
      await tapInSheet(tester, 'feedback-quit-skip');
      expect(tester.takeException(), isNull);
      h.dispose();
    });

    testWidgets('QA2-F14: each quit option is announced as a button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      // DR8: pain and other are behind "More".
      if (find.byKey(const Key('feedback-quit-more')).evaluate().isNotEmpty) {
        await tester.ensureVisible(find.byKey(const Key('feedback-quit-more')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('feedback-quit-more')));
        await tester.pumpAndSettle();
      }
      for (final key in <String>[
        'feedback-quit-just_looking',
        'feedback-quit-too_hard',
        'feedback-quit-pain',
        'feedback-quit-other',
      ]) {
        final node = tester.getSemantics(find.byKey(Key(key)));
        expect(
          node.getSemanticsData().flagsCollection.isButton,
          isTrue,
          reason: key,
        );
      }
      handle.dispose();
      h.dispose();
    });

    testWidgets('QA2-F25: a wrapped pain button grows instead of clipping', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const MaterialApp(
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: QuitReasonSheet(enrollmentId: null),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapInSheet(tester, 'feedback-quit-pain');
      final ok = find.byKey(const Key('feedback-quit-pain-ok'));
      final label = find.descendant(of: ok, matching: find.byType(Text));
      // "End workout" wraps at 200 % on a 300 dp sheet: taller than the old
      // fixed 56, and the button holds it.
      expect(tester.getSize(label).height, greaterThan(56));
      expect(
        tester.getSize(ok).height,
        greaterThanOrEqualTo(tester.getSize(label).height),
      );
      h.dispose();
    });
  });

  group('never offered', () {
    for (final reason in <String>['too_hard', 'pain']) {
      testWidgets('for a free workout ($reason)', (tester) async {
        await startFree(tester, AzmLocales.english);
        expect(h.workout!.session.isFree, isTrue);
        await endWorkout(tester);
        await tapInSheet(tester, 'feedback-quit-$reason');
        await expectNoOffer(tester);
        if (reason == 'pain') {
          await tapInSheet(tester, 'feedback-quit-pain-ok');
          await expectNoOffer(tester);
        }
        expect(find.byKey(const Key('adjust-preview')), findsNothing);
        h.dispose();
      });

      testWidgets('while adjusting is unavailable ($reason)', (tester) async {
        await startDayOne(tester, AzmLocales.english);
        h.container.read(adjustmentUnavailableProvider.notifier).state = true;
        await endWorkout(tester);
        await tapInSheet(tester, 'feedback-quit-$reason');
        await expectNoOffer(tester);
        h.dispose();
      });
    }

    testWidgets('once the server answers ADJUSTMENT_UNAVAILABLE, the summary '
        'offer disappears', (tester) async {
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-too_hard');
      expect(find.byKey(const Key('fb2c-easier-offer')), findsOneWidget);
      h.container.read(adjustmentUnavailableProvider.notifier).state = true;
      await expectNoOffer(tester);
      h.dispose();
    });

    for (final reason in <String>['too_hard', 'pain']) {
      testWidgets('for an enrolment that is not active ($reason)', (
        tester,
      ) async {
        h.dispose();
        final clock = ManualWorkoutClock();
        final backend = _NoActiveEnrollmentBackend(clock);
        h = WorkoutHarness(clock: clock, backend: backend);
        await startDayOne(tester, AzmLocales.english);
        // Completed or left on another device while this workout ran.
        backend.activeGone = true;
        h.container.invalidate(activeEnrollmentProvider);
        await endWorkout(tester);
        await tapInSheet(tester, 'feedback-quit-$reason');
        await expectNoOffer(tester);
        h.dispose();
      });

      testWidgets('when the plan is already as easy as it goes ($reason)', (
        tester,
      ) async {
        h.dispose();
        final clock = ManualWorkoutClock();
        h = WorkoutHarness(clock: clock, backend: _EasiestLevelBackend(clock));
        await startDayOne(tester, AzmLocales.english);
        await endWorkout(tester);
        await tapInSheet(tester, 'feedback-quit-$reason');
        await expectNoOffer(tester);
        h.dispose();
      });
    }

    for (final reason in SessionQuitReason.values.where(
      (reason) => reason != SessionQuitReason.tooHard,
    )) {
      testWidgets('after ${reason.wireName}', (tester) async {
        await startDayOne(tester, AzmLocales.english);
        await endWorkout(tester);
        await tapInSheet(tester, 'feedback-quit-${reason.wireName}');
        await expectNoOffer(tester);
        h.dispose();
      });
    }

    testWidgets('after skip', (tester) async {
      await startDayOne(tester, AzmLocales.english);
      await endWorkout(tester);
      await tapInSheet(tester, 'feedback-quit-skip');
      await expectNoOffer(tester);
      expect(h.backend.feedbackWrites, isEmpty);
      h.dispose();
    });
  });
}

/// Once [activeGone], the server no longer lists the enrolment as active.
class _NoActiveEnrollmentBackend extends MockBackend {
  _NoActiveEnrollmentBackend(ManualWorkoutClock clock)
    : super(clock: () => clock.now());

  bool activeGone = false;

  @override
  Future<ProgramEnrollmentView?> fetchActiveEnrollment({
    required String locale,
  }) async => activeGone ? null : super.fetchActiveEnrollment(locale: locale);
}

/// The enrolment is already at level -2, "Much easier".
class _EasiestLevelBackend extends MockBackend {
  _EasiestLevelBackend(ManualWorkoutClock clock)
    : super(clock: () => clock.now());

  @override
  Future<EnrollmentAdjustment?> fetchCurrentAdjustment({
    required String enrollmentId,
  }) async => EnrollmentAdjustment(
    id: 'adjustment-easiest',
    sequenceNumber: 2,
    level: -2,
    previousLevel: -1,
    source: AdjustmentSource.userChoice,
    ruleVersion: 1,
    createdAt: DateTime.utc(2026, 9, 1),
  );
}
