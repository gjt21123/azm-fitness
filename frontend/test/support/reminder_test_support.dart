import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A wall clock in a fixed IANA zone, so reminder tests never depend on the
/// machine running them. Call [ensureTimeZones] first.
class TzWallClock implements WallClock {
  TzWallClock(String name) : location = tz.getLocation(name);

  final tz.Location location;

  @override
  WallClockTime wallClockOf(DateTime instant) {
    final local = tz.TZDateTime.from(instant, location);
    return (
      date: LocalDate(local.year, local.month, local.day),
      minuteOfDay: local.hour * 60 + local.minute,
    );
  }

  @override
  DateTime instantOf(LocalDate date, int minuteOfDay) => tz.TZDateTime(
    location,
    date.year,
    date.month,
    date.day,
    minuteOfDay ~/ 60,
    minuteOfDay % 60,
  ).toUtc();
}

bool _timeZonesLoaded = false;

void ensureTimeZones() {
  if (_timeZonesLoaded) return;
  tzdata.initializeTimeZones();
  _timeZonesLoaded = true;
}

/// Wednesday 2026-10-21 12:00 in Riyadh.
final DateTime reminderTestNow = DateTime.utc(2026, 10, 21, 9);

/// The overrides every reminder test uses: no plugin channel is reached.
List<Override> reminderOverrides({
  required InMemoryReminderStore store,
  required FakeReminderScheduler scheduler,
  DateTime Function()? now,
  WallClock? clock,
}) {
  ensureTimeZones();
  return <Override>[
    reminderStoreProvider.overrideWithValue(store),
    reminderSchedulerProvider.overrideWithValue(scheduler),
    reminderNowProvider.overrideWithValue(now ?? () => reminderTestNow),
    reminderWallClockProvider.overrideWithValue(
      clock ?? TzWallClock('Asia/Riyadh'),
    ),
    localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
  ];
}

/// A stored document with [reminders], as raw JSON.
String storedReminders(
  List<Reminder> reminders, {
  bool permissionAsked = false,
}) => encodeReminderDocument(
  ReminderDocument(reminders: reminders, permissionAsked: permissionAsked),
);
