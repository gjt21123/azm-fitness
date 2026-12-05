import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/failure_messages.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/presentation/home_week.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/reminder_test_support.dart';
import '../../support/workout_test_harness.dart';

/// PRG2 (RFC-0010 M.3): the sequential programme map and Home entry
/// (§E.3), `PROGRAM_DAY_LOCKED`, Restart progress on `reset_progress`
/// (§F.4), the weekly default 4 (§H), plus PF5-F01 (Sunday) and PF5-F02
/// (the language dialog).
void main() {
  late WorkoutHarness h;

  setUp(() {
    // The local wipe after a reset rewrites the reminder document and asks
    // the scheduler again (RFC-0005 §E.4): both stay in memory here.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    h = WorkoutHarness(
      overrides: reminderOverrides(
        store: InMemoryReminderStore(),
        scheduler: FakeReminderScheduler(),
      ),
    );
  });
  tearDown(() => h.dispose());

  WorkoutSessionSummary session(
    String dayId,
    WorkoutSessionStatus status, {
    String? finishedLocalDate,
  }) => WorkoutSessionSummary(
    id: 's-$dayId-${status.name}',
    clientSessionId: 'c-$dayId-${status.name}',
    planDayId: dayId,
    status: status,
    startedAt: DateTime.utc(2026, 9, 2),
    finishedAt: status == WorkoutSessionStatus.active
        ? null
        : DateTime.utc(2026, 9, 2, 8),
    finishedLocalDate: finishedLocalDate,
  );

  group('frontier (§E.1)', () {
    Future<ProgramSchedule> build(
      List<WorkoutSessionSummary> sessions, {
      DateTime? today,
    }) async {
      await h.enroll();
      final view = (await h.backend.fetchActiveEnrollment(locale: 'en'))!;
      return ProgramSchedule.build(
        enrollment: view,
        sessions: sessions,
        today: today ?? DateTime(2026, 9, 2),
      );
    }

    test('a new enrolment: day 1 is current, every later day locked', () async {
      final schedule = await build(const <WorkoutSessionSummary>[]);
      expect(schedule.days.map((d) => d.state), <ScheduleDayState>[
        ScheduleDayState.current,
        ScheduleDayState.locked,
      ]);
      expect(scheduleGoDay(schedule)!.day.id, Fixture.dayOne);
      expect(currentScheduleDayIds(schedule), <String>{Fixture.dayOne});
      expect(schedule.remainingCount, 2);
    });

    test('an abandoned or active day 1 keeps day 2 locked', () async {
      for (final status in <WorkoutSessionStatus>[
        WorkoutSessionStatus.abandoned,
        WorkoutSessionStatus.active,
        WorkoutSessionStatus.unknown,
      ]) {
        final schedule = await build(<WorkoutSessionSummary>[
          session(Fixture.dayOne, status),
        ]);
        expect(schedule.days.map((d) => d.state), <ScheduleDayState>[
          ScheduleDayState.current,
          ScheduleDayState.locked,
        ], reason: status.name);
      }
    });

    test('a completed day 1 opens day 2 on the same calendar day', () async {
      final schedule = await build(<WorkoutSessionSummary>[
        session(
          Fixture.dayOne,
          WorkoutSessionStatus.completed,
          finishedLocalDate: '2026-09-02',
        ),
      ]);
      expect(schedule.frontierDay!.day.id, Fixture.dayTwo);
      expect(schedule.completedToday, isTrue);
      expect(schedule.dayById(Fixture.dayOne)!.isCompleted, isTrue);
    });

    test('a day done out of order does not move the frontier back', () async {
      // Another device (or the old calendar client) completed day 2 first.
      final schedule = await build(<WorkoutSessionSummary>[
        session(Fixture.dayTwo, WorkoutSessionStatus.completed),
      ]);
      expect(schedule.days.map((d) => d.state), <ScheduleDayState>[
        ScheduleDayState.current,
        ScheduleDayState.completed,
      ]);
      expect(scheduleGoDay(schedule)!.day.id, Fixture.dayOne);
    });

    test('every day completed: no frontier, nothing left', () async {
      final schedule = await build(<WorkoutSessionSummary>[
        session(Fixture.dayOne, WorkoutSessionStatus.completed),
        session(Fixture.dayTwo, WorkoutSessionStatus.completed),
      ]);
      expect(schedule.allCompleted, isTrue);
      expect(schedule.frontierDay, isNull);
      expect(scheduleGoDay(schedule), isNull);
      expect(currentScheduleDayIds(schedule), isEmpty);
      expect(schedule.remainingCount, 0);
    });
  });

  group('PROGRAM_DAY_LOCKED (§E.2)', () {
    test('the mock refuses day 2 until day 1 is completed', () async {
      h.backend.enforceSequentialUnlock = true;
      final enrollment = await h.enroll();
      Future<void> start(String client, String day) => h.backend.startWorkout(
        clientSessionId: client,
        enrollmentId: enrollment.enrollmentId,
        programDayId: day,
        startedAt: h.clock.now(),
      );

      await expectLater(
        start('9a000000-0000-4000-8000-000000000001', Fixture.dayTwo),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.programDayLocked)
              .having(
                (f) => f.details['next_program_day_id'],
                'next',
                Fixture.dayOne,
              ),
        ),
      );
      await start('9a000000-0000-4000-8000-000000000002', Fixture.dayOne);
      await h.backend.completeWorkout(
        clientSessionId: '9a000000-0000-4000-8000-000000000002',
        finishedAt: h.clock.now(),
        activeDurationSeconds: 0,
      );
      await start('9a000000-0000-4000-8000-000000000003', Fixture.dayTwo);
    });

    test('the code is a conflict, never retried, in both languages', () async {
      final failure = AzmFailure.code(AzmErrorCode.programDayLocked);
      expect(failure.kind, AzmErrorKind.conflict);
      expect(failure.isRetryable, isFalse);
      final en = await AppL10n.delegate.load(const Locale('en'));
      final ar = await AppL10n.delegate.load(const Locale('ar'));
      expect(
        failure.localizedMessage(en),
        'Finish the days before this one first. Your plan was refreshed.',
      );
      expect(
        failure.localizedMessage(ar),
        'أنهِ الأيام التي قبله أولًا. حُدّثت خطتك.',
      );
    });
  });

  group('reset_progress in the mock (rpc-account 1.2.0)', () {
    test('deletes sessions and enrolments, keeps body data; a retry is '
        'zero', () async {
      await h.enroll();
      await h.container.read(sessionControllerProvider.notifier).signIn();
      final measured = await h.backend.upsertBodyMeasurement(
        clientMeasurementId: '9b000000-0000-4000-8000-000000000001',
        measuredAt: h.clock.now(),
        weightKg: 70,
      );
      expect(measured.weightKg, 70);
      final first = await h.backend.resetProgress(clientRequestId: 'req-1');
      expect(first.enrollments, 1);
      expect(await h.backend.fetchActiveEnrollment(locale: 'en'), isNull);
      expect(h.backend.bodyMeasurementRows, hasLength(1));
      final retry = await h.backend.resetProgress(clientRequestId: 'req-1');
      expect(retry.enrollments, 0);
      expect(retry.sessions, 0);
      expect(retry.resetAt, first.resetAt);
    });
  });

  group('screens', () {
    Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      if (locale != null) {
        h.container.read(localeControllerProvider.notifier).select(locale);
      }
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    String location() => h.container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .toString();

    Future<void> openRestartFromMap(WidgetTester tester) async {
      h.container
          .read(routerProvider)
          .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('schedule-plan-controls')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('schedule-workout-settings')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('workout-settings-restart-progress')),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const Key('workout-settings-restart-progress')),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Home opens the frontier on any calendar day (English)', (
      tester,
    ) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);
      final card = find.byKey(const Key('home-today-workout'));
      expect(card, findsOneWidget);
      expect(find.byKey(const Key('home-catch-up')), findsNothing);
      expect(find.byKey(const Key('home-rest-day')), findsNothing);
      expect(
        find.descendant(of: card, matching: find.textContaining('Day 1: ')),
        findsOneWidget,
      );
      // The map: "7 days left" counts the span's numbered days (DR6,
      // RFC-0011 §E.2), and day 2 is locked.
      h.container
          .read(routerProvider)
          .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      expect(find.text('7 days left'), findsOneWidget);
      await tester.tap(find.byKey(Key('schedule-day-${Fixture.dayTwo}')));
      await tester.pump();
      expect(find.byKey(const Key('plan-day-locked')), findsOneWidget);
      // The toast covers the footer; dismiss it before "Go".
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('schedule-go')));
      await tester.pumpAndSettle();
      expect(location(), contains(Fixture.dayOne));
    });

    testWidgets('Restart progress from the map resets and goes Home (Arabic, '
        'RTL)', (tester) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.arabic);
      await openRestartFromMap(tester);
      final sheet = find.byKey(const Key('restart-progress-sheet'));
      expect(sheet, findsOneWidget);
      expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
      expect(find.text('إعادة ضبط تقدّمك؟'), findsOneWidget);
      expect(
        find.text(
          'يبقى وزنك وطولك وأهداف جسمك وتمارينك المخصصة وإعداداتك وتذكيراتك.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('restart-progress-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restart-progress-done')), findsOneWidget);
      expect(h.backend.progressResetCalls, hasLength(1));
      expect(h.backend.trainingHistoryDeletions, 0);
      await tester.tap(find.byKey(const Key('restart-progress-close')));
      await tester.pumpAndSettle();
      expect(location(), AzmRoutes.homePath);
      expect(await h.backend.fetchActiveEnrollment(locale: 'ar'), isNull);
    });

    testWidgets('offline: nothing is queued, a retry reuses the request id', (
      tester,
    ) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);
      await openRestartFromMap(tester);
      h.backend.failNextWithKind(
        MockOperation.resetProgress,
        AzmErrorKind.network,
      );
      await tester.tap(find.byKey(const Key('restart-progress-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restart-progress-offline')), findsOneWidget);
      expect(
        find.text('Connect to the internet to restart your progress.'),
        findsOneWidget,
      );
      expect(await h.backend.fetchActiveEnrollment(locale: 'en'), isNotNull);
      await tester.tap(find.byKey(const Key('restart-progress-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restart-progress-done')), findsOneWidget);
      expect(h.backend.progressResetCalls, hasLength(2));
      expect(
        h.backend.progressResetCalls.toSet(),
        hasLength(1),
        reason: 'the same p_client_request_id until a 200',
      );
    });

    testWidgets('a server error shows the reason and keeps the sheet', (
      tester,
    ) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);
      await openRestartFromMap(tester);
      h.backend.failNext(
        MockOperation.resetProgress,
        AzmErrorCode.invalidArgument,
      );
      await tester.tap(find.byKey(const Key('restart-progress-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restart-progress-error')), findsOneWidget);
      expect(find.textContaining("Couldn't restart your progress."), findsOne);
      expect(find.byKey(const Key('restart-progress-sheet')), findsOneWidget);
    });

    testWidgets('Workout settings has Restart progress, General does not '
        '(PF3, PRG2-F02); 200 % text fits', (tester) async {
      await pumpApp(tester, locale: AzmLocales.english);
      h.container.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-general')));
      await tester.pumpAndSettle();
      expect(find.text('Restart progress'), findsNothing);
      expect(find.byKey(const Key('settings-restart-progress')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('settings-workout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-workout')));
      await tester.pumpAndSettle();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('workout-settings-restart-progress'));
      await tester.scrollUntilVisible(
        row,
        80,
        scrollable: find.descendant(
          of: find.byKey(const Key('workout-settings')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restart-progress-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(const Key('restart-progress-cancel')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('restart-progress-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('restart-progress-sheet')), findsNothing);
      expect(h.backend.progressResetCalls, isEmpty);
    });

    testWidgets('the Language row opens the dialog and says System default '
        '(PF5-F02)', (tester) async {
      await pumpApp(tester);
      h.container.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('settings-language'));
      expect(
        find.descendant(of: row, matching: find.text('System default')),
        findsOneWidget,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('language-dialog')), findsOneWidget);
      expect(location(), AzmRoutes.profilePath);
      await tester.tap(find.byKey(const Key('language-option-en')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('language-dialog')), findsNothing);
      expect(
        find.descendant(of: row, matching: find.text('English')),
        findsOneWidget,
      );
    });
  });

  test('the Home week falls back to Sunday in every locale (PF5-F01)', () {
    for (final locale in const <Locale>[
      Locale('ar'),
      Locale('en'),
      Locale('en', 'GB'),
      Locale('en', 'US'),
    ]) {
      expect(defaultFirstWeekday(locale), DateTime.sunday, reason: '$locale');
    }
  });
}
