import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/state/locale_store.dart';
import '../application/reminder_snooze.dart';
import '../application/reminders_controller.dart';
import '../domain/occurrence_planner.dart';
import 'reminder_scheduler.dart';

/// The one Android channel (RFC-0002 §5). Its importance can never change
/// after creation; a later change needs a new id (`…_v2`).
const String reminderChannelId = 'azm_workout_reminders';

/// SR6b: the monochrome status-bar icon (white on transparent, derived from
/// the brand monogram) in `android/app/src/main/res/drawable`. The manifest
/// references it as well, so resource shrinking keeps it.
const String reminderSmallIcon = '@drawable/ic_stat_azm';

/// The snooze action's background entry point (RFC-0002 §3, criterion 9).
/// The plugin runs it in a separate isolate on its own Flutter engine,
/// including when the app is closed, so it builds its own scheduler and reads
/// the in-app language from the device store. Never throws.
@pragma('vm:entry-point')
Future<void> onReminderNotificationAction(NotificationResponse response) async {
  try {
    Locale? chosen;
    try {
      chosen = await const SharedPreferencesLocaleStore().read();
    } on Object {
      chosen = null;
    }
    await snoozeReminder(
      notificationId: response.id,
      actionId: response.actionId,
      now: DateTime.now(),
      clock: const DeviceWallClock(),
      scheduler: LocalNotificationScheduler(),
      text: reminderNotificationTextFor(chosen),
    );
  } on Object catch (error) {
    if (kDebugMode) debugPrint('reminders: snooze failed ($error)');
  }
}

/// The production scheduler over `flutter_local_notifications` 22.3.2. The
/// only file that imports the plugin.
///
/// - Inexact alarms only (`AndroidScheduleMode.inexactAllowWhileIdle`): no
///   exact-alarm permission exists in the manifest (RFC-0002 §5).
/// - Instants are scheduled in the `timezone` package's built-in UTC
///   location, so no time-zone database or detection plugin is needed: the
///   planner already turned the device's wall clock into an instant.
/// - Initialising never prompts (iOS request flags off): only a user action
///   reaches [requestPermission] (RFC-0002 principle 3).
class LocalNotificationScheduler implements ReminderScheduler {
  LocalNotificationScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _initialized;
  String? _channelName;

  Future<void> _ensureInitialized() {
    return _initialized ??= _plugin
        .initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings(reminderSmallIcon),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestSoundPermission: false,
              requestBadgePermission: false,
            ),
          ),
          // A tap opens the app at its normal launch route (RFC-0002 answer
          // 10); the payload is compared, never parsed (TM-29).
          onDidReceiveNotificationResponse: (response) {
            isReminderTapPayload(response.payload);
          },
          // SR6b: the snooze action never opens the app.
          onDidReceiveBackgroundNotificationResponse:
              onReminderNotificationAction,
        )
        .then((_) {})
        .catchError((Object error) {
          _initialized = null;
          throw error;
        });
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> notificationsEnabled() async {
    await _ensureInitialized();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final options = await _ios?.checkPermissions();
      return options?.isEnabled ?? false;
    }
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    await _ensureInitialized();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _ios?.requestPermissions(alert: true, sound: true) ?? false;
    }
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> openNotificationSettings() async {
    await _ensureInitialized();
    await _plugin.openAppNotificationSettings();
  }

  @override
  Future<Set<int>> pendingReminderIds() async {
    await _ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((p) => p.id).where(isAzmReminderNotificationId).toSet();
  }

  @override
  Future<void> schedule(
    PlannedNotification notification,
    ReminderNotificationText text,
  ) async {
    await _ensureInitialized();
    await _registerChannel(text);
    final snoozeLabel = text.snoozeAction;
    final laterLabel = text.laterAction;
    await _plugin.zonedSchedule(
      id: notification.id,
      title: text.title,
      body: text.body,
      scheduledDate: tz.TZDateTime.from(notification.at.toUtc(), tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          reminderChannelId,
          text.channelName,
          channelDescription: text.channelDescription,
          category: AndroidNotificationCategory.reminder,
          // One snooze per occurrence: the snooze itself has no action.
          // Android only; iOS needs a category and the AppDelegate
          // registrant callback (SR6b-D05).
          // RM2 (C35): "Later" (10 min) before the 30-minute snooze.
          actions: notification.id == snoozeNotificationId
              ? null
              : <AndroidNotificationAction>[
                  if (laterLabel != null)
                    AndroidNotificationAction(
                      reminderLaterActionId,
                      laterLabel,
                      cancelNotification: true,
                    ),
                  if (snoozeLabel != null)
                    AndroidNotificationAction(
                      reminderSnoozeActionId,
                      snoozeLabel,
                      cancelNotification: true,
                    ),
                ],
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: reminderTapPayload,
    );
  }

  /// Re-registers the channel when its localized name changes (a language
  /// change): recreating a channel only updates its name and description.
  Future<void> _registerChannel(ReminderNotificationText text) async {
    if (_channelName == text.channelName) return;
    await _android?.createNotificationChannel(
      AndroidNotificationChannel(
        reminderChannelId,
        text.channelName,
        description: text.channelDescription,
      ),
    );
    _channelName = text.channelName;
  }

  @override
  Future<void> cancel(int id) async {
    await _ensureInitialized();
    await _plugin.cancel(id: id);
  }
}
