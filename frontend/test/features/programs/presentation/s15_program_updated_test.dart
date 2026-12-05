import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// S14-D06 on the screens: a program release retired after enrollment keeps
/// serving it, so Home and the schedule say the program was updated, the
/// day stays startable, and the catalog no longer lists the old release. The
/// user is never asked to re-enroll.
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

  testWidgets('a retired pinned release is announced, not re-enrolled', (
    tester,
  ) async {
    await h.enroll();
    h.backend.retireProgramRelease(MockBackend.knownProgramReleaseId);
    await pumpApp(tester, locale: AzmLocales.arabic);

    // UI-04: the notice sits above today's workout, which stays startable.
    expect(find.byKey(const Key('home-program-updated')), findsOneWidget);
    expect(find.text('تم تحديث البرنامج'), findsOneWidget);
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    expect(find.byKey(const Key('home-no-enrollment')), findsNothing);

    // UI-09: the schedule carries the same notice and every day.
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('schedule-program-updated')), findsOneWidget);
    // RP2: the notice and the hero push the week below an 800 × 600 view.
    await tester.scrollUntilVisible(
      find.byKey(Key('schedule-day-${Fixture.dayOne}')),
      100,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('program-schedule')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(Key('schedule-day-${Fixture.dayOne}')), findsOneWidget);
    expect(find.byKey(Key('schedule-day-${Fixture.dayTwo}')), findsOneWidget);
    // RP2 (d102): leave sits in the plan's ⋮ menu.
    await tester.tap(find.byKey(const Key('schedule-plan-controls')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('schedule-leave')), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    // Same strings in English; the retired release is gone from the catalog
    // but its detail stays reachable through the enrollment.
    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await tester.pumpAndSettle();
    expect(find.text('Program updated'), findsOneWidget);
    h.container.read(routerProvider).go(AzmRoutes.programsPath);
    await tester.pumpAndSettle();
    // PF4 (p129): English card titles are in capitals.
    expect(find.text('STRENGTH PLUS'), findsOneWidget);
    expect(find.text('HOME START'), findsNothing);
    h.container
        .read(routerProvider)
        .go(programDetailLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('program-continue')), findsOneWidget);
    expect(find.byKey(const Key('program-enroll')), findsNothing);
  });
}
