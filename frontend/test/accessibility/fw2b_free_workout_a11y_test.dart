import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/discover_test_helpers.dart';
import '../support/workout_test_harness.dart';

/// The S20 guidelines (tap targets, labelled tap targets, text contrast in
/// light and dark) on the FW2b free-workout list, in both locales.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> openList(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}');
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('the free-workout list meets tap-target and label '
        'guidelines ($label)', (tester) async {
      final handle = tester.ensureSemantics();
      await openList(tester, locale);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('the free-workout list meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await openList(tester, AzmLocales.english);
    await h.container
        .read(themeModeControllerProvider.notifier)
        .select(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('the Discover entry meets the guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await openList(tester, AzmLocales.english);
    h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    await scrollDiscoverTo(
      tester,
      find.byKey(const Key('free-workouts-entry')),
    );
    expect(find.byKey(const Key('free-workouts-entry')), findsOneWidget);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
