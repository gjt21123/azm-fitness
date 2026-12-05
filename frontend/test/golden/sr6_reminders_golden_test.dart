import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/reminder_app_harness.dart';
import '../support/reminder_test_support.dart';

/// SR6/RFC-0002 §8: SET-04 (list and editor), ONB-13 (explanation) and
/// STATE-04 (denied), in Arabic RTL and English LTR at 100% and 200% text
/// scale.
void main() {
  setUpAll(loadAzmGoldenFonts);

  const explainPath =
      '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderExplainPath}';
  const editPath =
      '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderEditPath}';

  String twoReminders() => storedReminders(<Reminder>[
    Reminder(id: 'r1', minuteOfDay: 18 * 60, weekdays: <int>[6, 1, 3]),
    Reminder(
      id: 'r2',
      minuteOfDay: 6 * 60 + 30,
      weekdays: <int>[5],
      enabled: false,
    ),
  ], permissionAsked: true);

  final cases =
      <
        String,
        ({
          String location,
          InMemoryReminderStore Function() store,
          FakeReminderScheduler Function() scheduler,
          Future<void> Function(WidgetTester tester)? act,
        })
      >{
        'list': (
          location: AzmRoutes.remindersFullPath,
          store: () => InMemoryReminderStore(twoReminders()),
          scheduler: () => FakeReminderScheduler(enabled: true),
          act: null,
        ),
        'empty': (
          location: AzmRoutes.remindersFullPath,
          store: InMemoryReminderStore.new,
          scheduler: () => FakeReminderScheduler(enabled: true),
          act: null,
        ),
        'denied': (
          location: AzmRoutes.remindersFullPath,
          store: () => InMemoryReminderStore(twoReminders()),
          scheduler: FakeReminderScheduler.new,
          act: null,
        ),
        'error': (
          location: AzmRoutes.remindersFullPath,
          store: () => InMemoryReminderStore()..failure = Exception('io'),
          scheduler: () => FakeReminderScheduler(enabled: true),
          act: null,
        ),
        'explain': (
          location: explainPath,
          store: InMemoryReminderStore.new,
          scheduler: FakeReminderScheduler.new,
          act: null,
        ),
        'explain_error': (
          location: explainPath,
          store: InMemoryReminderStore.new,
          scheduler: () =>
              FakeReminderScheduler()..requestFailure = Exception('os'),
          act: (tester) async {
            final enable = find.byKey(const Key('reminder-explain-enable'));
            await tester.scrollUntilVisible(
              enable,
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            await tester.tap(enable);
            await tester.pumpAndSettle();
          },
        ),
        'editor': (
          location: editPath,
          store: InMemoryReminderStore.new,
          scheduler: () => FakeReminderScheduler(enabled: true),
          act: null,
        ),
      };

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';
    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;
      for (final entry in cases.entries) {
        testWidgets('reminders ${entry.key} ($localeLabel, $scaleLabel%)', (
          tester,
        ) async {
          final c = entry.value;
          final h = ReminderAppHarness(
            store: c.store(),
            scheduler: c.scheduler(),
            locale: locale,
          );
          addTearDown(h.dispose);
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 3.0;
          addTearDown(tester.view.reset);
          await h.pump(tester, location: c.location, textScale: scale);
          await c.act?.call(tester);

          await expectLater(
            find.byType(Scaffold).last,
            matchesGoldenFile(
              'goldens/sr6_reminders_${entry.key}_${localeLabel}_$scaleLabel.png',
            ),
          );
        });
      }
    }
  }
}
