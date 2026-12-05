import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:azm_app/features/health_connect/presentation/health_connect_widgets.dart';
import 'package:azm_app/features/progress/presentation/body_metric_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_health_connect_port.dart';
import '../support/golden_harness.dart';

/// HC2 (RFC-0006 A1 §C.2, §E.3, §G, D-057): the one-time "Sync weight and
/// height too?" card under the Settings row, a partial-share state line and
/// the weight sheet's "From Health Connect" line, at 100 % and 200 % text in
/// Arabic RTL and English LTR. AZM's own layout (1.8.x has no such card; its
/// sync is silent, B.9). Rendered on Windows (flutter.yml golden policy).
void main() {
  setUpAll(loadAzmGoldenFonts);

  late FakeHealthConnectPort port;
  late InMemoryHealthConnectStore store;

  setUp(() {
    port = FakeHealthConnectPort();
    store = InMemoryHealthConnectStore();
  });

  Future<void> pump(
    WidgetTester tester,
    Locale locale,
    Widget home, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: healthConnectOverrides(port: port, store: store),
    );
    addTearDown(container.dispose);
    await container.read(healthConnectControllerProvider.notifier).start();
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
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (locale, label) in <(Locale, String)>[
    (const Locale('ar'), 'ar'),
    (const Locale('en'), 'en'),
  ]) {
    for (final scale in <double>[1, 2]) {
      final percent = (scale * 100).round();
      testWidgets('one-time body card at $percent % ($label)', (tester) async {
        port.granted = Set<String>.of(HealthConnectPermissions.workouts);
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(enabled: true, caloriesGranted: true),
        );
        await pump(
          tester,
          locale,
          const Scaffold(
            body: SingleChildScrollView(child: HealthConnectRow()),
          ),
          scale: scale,
        );
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/hc2_row_body_card_${percent}_$label.png'),
        );
      });
    }

    testWidgets('on · workouts and weight ($label)', (tester) async {
      port.granted = <String>{
        ...HealthConnectPermissions.workouts,
        HealthConnectPermissions.readWeight,
        HealthConnectPermissions.writeWeight,
      };
      store.raw = encodeHealthConnectDocument(
        HealthConnectDocument(
          enabled: true,
          caloriesGranted: true,
          bodyAsked: true,
        ),
      );
      await pump(
        tester,
        locale,
        const Scaffold(body: Column(children: <Widget>[HealthConnectRow()])),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hc2_row_workouts_weight_100_$label.png'),
      );
    });

    testWidgets('weight sheet, a day from Health Connect ($label)', (
      tester,
    ) async {
      final today = DateTime(2026, 10, 29);
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      store.raw = encodeHealthConnectDocument(
        HealthConnectDocument(
          enabled: true,
          caloriesGranted: true,
          bodyAsked: true,
        ).withImport(
          healthConnectLocalDate(today),
          HealthConnectBodyType.weight,
          'rec-1',
        ),
      );
      await pump(
        tester,
        locale,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    showWeightLogSheet(context, today: today, initialKg: 80.4),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hc2_weight_sheet_imported_$label.png'),
      );
    });
  }
}
