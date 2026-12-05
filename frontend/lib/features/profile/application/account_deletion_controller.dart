import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/state/app_providers.dart';
import '../../../app/state/locale_store.dart';
import '../../../app/theme/theme_mode_store.dart';
import '../../../core/errors/azm_error.dart';
import '../../auth/application/session_controller.dart';
import '../../paywall/application/premium_providers.dart';
import '../../programs/application/program_controller.dart';
import '../../reminders/application/reminders_controller.dart';
import '../../workout/application/active_workout_controller.dart';
import 'device_profile.dart';

/// Where the SET-12 deletion flow is (ADR-0010 §4).
enum AccountDeletionPhase {
  /// Checking that the server is reachable before the action is offered.
  checking,

  /// Reachable: the explanation, the confirmation and the action.
  ready,

  /// Not reachable: the action is disabled ("connect to delete"); nothing is
  /// queued.
  offline,

  /// `delete_my_account` is in flight, or the local wipe after it.
  deleting,

  /// The call failed; the account still exists. Retry is offered.
  failed,

  /// The account is gone and this device holds nothing of it.
  deleted,
}

class AccountDeletionState {
  const AccountDeletionState(this.phase, {this.failure});

  final AccountDeletionPhase phase;

  /// The failure behind [AccountDeletionPhase.failed].
  final AzmFailure? failure;
}

/// SB2: the SET-12 flow. Probes reachability, calls `delete_my_account`, then
/// wipes every local copy of the account ([wipeLocalAccountData]) and, when
/// the user continues, returns the app to its first-launch state.
class AccountDeletionController
    extends AutoDisposeNotifier<AccountDeletionState> {
  /// Whether SET-12 stopped listening (the user left by a tab mid-delete).
  bool _abandoned = false;

  @override
  AccountDeletionState build() {
    ref
      ..onCancel(() => _abandoned = true)
      ..onResume(() => _abandoned = false);
    return const AccountDeletionState(AccountDeletionPhase.checking);
  }

  /// The reachability probe: a read of the caller's own profile. Offline is
  /// a `network` failure; any other answer means the server can be reached.
  Future<void> check() async {
    state = const AccountDeletionState(AccountDeletionPhase.checking);
    try {
      await ref.read(backendProvider).fetchProfile();
    } on AzmFailure catch (failure) {
      if (failure.kind == AzmErrorKind.network) {
        state = const AccountDeletionState(AccountDeletionPhase.offline);
        return;
      }
    }
    state = const AccountDeletionState(AccountDeletionPhase.ready);
  }

  /// Deletes the account. Only called after the screen's explicit
  /// confirmation. A network failure leaves the account and every local copy
  /// untouched and shows the offline state.
  ///
  /// RV1-F02: the controller stays alive until the call and the wipe are
  /// done, even when the screen is left by a tab meanwhile; with no screen
  /// left to show "deleted", it ends the session itself after the wipe.
  Future<void> delete() async {
    if (state.phase == AccountDeletionPhase.deleting) return;
    final keepAlive = ref.keepAlive();
    try {
      state = const AccountDeletionState(AccountDeletionPhase.deleting);
      try {
        await ref.read(backendProvider).deleteMyAccount();
      } on AzmFailure catch (failure) {
        state = failure.kind == AzmErrorKind.network
            ? const AccountDeletionState(AccountDeletionPhase.offline)
            : AccountDeletionState(
                AccountDeletionPhase.failed,
                failure: failure,
              );
        return;
      }
      await wipeLocalAccountData(ref);
      state = const AccountDeletionState(AccountDeletionPhase.deleted);
      if (_abandoned) finish();
    } finally {
      keepAlive.close();
    }
  }

  /// Leaves the deleted account: the session ends and the router returns to
  /// the first-launch screen.
  void finish() =>
      ref.read(sessionControllerProvider.notifier).endDeletedSession();
}

final accountDeletionControllerProvider =
    AutoDisposeNotifierProvider<
      AccountDeletionController,
      AccountDeletionState
    >(AccountDeletionController.new);

/// The device preferences a deletion keeps: they are not account data, and
/// the first-launch screen should stay in the language the user just read.
const Set<String> _keptPreferenceKeys = <String>{
  SharedPreferencesLocaleStore.key,
  SharedPreferencesThemeModeStore.key,
};

/// ADR-0010 §4: removes everything this device holds of the deleted account.
///
/// - the active-workout document with its pending sync and feedback
///   (ADR-0004), after the controller holding it is reset so nothing writes
///   it back;
/// - reminders: SR6's sign-out path cancels every AZM reminder and deletes
///   its key (RFC-0002 answer 3);
/// - every other `azm.*` preference: the review flag (SR5), the paywall
///   offer flags (SP1b), the feedback suggestion (FB2a), the sound choice,
///   the device-only profile (RP5: gender, birth year, weight, height…);
///   locale and theme are kept ([_keptPreferenceKeys]);
/// - cached reads of the account (enrolment, schedule, Premium state).
///
/// Never throws: a step that fails does not stop the others.
Future<void> wipeLocalAccountData(Ref ref) async {
  ref.invalidate(activeWorkoutControllerProvider);
  try {
    await ref.read(workoutSessionStoreProvider).clear();
  } on Object {
    // The prefix sweep below removes the key too.
  }
  await ref.read(remindersControllerProvider.notifier).clearAll();
  try {
    final preferences = await SharedPreferences.getInstance();
    for (final key in preferences.getKeys().toList()) {
      if (key.startsWith('azm.') && !_keptPreferenceKeys.contains(key)) {
        await preferences.remove(key);
      }
    }
  } on Object {
    // Unreachable storage: nothing more can be removed from here.
  }
  ref
    ..invalidate(deviceProfileControllerProvider)
    ..invalidate(activeEnrollmentProvider)
    ..invalidate(programScheduleProvider)
    ..invalidate(ownPremiumGrantsProvider)
    ..invalidate(gatedProgramReleaseIdsProvider);
  ref.read(enrollmentRefreshTickProvider.notifier).state++;
  ref.read(premiumRefreshTickProvider.notifier).state++;
}
