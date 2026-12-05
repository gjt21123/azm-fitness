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
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_health_connect_port.dart';
import '../../support/reminder_test_support.dart';

/// HC1 criteria 8 and 10 (RFC-0006 §F, §G): every row state in Arabic and
/// English, the explanation and Disconnect sheets, the Settings and result
/// placement, the flag, and the §F.2 checkbox in SET-12, SET-10 and the
/// health-notice withdrawal.
void main() {
  late FakeHealthConnectPort port;
  late InMemoryHealthConnectStore store;

  setUp(() {
    port = FakeHealthConnectPort();
    store = InMemoryHealthConnectStore();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  HealthConnectEntry pending(String id) => HealthConnectEntry(
    clientSessionId: id,
    startedAt: DateTime.utc(2026, 10, 23, 14),
    finishedAt: DateTime.utc(2026, 10, 23, 14, 30),
    activeSeconds: 1500,
    title: 'W',
    queuedAt: hcTestNow,
  );

  /// Puts the fake and the store in the shape of [row].
  void arrange(HealthConnectRowState row) {
    final all = Set<String>.of(HealthConnectPermissions.all);
    switch (row) {
      case HealthConnectRowState.hidden:
        port.availabilityValue = HealthConnectAvailability.unavailable;
      case HealthConnectRowState.loading:
        break;
      case HealthConnectRowState.installOrUpdate:
        port.availabilityValue = HealthConnectAvailability.updateRequired;
      case HealthConnectRowState.off:
        break;
      case HealthConnectRowState.on:
        port.granted = all;
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(enabled: true, caloriesGranted: true),
        );
      case HealthConnectRowState.onWithoutCalories:
        port.granted = <String>{HealthConnectPermissions.exercise};
        // The HC2 one-time body card is answered here; its own tests are in
        // hc2_widgets_test.dart.
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(enabled: true, bodyAsked: true),
        );
      case HealthConnectRowState.pending:
        port
          ..granted = all
          ..writeFailures.addAll(<HealthConnectFailureKind>[
            HealthConnectFailureKind.transient,
          ]);
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(
            enabled: true,
            caloriesGranted: true,
            outbox: <HealthConnectEntry>[pending('a'), pending('b')],
          ),
        );
      case HealthConnectRowState.revoked:
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(enabled: true, caloriesGranted: true),
        );
      case HealthConnectRowState.cancelledTwice:
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(cancelCount: 2),
        );
      case HealthConnectRowState.writeFailed:
        port.granted = all;
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(
            enabled: true,
            caloriesGranted: true,
            failedNotice: true,
          ),
        );
    }
  }

  Future<ProviderContainer> pumpRow(
    WidgetTester tester,
    Locale locale, {
    bool flag = true,
    bool start = true,
    double textScale = 1,
  }) async {
    final container = ProviderContainer(
      overrides: healthConnectOverrides(port: port, store: store, flag: flag),
    );
    addTearDown(container.dispose);
    if (start) {
      await container.read(healthConnectControllerProvider.notifier).start();
    }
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
          home: const Scaffold(
            body: Column(children: <Widget>[HealthConnectRow()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Switch theSwitch(WidgetTester tester) =>
      tester.widget<Switch>(find.byKey(const Key('health-connect-switch')));

  final expectations =
      <
        HealthConnectRowState,
        ({bool on, String? en, String? ar, String? action})
      >{
        HealthConnectRowState.installOrUpdate: (
          on: false,
          en: 'Install or update Health Connect',
          ar: 'تثبيت Health Connect أو تحديثه',
          action: 'health-connect-install',
        ),
        HealthConnectRowState.off: (
          on: false,
          en: 'Save finished workouts to Health Connect',
          ar: 'حفظ التمارين المكتملة في Health Connect',
          action: null,
        ),
        // HC2 (RFC-0006 A1 §C.2): the on line says what is shared; the
        // fake grants all six.
        HealthConnectRowState.on: (
          on: true,
          en: 'On · workouts, weight and height',
          ar: 'يعمل · التمارين والوزن والطول',
          action: null,
        ),
        HealthConnectRowState.onWithoutCalories: (
          on: true,
          en: 'On · calories not shared',
          ar: 'مفعّلة · دون مشاركة السعرات',
          action: 'health-connect-manage',
        ),
        HealthConnectRowState.pending: (
          on: true,
          en: '2 workouts waiting to be saved',
          ar: 'تمرينان بانتظار الحفظ',
          action: null,
        ),
        HealthConnectRowState.revoked: (
          on: false,
          en: 'Health Connect access was turned off',
          ar: 'أُوقف وصول عزم إلى Health Connect',
          action: 'health-connect-open',
        ),
        HealthConnectRowState.cancelledTwice: (
          on: false,
          en: 'Save finished workouts to Health Connect',
          ar: 'حفظ التمارين المكتملة في Health Connect',
          action: 'health-connect-insufficient',
        ),
        HealthConnectRowState.writeFailed: (
          on: true,
          en: "A workout couldn't be saved to Health Connect",
          ar: 'تعذّر حفظ أحد التمارين في Health Connect',
          action: 'health-connect-dismiss',
        ),
      };

  for (final (locale, label) in <(Locale, String)>[
    (const Locale('ar'), 'ar'),
    (const Locale('en'), 'en'),
  ]) {
    group('row states ($label)', () {
      for (final MapEntry(key: row, value: expected) in expectations.entries) {
        testWidgets('${row.name}: switch, state line and action', (
          tester,
        ) async {
          arrange(row);
          final container = await pumpRow(tester, locale);
          expect(container.read(healthConnectControllerProvider).row, row);
          expect(theSwitch(tester).value, expected.on);
          final line = label == 'ar' ? expected.ar! : expected.en!;
          expect(
            tester
                .widget<Text>(find.byKey(const Key('health-connect-state')))
                .data,
            line,
          );
          if (expected.action != null) {
            expect(find.byKey(Key(expected.action!)), findsOneWidget);
          }
          // The row direction follows the locale (RTL in Arabic).
          expect(
            Directionality.of(
              tester.element(find.byKey(const Key('health-connect-row'))),
            ),
            label == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
        });

        testWidgets('${row.name}: 200 % text fits', (tester) async {
          arrange(row);
          await pumpRow(tester, locale, textScale: 2);
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('health-connect-row')), findsOneWidget);
        });
      }

      testWidgets('loading: the switch is disabled, no state line', (
        tester,
      ) async {
        await pumpRow(tester, locale, start: false);
        expect(theSwitch(tester).onChanged, isNull);
        expect(find.byKey(const Key('health-connect-state')), findsNothing);
      });

      testWidgets('unavailable: the row is hidden', (tester) async {
        arrange(HealthConnectRowState.hidden);
        await pumpRow(tester, locale);
        expect(find.byKey(const Key('health-connect-row')), findsNothing);
      });

      testWidgets('the flag off hides everything', (tester) async {
        arrange(HealthConnectRowState.on);
        await pumpRow(tester, locale, flag: false);
        expect(find.byKey(const Key('health-connect-row')), findsNothing);
      });
    });
  }

  testWidgets('one control: label, switch state, state line in order', (
    tester,
  ) async {
    arrange(HealthConnectRowState.onWithoutCalories);
    await pumpRow(tester, const Locale('en'));
    final handle = tester.ensureSemantics();
    final node = tester.getSemantics(
      find.byKey(const Key('health-connect-row')),
    );
    final data = node.getSemanticsData();
    expect(data.label, 'Sync to Health Connect\nOn · calories not shared');
    expect(data.flagsCollection.isToggled, isNotNull);
    handle.dispose();
  });

  testWidgets('turning on: the explanation, then Health Connect, then on', (
    tester,
  ) async {
    final container = await pumpRow(tester, const Locale('en'));
    await tester.tap(find.byKey(const Key('health-connect-switch')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('health-connect-explanation')), findsOneWidget);
    expect(port.requestCount, 0);
    expect(find.textContaining('AZM reads nothing'), findsOneWidget);
    expect(find.textContaining('not a measurement'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const Key('health-connect-continue')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-connect-continue')));
    await tester.pumpAndSettle();
    expect(port.requestCount, 1);
    expect(theSwitch(tester).value, isTrue);
    expect(
      container.read(healthConnectControllerProvider).row,
      HealthConnectRowState.on,
    );
  });

  testWidgets('"Not now" leaves the switch off and asks nothing', (
    tester,
  ) async {
    await pumpRow(tester, const Locale('ar'));
    await tester.tap(find.byKey(const Key('health-connect-row')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('health-connect-not-now')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('health-connect-not-now')));
    await tester.pumpAndSettle();
    expect(port.requestCount, 0);
    expect(theSwitch(tester).value, isFalse);
  });

  testWidgets('turning off: Disconnect with the unticked removal box', (
    tester,
  ) async {
    arrange(HealthConnectRowState.on);
    await pumpRow(tester, const Locale('en'));
    await tester.tap(find.byKey(const Key('health-connect-switch')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('health-connect-disconnect')), findsOneWidget);
    final box = tester.widget<CheckboxListTile>(
      find.byKey(const Key('health-connect-remove-checkbox')),
    );
    expect(box.value, isFalse);
    await tester.ensureVisible(
      find.byKey(const Key('health-connect-disconnect-confirm')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('health-connect-disconnect-confirm')),
    );
    await tester.pumpAndSettle();
    expect(port.revokeCount, 1);
    expect(port.deleteCount, 0);
    expect(theSwitch(tester).value, isFalse);
    // §C.3 step 7: still granted until Health Connect restarts → manage.
    expect(find.byKey(const Key('health-connect-manage')), findsNothing);
  });

  group('in the app', () {
    ProviderContainer appContainer({bool flag = true}) {
      final container = ProviderContainer(
        overrides: <Override>[
          ...healthConnectOverrides(port: port, store: store, flag: flag),
          mockBackendProvider.overrideWithValue(MockBackend()),
          workoutSessionStoreProvider.overrideWithValue(
            InMemoryWorkoutSessionStore(),
          ),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          ...reminderOverrides(
            store: InMemoryReminderStore(),
            scheduler: FakeReminderScheduler(enabled: true),
          ),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(localeControllerProvider.notifier)
          .select(const Locale('en'));
      return container;
    }

    Future<void> pumpApp(
      WidgetTester tester,
      ProviderContainer container,
      String location,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go(location);
      await tester.pumpAndSettle();
    }

    testWidgets('Settings shows the row after Language (p117)', (tester) async {
      final container = appContainer();
      await pumpApp(tester, container, AzmRoutes.profilePath);
      expect(find.byKey(const Key('health-connect-row')), findsOneWidget);
      final language = tester.getRect(
        find.byKey(const Key('settings-language')),
      );
      final row = tester.getRect(find.byKey(const Key('health-connect-row')));
      expect(row.top, greaterThanOrEqualTo(language.bottom - 1));
      expect(
        tester.getRect(find.byKey(const Key('settings-privacy'))).top,
        greaterThan(row.bottom),
      );
    });

    testWidgets('the flag off: no row in Settings, no trigger', (tester) async {
      final container = appContainer(flag: false);
      await pumpApp(tester, container, AzmRoutes.profilePath);
      expect(find.byKey(const Key('health-connect-row')), findsNothing);
      expect(
        container.read(healthConnectControllerProvider).load,
        HealthConnectLoad.loading,
      );
    });

    testWidgets('SET-12: no checkbox unless sync is on and held', (
      tester,
    ) async {
      final container = appContainer();
      await pumpApp(
        tester,
        container,
        '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
        '/${AzmRoutes.profileAccountDeletePath}',
      );
      expect(find.byKey(const Key('account-deletion-form')), findsOneWidget);
      expect(find.byKey(const Key('health-connect-remove')), findsNothing);
    });

    testWidgets('SET-12: server first, then the ticked removal and revoke; '
        'the done copy says so', (tester) async {
      arrange(HealthConnectRowState.on);
      final container = appContainer();
      await pumpApp(
        tester,
        container,
        '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
        '/${AzmRoutes.profileAccountDeletePath}',
      );
      await container
          .read(healthConnectControllerProvider.notifier)
          .recordCompletion(hcWorkout());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('health-connect-remove')), findsOneWidget);
      final box = tester.widget<CheckboxListTile>(
        find.byKey(const Key('health-connect-remove-checkbox')),
      );
      expect(box.value, isFalse);
      await tester.ensureVisible(
        find.byKey(const Key('health-connect-remove-checkbox')),
      );
      await tester.tap(find.byKey(const Key('health-connect-remove-checkbox')));
      await tester.tap(find.byKey(const Key('account-deletion-confirm')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('account-deletion-submit')),
      );
      await tester.tap(find.byKey(const Key('account-deletion-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-deletion-done')), findsOneWidget);
      expect(port.deleteCount, 1);
      expect(port.revokeCount, 1);
      expect(port.sessions, isEmpty);
      expect(
        find.textContaining("AZM's workouts were removed from Health Connect"),
        findsOneWidget,
      );
    });

    testWidgets('SET-12 unticked: records stay, the help line is shown', (
      tester,
    ) async {
      arrange(HealthConnectRowState.on);
      final container = appContainer();
      await pumpApp(
        tester,
        container,
        '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
        '/${AzmRoutes.profileAccountDeletePath}',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-deletion-confirm')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('account-deletion-submit')),
      );
      await tester.tap(find.byKey(const Key('account-deletion-submit')));
      await tester.pumpAndSettle();
      expect(port.deleteCount, 0);
      expect(port.revokeCount, 1);
      expect(find.textContaining('Delete app data'), findsOneWidget);
    });

    for (final (sheet, open) in <(String, String)>[
      ('privacy-reset-sheet', 'privacy-reset'),
      ('privacy-withdraw-sheet', 'privacy-recording'),
    ]) {
      testWidgets('$sheet carries the unticked checkbox while connected', (
        tester,
      ) async {
        arrange(HealthConnectRowState.on);
        final container = appContainer();
        await pumpApp(
          tester,
          container,
          '${AzmRoutes.profilePath}/${AzmRoutes.profilePrivacyPath}',
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(Key(open)),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(Key(open)));
        await tester.pumpAndSettle();
        expect(find.byKey(Key(sheet)), findsOneWidget);
        expect(find.byKey(const Key('health-connect-remove')), findsOneWidget);
        final box = tester.widget<CheckboxListTile>(
          find.byKey(const Key('health-connect-remove-checkbox')),
        );
        expect(box.value, isFalse);
        expect(container.read(activeWorkoutControllerProvider), isNull);
      });
    }
  });

  test('no Health Connect string interpolates a personal value', () {
    final en = lookupAppL10n(const Locale('en'));
    // The only placeholders are a count and a formatted time.
    expect(en.healthConnectStatePending(3), '3 workouts waiting to be saved');
    expect(en.healthConnectStateOnSaved('15:31'), 'On · last saved 15:31');
  });

  test('the removal message follows the outcome', () {
    final en = lookupAppL10n(const Locale('en'));
    expect(healthConnectRemovalMessage(en, null), isNull);
    expect(
      healthConnectRemovalMessage(en, HealthConnectRemoval.notConnected),
      isNull,
    );
    expect(
      healthConnectRemovalMessage(en, HealthConnectRemoval.kept),
      en.healthConnectKeepNote,
    );
    expect(
      healthConnectRemovalMessage(en, HealthConnectRemoval.failed),
      contains(en.healthConnectKeepNote),
    );
  });
}
