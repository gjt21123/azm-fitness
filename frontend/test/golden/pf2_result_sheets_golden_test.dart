import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/progress/presentation/body_metric_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_health_connect_port.dart';
import '../support/golden_harness.dart';

/// PF2 (1.8.0 `p109`, `p110`): the result's BMI sheet — "BMI ?", the weight
/// (kg | lbs) and height (cm | ft) rulers, Cancel and Save — closed and with
/// the "?" explanation open, at 100 % and 200 % text in Arabic RTL and
/// English LTR. Rendered on Windows (flutter.yml golden policy); no PNG is
/// committed from the cloud session.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<void> pump(
    WidgetTester tester,
    Locale locale, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: healthConnectOverrides(
        port: FakeHealthConnectPort(),
        store: InMemoryHealthConnectStore(),
      ),
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: locale,
          theme: AzmTheme.light(locale: locale),
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () =>
                      showBmiSheet(context, today: DateTime(2026, 10, 29)),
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
  }

  for (final (locale, label) in <(Locale, String)>[
    (const Locale('ar'), 'ar'),
    (const Locale('en'), 'en'),
  ]) {
    for (final scale in <double>[1, 2]) {
      final percent = (scale * 100).round();
      testWidgets('BMI sheet at $percent % ($label)', (tester) async {
        await pump(tester, locale, scale: scale);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/pf2_bmi_sheet_${percent}_$label.png'),
        );
      });
    }

    testWidgets('BMI sheet with "?" open ($label)', (tester) async {
      await pump(tester, locale);
      await tester.tap(find.byKey(const Key('bmi-sheet-help')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/pf2_bmi_sheet_help_100_$label.png'),
      );
    });
  }
}
