import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/plan_adjustment.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/data/feedback_suggestion_store.dart';
import 'package:azm_app/features/workout/presentation/feedback/feedback_suggestion_card.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';

import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/semantics_actions.dart';
import '../../../support/workout_test_harness.dart';

/// FB2a through the real router and the contract mocks: RFC-0004 §D.1 "How
/// did that feel?" on the result screen, §D.2 the quit-reason sheet (the
/// *pain* option makes no network write), and the §D.4 card's rendering.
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

  testWidgets('QA2-F01: a screen reader can choose a feel answer', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await startDayOne(tester, AzmLocales.english);
    await second(tester, 60);
    await tester.pumpAndSettle();
    await show(tester, find.byKey(const Key('feedback-feel-skip')));

    await semanticsTap(tester, find.byKey(const Key('feedback-feel-too_easy')));
    expect(h.backend.feedbackWrites.map((write) => write['feel']), <String>[
      'too_easy',
    ]);
    // PF2 (p107): the answered card loses its subtitle; scroll back to it.
    await tester.ensureVisible(
      find.byKey(const Key('feedback-feel-thanks'), skipOffstage: false),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-feel-thanks')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('§D.1 English: answer, change, thanks, sent after completion', (
    tester,
  ) async {
    await startDayOne(tester, AzmLocales.english);
    await second(tester, 60); // the single timed set completes the workout
    await tester.pumpAndSettle();
    expect(location(), workoutSummaryLocation);

    final card = find.byKey(const Key('feedback-feel'));
    await show(tester, find.byKey(const Key('feedback-feel-skip')));
    expect(card, findsOneWidget);
    expect(find.text('How did that feel?'), findsOneWidget);
    expect(find.text('Too easy'), findsOneWidget);
    expect(find.text('Just right'), findsOneWidget);
    expect(find.text('Too hard'), findsOneWidget);
    expect(find.byKey(const Key('feedback-feel-thanks')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('feedback-feel-too_hard')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-feel-too_hard')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('feedback-feel-thanks'), skipOffstage: false),
    );
    await tester.pumpAndSettle();
    expect(
      find.text("Thanks — we'll use this to suggest what fits you."),
      findsOneWidget,
    );
    expect(find.byKey(const Key('feedback-feel-skip')), findsNothing);
    final semantics = tester.getSemantics(
      find.byKey(const Key('feedback-feel-too_hard')),
    );
    expect(semantics.flagsCollection.isChecked, CheckedState.isTrue);
    expect(semantics.flagsCollection.isInMutuallyExclusiveGroup, isTrue);

    await tester.ensureVisible(
      find.byKey(const Key('feedback-feel-just_right'), skipOffstage: false),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-feel-just_right')));
    await tester.pumpAndSettle();
    expect(h.backend.feedbackWrites.map((write) => write['feel']), <String>[
      'too_hard',
      'just_right',
    ]);
    expect(
      find.byKey(const Key('summary-synced')),
      findsNothing,
      reason: 'scrolled away; there is no feedback sync badge',
    );
    h.dispose();
  });

  testWidgets('§D.1 Arabic RTL: the card is localized and mirrored', (
    tester,
  ) async {
    await startDayOne(tester, AzmLocales.arabic);
    await second(tester, 60);
    await tester.pumpAndSettle();
    await show(tester, find.byKey(const Key('feedback-feel-skip')));
    expect(find.text('كيف كان التمرين؟'), findsOneWidget);
    expect(find.text('سهل جداً'), findsOneWidget);
    expect(find.text('مناسب'), findsOneWidget);
    expect(find.text('صعب جداً'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byKey(const Key('feedback-feel')))),
      TextDirection.rtl,
    );
    await tester.tap(find.byKey(const Key('feedback-feel-skip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-feel')), findsNothing);
    expect(h.backend.feedbackWrites, isEmpty);
    h.dispose();
  });

  testWidgets('§D.2: the pain option shows the safety copy and makes no '
      'network write', (tester) async {
    await startDayOne(tester, AzmLocales.english);
    await second(tester, 5);
    await endWorkout(tester);
    // DR8 (D-060 Q4): the question and its "Optional" line are behind the
    // (i) beside "Quit".
    await tester.tap(find.byKey(const Key('feedback-quit-info')));
    await tester.pumpAndSettle();
    expect(find.text('Why are you stopping?'), findsOneWidget);
    expect(
      find.text('Optional — it helps us improve your plan'),
      findsOneWidget,
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-quit-info-dialog')), findsNothing);

    await tapInSheet(tester, 'feedback-quit-pain');
    expect(
      find.text(
        'Stop exercising now. If the pain is severe or doesn\'t go away, '
        'see a doctor or physiotherapist.',
      ),
      findsOneWidget,
    );
    // FB2c: the "make the plan easier" offer sits below the copy; ending
    // without it sends nothing either.
    expect(find.byKey(const Key('fb2c-pain-easier-offer')), findsOneWidget);
    await tapInSheet(tester, 'feedback-quit-pain-ok');

    expect(location(), workoutSummaryLocation);
    expect(find.text('Workout ended early'), findsOneWidget);
    await h.controller.flush();
    expect(h.backend.feedbackWrites, isEmpty, reason: 'pain is never sent');
    expect(h.workout!.session.pendingFeedback, isNull);
    expect(h.workout!.session.feedback, isNull, reason: 'nor stored');
    expect(find.byKey(const Key('feedback-feel')), findsNothing);
    expect(h.backend.adjustmentCalls, isEmpty);
    expect(find.byKey(const Key('adjust-preview')), findsNothing);
    h.dispose();
  });

  testWidgets('§D.2 Arabic: a stored reason is sent after abandon_workout and '
      '"don\'t know how" shows the instructions hint', (tester) async {
    await startDayOne(tester, AzmLocales.arabic);
    await second(tester, 5);
    await endWorkout(tester);
    // DR8: three reasons first; pain is behind «المزيد».
    expect(find.text('شعرت بألم أو انزعاج'), findsNothing);
    await tester.tap(find.byKey(const Key('feedback-quit-more')));
    await tester.pumpAndSettle();
    expect(find.text('شعرت بألم أو انزعاج'), findsOneWidget);
    await tapInSheet(tester, 'feedback-quit-dont_know_how');

    expect(location(), workoutSummaryLocation);
    expect(h.backend.feedbackWrites.single['quit_reason'], 'dont_know_how');
    await show(
      tester,
      find.byKey(const Key('feedback-quit-dont-know-how-hint')),
    );
    expect(
      find.text(
        // QA2-F15: names the "?" the player really shows (RP3, d034).
        'في المرة القادمة، اضغط على علامة ؟ بجانب اسم التمرين لترى طريقة أدائه.',
      ),
      findsOneWidget,
    );
    h.dispose();
  });

  testWidgets('§G.5: a zero-set end opens the sheet once on the summary', (
    tester,
  ) async {
    await startDayOne(tester, AzmLocales.english);
    await h.controller.skipSet();
    await tester.pumpAndSettle();
    expect(location(), workoutSummaryLocation);
    expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
    await tapInSheet(tester, 'feedback-quit-no_time');
    expect(find.byKey(const Key('feedback-quit-sheet')), findsNothing);
    expect(h.backend.feedbackWrites.single['quit_reason'], 'no_time');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-quit-sheet')), findsNothing);
    h.dispose();
  });

  group('§D.4 card (on since FB2b)', () {
    for (final locale in AzmLocales.supported) {
      testWidgets('two too-hard ratings show the easier card '
          '(${locale.languageCode})', (tester) async {
        final backend = _RatedBackend();
        final store = InMemoryFeedbackSuggestionStore();
        final c = WorkoutHarness(
          backend: backend,
          overrides: <Override>[
            feedbackSuggestionStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(c.dispose);
        final enrollment = await c.enroll();
        c.container.read(localeControllerProvider.notifier).select(locale);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c.container,
            child: MaterialApp(
              locale: locale,
              localizationsDelegates: AppL10n.localizationsDelegates,
              supportedLocales: AppL10n.supportedLocales,
              home: Scaffold(
                body: FeedbackSuggestionCard(
                  enrollmentId: enrollment.enrollmentId,
                  enabled: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l10n = AppL10n.of(
          tester.element(find.byKey(const Key('feedback-suggestion'))),
        );
        expect(find.text(l10n.feedbackSuggestEasier), findsOneWidget);
        expect(find.text(l10n.feedbackLevelAppliesNext), findsOneWidget);
        expect(store.shown, contains(enrollment.enrollmentId));
        await tester.tap(find.byKey(const Key('feedback-suggestion-not-now')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('feedback-suggestion')), findsNothing);
      });
    }

    Future<WorkoutHarness> pumpCard(
      WidgetTester tester, {
      String feel = 'too_hard',
      bool free = false,
      Duration sinceEnrolment = Duration.zero,
    }) async {
      // One clock for the mock and the card, so the enrolment's start day
      // and "now" agree.
      final clock = ManualWorkoutClock();
      final c = WorkoutHarness(
        clock: clock,
        backend: _RatedBackend(feel: feel, clock: () => clock.now()),
        overrides: <Override>[
          feedbackSuggestionStoreProvider.overrideWithValue(
            InMemoryFeedbackSuggestionStore(),
          ),
        ],
      );
      addTearDown(c.dispose);
      final enrollment = await c.enroll();
      c.clock.advance(sinceEnrolment);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c.container,
          child: MaterialApp(
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            home: Scaffold(
              body: FeedbackSuggestionCard(
                enrollmentId: free ? null : enrollment.enrollmentId,
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('QA2-F26: two too-easy ratings suggest harder and preview +1', (
      tester,
    ) async {
      // "Harder" waits a week after the enrolment started.
      final c = await pumpCard(
        tester,
        feel: 'too_easy',
        sinceEnrolment: const Duration(days: 10),
      );
      expect(
        find.text(
          'Your last two workouts felt too easy. Make the plan a little '
          'harder?',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('feedback-suggestion-preview')));
      await tester.pumpAndSettle();
      expect(find.text('Preview: A little harder'), findsOneWidget);
      expect(c.backend.adjustmentCalls, isEmpty);
    });

    testWidgets('QA2-F26: hidden for a free workout', (tester) async {
      await pumpCard(tester, free: true);
      expect(find.byKey(const Key('feedback-suggestion')), findsNothing);
    });

    testWidgets('QA2-F26: hidden once adjusting is unavailable', (
      tester,
    ) async {
      final c = await pumpCard(tester);
      expect(find.byKey(const Key('feedback-suggestion')), findsOneWidget);
      c.container.read(adjustmentUnavailableProvider.notifier).state = true;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('feedback-suggestion')), findsNothing);
    });

    testWidgets('QA2-F26: hidden when the ratings are neutral', (tester) async {
      await pumpCard(tester, feel: 'just_right');
      expect(find.byKey(const Key('feedback-suggestion')), findsNothing);
    });

    testWidgets('the default build shows it and "Preview change" opens the '
        'adjust-plan preview at -1 with p_source suggestion (FB2b)', (
      tester,
    ) async {
      final c = WorkoutHarness(
        backend: _RatedBackend(),
        overrides: <Override>[
          feedbackSuggestionStoreProvider.overrideWithValue(
            InMemoryFeedbackSuggestionStore(),
          ),
        ],
      );
      addTearDown(c.dispose);
      final enrollment = await c.enroll();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c.container,
          child: MaterialApp(
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            home: Scaffold(
              body: FeedbackSuggestionCard(
                enrollmentId: enrollment.enrollmentId,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('feedback-suggestion')), findsOneWidget);
      await tester.tap(find.byKey(const Key('feedback-suggestion-preview')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
      expect(find.text('Preview: A little easier'), findsOneWidget);
      await tester.tap(find.byKey(const Key('adjust-apply')));
      await tester.pumpAndSettle();
      final call = c.backend.adjustmentCalls.single;
      expect(call['p_level'], -1);
      expect(call['p_source'], 'suggestion');
      expect(find.text('Your plan was updated'), findsOneWidget);
    });
  });
}

/// Two completed sessions of the enrolment, both rated *too hard*.
class _RatedBackend extends MockBackend {
  _RatedBackend({this.feel = 'too_hard', super.clock});

  final String feel;

  @override
  Future<List<WorkoutSessionSummary>> fetchEnrollmentSessions({
    required String enrollmentId,
  }) async => <WorkoutSessionSummary>[
    for (final day in <int>[3, 5])
      WorkoutSessionSummary(
        id: 'session-$day',
        clientSessionId: 'client-$day',
        planDayId: 'day-$day',
        status: WorkoutSessionStatus.completed,
        startedAt: DateTime.utc(2026, 9, day, 7),
        finishedAt: DateTime.utc(2026, 9, day, 8),
        enrollmentId: enrollmentId,
      ),
  ];

  @override
  Future<List<SessionFeedbackRow>> fetchSessionFeedback() async =>
      <SessionFeedbackRow>[
        for (final day in <int>[5, 3])
          SessionFeedbackRow(
            sessionId: 'session-$day',
            feel: feel,
            createdAt: DateTime.utc(2026, 9, day, 9),
          ),
      ];
}
