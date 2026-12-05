import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SR1 (WKO-11) through the real router and the contract mocks: the player
/// opens on "get ready", names the first exercise, counts down, can be cut
/// short with "Start now", and hands over to the set at zero — in English
/// LTR and Arabic RTL.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness(getReadySeconds: 10));
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    await h.enroll();
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> startDayTwo(WidgetTester tester) async {
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
  }

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  String countdown(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const Key('player-get-ready-seconds')))
      .data!;

  testWidgets('the player opens on "get ready" and counts into the set '
      '(English LTR)', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, AzmLocales.english);
    await startDayTwo(tester);

    expect(
      h.container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString(),
      workoutPlayerLocation,
    );
    expect(find.byKey(const Key('player-get-ready')), findsOneWidget);
    // RP3 (d031): the reference's title and the exercise in capitals.
    expect(find.text('READY TO GO!'), findsOneWidget);
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    expect(countdown(tester), '10');
    expect(find.byKey(const Key('player-work')), findsNothing);
    expect(find.byKey(const Key('player-log-set')), findsNothing);
    expect(
      find.bySemanticsLabel(
        'Ready to go. Bodyweight squat starts in 10 seconds',
      ),
      findsOneWidget,
    );

    await second(tester, 3);
    expect(countdown(tester), '7');
    expect(h.workout!.activeSeconds, 0, reason: 'no active time');

    await second(tester, 7);
    expect(find.byKey(const Key('player-get-ready')), findsNothing);
    expect(find.byKey(const Key('player-work')), findsOneWidget);
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget, reason: 'the set starts full');
    h.dispose();
    semantics.dispose();
  });

  testWidgets('"Start now" skips the rest of the countdown', (tester) async {
    await pumpApp(tester, AzmLocales.english);
    await startDayTwo(tester);
    await second(tester, 2);

    final startNow = find.byKey(const Key('player-start-now'));
    await tester.scrollUntilVisible(
      startNow,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-player')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(startNow);
    await tester.pumpAndSettle();
    await tester.tap(startNow);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-get-ready')), findsNothing);
    expect(find.byKey(const Key('player-work')), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    h.dispose();
  });

  testWidgets('"get ready" in Arabic RTL', (tester) async {
    await pumpApp(tester, AzmLocales.arabic);
    await startDayTwo(tester);

    final card = find.byKey(const Key('player-get-ready'));
    expect(card, findsOneWidget);
    expect(Directionality.of(tester.element(card)), TextDirection.rtl);
    expect(find.text('جاهز للانطلاق'), findsOneWidget);
    expect(find.text('سكوات بوزن الجسم'), findsOneWidget);
    expect(find.byTooltip('ابدأ الآن'), findsOneWidget);
    expect(find.text('READY TO GO!'), findsNothing);
    h.dispose();
  });

  testWidgets('Back pauses the countdown; continuing restarts it (RP3: the '
      'reference has no pause on get ready, F13)', (tester) async {
    await pumpApp(tester, AzmLocales.english);
    await startDayTwo(tester);
    await second(tester, 4);
    expect(countdown(tester), '6');

    // DR5 (p094): get ready has no back disc; the system Back asks.
    expect(find.byKey(const Key('player-abandon')), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.paused);
    // RP3b (p102): the light overlay; its Continue resumes.
    expect(find.byKey(const Key('quit-overlay')), findsOneWidget);

    await tester.tap(find.byKey(const Key('quit-continue')));
    await tester.pumpAndSettle();
    expect(countdown(tester), '10');
    expect(find.byType(WorkoutPlayerScreen), findsOneWidget);
    h.dispose();
  });
}
