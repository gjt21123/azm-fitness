import '../data/reminder_scheduler.dart';
import '../domain/occurrence_planner.dart';

/// The reminder id the snooze notification carries in [PlannedNotification].
const String snoozeReminderId = 'snooze';

/// RFC-0002 §3 and criterion 9 (SR6b): "Remind me in 30 min" on a reminder
/// notification, and RM2's "Later" (C35), the same snooze 10 minutes on.
/// Runs in the plugin's background isolate when the app is closed, so it
/// takes everything it needs as arguments.
///
/// - Only [reminderSnoozeActionId] or [reminderLaterActionId] on a
///   scheduled occurrence (10000–10999) counts; anything else does nothing
///   (TM-29).
/// - One snooze per occurrence: the snooze notification (id 11000) carries
///   no action, and a response on it is refused here as well.
/// - A snooze landing between 23:00 and 05:00 local is dropped
///   ([snoozeInstant]).
///
/// Returns what was scheduled, or null.
Future<PlannedNotification?> snoozeReminder({
  required int? notificationId,
  required String? actionId,
  required DateTime now,
  required WallClock clock,
  required ReminderScheduler scheduler,
  required ReminderNotificationText text,
}) async {
  final Duration after;
  switch (actionId) {
    case reminderSnoozeActionId:
      after = snoozeDuration;
    case reminderLaterActionId:
      after = laterDuration;
    default:
      return null;
  }
  if (notificationId == null ||
      notificationId < firstReminderNotificationId ||
      notificationId > lastReminderNotificationId) {
    return null;
  }
  final at = snoozeInstant(now, clock, after: after);
  if (at == null) return null;
  final snooze = PlannedNotification(
    id: snoozeNotificationId,
    reminderId: snoozeReminderId,
    at: at,
  );
  await scheduler.schedule(
    snooze,
    ReminderNotificationText(
      title: text.title,
      body: text.body,
      channelName: text.channelName,
      channelDescription: text.channelDescription,
    ),
  );
  return snooze;
}
