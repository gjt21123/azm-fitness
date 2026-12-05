import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/ids/client_ids.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// S20: `player-conflict` and `summary-conflict` (`_SyncBanner`/
/// `_SummarySyncStatus`, the `SESSION_ACTIVE_EXISTS` rows) had **no** test at
/// any level before this file — not a widget test, not a golden, only the
/// application-layer `s15_recovery_test.dart` exercised
/// `conflictingClientSessionId` itself, never the screen that renders it.
/// The S18 handoff's briefing to S20 described these as "covered by golden
/// and widget tests, just not on a device"; that was not accurate for these
/// two states specifically, found while scoping the device pass these two
/// keys were named for.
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

  Future<void> openPreview(WidgetTester tester, String dayId) async {
    h.container.read(routerProvider).go(workoutPreviewLocation(dayId));
    await tester.pumpAndSettle();
  }

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  testWidgets(
    'a session another device already holds surfaces as player-conflict on retry (English LTR)',
    (tester) async {
      final enrollment = await h.enroll();
      await pumpApp(tester, locale: AzmLocales.english);

      // Start fully offline, so the local plan runs ahead of any sync.
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await openPreview(tester, Fixture.dayTwo);
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-offline')), findsOneWidget);

      // Another device starts this same enrollment while this one is
      // offline — the exact scenario `SESSION_ACTIVE_EXISTS` exists for.
      final other = ClientIds.newId();
      await h.backend.startWorkout(
        clientSessionId: other,
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now(),
      );

      await tester.tap(find.text('Retry sync'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player-conflict')), findsOneWidget);
      expect(
        find.text(
          'Another workout is still open on the server. End it to continue syncing this one.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('player-offline')), findsNothing);

      await tester.tap(find.text('End the other workout and continue'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player-conflict')), findsNothing);
      expect(h.workout!.conflictingClientSessionId, isNull);
      expect(h.workout!.session.startSynced, isTrue);
      h.dispose();
    },
  );

  testWidgets(
    'a workout completed fully offline surfaces the same conflict as summary-conflict on retry (Arabic RTL)',
    (tester) async {
      final enrollment = await h.enroll();
      await pumpApp(tester, locale: AzmLocales.arabic);

      // Day one's single timed warm-up completes the whole session by
      // itself; forcing `startWorkout` to fail twice (the initial tap, then
      // the flush the auto-completion triggers) keeps the session's own
      // start unsynced all the way to the summary screen, which is the only
      // way `_SummarySyncStatus` can ever reach its conflict branch (it is
      // set solely by the start-replay step of `_flushOnce`).
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await openPreview(tester, Fixture.dayOne);
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-offline')), findsOneWidget);

      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await second(tester, 60);
      await tester.pumpAndSettle();

      expect(
        h.container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .toString(),
        '${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}',
      );
      expect(find.byKey(const Key('summary-sync-failed')), findsOneWidget);

      final other = ClientIds.newId();
      await h.backend.startWorkout(
        clientSessionId: other,
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        startedAt: h.clock.now(),
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('summary-retry')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.byKey(const Key('summary-retry')));
      await tester.pumpAndSettle();

      // FB2a: "How did that feel?" sits between the sync line and the
      // actions, so the sync line is scrolled back into view.
      await tester.scrollUntilVisible(
        find.byKey(const Key('summary-conflict')),
        -200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(const Key('summary-conflict')), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('workout-summary'))),
        ),
        TextDirection.rtl,
      );
      h.dispose();
    },
  );
}
