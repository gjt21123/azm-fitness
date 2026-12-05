import 'reminder.dart';

/// Notification ids AZM owns (RFC-0002 §3): 10000–10999 for scheduled
/// occurrences, 11000 for the snooze. Reconcile touches only these, never a
/// blanket `cancelAll`.
const int firstReminderNotificationId = 10000;
const int lastReminderNotificationId = 10999;
const int snoozeNotificationId = 11000;

bool isAzmReminderNotificationId(int id) =>
    (id >= firstReminderNotificationId && id <= lastReminderNotificationId) ||
    id == snoozeNotificationId;

/// The rolling window (RFC-0002 §3).
const int planHorizonDays = 28;
const int planCap = 56;

/// A local wall-clock time on a [LocalDate].
typedef WallClockTime = ({LocalDate date, int minuteOfDay});

/// Converts between instants and the device's wall clock. The device clock
/// in the app ([DeviceWallClock]); a fixed `timezone` location in the DST
/// tests.
abstract interface class WallClock {
  WallClockTime wallClockOf(DateTime instant);

  /// An instant whose wall clock is (or is near) [date] at [minuteOfDay];
  /// the planner validates it, so an implementation need not handle gaps.
  DateTime instantOf(LocalDate date, int minuteOfDay);
}

/// The device's own time-zone rules, through Dart's local [DateTime].
class DeviceWallClock implements WallClock {
  const DeviceWallClock();

  @override
  WallClockTime wallClockOf(DateTime instant) {
    final local = instant.toLocal();
    return (
      date: LocalDate(local.year, local.month, local.day),
      minuteOfDay: local.hour * 60 + local.minute,
    );
  }

  @override
  DateTime instantOf(LocalDate date, int minuteOfDay) => DateTime(
    date.year,
    date.month,
    date.day,
    minuteOfDay ~/ 60,
    minuteOfDay % 60,
  ).toUtc();
}

/// One notification the scheduler must hold.
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.reminderId,
    required this.at,
  });

  final int id;
  final String reminderId;

  /// The absolute instant, in UTC.
  final DateTime at;

  @override
  bool operator ==(Object other) =>
      other is PlannedNotification &&
      other.id == id &&
      other.reminderId == reminderId &&
      other.at == at;

  @override
  int get hashCode => Object.hash(id, reminderId, at);

  @override
  String toString() => 'PlannedNotification($id, $reminderId, $at)';
}

/// RFC-0002 §4: the instant for a wall-clock time on [date]. A time that
/// does not exist (spring forward) moves to the next valid minute; an
/// ambiguous one (fall back) takes the first. Null only when no valid
/// minute remains that day.
DateTime? resolveWallClock(WallClock clock, LocalDate date, int minuteOfDay) {
  for (var minute = minuteOfDay; minute < 24 * 60; minute++) {
    final candidate = clock.instantOf(date, minute).toUtc();
    if (!_matches(clock.wallClockOf(candidate), date, minute)) continue;
    // Fall back: the same wall clock may also exist one shift earlier.
    for (final shift in const <int>[60, 30]) {
      final earlier = candidate.subtract(Duration(minutes: shift));
      if (_matches(clock.wallClockOf(earlier), date, minute)) return earlier;
    }
    return candidate;
  }
  return null;
}

bool _matches(WallClockTime time, LocalDate date, int minute) =>
    time.date == date && time.minuteOfDay == minute;

/// The pure planner of RFC-0002 §3: expands every **enabled** reminder over
/// the next [horizonDays] local days, drops the past and the day already
/// trained on, keeps at most [maxOccurrencesPerDay] per local day, and the
/// soonest [cap] overall. Ids are assigned in instant order, so the same
/// input always yields the same plan.
List<PlannedNotification> planOccurrences({
  required List<Reminder> reminders,
  required DateTime now,
  required WallClock clock,
  LocalDate? lastTrainedOn,
  int horizonDays = planHorizonDays,
  int cap = planCap,
}) {
  final today = clock.wallClockOf(now).date;
  final candidates = <({DateTime at, String reminderId, LocalDate date})>[];
  for (var offset = 0; offset < horizonDays; offset++) {
    final date = today.addDays(offset);
    if (date == lastTrainedOn) continue;
    for (final reminder in reminders) {
      if (!reminder.enabled || !reminder.weekdays.contains(date.weekday)) {
        continue;
      }
      final at = resolveWallClock(clock, date, reminder.minuteOfDay);
      if (at == null || !at.isAfter(now)) continue;
      candidates.add((at: at, reminderId: reminder.id, date: date));
    }
  }
  candidates.sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : a.reminderId.compareTo(b.reminderId);
  });

  final perDay = <LocalDate, int>{};
  final plan = <PlannedNotification>[];
  for (final candidate in candidates) {
    if (plan.length >= cap) break;
    final count = perDay[candidate.date] ?? 0;
    if (count >= maxOccurrencesPerDay) continue;
    perDay[candidate.date] = count + 1;
    plan.add(
      PlannedNotification(
        id: firstReminderNotificationId + plan.length,
        reminderId: candidate.reminderId,
        at: candidate.at,
      ),
    );
  }
  return plan;
}

/// The next planned instant for each reminder id, for the "Next: …" line.
Map<String, DateTime> nextOccurrenceByReminder(List<PlannedNotification> plan) {
  final next = <String, DateTime>{};
  for (final item in plan) {
    next.putIfAbsent(item.reminderId, () => item.at);
  }
  return next;
}

/// The fixed snooze (RFC-0002 §3, answer 6).
const Duration snoozeDuration = Duration(minutes: 30);

/// The "Later" action's delay (RM2, C35: the reference's 10 minutes).
const Duration laterDuration = Duration(minutes: 10);

/// The snooze instant [after] from [now], or null when it would land
/// between 23:00 and 05:00 local time (the one fixed quiet guard, for both
/// the SR6b snooze and RM2's "Later").
DateTime? snoozeInstant(
  DateTime now,
  WallClock clock, {
  Duration after = snoozeDuration,
}) {
  final at = now.toUtc().add(after);
  final minute = clock.wallClockOf(at).minuteOfDay;
  if (minute >= 23 * 60 || minute < 5 * 60) return null;
  return at;
}
