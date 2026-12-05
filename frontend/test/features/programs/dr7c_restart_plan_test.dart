import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/backend/program_restart.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/metrics.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/plan_restart.dart';
import 'package:azm_app/features/programs/application/program_catalog.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// DR7c (RFC-0011 §F, D-061): "Restart plan" in the programme ⋮ menu on
/// `restart_program` (rpc-program-enrollment 1.2.0): who sees it (Q-11), the
/// mock's ordered steps, and the sheet's confirm, replay, offline,
/// open-workout and newer-release states in English LTR and Arabic RTL.
void main() {
  const otherRelease = '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c00';

  ProgramEnrollmentView activeOn(String releaseId, {bool retired = false}) =>
      ProgramEnrollmentView(
        id: 'e-active',
        status: EnrollmentStatus.active,
        startedOn: '2026-09-02',
        release: ProgramReleaseView(
          id: releaseId,
          durationWeeks: 1,
          sessionsPerWeek: 2,
          difficulty: 'beginner',
          status: retired ? ReleaseStatus.retired : ReleaseStatus.published,
        ),
      );

  MetricsProgramProgress row(
    String id,
    String releaseId,
    EnrollmentStatus status, {
    DateTime? completedAt,
  }) => MetricsProgramProgress(
    enrollmentId: id,
    programReleaseId: releaseId,
    enrollmentStatus: status,
    startedOn: '2026-09-02',
    programTotalDays: 2,
    completedDays: status == EnrollmentStatus.completed ? 2 : 0,
    completedAt: completedAt,
  );

  group('planRestartTarget (RFC-0011 Q-11)', () {
    const here = MockBackend.knownProgramReleaseId;

    test('the active enrolment of this plan is the target', () {
      final target = planRestartTarget(
        programReleaseId: here,
        active: activeOn(here),
        progress: null,
      );
      expect(target?.enrollmentId, 'e-active');
      expect(target?.movesToNewRelease, isFalse);
    });

    test('a retired pinned release moves to the newer one', () {
      final target = planRestartTarget(
        programReleaseId: here,
        active: activeOn(here, retired: true),
        progress: null,
      );
      expect(target?.movesToNewRelease, isTrue);
    });

    test('another plan\'s active enrolment offers nothing here', () {
      expect(
        planRestartTarget(
          programReleaseId: here,
          active: activeOn(otherRelease),
          progress: <MetricsProgramProgress>[
            row('c', here, EnrollmentStatus.completed),
          ],
        ),
        isNull,
      );
    });

    test('the latest completed enrolment, only when nothing is active', () {
      final rows = <MetricsProgramProgress>[
        row(
          'old',
          otherRelease,
          EnrollmentStatus.completed,
          completedAt: DateTime.utc(2026, 9, 10),
        ),
        row(
          'latest',
          here,
          EnrollmentStatus.completed,
          completedAt: DateTime.utc(2026, 10, 1),
        ),
        row('left', otherRelease, EnrollmentStatus.abandoned),
      ];
      final target = planRestartTarget(
        programReleaseId: here,
        active: null,
        progress: rows,
        publishedReleaseIds: <String>{here},
      );
      expect(target?.enrollmentId, 'latest');
      expect(target?.movesToNewRelease, isFalse);
      // The older completed plan is not the latest: nothing there.
      expect(
        planRestartTarget(
          programReleaseId: otherRelease,
          active: null,
          progress: rows,
        ),
        isNull,
      );
      // Not listed any more: a newer release replaces it.
      expect(
        planRestartTarget(
          programReleaseId: here,
          active: null,
          progress: rows,
          publishedReleaseIds: const <String>{},
        )?.movesToNewRelease,
        isTrue,
      );
    });

    test('a plan never started, or an active metrics row, offers nothing', () {
      expect(
        planRestartTarget(programReleaseId: here, active: null, progress: null),
        isNull,
      );
      expect(
        planRestartTarget(
          programReleaseId: here,
          active: null,
          progress: <MetricsProgramProgress>[
            row('c', here, EnrollmentStatus.completed),
            row('a', otherRelease, EnrollmentStatus.active),
          ],
        ),
        isNull,
      );
    });
  });

  group('MockBackend.restartProgram (rpc-program-enrollment 1.2.0)', () {
    late WorkoutHarness h;
    setUp(() => h = WorkoutHarness());
    tearDown(() => h.dispose());

    Future<void> completeTheProgram(String enrollmentId) async {
      for (final (index, day) in <String>[
        Fixture.dayOne,
        Fixture.dayTwo,
      ].indexed) {
        final started = await h.backend.startWorkout(
          clientSessionId: '7d6c5b4a-0000-4000-8000-00000000020$index',
          enrollmentId: enrollmentId,
          programDayId: day,
          startedAt: h.clock.now(),
        );
        h.clock.advance(const Duration(minutes: 5));
        await h.backend.completeWorkout(
          clientSessionId: started.clientSessionId,
          finishedAt: h.clock.now(),
          activeDurationSeconds: 240,
        );
      }
    }

    test(
      'restarts an active enrolment; a replay answers the same row',
      () async {
        final old = await h.enroll();
        final first = await h.backend.restartProgram(
          enrollmentId: old.enrollmentId,
          clientEnrollmentId: 'c-new',
        );
        expect(first.created, isTrue);
        expect(first.status, EnrollmentStatus.active);
        expect(first.restartedFromEnrollmentId, old.enrollmentId);
        expect(first.programReleaseId, MockBackend.knownProgramReleaseId);
        expect(first.releaseChanged, isFalse);
        final progress = await h.backend.fetchMetricsProgramProgress();
        expect(
          progress
              .firstWhere((r) => r.enrollmentId == old.enrollmentId)
              .enrollmentStatus,
          EnrollmentStatus.abandoned,
        );
        final active = await h.backend.fetchActiveEnrollment(locale: 'en');
        expect(active?.id, first.enrollmentId);

        final replay = await h.backend.restartProgram(
          enrollmentId: old.enrollmentId,
          clientEnrollmentId: 'c-new',
        );
        expect(replay.created, isFalse);
        expect(replay.enrollmentId, first.enrollmentId);

        await expectLater(
          h.backend.restartProgram(
            enrollmentId: first.enrollmentId,
            clientEnrollmentId: 'c-new',
          ),
          throwsA(
            isA<AzmFailure>().having(
              (f) => f.code,
              'code',
              AzmErrorCode.idempotencyPayloadMismatch,
            ),
          ),
        );
        // The old enrolment is abandoned now.
        await expectLater(
          h.backend.restartProgram(
            enrollmentId: old.enrollmentId,
            clientEnrollmentId: 'c-other',
          ),
          throwsA(
            isA<AzmFailure>().having(
              (f) => f.code,
              'code',
              AzmErrorCode.enrollmentNotActive,
            ),
          ),
        );
      },
    );

    test('an open workout refuses with SESSION_ACTIVE_EXISTS', () async {
      final old = await h.enroll();
      await h.backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-000000000301',
        enrollmentId: old.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now(),
      );
      await expectLater(
        h.backend.restartProgram(
          enrollmentId: old.enrollmentId,
          clientEnrollmentId: 'c-new',
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.sessionActiveExists)
              .having(
                (f) => f.details['client_session_id'],
                'client_session_id',
                '7d6c5b4a-0000-4000-8000-000000000301',
              ),
        ),
      );
    });

    test('a completed enrolment restarts unless another is active', () async {
      final old = await h.enroll();
      await completeTheProgram(old.enrollmentId);
      final restarted = await h.backend.restartProgram(
        enrollmentId: old.enrollmentId,
        clientEnrollmentId: 'c-new',
      );
      expect(restarted.created, isTrue);
      final rows = await h.backend.fetchMetricsProgramProgress();
      expect(
        rows
            .firstWhere((r) => r.enrollmentId == old.enrollmentId)
            .enrollmentStatus,
        EnrollmentStatus.completed,
        reason: 'a completed enrolment stays completed',
      );
      await expectLater(
        h.backend.restartProgram(
          enrollmentId: old.enrollmentId,
          clientEnrollmentId: 'c-third',
        ),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.code,
            'code',
            AzmErrorCode.enrollmentActiveExists,
          ),
        ),
      );
    });

    test('a re-released programme moves to the new release', () async {
      final old = await h.enroll();
      h.backend
        ..retireProgramRelease(MockBackend.knownProgramReleaseId)
        ..programRereleases[MockBackend.knownProgramReleaseId] =
            MockBackend.gatedProgramReleaseId
        ..freeAccessUntil = DateTime.utc(2030);
      final restarted = await h.backend.restartProgram(
        enrollmentId: old.enrollmentId,
        clientEnrollmentId: 'c-new',
      );
      expect(restarted.releaseChanged, isTrue);
      expect(restarted.programReleaseId, MockBackend.gatedProgramReleaseId);
    });

    test('a retired release with no successor is not available', () async {
      final old = await h.enroll();
      h.backend.retireProgramRelease(MockBackend.knownProgramReleaseId);
      await expectLater(
        h.backend.restartProgram(
          enrollmentId: old.enrollmentId,
          clientEnrollmentId: 'c-new',
        ),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.code,
            'code',
            AzmErrorCode.releaseNotAvailable,
          ),
        ),
      );
    });

    test('the response parses the contract example', () {
      final result = ProgramRestartResult.fromJson(<String, dynamic>{
        'enrollment_id': 'c4d5e6f7-0a1b-4c2d-8e3f-4a5b6c7d8e9f',
        'client_enrollment_id': '5e6f7a8b-9c0d-4e1f-a2b3-c4d5e6f7a8b9',
        'program_release_id': '81000000-0000-4000-8000-000000000001',
        'status': 'active',
        'started_on': '2026-11-05',
        'created': true,
        'restarted_from_enrollment_id': 'b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d',
        'release_changed': false,
      });
      expect(result.created, isTrue);
      expect(result.status, EnrollmentStatus.active);
      expect(
        result.restartedFromEnrollmentId,
        'b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d',
      );
      expect(result.releaseChanged, isFalse);
    });
  });

  group('the ⋮ item and the sheet', () {
    late WorkoutHarness h;
    setUp(() => h = WorkoutHarness());
    tearDown(() => h.dispose());

    Future<void> pumpApp(WidgetTester tester, Locale locale) async {
      tester.view.physicalSize = const Size(1275, 2700);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      h.container.read(localeControllerProvider.notifier).select(locale);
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

    Future<void> openSchedule(WidgetTester tester) async {
      h.container
          .read(routerProvider)
          .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
    }

    Future<void> openRestart(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('program-plan-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dr7c-restart-plan')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dr7c-restart-sheet')), findsOneWidget);
    }

    testWidgets('restarts the plan from the dark ⋮ popup (English LTR)', (
      tester,
    ) async {
      final old = await h.enroll();
      await pumpApp(tester, AzmLocales.english);
      await openSchedule(tester);

      await tester.tap(find.byKey(const Key('program-plan-menu')));
      await tester.pumpAndSettle();
      final item = find.byKey(const Key('dr7c-restart-plan'));
      expect(item, findsOneWidget);
      expect(find.text('Restart plan'), findsOneWidget);
      expect(find.byIcon(Icons.sync), findsOneWidget);
      // p042: the item comes first, in a compact dark popup.
      expect(find.byType(PopupMenuItem<VoidCallback>), findsOneWidget);
      expect(find.byKey(const Key('schedule-leave')), findsNothing);
      final popup = tester.widget<Material>(
        find.ancestor(of: item, matching: find.byType(Material)).last,
      );
      expect(popup.color, AzmTokens.inkControl);
      expect(tester.getSize(item).height, greaterThanOrEqualTo(48));

      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your progress in this plan starts again from day 1. '
          'Your workout history and streak stay.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('dr7c-restart-new-release')), findsNothing);

      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dr7c-restart-sheet')), findsNothing);
      expect(find.text('Plan restarted from day 1.'), findsOneWidget);
      expect(
        location(),
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
      final active = await h.backend.fetchActiveEnrollment(locale: 'en');
      expect(active?.id, isNot(old.enrollmentId));
      expect(h.backend.restartProgramCalls, hasLength(1));
      expect(h.backend.restartProgramCalls.single.$1, old.enrollmentId);
    });

    testWidgets(
      'offline keeps the client id; the retry replays it (Arabic RTL)',
      (tester) async {
        await h.enroll();
        await pumpApp(tester, AzmLocales.arabic);
        await openSchedule(tester);
        await tester.tap(find.byKey(const Key('program-plan-menu')));
        await tester.pumpAndSettle();
        expect(find.text('إعادة الخطة'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dr7c-restart-plan')));
        await tester.pumpAndSettle();

        final sheet = find.byKey(const Key('dr7c-restart-sheet'));
        expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
        expect(
          find.text(
            'يبدأ تقدّمك في هذه الخطة من اليوم الأول من جديد. '
            'يبقى سجل تمارينك وسلسلة أيامك كما هما.',
          ),
          findsOneWidget,
        );

        h.backend.failNextWithKind(
          MockOperation.restartProgram,
          AzmErrorKind.network,
        );
        await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('dr7c-restart-offline')), findsOneWidget);
        expect(
          find.text(
            'أنت غير متصل. لم يتغيّر شيء. اتصل بالإنترنت وحاول مرة أخرى.',
          ),
          findsOneWidget,
        );
        expect(find.text('أعد المحاولة'), findsOneWidget);

        await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('dr7c-restart-sheet')), findsNothing);
        expect(find.text('أُعيدت الخطة من اليوم الأول.'), findsOneWidget);
        final calls = h.backend.restartProgramCalls;
        expect(calls, hasLength(2));
        expect(calls[0].$2, calls[1].$2, reason: 'one client id until success');
      },
    );

    testWidgets('a lost answer is replayed, not restarted twice', (
      tester,
    ) async {
      final old = await h.enroll();
      await pumpApp(tester, AzmLocales.english);
      await openSchedule(tester);
      final controller = h.container.read(
        planRestartControllerProvider.notifier,
      );
      // The server restarted, but the answer was lost on the way back.
      final id = controller.pendingClientId(old.enrollmentId);
      expect(id, isNull);
      await openRestart(tester);
      h.backend.failNextWithKind(
        MockOperation.restartProgram,
        AzmErrorKind.network,
      );
      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();
      final kept = controller.pendingClientId(old.enrollmentId)!;
      await h.backend.restartProgram(
        enrollmentId: old.enrollmentId,
        clientEnrollmentId: kept,
      );
      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Plan restarted from day 1.'), findsOneWidget);
      expect(controller.pendingClientId(old.enrollmentId), isNull);
      final progress = await h.backend.fetchMetricsProgramProgress();
      expect(
        progress.where((r) => r.enrollmentStatus == EnrollmentStatus.active),
        hasLength(1),
      );
    });

    testWidgets('an open workout elsewhere: discard it, then restart', (
      tester,
    ) async {
      final old = await h.enroll();
      await h.backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-000000000401',
        enrollmentId: old.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now(),
      );
      await pumpApp(tester, AzmLocales.english);
      await openSchedule(tester);
      await openRestart(tester);
      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dr7c-restart-blocked')), findsOneWidget);
      expect(
        find.text(
          'A workout in this plan is still open. End it or discard it first, '
          'then restart the plan.',
        ),
        findsOneWidget,
      );
      // Not running on this device: nothing to open here.
      expect(find.byKey(const Key('dr7c-restart-open-workout')), findsNothing);
      expect(
        find.text('Sets you already logged stay in your history.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('dr7c-restart-discard')));
      await tester.pumpAndSettle();
      expect(find.text('Plan restarted from day 1.'), findsOneWidget);
      final session = await h.backend.fetchSessionByClientId(
        '7d6c5b4a-0000-4000-8000-000000000401',
      );
      expect(session?.status, WorkoutSessionStatus.abandoned);
    });

    testWidgets('a workout running here: open it, or discard it first', (
      tester,
    ) async {
      await h.startDayTwo();
      await h.settle();
      await pumpApp(tester, AzmLocales.english);
      await openSchedule(tester);
      await openRestart(tester);
      // Known before any call: the sheet asks first.
      expect(find.byKey(const Key('dr7c-restart-blocked')), findsOneWidget);
      expect(find.byKey(const Key('dr7c-restart-submit')), findsNothing);
      expect(h.backend.restartProgramCalls, isEmpty);
      expect(
        find.byKey(const Key('dr7c-restart-open-workout')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('dr7c-restart-discard')));
      await tester.pumpAndSettle();
      expect(find.text('Plan restarted from day 1.'), findsOneWidget);
      expect(h.backend.restartProgramCalls, hasLength(1));
      expect(h.workout?.isRunning ?? false, isFalse);
    });

    testWidgets('a refusal shows the localized reason', (tester) async {
      await h.enroll();
      await pumpApp(tester, AzmLocales.english);
      await openSchedule(tester);
      await openRestart(tester);
      h.backend.failNext(
        MockOperation.restartProgram,
        AzmErrorCode.releaseNotAvailable,
      );
      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dr7c-restart-error')), findsOneWidget);
      expect(find.textContaining("Couldn't restart the plan."), findsOneWidget);
      await tester.tap(find.byKey(const Key('dr7c-restart-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dr7c-restart-sheet')), findsNothing);
    });

    testWidgets('a superseded release says the restart moves to the new one', (
      tester,
    ) async {
      await h.enroll();
      h.backend.retireProgramRelease(MockBackend.knownProgramReleaseId);
      await pumpApp(tester, AzmLocales.english);
      await openSchedule(tester);
      await openRestart(tester);
      expect(
        find.text(
          'This plan has been updated. Restarting moves you to its newest '
          'version.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'detail waits for history, including failed reads and retries',
      (tester) async {
        const release = MockBackend.knownProgramReleaseId;
        var pending = Completer<List<MetricsProgramProgress>>()..complete([]);
        h.dispose();
        h = WorkoutHarness(
          overrides: [
            metricsProgramProgressProvider.overrideWith(
              (ref) => pending.future,
            ),
          ],
        );
        await pumpApp(tester, AzmLocales.english);
        h.container.read(routerProvider).go(programDetailLocation(release));
        await tester.pumpAndSettle();
        pending = Completer<List<MetricsProgramProgress>>();
        h.container.invalidate(metricsProgramProgressProvider);
        await tester.pump();
        await tester.pump();
        final counter = find.byKey(const Key('plan-week-1-progress'));
        expect(find.byKey(const Key('plan-week-1')), findsOneWidget);
        expect(counter, findsNothing);
        pending.completeError(StateError('history unavailable'));
        await tester.pumpAndSettle();
        expect(counter, findsNothing);

        pending = Completer<List<MetricsProgramProgress>>();
        h.container.invalidate(metricsProgramProgressProvider);
        await tester.pumpAndSettle();
        expect(counter, findsNothing);
        pending.complete([
          row('previous', release, EnrollmentStatus.completed),
        ]);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('program-plan-menu')), findsOneWidget);
        expect(counter, findsNothing);

        pending = Completer<List<MetricsProgramProgress>>();
        h.container.invalidate(metricsProgramProgressProvider);
        await tester.pumpAndSettle();
        expect(counter, findsNothing);
        pending.complete([]);
        await tester.pumpAndSettle();
        expect(counter, findsOneWidget);
      },
    );

    testWidgets(
      'listing load and failure keep a completed release without a slot',
      (tester) async {
        const release = MockBackend.knownProgramReleaseId;
        final listings = await h.backend.fetchProgramListings(locale: 'en');
        var pending = Completer<List<ProgramListing>>()..complete(listings);
        h.dispose();
        h = WorkoutHarness(
          overrides: [
            programListingsProvider.overrideWith((ref) => pending.future),
            metricsProgramProgressProvider.overrideWith(
              (ref) async => [
                row('previous', release, EnrollmentStatus.completed),
              ],
            ),
          ],
        );
        await pumpApp(tester, AzmLocales.english);
        h.container.read(routerProvider).go(programDetailLocation(release));
        await tester.pumpAndSettle();
        final counter = find.byKey(const Key('plan-week-1-progress'));
        expect(find.byKey(const Key('program-plan-menu')), findsOneWidget);
        expect(counter, findsNothing);
        pending = Completer<List<ProgramListing>>();
        h.container.invalidate(programListingsProvider);
        await tester.pump();
        await tester.pump();
        expect(counter, findsNothing);
        pending.completeError(StateError('listings unavailable'));
        await tester.pumpAndSettle();
        expect(counter, findsNothing);

        pending = Completer<List<ProgramListing>>()..complete(listings);
        h.container.invalidate(programListingsProvider);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('program-plan-menu')), findsOneWidget);
        expect(counter, findsNothing);
      },
    );

    testWidgets('the plan map: never started offers no ⋮; a completed one '
        'offers Restart plan', (tester) async {
      await pumpApp(tester, AzmLocales.english);
      h.container
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('program-plan-menu')), findsNothing);

      expect(find.byKey(const Key('plan-week-1-progress')), findsOneWidget);

      final old = await h.enroll();
      for (final (index, day) in <String>[
        Fixture.dayOne,
        Fixture.dayTwo,
      ].indexed) {
        final started = await h.backend.startWorkout(
          clientSessionId: '7d6c5b4a-0000-4000-8000-00000000050$index',
          enrollmentId: old.enrollmentId,
          programDayId: day,
          startedAt: h.clock.now(),
        );
        h.clock.advance(const Duration(minutes: 5));
        await h.backend.completeWorkout(
          clientSessionId: started.clientSessionId,
          finishedAt: h.clock.now(),
          activeDurationSeconds: 240,
        );
      }
      h.container.read(enrollmentRefreshTickProvider.notifier).state++;
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('plan-week-1-progress')), findsNothing);
      await openRestart(tester);
      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Plan restarted from day 1.'), findsOneWidget);
      expect(
        location(),
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
      expect(h.backend.restartProgramCalls.single.$1, old.enrollmentId);
    });
  });
}
