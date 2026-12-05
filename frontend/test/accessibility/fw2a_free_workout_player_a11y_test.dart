import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/workout_test_harness.dart';

/// The S20 guidelines (tap targets, labelled tap targets, text contrast) on
/// the FW2a free preview and the summary of a free session, in both locales.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> boot(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String to) => h.container.read(routerProvider).go(to);

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('the free preview meets the guidelines ($label)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await boot(tester, locale);
      go(
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.fullBodyAReleaseId,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('the summary of a free session meets the guidelines '
        '($label)', (tester) async {
      final handle = tester.ensureSemantics();
      await boot(tester, locale);
      await h.controller.startFree(
        release: await h.release(FreeWorkoutFixtures.fullBodyAReleaseId),
        contentLocale: label,
      );
      await h.controller.logSet(durationSeconds: 60);
      await h.controller.abandon();
      await h.settle();
      go('${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}');
      await tester.pumpAndSettle();
      // RP3: the result page's actions sit below the hero, the stats and
      // the weight card; check the whole page as the user scrolls it.
      final more = find.byKey(const Key('summary-more-workouts'));
      await tester.scrollUntilVisible(
        more,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(more, findsOneWidget);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
      h.dispose();
    });
  }
}
