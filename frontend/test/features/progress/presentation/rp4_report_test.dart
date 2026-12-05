import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/core/models/metrics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_body_metrics.dart';
import '../../../support/workout_test_harness.dart';

/// RP4 (D-043, d063/d064/d066): the Report's weight, BMI and streak cards
/// and the weight and height sheets, on a connected in-memory weight log
/// (the real one is BEP1's).
void main() {
  final today = DateTime(2026, 10, 20, 12);
  late WorkoutHarness h;
  late FakeBodyMetricsSource body;

  WorkoutHarness harness({List<Override> extra = const <Override>[]}) =>
      WorkoutHarness(
        overrides: <Override>[
          bodyMetricsSourceProvider.overrideWithValue(body),
          nowProvider.overrideWithValue(today),
          ...extra,
        ],
      );

  setUp(() {
    body = FakeBodyMetricsSource(
      weights: <WeightEntry>[
        WeightEntry(day: DateTime(2026, 10, 18), kg: 77.1),
        WeightEntry(day: DateTime(2026, 10, 20), kg: 76.3),
      ],
      heightCm: 175,
    );
  });
  tearDown(() => h.dispose());

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  Future<void> openReport(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    tallView(tester);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
  }

  Future<void> completeOneWorkout() async {
    final enrollment = await h.enroll();
    final startedAt = h.clock.now();
    final started = await h.backend.startWorkout(
      clientSessionId: 'rp4-session',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: startedAt,
    );
    await h.backend.recordSetLogs(
      clientSessionId: 'rp4-session',
      sets: <SetLogInput>[
        SetLogInput(
          clientSetId: 'rp4-set-1',
          sessionExerciseId: started.exercises.first.sessionExerciseId,
          setNumber: 1,
          completionState: SetCompletionState.completed,
          reps: 10,
          performedAt: startedAt,
        ),
      ],
    );
    h.clock.advance(const Duration(minutes: 10));
    await h.backend.completeWorkout(
      clientSessionId: 'rp4-session',
      finishedAt: h.clock.now(),
      activeDurationSeconds: 300,
    );
  }

  Text textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key)));

  /// The current weight is a rich text: the figure and its unit.
  String weightText(WidgetTester tester) =>
      textOf(tester, 'report-weight-current').textSpan!.toPlainText();

  /// Steps the ruler the way TalkBack does: the slider's increase or
  /// decrease action, [times] over.
  Future<void> stepRuler(
    WidgetTester tester,
    SemanticsAction action,
    int times,
  ) async {
    for (var i = 0; i < times; i++) {
      final node = tester.getSemantics(find.byKey(const Key('measure-ruler')));
      expect(node.getSemanticsData().hasAction(action), isTrue);
      node.owner!.performAction(node.id, action);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the weight and BMI cards read the log (d063/d064)', (
    tester,
  ) async {
    h = harness();
    await completeOneWorkout();
    await openReport(tester);

    expect(weightText(tester), '76.3 kg');
    expect(find.text('Heaviest'), findsOneWidget);
    expect(find.text('77.1'), findsOneWidget);
    expect(find.text('Lightest'), findsOneWidget);
    expect(find.byKey(const Key('report-weight-chart')), findsOneWidget);
    expect(textOf(tester, 'report-bmi-value').data, '24.9');
    expect(textOf(tester, 'report-bmi-class').data, 'Healthy weight');
    expect(find.byKey(const Key('report-bmi-scale')), findsOneWidget);
    expect(find.text('175 cm'), findsOneWidget);
    // RFC-0006 §B.4: 300 active seconds at 76.3 kg are about 18 kcal.
    expect(
      find.descendant(
        of: find.byKey(const Key('progress-totals-section')),
        matching: find.text('18'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an imperial profile shows lb and feet, stored values '
      'unchanged', (tester) async {
    h = harness(
      extra: <Override>[
        unitSystemProvider.overrideWithValue(UnitSystem.imperial),
      ],
    );
    await openReport(tester);

    expect(weightText(tester), '168.2 lb');
    expect(find.text('170.0'), findsOneWidget); // heaviest, 77.1 kg
    expect(find.text('5 ft 9 in'), findsOneWidget);
    expect(textOf(tester, 'report-bmi-value').data, '24.9');
  });

  testWidgets('Log opens the weight sheet; Save writes one entry for the '
      'day and the card updates (d066)', (tester) async {
    final handle = tester.ensureSemantics();
    h = harness();
    await openReport(tester);

    await tester.tap(find.byKey(const Key('report-weight-log')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
    expect(find.text('Oct 20, 2026'), findsOneWidget);
    expect(textOf(tester, 'body-metric-value').data, '76.3');

    // A drag moves the ruler; five steps up from 76.3 read 76.8.
    await tester.drag(
      find.byKey(const Key('measure-ruler')),
      const Offset(-200, 0),
    );
    await tester.pumpAndSettle();
    expect(textOf(tester, 'body-metric-value').data, isNot('76.3'));
    await stepRuler(tester, SemanticsAction.decrease, 40);
    await stepRuler(tester, SemanticsAction.increase, 1);
    final low = double.parse(textOf(tester, 'body-metric-value').data!);
    expect(low, lessThan(76.3));
    await tester.tap(find.byKey(const Key('body-metric-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-weight-log')));
    await tester.pumpAndSettle();
    await stepRuler(tester, SemanticsAction.increase, 5);
    expect(textOf(tester, 'body-metric-value').data, '76.8');

    await tester.tap(find.byKey(const Key('body-metric-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
    expect(body.writes, 1);
    final saved = await body.read();
    expect(saved.weights, hasLength(2), reason: 'same day replaced');
    expect(saved.latestKg, closeTo(76.8, 0.001));
    expect(weightText(tester), '76.8 kg');
    handle.dispose();
  });

  testWidgets('the unit switch shows lb in the sheet and still saves kg', (
    tester,
  ) async {
    h = harness();
    await openReport(tester);
    await tester.tap(find.byKey(const Key('report-weight-log')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('weight-unit-1')));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'body-metric-value').data, '168.2');
    await tester.tap(find.byKey(const Key('body-metric-save')));
    await tester.pumpAndSettle();
    expect((await body.read()).latestKg, closeTo(76.3, 0.05));
  });

  testWidgets('a failed save keeps the sheet open with its message', (
    tester,
  ) async {
    h = harness();
    await openReport(tester);
    await tester.tap(find.byKey(const Key('report-weight-log')));
    await tester.pumpAndSettle();

    body.failNextWrite = StateError('offline');
    await tester.tap(find.byKey(const Key('body-metric-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
    expect(find.byKey(const Key('body-metric-save-failed')), findsOneWidget);
    expect(body.writes, 0);

    await tester.tap(find.byKey(const Key('body-metric-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
  });

  testWidgets('the height row and Edit open the height sheet; Save updates '
      'the BMI', (tester) async {
    final handle = tester.ensureSemantics();
    h = harness();
    await openReport(tester);

    await tester.tap(find.byKey(const Key('report-bmi-edit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('height-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('body-metric-cancel')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('report-height-row')));
    await tester.pumpAndSettle();
    await stepRuler(tester, SemanticsAction.decrease, 10);
    expect(textOf(tester, 'body-metric-value').data, '165');
    await tester.tap(find.byKey(const Key('body-metric-save')));
    await tester.pumpAndSettle();

    expect(body.heightCm, 165);
    expect(find.text('165 cm'), findsOneWidget);
    // 76.3 / 1.65² = 28.0: overweight.
    expect(textOf(tester, 'report-bmi-value').data, '28.0');
    expect(textOf(tester, 'report-bmi-class').data, 'Overweight');
    handle.dispose();
  });

  testWidgets('no height yet: the BMI card shows "--" over the scale '
      '(PF5, p115)', (tester) async {
    body.heightCm = null;
    h = harness();
    await openReport(tester);
    expect(textOf(tester, 'report-bmi-value').data, '--');
    expect(find.byKey(const Key('report-bmi-class')), findsNothing);
    expect(find.byKey(const Key('report-bmi-scale')), findsOneWidget);
    expect(
      find.text('Log your weight and height to see your BMI.'),
      findsNothing,
    );
    // BOD1a (RFC-0007 A1 §3): the height row reads "--" too.
    expect(find.text('Not set'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('report-height-row')),
        matching: find.text('--'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('no weight yet: "--" three times over the empty chart, and '
      'the sheet starts at 75.0 kg (PF5, p114/p116)', (tester) async {
    body = FakeBodyMetricsSource(heightCm: 175);
    h = harness();
    await openReport(tester);
    expect(weightText(tester), '--');
    expect(
      find.descendant(
        of: find.byKey(const Key('report-weight-card')),
        matching: find.text('--'),
      ),
      findsNWidgets(3),
    );
    expect(find.byKey(const Key('report-weight-chart')), findsOneWidget);
    expect(textOf(tester, 'report-bmi-value').data, '--');
    // A connected log has no "not stored" note.
    expect(find.byKey(const Key('report-body-not-stored')), findsNothing);

    await tester.tap(find.byKey(const Key('report-weight-log')));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'body-metric-value').data, '75.0');
    // p116: the sheet covers the bottom bar: it is on the root navigator,
    // above the shell's.
    final sheetNavigator = tester.state<NavigatorState>(
      find
          .ancestor(
            of: find.byKey(const Key('weight-log-sheet')),
            matching: find.byType(Navigator),
          )
          .first,
    );
    expect(
      sheetNavigator,
      same(tester.state<NavigatorState>(find.byType(Navigator).first)),
    );
  });

  testWidgets('the personal best is metrics_best_streak, not the history '
      '(BEP1c)', (tester) async {
    WorkoutSessionSummary done(String id, String day) => WorkoutSessionSummary(
      id: id,
      clientSessionId: 'c-$id',
      planDayId: null,
      status: WorkoutSessionStatus.completed,
      startedAt: DateTime.parse('${day}T09:00:00Z'),
      finishedAt: DateTime.parse('${day}T09:20:00Z'),
      finishedLocalDate: day,
    );
    h = harness(
      extra: <Override>[
        sessionHistoryProvider.overrideWith(
          (ref) async => <WorkoutSessionSummary>[
            done('a', '2026-10-10'),
            done('b', '2026-10-11'),
            done('c', '2026-10-12'),
            done('d', '2026-10-20'),
          ],
        ),
        currentStreakProvider.overrideWith(
          (ref) async => const CurrentStreak(
            streakDays: 1,
            asOfDate: '2026-10-20',
            completedToday: true,
          ),
        ),
        // The server's longest run (rule M2) over the whole history, which
        // the client no longer computes from the rows it holds.
        bestStreakProvider.overrideWith(
          (ref) async => const BestStreak(
            bestStreakDays: 6,
            bestEndedOn: '2026-10-12',
            currentStreakDays: 1,
            asOfDate: '2026-10-20',
          ),
        ),
      ],
    );
    await openReport(tester);

    expect(textOf(tester, 'report-streak-current').data, '1');
    expect(textOf(tester, 'report-streak-best').data, '6 days');
    // The week strip (Sunday first in English): today is the 20th.
    expect(find.byKey(const Key('report-day-2026-10-18')), findsOneWidget);
    expect(find.byKey(const Key('report-day-2026-10-24')), findsOneWidget);
  });

  testWidgets('All records and the week strip open the history', (
    tester,
  ) async {
    h = harness();
    await openReport(tester);
    await tester.tap(find.byKey(const Key('report-all-records')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-calendar')), findsOneWidget);

    h.container.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-day-2026-10-20')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-calendar')), findsOneWidget);
  });

  testWidgets('Arabic RTL: the report is mirrored and localized', (
    tester,
  ) async {
    h = harness();
    await openReport(tester, locale: AzmLocales.arabic);

    expect(find.text('التقرير'), findsOneWidget);
    expect(find.text('الوزن'), findsOneWidget);
    expect(find.text('مؤشر كتلة الجسم'), findsOneWidget);
    expect(find.text('وزن صحي'), findsOneWidget);
    expect(weightText(tester), '76.3 كجم');
    expect(
      Directionality.of(tester.element(find.text('التقرير'))),
      TextDirection.rtl,
    );
    // The title sits at the reading start: the right edge in Arabic.
    final title = tester.getRect(find.text('التقرير'));
    expect(title.right, greaterThan(300));
  });
}
