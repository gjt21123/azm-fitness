import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/data_rights.dart';
import '../../profile/application/device_profile.dart';
import '../../progress/application/body_metrics.dart';
import '../../progress/application/progress_controller.dart';
import '../../programs/application/plan_adjustment.dart';
import '../../programs/application/program_controller.dart';
import '../../reminders/application/reminders_controller.dart';
import '../../reminders/domain/reminder.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/application/feedback_suggestion.dart';
import '../../workout/application/workout_preferences.dart';

/// Where the consent status read is.
enum PrivacyLoad {
  loading,
  ready,

  /// The server could not be reached. The last statuses this run saw, if
  /// any, are shown with an offline note; every action is disabled and
  /// nothing is queued (RFC-0005 §E.3).
  offline,

  /// Any other failure: the rows show "Couldn't load" with a retry.
  failed,
}

class PrivacyState {
  const PrivacyState(this.load, {this.overview, this.failure});

  final PrivacyLoad load;

  /// The statuses on screen: fresh when [load] is ready, cached when offline.
  final ConsentOverview? overview;
  final AzmFailure? failure;

  bool get offline => load == PrivacyLoad.offline;
}

/// The outcome of one Privacy & your data action, for the sheet that ran it.
sealed class PrivacyActionResult {
  const PrivacyActionResult();
}

/// The server confirmed; the local wipe (when one applies) already ran.
class PrivacyActionDone extends PrivacyActionResult {
  const PrivacyActionDone([this.deleted]);

  final DeletedTrainingRecords? deleted;
}

/// No connection. Nothing was sent or queued.
class PrivacyActionOffline extends PrivacyActionResult {
  const PrivacyActionOffline();
}

/// `RATE_LIMITED`.
class PrivacyActionRateLimited extends PrivacyActionResult {
  const PrivacyActionRateLimited(this.retryAfter);

  final Duration? retryAfter;
}

/// `CONSENT_STATE_INVALID`: the status changed elsewhere (another device);
/// it was re-read.
class PrivacyActionStateChanged extends PrivacyActionResult {
  const PrivacyActionStateChanged();
}

/// Any other failure; the sheet offers a retry with the same client id.
class PrivacyActionFailed extends PrivacyActionResult {
  const PrivacyActionFailed(this.failure);

  final AzmFailure failure;
}

/// The last consent statuses read in this run, for the offline state.
final _cachedConsentOverviewProvider = StateProvider<ConsentOverview?>(
  (ref) => null,
);

/// RFC-0005 §E: Settings → Privacy & your data. Reads the consent statuses
/// and runs the health-notice withdrawal or renewal and the training-history
/// reset. Each runs only online and is never queued; the local wipe (§E.4)
/// runs only after the server confirmed.
class PrivacyController extends AutoDisposeNotifier<PrivacyState> {
  @override
  PrivacyState build() {
    Future<void>.microtask(load);
    return PrivacyState(
      PrivacyLoad.loading,
      overview: ref.read(_cachedConsentOverviewProvider),
    );
  }

  Future<void> load() async {
    state = PrivacyState(PrivacyLoad.loading, overview: state.overview);
    try {
      final grants = await ref.read(backendProvider).fetchConsentStatus();
      final overview = ConsentOverview(grants);
      ref.read(_cachedConsentOverviewProvider.notifier).state = overview;
      state = PrivacyState(PrivacyLoad.ready, overview: overview);
    } on AzmFailure catch (failure) {
      state = PrivacyState(
        failure.kind == AzmErrorKind.network
            ? PrivacyLoad.offline
            : PrivacyLoad.failed,
        overview: failure.kind == AzmErrorKind.network
            ? ref.read(_cachedConsentOverviewProvider)
            : null,
        failure: failure,
      );
    }
  }

  /// Stop recording my training: `change_consent(withdrawn)`. The server
  /// destroys the training and body records in the same transaction; this
  /// device then drops its copies.
  Future<PrivacyActionResult> withdrawHealthNotice(String clientChangeId) =>
      _run(() async {
        final result = await ref
            .read(backendProvider)
            .changeHealthNoticeConsent(
              clientChangeId: clientChangeId,
              change: ConsentChangeKind.withdrawn,
            );
        await wipeLocalTrainingData(ref);
        // RFC-0005 Q-1 (RP5b): the notice also covers the body data, so the
        // device-only weight and height go too (onboarding's and the
        // result screen's copies). The account's rows went with the
        // withdrawal; from now on nothing is stored (BEP1c).
        await _clearDeviceBodyData(ref);
        ref.invalidate(healthNoticeInForceProvider);
        return PrivacyActionDone(result.deleted);
      });

  /// Resume recording: `change_consent(renewed)`. A double tap is harmless
  /// (`created: false`).
  Future<PrivacyActionResult> renewHealthNotice(String clientChangeId) =>
      _run(() async {
        await ref
            .read(backendProvider)
            .changeHealthNoticeConsent(
              clientChangeId: clientChangeId,
              change: ConsentChangeKind.renewed,
            );
        // BEP1c: weight and height are stored in the account again.
        ref.invalidate(healthNoticeInForceProvider);
        ref.read(enrollmentRefreshTickProvider.notifier).state++;
        return const PrivacyActionDone();
      });

  /// SET-10 "Delete my training history" (RFC-0010 §F.4 keeps the two
  /// names apart; "Restart progress" is `reset_progress`, PRG2):
  /// `delete_training_history`, then the local wipe.
  Future<PrivacyActionResult> deleteTrainingHistory() => _run(() async {
    final deleted = await ref.read(backendProvider).deleteTrainingHistory();
    await wipeLocalTrainingData(ref);
    return PrivacyActionDone(deleted);
  });

  Future<PrivacyActionResult> _run(
    Future<PrivacyActionResult> Function() action,
  ) async {
    // The action and its wipe finish even if the screen is left meanwhile.
    final keepAlive = ref.keepAlive();
    try {
      final result = await action();
      await load();
      return result;
    } on AzmFailure catch (failure) {
      if (failure.kind == AzmErrorKind.network) {
        state = PrivacyState(
          PrivacyLoad.offline,
          overview: state.overview,
          failure: failure,
        );
        return const PrivacyActionOffline();
      }
      if (failure.code == AzmErrorCode.rateLimited) {
        return PrivacyActionRateLimited(failure.retryAfter);
      }
      if (failure.code == AzmErrorCode.consentStateInvalid) {
        await load();
        return const PrivacyActionStateChanged();
      }
      return PrivacyActionFailed(failure);
    } finally {
      keepAlive.close();
    }
  }
}

Future<void> _clearDeviceBodyData(Ref ref) async {
  await ref.read(deviceProfileControllerProvider.notifier).clearBodyFields();
  await ref.read(bodyMetricsControllerProvider.notifier).clear();
}

final privacyControllerProvider =
    AutoDisposeNotifierProvider<PrivacyController, PrivacyState>(
      PrivacyController.new,
    );

/// RFC-0005 §E.4: what this device holds of the training records the server
/// just destroyed, after a withdrawal or a reset. The SB2 account wipe's
/// training subset:
///
/// - the active-workout document with its pending sync (ADR-0004), after the
///   controller holding it is reset so nothing writes it back;
/// - `azm.feedback_suggestion.v1`;
/// - the reminder document's completed-workout count and last-completed
///   date; the reminders themselves, the permission flag and the one-time
///   offer flag stay (the schedule is not training data);
/// - cached history, progress, enrolment and plan reads.
///
/// The in-app review flag (D-034), Premium state and every other preference
/// stay. Never throws: a step that fails does not stop the others.
Future<void> wipeLocalTrainingData(Ref ref) async {
  ref.invalidate(activeWorkoutControllerProvider);
  try {
    await ref.read(workoutSessionStoreProvider).clear();
  } on Object {
    // Nothing more can be removed from here.
  }
  try {
    await ref.read(feedbackSuggestionStoreProvider).clear();
  } on Object {
    // As above.
  }
  await _resetReminderTrainingCounters(ref);
  ref
    ..invalidate(activeEnrollmentProvider)
    ..invalidate(programScheduleProvider)
    ..invalidate(currentAdjustmentProvider)
    ..invalidate(sessionAdjustmentLevelsProvider)
    // BEP1c: the server destroyed the account's body measurements too.
    ..invalidate(bestStreakProvider);
  ref.read(bodyMetricsRefreshTickProvider.notifier).state++;
  ref.read(enrollmentRefreshTickProvider.notifier).state++;
}

Future<void> _resetReminderTrainingCounters(Ref ref) async {
  try {
    final store = ref.read(reminderStoreProvider);
    final read = await store.read();
    // A corrupt document is left for the reminders screen to handle.
    if (read.unreadable) return;
    final document = read.document;
    await store.write(
      ReminderDocument(
        reminders: document.reminders,
        offerShown: document.offerShown,
        permissionAsked: document.permissionAsked,
      ),
    );
    // Re-read so the planner no longer skips today for a deleted workout.
    await ref.read(remindersControllerProvider.notifier).load();
  } on Object {
    // Unreachable storage: the counters stay until the next write.
  }
}
