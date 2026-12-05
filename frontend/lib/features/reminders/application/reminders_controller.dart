import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/app_providers.dart';
import '../data/local_notification_scheduler.dart';
import '../data/reminder_scheduler.dart';
import '../data/reminder_store.dart';
import '../domain/occurrence_planner.dart';
import '../domain/reminder.dart';

/// Where [ReminderStore] comes from. Overridden in tests.
final reminderStoreProvider = Provider<ReminderStore>(
  (ref) => const SharedPreferencesReminderStore(),
);

/// Where [ReminderScheduler] comes from. Overridden in tests.
final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalNotificationScheduler(),
);

/// The clock the planner reads. Overridden in tests.
final reminderNowProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The wall-clock rules the planner uses. Overridden in the DST tests.
final reminderWallClockProvider = Provider<WallClock>(
  (ref) => const DeviceWallClock(),
);

enum RemindersStatus { loading, ready, failed }

class RemindersState {
  const RemindersState({
    required this.status,
    required this.document,
    this.unreadable = false,
    this.permission = ReminderPermission.notDetermined,
    this.scheduleFailed = false,
    this.plan = const <PlannedNotification>[],
  });

  RemindersState.loading()
    : this(status: RemindersStatus.loading, document: ReminderDocument());

  final RemindersStatus status;
  final ReminderDocument document;

  /// The stored document could not be read and is treated as empty.
  final bool unreadable;
  final ReminderPermission permission;

  /// The last reconcile could not reach the OS scheduler; settings are kept.
  final bool scheduleFailed;

  /// What the scheduler should hold right now.
  final List<PlannedNotification> plan;

  List<Reminder> get reminders => document.reminders;

  /// RFC-0002 §8 "revoked later": saved reminders that cannot be delivered.
  bool get silenced =>
      permission != ReminderPermission.granted &&
      reminders.any((r) => r.enabled);

  Map<String, DateTime> get nextByReminder => nextOccurrenceByReminder(plan);

  RemindersState copyWith({
    RemindersStatus? status,
    ReminderDocument? document,
    bool? unreadable,
    ReminderPermission? permission,
    bool? scheduleFailed,
    List<PlannedNotification>? plan,
  }) {
    return RemindersState(
      status: status ?? this.status,
      document: document ?? this.document,
      unreadable: unreadable ?? this.unreadable,
      permission: permission ?? this.permission,
      scheduleFailed: scheduleFailed ?? this.scheduleFailed,
      plan: plan ?? this.plan,
    );
  }
}

/// RFC-0002: owns the reminder document and keeps the OS scheduler in step
/// with it. [reconcile] is the single path to the OS and is idempotent: the
/// same document, permission and clock always leave the same pending set.
///
/// Reconcile runs on start ([start]), resume and permission change
/// ([refreshPermission]), every edit, a confirmed completed workout
/// ([recordCompletion]), a language change and sign-out ([clearAll]); the
/// app-level triggers live in `app/state/reminder_triggers.dart`.
class RemindersController extends Notifier<RemindersState> {
  Future<void> _queue = Future<void>.value();
  bool _started = false;

  @override
  RemindersState build() => RemindersState.loading();

  ReminderStore get _store => ref.read(reminderStoreProvider);
  ReminderScheduler get _scheduler => ref.read(reminderSchedulerProvider);

  /// Runs [operation] after every earlier one, so two triggers never
  /// interleave their scheduler calls.
  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// First read and reconcile. Safe to call more than once.
  Future<void> start() {
    if (_started) return _queue;
    _started = true;
    return load();
  }

  /// Reads the store and the OS permission, then reconciles. Never throws:
  /// a failing device store becomes [RemindersStatus.failed] (retry).
  Future<void> load() => _serial(() async {
    state = state.copyWith(status: RemindersStatus.loading);
    final ReminderStoreRead read;
    try {
      read = await _store.read();
    } on Object {
      state = state.copyWith(status: RemindersStatus.failed);
      return;
    }
    state = state.copyWith(
      status: RemindersStatus.ready,
      document: read.document,
      unreadable: read.unreadable,
      permission: await _readPermission(read.document),
    );
    await _reconcile();
  });

  /// Resume and permission change: re-read the OS state and re-arm.
  Future<void> refreshPermission() => _serial(() async {
    if (state.status != RemindersStatus.ready) return;
    state = state.copyWith(permission: await _readPermission(state.document));
    await _reconcile();
  });

  /// Re-plans from the current state (a language change, a retry).
  Future<void> reconcile() => _serial(() async {
    if (state.status != RemindersStatus.ready) return;
    await _reconcile();
  });

  /// Adds or replaces [reminder]. Throws [ReminderLimitException] before
  /// anything is written when a cap would break; rethrows a store failure.
  Future<void> save(Reminder reminder) =>
      _write(state.document.upsert(reminder));

  Future<void> setEnabled(String id, bool enabled) {
    final reminder = state.reminders.firstWhere((r) => r.id == id);
    return save(reminder.copyWith(enabled: enabled));
  }

  Future<void> delete(String id) => _write(state.document.remove(id));

  /// A fresh reminder id for the editor.
  String newReminderId() => state.document.nextReminderId();

  Future<void> _write(ReminderDocument next) => _serial(() async {
    await _store.write(next);
    state = state.copyWith(document: next, unreadable: false);
    await _reconcile();
  });

  /// The user tapped the explanation's primary action: show the OS prompt
  /// (Android 13+, iOS). Throws when the OS call fails; nothing is saved
  /// then (RFC-0002 §8, explanation error state).
  Future<ReminderPermission> requestPermission() => _serial(() async {
    await _scheduler.requestPermission();
    final next = state.document.copyWith(permissionAsked: true);
    try {
      if (!state.unreadable) await _store.write(next);
    } on Object {
      // The OS answered; the flag only refines the "not asked yet" wording.
    }
    state = state.copyWith(
      document: next,
      permission: await _readPermission(next),
    );
    await _reconcile();
    return state.permission;
  });

  /// STATE-04's "Open notification settings". The screen re-reads the OS
  /// state when the app resumes.
  Future<void> openNotificationSettings() async {
    try {
      await _scheduler.openNotificationSettings();
    } on Object {
      // Nothing else to offer; the panel stays.
    }
  }

  /// A confirmed **completed** workout (never an abandon, D-033): today's
  /// remaining reminders are dropped, and the SR6-D02 count moves once per
  /// session.
  Future<void> recordCompletion(String sessionId) => _serial(() async {
    if (state.status != RemindersStatus.ready) return;
    final document = state.document;
    if (document.lastCompletedSessionId == sessionId) return;
    final clock = ref.read(reminderWallClockProvider);
    final today = clock.wallClockOf(ref.read(reminderNowProvider)()).date;
    final next = document.copyWith(
      lastTrainedOn: today,
      completedWorkouts: document.completedWorkouts + 1,
      lastCompletedSessionId: sessionId,
    );
    state = state.copyWith(document: next);
    try {
      // A corrupt document is left untouched until the user acts.
      if (!state.unreadable) await _store.write(next);
    } on Object {
      // Applies to this run.
    }
    await _reconcile();
  });

  /// SR6b: the post-workout offer was shown (once per install). True when
  /// the flag reached the store, so the offer can never show twice.
  Future<bool> markOfferShown() => _serial(() async {
    final next = state.document.copyWith(offerShown: true);
    state = state.copyWith(document: next);
    if (state.unreadable) return false;
    try {
      await _store.write(next);
      return true;
    } on Object {
      // Applies to this run.
      return false;
    }
  });

  /// Sign-out and account deletion (RFC-0002 answer 3, TM-32): cancel every
  /// AZM reminder and delete the key. Never throws.
  Future<void> clearAll() => _serial(() async {
    try {
      await _store.clear();
    } on Object {
      // Still cancel below.
    }
    try {
      for (final id in await _scheduler.pendingReminderIds()) {
        await _scheduler.cancel(id);
      }
    } on Object {
      // The plugin is unreachable; nothing is pending that we can see.
    }
    state = RemindersState(
      status: RemindersStatus.ready,
      document: ReminderDocument(),
      permission: state.permission,
    );
  });

  Future<ReminderPermission> _readPermission(ReminderDocument document) async {
    bool enabled;
    try {
      enabled = await _scheduler.notificationsEnabled();
    } on Object {
      enabled = false;
    }
    if (enabled) return ReminderPermission.granted;
    return document.permissionAsked
        ? ReminderPermission.denied
        : ReminderPermission.notDetermined;
  }

  Future<void> _reconcile() async {
    final now = ref.read(reminderNowProvider)();
    final clock = ref.read(reminderWallClockProvider);
    final plan =
        state.permission == ReminderPermission.granted && !state.unreadable
        ? planOccurrences(
            reminders: state.reminders,
            now: now,
            clock: clock,
            lastTrainedOn: state.document.lastTrainedOn,
          )
        : const <PlannedNotification>[];
    // RV1-F04: a snooze is always for today (the 23:00 guard), and a day the
    // user trained on has no reminder left to repeat.
    final trainedToday =
        state.document.lastTrainedOn == clock.wallClockOf(now).date;
    try {
      final text = _notificationText();
      final wanted = plan.map((p) => p.id).toSet();
      for (final id in await _scheduler.pendingReminderIds()) {
        // SR6b: a pending snooze survives a re-plan while any reminder can
        // still fire; switching every reminder off removes it too.
        if (id == snoozeNotificationId && plan.isNotEmpty && !trainedToday) {
          continue;
        }
        if (!wanted.contains(id)) await _scheduler.cancel(id);
      }
      for (final item in plan) {
        await _scheduler.schedule(item, text);
      }
      state = state.copyWith(plan: plan, scheduleFailed: false);
    } on Object {
      state = state.copyWith(plan: plan, scheduleFailed: true);
    }
    if (kDebugMode) {
      // Counts only, never times (RFC-0002 observability); debug builds only.
      debugPrint('reminders: reconciled ${plan.length} occurrence(s)');
    }
  }

  /// The localized text at schedule time, in the in-app language (SR2), not
  /// the device's.
  ReminderNotificationText _notificationText() =>
      reminderNotificationTextFor(ref.read(localeControllerProvider));
}

final remindersControllerProvider =
    NotifierProvider<RemindersController, RemindersState>(
      RemindersController.new,
    );

/// The reminder text in the in-app language [chosen] (null follows the
/// device). Also used by the snooze action's background isolate, which has
/// no provider container.
ReminderNotificationText reminderNotificationTextFor(Locale? chosen) {
  final locale = AzmLocales.resolve(
    chosen ?? PlatformDispatcher.instance.locale,
    AzmLocales.supported,
  );
  final l10n = lookupAppL10n(locale);
  return ReminderNotificationText(
    title: l10n.reminderNotificationTitle,
    body: l10n.reminderNotificationBody,
    channelName: l10n.reminderChannelName,
    channelDescription: l10n.reminderChannelDescription,
    snoozeAction: l10n.reminderSnoozeAction,
    laterAction: l10n.pf5ReminderLaterAction,
  );
}
