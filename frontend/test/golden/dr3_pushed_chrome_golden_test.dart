import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR3 goldens (PARITY-AUDIT-2 X6), Arabic RTL and English LTR at 100 %:
/// the programme map with its collapsed white, titled toolbar and the
/// floating Go pill (p040; a state PAR2 found no golden for), and History
/// reached from the Report, with no bottom bar and no Done pill (p072).
void main() {
  setUpAll(loadAzmGoldenFonts);

  // A fixed instant: History's calendar reads `nowProvider` for its month,
  // so the shot does not drift with the day the suite runs.
  final now = DateTime.utc(2026, 10, 21, 9);

  late WorkoutHarness h;

  setUp(
    () => h = WorkoutHarness(
      backend: MockBackend(clock: () => now),
      overrides: <Override>[nowProvider.overrideWithValue(now)],
    ),
  );
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    // A 360 × 400 dp window, so the mock's small plan scrolls past its hero.
    tester.view.physicalSize = const Size(1080, 1200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    testWidgets('DR3 collapsed plan toolbar ($l)', (tester) async {
      await pumpApp(tester, locale);
      go(programDetailLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('program-detail')),
        const Offset(0, -1500),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-toolbar-title')), findsOneWidget);
      await expectLater(
        find.byType(AzmApp),
        matchesGoldenFile('goldens/dr3_plan_collapsed_${l}_100.png'),
      );
    });

    testWidgets('DR3 History from the Report ($l)', (tester) async {
      await pumpApp(tester, locale);
      go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      await expectLater(
        find.byType(AzmApp),
        matchesGoldenFile('goldens/dr3_history_pushed_${l}_100.png'),
      );
    });
  }
}
