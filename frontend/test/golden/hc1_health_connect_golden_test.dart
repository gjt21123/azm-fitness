import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:azm_app/features/health_connect/presentation/health_connect_widgets.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_health_connect_port.dart';
import '../support/golden_harness.dart';
import '../support/reminder_test_support.dart';

/// HC1 (RFC-0006 §G, D-047): "Sync to Health Connect" beside 1.8.0 `p117`
/// (the private design captures, the
/// row with the white tile and the switch), every §G.2 state at 100 % and
/// 200 % text, and the explanation and Disconnect sheets, in Arabic RTL and
/// English LTR. Rendered on Windows (flutter.yml golden policy).
void main() {
  setUpAll(loadAzmGoldenFonts);

  late FakeHealthConnectPort port;
  late InMemoryHealthConnectStore store;

  setUp(() {
    port = FakeHealthConnectPort();
    store = InMemoryHealthConnectStore();
  });

  HealthConnectEntry pending(String id) => HealthConnectEntry(
    clientSessionId: id,
    startedAt: DateTime.utc(2026, 10, 23, 14),
    finishedAt: DateTime.utc(2026, 10, 23, 14, 30),
    activeSeconds: 1500,
    title: 'W',
    queuedAt: hcTestNow,
  );

  void arrange(HealthConnectRowState row) {
    final all = Set<String>.of(HealthConnectPermissions.all);
    HealthConnectDocument? document;
    switch (row) {
      case HealthConnectRowState.hidden:
      case HealthConnectRowState.loading:
      case HealthConnectRowState.off:
        break;
      case HealthConnectRowState.installOrUpdate:
        port.availabilityValue = HealthConnectAvailability.updateRequired;
      case HealthConnectRowState.on:
        port.granted = all;
        document = HealthConnectDocument(enabled: true, caloriesGranted: true);
      case HealthConnectRowState.onWithoutCalories:
        port.granted = <String>{HealthConnectPermissions.exercise};
        // HC2's one-time body card answered: it has its own goldens.
        document = HealthConnectDocument(enabled: true, bodyAsked: true);
      case HealthConnectRowState.pending:
        port
          ..granted = all
          ..writeFailures.add(HealthConnectFailureKind.transient);
        document = HealthConnectDocument(
          enabled: true,
          caloriesGranted: true,
          outbox: <HealthConnectEntry>[pending('a'), pending('b')],
        );
      case HealthConnectRowState.revoked:
        document = HealthConnectDocument(enabled: true, caloriesGranted: true);
      case HealthConnectRowState.cancelledTwice:
        document = HealthConnectDocument(cancelCount: 2);
      case HealthConnectRowState.writeFailed:
        port.granted = all;
        document = HealthConnectDocument(
          enabled: true,
          caloriesGranted: true,
          failedNotice: true,
        );
    }
    if (document != null) store.raw = encodeHealthConnectDocument(document);
  }

  for (final (locale, label) in <(Locale, String)>[
    (const Locale('ar'), 'ar'),
    (const Locale('en'), 'en'),
  ]) {
    for (final row in HealthConnectRowState.values.where(
      (r) => r != HealthConnectRowState.hidden,
    )) {
      for (final scale in <double>[1, 2]) {
        final percent = (scale * 100).round();
        testWidgets('row ${row.name} at $percent % ($label)', (tester) async {
          arrange(row);
          tester.view.physicalSize = const Size(1080, 2000);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          final container = ProviderContainer(
            overrides: healthConnectOverrides(port: port, store: store),
          );
          addTearDown(container.dispose);
          if (row != HealthConnectRowState.loading) {
            await container
                .read(healthConnectControllerProvider.notifier)
                .start();
          }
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
                home: const Scaffold(
                  body: Column(children: <Widget>[HealthConnectRow()]),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              'goldens/hc1_row_${row.name}_${percent}_$label.png',
            ),
          );
        });
      }
    }

    ProviderContainer appContainer() {
      final c = ProviderContainer(
        overrides: <Override>[
          ...healthConnectOverrides(port: port, store: store),
          mockBackendProvider.overrideWithValue(MockBackend()),
          deviceProfileStoreProvider.overrideWithValue(
            InMemoryDeviceProfileStore(),
          ),
          workoutSettingsStoreProvider.overrideWithValue(
            InMemoryWorkoutSettingsStore(),
          ),
          voiceCoachProvider.overrideWithValue(RecordingVoiceCoach()),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          ...reminderOverrides(
            store: InMemoryReminderStore(),
            scheduler: FakeReminderScheduler(enabled: true),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.read(localeControllerProvider.notifier).select(locale);
      return c;
    }

    Future<void> pumpSettings(WidgetTester tester, ProviderContainer c) async {
      tester.view.physicalSize = const Size(1264, 2736);
      tester.view.devicePixelRatio = 476 / 160;
      addTearDown(tester.view.reset);
      await c.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      c.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
    }

    testWidgets('settings tab with the row, p117 ($label)', (tester) async {
      final c = appContainer();
      await pumpSettings(tester, c);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hc1_settings_$label.png'),
      );
    });

    testWidgets('explanation sheet ($label)', (tester) async {
      final c = appContainer();
      await pumpSettings(tester, c);
      await tester.tap(find.byKey(const Key('health-connect-switch')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hc1_explanation_$label.png'),
      );
    });

    testWidgets('Disconnect sheet ($label)', (tester) async {
      arrange(HealthConnectRowState.on);
      final c = appContainer();
      await pumpSettings(tester, c);
      await tester.tap(find.byKey(const Key('health-connect-switch')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hc1_disconnect_$label.png'),
      );
    });
  }
}
