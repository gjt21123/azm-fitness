import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// The conflicting states of the S15 scope on the real router: a start the
/// server refuses for good (enrollment abandoned elsewhere) and a session the
/// server closed elsewhere, each with its localized message and its safe
/// recovery, in English LTR and Arabic RTL.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
    // PF4 (PAR1-Q2): AZM's state cards sit under the challenge carousel
    // now; a tall view (360 × 2000 dp) builds the whole lazy Home.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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

  Future<void> startDayTwoFromPreview(WidgetTester tester) async {
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-player')), findsOneWidget);
  }

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  testWidgets(
    'an enrollment abandoned elsewhere refuses the start; the player says '
    'why and the workout can be discarded (English LTR)',
    (tester) async {
      final enrollment = await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);

      // Start offline, so the enrollment can change before the replay.
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await startDayTwoFromPreview(tester);
      expect(find.byKey(const Key('player-offline')), findsOneWidget);

      h.backend.abandonEnrollmentElsewhere(enrollment.enrollmentId);
      await tester.tap(find.text('Retry sync'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player-start-refused')), findsOneWidget);
      expect(
        find.textContaining('That enrollment is no longer active.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('player-offline')), findsNothing);

      await tester.tap(find.text('Discard this workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dialog-confirm')));
      await tester.pumpAndSettle();

      expect(location(), AzmRoutes.homePath);
      // SF2: no active enrollment now shows the suggested program.
      expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
      expect(h.store.isEmpty, isTrue);
      expect(h.container.read(activeWorkoutControllerProvider), isNull);
    },
  );

  testWidgets(
    'a session closed elsewhere lands on the summary saying so (Arabic RTL)',
    (tester) async {
      await h.enroll();
      await pumpApp(tester, locale: AzmLocales.arabic);
      await startDayTwoFromPreview(tester);
      final clientSessionId = h.workout!.clientSessionId;
      expect(h.workout!.session.startSynced, isTrue);

      h.backend.closeSessionElsewhere(
        clientSessionId,
        status: WorkoutSessionStatus.abandoned,
      );
      // The 60-second warm-up completes itself; its set log answers
      // SESSION_NOT_ACTIVE and the device converges to the server's record.
      await second(tester, 61);
      await tester.pumpAndSettle();

      expect(
        location(),
        '${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}',
      );
      expect(find.byKey(const Key('summary-closed-elsewhere')), findsOneWidget);
      expect(
        find.text(
          'أُغلق هذا التمرين من جهاز أو جلسة أخرى، والمعروض هو سجل الخادم.',
        ),
        findsOneWidget,
      );
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('workout-summary'))),
        ),
        TextDirection.rtl,
      );
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.abandoned);
      expect(workout.isSynced, isTrue);

      // SD3b's plan-progress card and result badge push the summary's own
      // action below the fold on the fixed test viewport, and it sits far
      // enough below that even a plain `find.byKey` existence check fails
      // (a sliver only keeps "onstage" elements near the current scroll
      // position — the same reason `ensureVisible` cannot locate it either)
      // — `scrollUntilVisible` scrolls incrementally instead, so it has to
      // run before the existence check, not after. Scoped to
      // `workout-summary`'s own `ListView`.
      await tester.scrollUntilVisible(
        find.byKey(const Key('summary-done')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // `scrollUntilVisible` only guarantees the target is "onstage" (within
      // the sliver's cache extent), which can still be a few pixels short of
      // the visible viewport; `ensureVisible` can now locate it and nudges
      // it fully into view.
      await tester.ensureVisible(find.byKey(const Key('summary-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('summary-done')), findsOneWidget);
      await tester.tap(find.byKey(const Key('summary-done')));
      await tester.pumpAndSettle();
      // PF2 (p112): Next opens History.
      expect(location(), AzmRoutes.historyAfterWorkoutLocation());
      expect(h.store.isEmpty, isTrue);
    },
  );
}
