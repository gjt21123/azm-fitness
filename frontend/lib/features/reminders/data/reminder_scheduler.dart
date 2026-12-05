import '../domain/occurrence_planner.dart';

/// The OS notification permission as the app can know it.
enum ReminderPermission {
  /// Notifications may be posted.
  granted,

  /// Off, and AZM has not asked yet (Android 13+/iOS can still prompt).
  notDetermined,

  /// Off after an answer, or switched off later in system settings.
  denied,
}

/// The static, localized text of a reminder (RFC-0002 principle 2, TM-30):
/// no name, streak, weight or workout title.
class ReminderNotificationText {
  const ReminderNotificationText({
    required this.title,
    required this.body,
    required this.channelName,
    required this.channelDescription,
    this.snoozeAction,
    this.laterAction,
  });

  final String title;
  final String body;
  final String channelName;
  final String channelDescription;

  /// The label of the 30-minute snooze action (SR6b, Android); null leaves
  /// the notification without it.
  final String? snoozeAction;

  /// The label of the 10-minute "Later" action (RM2, C35, Android); null
  /// leaves the notification without it.
  final String? laterAction;
}

/// The single opaque tap payload (RFC-0002 §3, TM-29): compared, never
/// parsed; it carries no route, URL, user id or workout id.
const String reminderTapPayload = 'azm.reminder';

/// Whether a tapped notification's [payload] is an AZM reminder. Anything
/// else does nothing: the app opens at its normal launch route either way.
bool isReminderTapPayload(String? payload) => payload == reminderTapPayload;

/// The snooze action's id (RFC-0002 §3, SR6b). Like the payload it is a
/// constant that is compared, never parsed.
const String reminderSnoozeActionId = 'azm.reminder.snooze';

/// The "Later" action's id (RM2, C35): the same snooze, 10 minutes on.
const String reminderLaterActionId = 'azm.reminder.later';

/// The OS side of reminders. Every test except the device ones uses
/// [FakeReminderScheduler].
abstract interface class ReminderScheduler {
  /// Reads the OS state. Never prompts.
  Future<bool> notificationsEnabled();

  /// Shows the OS prompt where one exists (Android 13+, iOS); returns the
  /// resulting state. On Android 12 and lower there is no prompt and this
  /// returns the current state.
  Future<bool> requestPermission();

  /// Opens the app's notification settings (STATE-04).
  Future<void> openNotificationSettings();

  /// Pending notification ids in AZM's reserved range.
  Future<Set<int>> pendingReminderIds();

  /// Schedules (or replaces) one inexact one-shot notification.
  Future<void> schedule(
    PlannedNotification notification,
    ReminderNotificationText text,
  );

  Future<void> cancel(int id);
}

/// The test double: an in-memory pending set and a scriptable permission.
class FakeReminderScheduler implements ReminderScheduler {
  FakeReminderScheduler({
    this.enabled = false,
    this.grantOnRequest = true,
    this.failure,
  });

  bool enabled;
  bool grantOnRequest;

  /// Thrown by every scheduling call while set.
  Object? failure;

  /// Thrown by [requestPermission] while set.
  Object? requestFailure;

  final Map<int, ({PlannedNotification planned, ReminderNotificationText text})>
  pending = {};
  int requestCount = 0;
  int openSettingsCount = 0;
  int scheduleCount = 0;
  int cancelCount = 0;

  /// A foreign id outside AZM's range, to prove reconcile never touches it.
  void addForeign(int id, DateTime at) {
    pending[id] = (
      planned: PlannedNotification(id: id, reminderId: 'foreign', at: at),
      text: const ReminderNotificationText(
        title: '',
        body: '',
        channelName: '',
        channelDescription: '',
      ),
    );
  }

  @override
  Future<bool> notificationsEnabled() async => enabled;

  @override
  Future<bool> requestPermission() async {
    requestCount++;
    final toThrow = requestFailure;
    if (toThrow != null) throw toThrow;
    if (grantOnRequest) enabled = true;
    return enabled;
  }

  @override
  Future<void> openNotificationSettings() async => openSettingsCount++;

  @override
  Future<Set<int>> pendingReminderIds() async {
    final toThrow = failure;
    if (toThrow != null) throw toThrow;
    return pending.keys.where(isAzmReminderNotificationId).toSet();
  }

  @override
  Future<void> schedule(
    PlannedNotification notification,
    ReminderNotificationText text,
  ) async {
    final toThrow = failure;
    if (toThrow != null) throw toThrow;
    scheduleCount++;
    pending[notification.id] = (planned: notification, text: text);
  }

  @override
  Future<void> cancel(int id) async {
    final toThrow = failure;
    if (toThrow != null) throw toThrow;
    cancelCount++;
    pending.remove(id);
  }
}
