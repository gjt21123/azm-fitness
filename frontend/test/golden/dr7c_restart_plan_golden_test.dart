import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR7c goldens at the 425 dp capture width (D-060 Q2), Arabic RTL and
/// English LTR: the compact dark ⋮ popup with «إعادة الخطة» first (PAR2
/// p042), the confirmation sheet at 100 % and 200 % text scale (RFC-0011
/// §F.6 copy), and the open-workout step (`SESSION_ACTIVE_EXISTS`). No PNG is
/// committed from Linux; the coordinator renders them on Windows.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<WorkoutHarness> pumpSchedule(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
    bool openWorkout = false,
  }) async {
    tester.view.physicalSize = const Size(1275, 2700);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final h = WorkoutHarness();
    addTearDown(h.dispose);
    h.container.read(localeControllerProvider.notifier).select(locale);
    final enrollment = await h.enroll();
    if (openWorkout) {
      await h.backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-000000000701',
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now(),
      );
    }
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    return h;
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('⋮ popup ($label, 425)', (tester) async {
      await pumpSchedule(tester, locale);
      await tester.tap(find.byKey(const Key('program-plan-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dr7c-restart-plan')), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/dr7c_menu_${label}_425.png'),
      );
    });

    for (final scale in <double>[1.0, 2.0]) {
      final scaleLabel = scale == 1.0 ? '100' : '200';
      testWidgets('confirm sheet ($label, $scaleLabel%, 425)', (tester) async {
        await pumpSchedule(tester, locale, textScale: scale);
        await tester.tap(find.byKey(const Key('program-plan-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dr7c-restart-plan')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('dr7c-restart-sheet')), findsOneWidget);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'goldens/dr7c_sheet_${label}_${scaleLabel}_425.png',
          ),
        );
      });
    }

    testWidgets('open workout ($label, 425)', (tester) async {
      await pumpSchedule(tester, locale, openWorkout: true);
      await tester.tap(find.byKey(const Key('program-plan-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dr7c-restart-plan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dr7c-restart-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dr7c-restart-blocked')), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/dr7c_blocked_${label}_425.png'),
      );
    });
  }
}
