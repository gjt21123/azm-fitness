import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/e2e_support.dart';

/// SR6/RFC-0002 on the `azm_api35` emulator, through the real
/// SharedPreferences store and the real `flutter_local_notifications`
/// plugin. Contract mocks. The host grants `POST_NOTIFICATIONS` first
/// (`adb shell pm grant com.azm.fit android.permission.POST_NOTIFICATIONS`);
/// the in-app explanation and prompt are covered by the widget tests.
///
///   ARM:   flutter test integration_test/sr6_reminders_test.dart \
///            -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=ARM \
///            --dart-define=AZM_E2E_LEAD_MINUTES=3
///          Stores one daily reminder LEAD minutes from now (device clock)
///          and leaves it armed, so the host can watch it fire, reboot,
///          `adb install -r` and change the time zone.
///   CHECK: the same with AZM_E2E_PHASE=CHECK (after a time-zone change):
///          re-plans from the stored document and checks the next instant is
///          the stored wall-clock time in the device's **current** zone.
///   CLEAN: AZM_E2E_PHASE=CLEAN signs out and checks every AZM reminder is
///          cancelled and the key deleted (TM-32).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'ARM');
  const lead = int.fromEnvironment('AZM_E2E_LEAD_MINUTES', defaultValue: 3);

  Future<ProviderContainer> launch(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
        // No reminder overrides: the real store and the real plugin.
      ],
    );
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.remindersFullPath);
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      final state = container.read(remindersControllerProvider);
      if (state.status == RemindersStatus.ready && state.plan.isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    return container;
  }

  Future<Set<int>> pendingAzmIds() async {
    final pending = await FlutterLocalNotificationsPlugin()
        .pendingNotificationRequests();
    return pending.map((p) => p.id).where(isAzmReminderNotificationId).toSet();
  }

  testWidgets('ARM: a daily reminder is scheduled through the plugin', (
    tester,
  ) async {
    if (phase != 'ARM') return mark('SKIP ARM ($phase)');
    final now = DateTime.now().add(const Duration(minutes: lead));
    final minute = now.hour * 60 + now.minute;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      SharedPreferencesReminderStore.key,
      encodeReminderDocument(
        ReminderDocument(
          reminders: <Reminder>[
            Reminder(
              id: 'r1',
              minuteOfDay: minute,
              weekdays: <int>[1, 2, 3, 4, 5, 6, 7],
            ),
          ],
          permissionAsked: true,
        ),
      ),
    );

    final container = await launch(tester);
    final state = container.read(remindersControllerProvider);
    expect(state.permission, ReminderPermission.granted);
    expect(state.scheduleFailed, isFalse);
    expect(find.byKey(const Key('reminder-row-r1')), findsOneWidget);
    final ids = await pendingAzmIds();
    expect(ids, state.plan.map((p) => p.id).toSet());
    expect(ids, contains(firstReminderNotificationId));
    expect(ids.length, inInclusiveRange(27, 28));
    mark(
      'ARMED minute=$minute pending=${ids.length} '
      'first=${state.plan.first.at.toIso8601String()} '
      'tz=${DateTime.now().timeZoneName} '
      'offset=${DateTime.now().timeZoneOffset}',
    );
  });

  testWidgets(
    'CHECK: after a time-zone change the plan follows the wall clock',
    (tester) async {
      if (phase != 'CHECK') return mark('SKIP CHECK ($phase)');
      final container = await launch(tester);
      final state = container.read(remindersControllerProvider);
      final stored = state.reminders.single.minuteOfDay;
      final local = state.plan.first.at.toLocal();
      expect(local.hour * 60 + local.minute, stored);
      final ids = await pendingAzmIds();
      expect(ids, state.plan.map((p) => p.id).toSet());
      mark(
        'CHECKED minute=$stored first=${state.plan.first.at.toIso8601String()} '
        'tz=${DateTime.now().timeZoneName} '
        'offset=${DateTime.now().timeZoneOffset}',
      );
    },
  );

  testWidgets('CLEAN: sign-out cancels every AZM reminder and the key', (
    tester,
  ) async {
    if (phase != 'CLEAN') return mark('SKIP CLEAN ($phase)');
    final container = await launch(tester);
    await container.read(sessionControllerProvider.notifier).signOut();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(await pendingAzmIds(), isEmpty);
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    expect(
      preferences.containsKey(SharedPreferencesReminderStore.key),
      isFalse,
    );
    mark('CLEANED');
  });
}
