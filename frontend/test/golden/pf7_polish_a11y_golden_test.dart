import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/presentation/body_metric_sheets.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// PF7: one 200 % golden per overflow fixed. PF2-F02, the programme-day
/// preview on a 363 dp phone (1080 × 1920 px at 476 dpi); PF2-F03, the
/// weight and height ruler sheets (the BMI sheet's 200 % golden is PF2's
/// `pf2_bmi_sheet_200_*`). Arabic RTL and English LTR. Rendered on Windows
/// (`flutter.yml` golden policy); no PNG is committed from the cloud.
void main() {
  setUpAll(loadAzmGoldenFonts);

  for (final locale in <Locale>[AzmLocales.arabic, AzmLocales.english]) {
    final l = locale.languageCode;

    testWidgets('PF2-F02: programme-day preview at 200 % on 363 dp ($l)', (
      tester,
    ) async {
      final h = WorkoutHarness();
      addTearDown(h.dispose);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 476 / 160;
      addTearDown(tester.view.reset);
      h.container.read(localeControllerProvider.notifier).select(locale);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await h.enroll();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AzmApp),
        matchesGoldenFile('goldens/pf7_preview_363_${l}_200.png'),
      );
    });

    for (final (name, sheet) in <(String, Future<void> Function(BuildContext))>[
      (
        'weight',
        (context) => showWeightLogSheet(context, today: DateTime(2026, 10, 29)),
      ),
      ('height', (context) => showHeightSheet(context)),
    ]) {
      testWidgets('PF2-F03: $name sheet at 200 % ($l)', (tester) async {
        tester.view.physicalSize = const Size(1080, 2340);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: locale,
              theme: AzmTheme.light(locale: locale),
              localizationsDelegates: AppL10n.localizationsDelegates,
              supportedLocales: AppL10n.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () => sheet(context),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/pf7_${name}_sheet_${l}_200.png'),
        );
      });
    }
  }
}
