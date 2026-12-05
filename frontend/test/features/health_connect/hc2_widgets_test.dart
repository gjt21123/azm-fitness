import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/health_connect_triggers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:azm_app/features/health_connect/presentation/health_connect_widgets.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/presentation/body_metric_sheets.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart' as device;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_health_connect_port.dart';

/// HC2 criterion 12 (RFC-0006 A1 §C.2, §E.3, §F, §G): the new state lines,
/// the one-time card, the updated explanation sheet, the checkbox copy and
/// the weight sheet's "From Health Connect" line, in Arabic and English, at
/// 100 % and 200 %, with the reading order.
void main() {
  late FakeHealthConnectPort port;
  late InMemoryHealthConnectStore store;

  setUp(() {
    port = FakeHealthConnectPort();
    store = InMemoryHealthConnectStore();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// The switch on with [granted]; [asked] false is an HC1 user.
  void arrange(Set<String> granted, {bool asked = true}) {
    port.granted = Set<String>.of(granted);
    store.raw = encodeHealthConnectDocument(
      HealthConnectDocument(
        enabled: true,
        caloriesGranted: true,
        bodyAsked: asked,
      ),
    );
  }

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Locale locale,
    Widget child, {
    double textScale = 1,
    List<Override> extra = const <Override>[],
  }) async {
    final container = ProviderContainer(
      overrides: <Override>[
        ...healthConnectOverrides(port: port, store: store),
        ...extra,
      ],
    );
    addTearDown(container.dispose);
    await container.read(healthConnectControllerProvider.notifier).start();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          theme: AzmTheme.light(locale: locale),
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(body: ListView(children: <Widget>[child])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  String stateLine(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('health-connect-state'))).data!;

  const w = HealthConnectPermissions.readWeight;
  const ww = HealthConnectPermissions.writeWeight;
  const h = HealthConnectPermissions.readHeight;
  const hw = HealthConnectPermissions.writeHeight;
  final lines = <(Set<String>, String, String)>[
    (
      HealthConnectPermissions.workouts,
      'On · workouts only',
      'يعمل · التمارين فقط',
    ),
    (
      <String>{...HealthConnectPermissions.workouts, w, ww},
      'On · workouts and weight',
      'يعمل · التمارين والوزن',
    ),
    (
      <String>{...HealthConnectPermissions.workouts, hw},
      'On · workouts and height',
      'يعمل · التمارين والطول',
    ),
    (
      HealthConnectPermissions.all,
      'On · workouts, weight and height',
      'يعمل · التمارين والوزن والطول',
    ),
    // A weight read alone still shares weight (A1 §C.2: per direction).
    (
      <String>{...HealthConnectPermissions.workouts, w, h},
      'On · workouts, weight and height',
      'يعمل · التمارين والوزن والطول',
    ),
  ];

  for (final (locale, label) in <(Locale, String)>[
    (const Locale('ar'), 'ar'),
    (const Locale('en'), 'en'),
  ]) {
    group('HC2 ($label)', () {
      for (final (granted, en, ar) in lines) {
        testWidgets('the on line for ${granted.length} grants: $en', (
          tester,
        ) async {
          arrange(granted);
          await pump(tester, locale, const HealthConnectRow());
          expect(stateLine(tester), label == 'ar' ? ar : en);
        });
      }

      testWidgets('an HC1 user sees the one-time card in Settings only', (
        tester,
      ) async {
        arrange(HealthConnectPermissions.workouts, asked: false);
        await pump(
          tester,
          locale,
          const Column(
            children: <Widget>[
              HealthConnectRow(),
              HealthConnectRow(offersBodyCard: false, key: Key('result-row')),
            ],
          ),
        );
        expect(
          find.byKey(const Key('health-connect-body-card')),
          findsOneWidget,
        );
        expect(
          find.text(
            label == 'ar'
                ? 'مزامنة الوزن والطول؟'
                : 'Sync weight and height too?',
          ),
          findsOneWidget,
        );
        expect(port.requestCount, 0, reason: 'never a prompt by itself');
        expect(
          Directionality.of(
            tester.element(find.byKey(const Key('health-connect-body-card'))),
          ),
          label == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
      });

      testWidgets('"Allow weight and height" asks for the four, then the card '
          'goes', (tester) async {
        arrange(HealthConnectPermissions.workouts, asked: false);
        await pump(tester, locale, const HealthConnectRow());
        await tester.tap(find.byKey(const Key('health-connect-body-allow')));
        await tester.pumpAndSettle();
        expect(port.lastRequested, HealthConnectPermissions.body);
        expect(find.byKey(const Key('health-connect-body-card')), findsNothing);
        expect(
          stateLine(tester),
          label == 'ar'
              ? 'يعمل · التمارين والوزن والطول'
              : 'On · workouts, weight and height',
        );
      });

      testWidgets('"Not now" hides the card for good', (tester) async {
        arrange(HealthConnectPermissions.workouts, asked: false);
        await pump(tester, locale, const HealthConnectRow());
        await tester.tap(find.byKey(const Key('health-connect-body-not-now')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('health-connect-body-card')), findsNothing);
        expect(port.requestCount, 0);
        expect(store.document.bodyAsked, isTrue);
      });

      testWidgets('the card fits at 200 %', (tester) async {
        arrange(HealthConnectPermissions.workouts, asked: false);
        await pump(tester, locale, const HealthConnectRow(), textScale: 2);
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('health-connect-body-card')),
          findsOneWidget,
        );
      });

      testWidgets('reading order: title, body, then the two actions', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        arrange(HealthConnectPermissions.workouts, asked: false);
        await pump(tester, locale, const HealthConnectRow());
        final l10n = lookupAppL10n(locale);
        final order = <String>[
          l10n.hc2AllowBodyCardTitle,
          l10n.hc2AllowBodyCardBody,
          l10n.hc2AllowBodyCardAllow,
          l10n.hc2AllowBodyCardNotNow,
        ];
        final tops = <double>[
          for (final text in order) tester.getRect(find.text(text)).top,
        ];
        expect(tops[0], lessThan(tops[1]));
        expect(tops[1], lessThan(tops[2]));
        expect(
          tester.getSemantics(find.text(l10n.hc2AllowBodyCardTitle)),
          matchesSemantics(isHeader: true, label: l10n.hc2AllowBodyCardTitle),
        );
        expect(
          tester.getSemantics(
            find.byKey(const Key('health-connect-body-allow')),
          ),
          matchesSemantics(
            isButton: true,
            isEnabled: true,
            hasEnabledState: true,
            isFocusable: true,
            hasTapAction: true,
            hasFocusAction: true,
            label: l10n.hc2AllowBodyCardAllow,
          ),
        );
        handle.dispose();
      });

      for (final account in <bool>[false, true]) {
        testWidgets('the explanation says what is read '
            '(${account ? 'account' : 'guest'})', (tester) async {
          await pump(
            tester,
            locale,
            const HealthConnectExplanationSheet(),
            extra: <Override>[
              bodyMetricsAccessProvider.overrideWithValue(
                account ? BodyMetricsAccess.server : BodyMetricsAccess.device,
              ),
            ],
          );
          final l10n = lookupAppL10n(locale);
          expect(find.text(l10n.hc2ExplainBody), findsOneWidget);
          expect(find.text(l10n.healthConnectExplainBody), findsNothing);
          expect(
            find.byKey(const Key('health-connect-server-note')),
            account ? findsOneWidget : findsNothing,
          );
        });
      }

      testWidgets('the checkbox names four types; Restart progress keeps '
          'workouts only', (tester) async {
        await pump(
          tester,
          locale,
          Column(
            children: <Widget>[
              HealthConnectRemovalCheckbox.visible(
                value: false,
                onChanged: (_) {},
              ),
              HealthConnectRemovalCheckbox.visible(
                key: const Key('workouts-only'),
                value: false,
                onChanged: (_) {},
                workoutsOnly: true,
              ),
            ],
          ),
        );
        final l10n = lookupAppL10n(locale);
        expect(find.text(l10n.hc2RemoveCheckboxAll), findsOneWidget);
        expect(find.text(l10n.healthConnectRemoveCheckbox), findsOneWidget);
      });

      testWidgets('the weight sheet marks an imported day', (tester) async {
        final today = DateTime.now();
        arrange(HealthConnectPermissions.all);
        store.raw = encodeHealthConnectDocument(
          store.document.withImport(
            healthConnectLocalDate(today),
            HealthConnectBodyType.weight,
            'rec-1',
          ),
        );
        await pump(
          tester,
          locale,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showWeightLogSheet(context, today: today),
              child: const Text('open'),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('weight-log-from-health-connect')),
          findsOneWidget,
        );
        expect(
          find.text(lookupAppL10n(locale).hc2FromHealthConnect),
          findsOneWidget,
        );
      });

      testWidgets('a day not imported has no line', (tester) async {
        arrange(HealthConnectPermissions.all);
        await pump(
          tester,
          locale,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showWeightLogSheet(context, today: DateTime.now()),
              child: const Text('open'),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('weight-log-from-health-connect')),
          findsNothing,
        );
      });
    });
  }

  group('the HC2 triggers', () {
    final triggers = Provider<void>(watchHealthConnectTriggers);

    test('a typed save reaches Health Connect; the Report asks for an '
        'import', () async {
      arrange(HealthConnectPermissions.all);
      final container = ProviderContainer(
        overrides: healthConnectOverrides(port: port, store: store),
      );
      addTearDown(container.dispose);
      container.read(triggers);
      await container.read(healthConnectControllerProvider.notifier).start();
      final now = hcTestNow;
      final local = now.toLocal();
      container
          .read(bodyMetricsHooksProvider)
          .saved(
            BodyMetricSave(
              kind: BodyMetricKind.weight,
              day: DateTime(local.year, local.month, local.day),
              value: 70.25,
              savedAt: now,
            ),
          );
      await container.read(healthConnectControllerProvider.notifier).refresh();
      expect(port.bodyRecords.values.single.value, 70.25);

      final before = port.changesCount;
      container.read(bodyMetricsHooksProvider).requestImport();
      await container.read(healthConnectControllerProvider.notifier).refresh();
      // The resume read always runs; the Report one was throttled.
      expect(port.changesCount, before + 2);
    });

    test('a guest: a new device weight or height is a save; an unchanged '
        'one is not', () {
      final at = DateTime.utc(2026, 10, 29, 6);
      final previous = device.BodyMetrics(
        weightKg: 70,
        heightCm: 170,
        weightRecordedAt: at,
      );
      expect(deviceBodyMetricSaves(previous, previous, at), isEmpty);
      final next = previous
          .withWeight(71, at.add(const Duration(hours: 1)))
          .withHeight(171);
      final saves = deviceBodyMetricSaves(previous, next, at);
      expect(saves.map((s) => s.kind), <BodyMetricKind>[
        BodyMetricKind.weight,
        BodyMetricKind.height,
      ]);
      expect(saves.first.savedAt, at.add(const Duration(hours: 1)));
      expect(saves.last.value, 171);
    });
  });

  test('the flag off: no import sink is touched', () async {
    final container = ProviderContainer(
      overrides: healthConnectOverrides(port: port, store: store, flag: false),
    );
    addTearDown(container.dispose);
    await container.read(healthConnectControllerProvider.notifier).start();
    expect(port.readCount, 0);
    expect(container.read(appConfigProvider).healthConnectEnabled, isFalse);
    expect(RendererBinding.instance, isNotNull);
  });
}
