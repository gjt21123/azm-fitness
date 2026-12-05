import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// FB2b goldens, Arabic RTL and English LTR at 100 % and 200 % text scale:
/// RFC-0004 §D.3 (functional wireframe, D-038) — the schedule's "Adjust plan
/// difficulty" entry with "Undo last change", the sheet at +1 (one harder
/// step disabled), and the before/after preview.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<WorkoutHarness> pumpSchedule(
    WidgetTester tester,
    Locale locale,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final h = WorkoutHarness();
    addTearDown(h.dispose);
    h.container.read(localeControllerProvider.notifier).select(locale);
    final enrollment = await h.enroll();
    await h.backend.adjustProgramDifficulty(
      clientAdjustmentId: 'golden',
      enrollmentId: enrollment.enrollmentId,
      level: 1,
      source: AdjustmentSource.userChoice,
    );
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

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';
    for (final locale in AzmLocales.supported) {
      final label = locale.languageCode;

      testWidgets('schedule entry and sheet ($label, $scaleLabel%)', (
        tester,
      ) async {
        await pumpSchedule(tester, locale, scale);
        // D-063: Plan controls owns difficulty/current value and eligible undo;
        // selecting difficulty opens the existing five-step picker.
        await tester.tap(find.byKey(const Key('schedule-plan-controls')));
        await tester.pumpAndSettle();
        final entry = find.byKey(const Key('adjust-plan-entry'));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/fb2b_entry_${label}_$scaleLabel.png'),
        );
        await tester.tap(entry);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/fb2b_sheet_${label}_$scaleLabel.png'),
        );
      });

      testWidgets('before/after preview ($label, $scaleLabel%)', (
        tester,
      ) async {
        await pumpSchedule(tester, locale, scale);
        await tester.tap(find.byKey(const Key('schedule-plan-controls')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('adjust-plan-entry')));
        await tester.pumpAndSettle();
        final option = find.byKey(const Key('adjust-option-1'));
        await tester.scrollUntilVisible(
          option,
          100,
          scrollable: find.descendant(
            of: find.byKey(const Key('adjust-plan-sheet')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('adjust-done')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/fb2b_preview_${label}_$scaleLabel.png'),
        );
      });
    }
  }
}
