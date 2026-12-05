import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/content_backed.dart';
import '../../../support/workout_test_harness.dart';

/// DR6 (PARITY-AUDIT-2 p043/p055, RFC-0011 §E.2): the day-list map for
/// `map_style: day_list`, numbered rest rows and grid cells, ordinal day
/// labels, and one days-left rule for the card and the map, over the
/// content AZM publishes (core-burn-14: rest on days 4 and 11).
void main() {
  final content = AzmContent.load();
  final coreBurn = content.programReleaseId('core-burn-14-beginner');
  late WorkoutHarness h;

  WorkoutHarness harness([List<Override> overrides = const <Override>[]]) {
    final clock = ManualWorkoutClock();
    return WorkoutHarness(
      clock: clock,
      backend: ContentMockBackend(content, clock: () => clock.now()),
      overrides: overrides,
    );
  }

  setUp(() => h = harness());
  tearDown(() => h.dispose());

  /// An enrolment with its first [doneDays] workout days completed.
  List<Override> enrolled(
    int doneDays, {
    String? releaseId,
    bool partialNext = false,
  }) {
    final release = content
        .programListings('en')
        .firstWhere((listing) => listing.release.id == (releaseId ?? coreBurn))
        .release;
    final enrollment = ProgramEnrollmentView(
      id: 'e0000000-0000-4000-8000-0000000000d6',
      status: EnrollmentStatus.active,
      startedOn: '2026-11-01',
      release: release,
    );
    final sessions = <WorkoutSessionSummary>[
      for (final (index, day) in sortedProgramDays(
        release,
      ).take(doneDays + (partialNext ? 1 : 0)).indexed)
        WorkoutSessionSummary(
          id: 's-${day.id}',
          clientSessionId: 'c-${day.id}',
          planDayId: day.id,
          status: index == doneDays
              ? WorkoutSessionStatus.partial
              : WorkoutSessionStatus.completed,
          startedAt: DateTime.utc(2026, 11, 1),
          finishedAt: DateTime.utc(2026, 11, 1, 1),
          finishedLocalDate: '2026-11-01',
        ),
    ];
    return <Override>[
      activeEnrollmentProvider.overrideWith((ref) async => enrollment),
      programScheduleProvider.overrideWith(
        (ref) async => ProgramSchedule.build(
          enrollment: enrollment,
          sessions: sessions,
          today: DateTime(2026, 11, 5),
        ),
      ),
    ];
  }

  Future<void> pumpAt(
    WidgetTester tester,
    String location, {
    Locale locale = const Locale('en'),
  }) async {
    // 425 dp wide (D-060 Q2), tall enough for the whole 14-day list.
    tester.view.physicalSize = const Size(1275, 7200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.backend.freeAccessUntil = DateTime.utc(2099);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  group('day list before enrolment (p043)', () {
    testWidgets('14 numbered rows; rest rows on 4 and 11; 14 days left', (
      tester,
    ) async {
      await pumpAt(tester, programDetailLocation(coreBurn));
      expect(find.byKey(const Key('plan-day-list')), findsOneWidget);
      expect(find.byKey(const Key('plan-week-1')), findsNothing);
      for (var o = 1; o <= 14; o++) {
        expect(find.byKey(Key('plan-day-list-row-$o')), findsOneWidget);
      }
      expect(find.byKey(const Key('plan-day-list-row-15')), findsNothing);
      expect(find.text('Rest day'), findsNWidgets(2));
      for (final o in <int>[4, 11]) {
        expect(
          find.descendant(
            of: find.byKey(Key('plan-day-list-row-$o')),
            matching: find.text('Rest day'),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('14 days left'), findsOneWidget);
      expect(find.byIcon(Icons.hotel), findsNothing);
    });

    testWidgets('day 1 expands with Start; no floating Go', (tester) async {
      await pumpAt(tester, programDetailLocation(coreBurn));
      expect(find.byKey(const Key('plan-day-list-start')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-day-list-row-1')),
          matching: find.byKey(const Key('plan-day-list-start')),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('program-enroll')), findsNothing);
      // Every later workout day is locked.
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(13));
    });

    testWidgets('rows read their ordinal; rest rows say so', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAt(tester, programDetailLocation(coreBurn));
      expect(find.bySemanticsLabel('Day 4, rest day'), findsOneWidget);
      expect(find.bySemanticsLabel('Day 11, rest day'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Day 12 · ')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Arabic RTL: the ordinal sits at the start (right)', (
      tester,
    ) async {
      await pumpAt(
        tester,
        programDetailLocation(coreBurn),
        locale: const Locale('ar'),
      );
      final row = tester.getRect(find.byKey(const Key('plan-day-list-row-2')));
      final ordinal = tester.getRect(
        find.byKey(const Key('plan-day-list-ordinal-2')),
      );
      expect(ordinal.center.dx, greaterThan(row.center.dx));
      expect(find.text('يوم راحة'), findsNWidgets(2));
    });

    testWidgets('the reference row geometry at 425 dp', (tester) async {
      await pumpAt(tester, programDetailLocation(coreBurn));
      final two = tester.getRect(find.byKey(const Key('plan-day-list-row-2')));
      final three = tester.getRect(
        find.byKey(const Key('plan-day-list-row-3')),
      );
      expect(two.height, closeTo(84, 0.5));
      expect(three.top - two.bottom, closeTo(12.8, 0.5));
      final start = tester.getRect(
        find.byKey(const Key('plan-day-list-start')),
      );
      expect(start.height, closeTo(52, 0.5));
    });
  });

  group('current grid-week slot', () {
    final releaseId = content.programReleaseId('full-body-28');
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      for (final (done, week, slot) in [
        (3, 1, 4), // Light day 4 is still required.
        (6, 1, 7), // Light day 7 before the week boundary.
        (7, 2, 1),
        (27, 4, 7),
        (28, 0, 0), // No frontier.
      ]) {
        testWidgets(
          '${locale.languageCode} after $done days on both grid entries',
          (tester) async {
            h.dispose();
            h = harness(
              enrolled(done, releaseId: releaseId, partialNext: done == 3),
            );
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            await pumpAt(
              tester,
              programScheduleLocation(releaseId),
              locale: locale,
            );
            for (final route in [
              programScheduleLocation(releaseId),
              programDetailLocation(releaseId),
            ]) {
              h.container.read(routerProvider).go(route);
              await tester.pumpAndSettle();
              for (var w = 1; w <= 4; w++) {
                final block = find.byKey(
                  Key('plan-week-$w'),
                  skipOffstage: false,
                );
                if (block.evaluate().isEmpty) {
                  await tester.scrollUntilVisible(
                    block,
                    400,
                    scrollable: find.byType(Scrollable).first,
                  );
                  await tester.pumpAndSettle();
                }
                expect(block, findsOneWidget);
                final counter = find.byKey(
                  Key('plan-week-$w-progress'),
                  skipOffstage: false,
                );
                if (w != week) {
                  expect(counter, findsNothing);
                  continue;
                }
                final text = tester.widget<Text>(counter);
                expect(text.textSpan!.toPlainText(), '$slot/7');
                expect(
                  text.semanticsLabel,
                  locale.languageCode == 'ar'
                      ? 'اليوم الحالي $slot من 7 في هذا الأسبوع'
                      : 'Current day $slot of 7 in this week',
                );
              }
              expect(tester.takeException(), isNull);
            }
          },
        );
      }
    }
  });

  group('a grid keeps its weeks and numbers its rest slots', () {
    // CB1 (DR12I-F01): full-body-28's DR12 release fills every slot with a
    // workout or a light day, so the grid with rest is dumbbell-strength
    // (12 days in 4 weeks; rest on 2, 4, 6 and 7 of week 1).
    testWidgets('dumbbell-strength: rest days 4 and 7 are numbered cells', (
      tester,
    ) async {
      await pumpAt(
        tester,
        programDetailLocation(content.programReleaseId('dumbbell-strength')),
      );
      expect(find.byKey(const Key('plan-day-list')), findsNothing);
      expect(find.byKey(const Key('plan-week-1')), findsOneWidget);
      expect(find.byIcon(Icons.hotel), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-week-1')),
          matching: find.byKey(const Key('plan-rest-day-4')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-rest-day-4')).first,
          matching: find.text('4'),
        ),
        findsOneWidget,
      );
      // 28 numbered days, rest included (7 × 4 weeks, not 12 workouts).
      expect(find.text('28 days left'), findsOneWidget);
      expect(find.byKey(const Key('program-enroll')), findsOneWidget);
    });
  });

  group('one rule for the card and the map', () {
    testWidgets('the card length is the span (14, not 14 by weeks only)', (
      tester,
    ) async {
      await pumpAt(tester, AzmRoutes.programsPath);
      // DR4: a card other than the personalised one says the length on
      // its "N days" line instead of the fact grid.
      final days = find.byKey(Key('program-card-days-$coreBurn'));
      await tester.ensureVisible(days);
      expect(tester.widget<Text>(days).data, '14 days');
    });

    testWidgets('enrolled after day 3: 10 days left, the card says day 5', (
      tester,
    ) async {
      h.dispose();
      h = harness(enrolled(3));
      await pumpAt(tester, programScheduleLocation(coreBurn));
      expect(find.text('10 days left'), findsOneWidget);
      // Day 4 rests behind the user: no lock, no "done".
      final rest = find.byKey(const Key('plan-day-list-row-4'));
      expect(
        find.descendant(of: rest, matching: find.byIcon(Icons.lock_outline)),
        findsNothing,
      );
      expect(
        find.descendant(of: rest, matching: find.byIcon(Icons.check_circle)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-day-list-row-5')),
          matching: find.byKey(const Key('plan-day-list-start')),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('schedule-go')), findsNothing);

      h.container.read(routerProvider).go(AzmRoutes.programsPath);
      await tester.pumpAndSettle();
      final card = find.byKey(Key('program-card-$coreBurn'));
      await tester.ensureVisible(card);
      expect(
        find.descendant(of: card, matching: find.textContaining('DAY 5')),
        findsOneWidget,
      );
    });
  });
}
