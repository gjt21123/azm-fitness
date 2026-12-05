import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/azm_error.dart';
import '../../progress/application/body_metrics.dart'
    show
        BodyMetricsAccess,
        BodyMetricsSource,
        bodyMetricsAccessProvider,
        bodyMetricsDeviceCopyProvider,
        bodyMetricsRefreshTickProvider,
        bodyMetricsSourceProvider,
        healthNoticeInForceProvider;
import '../data/body_metrics_store.dart';
import '../data/exercise_reaction_store.dart';
import '../../../core/models/catalog.dart';
import '../data/workout_edits_store.dart';
import '../data/workout_replacements_store.dart';
import '../data/workout_settings_store.dart';
import '../domain/body_metrics.dart';
import '../domain/workout_settings.dart';

// RP3: the device-local state the reference player keeps beside a workout —
// the workout settings (d079), the weight and height of the result screen
// (d056) and the like/dislike thumbs (d031). Each follows the Sounds
// switch's pattern (`SoundEnabledController`): a default at once, the stored
// value read on first use, a choice made before that read wins, and a store
// that cannot be reached never fails the player.

/// Where the workout settings are persisted. Overridden in tests.
final workoutSettingsStoreProvider = Provider<WorkoutSettingsStore>(
  (ref) => const SharedPreferencesWorkoutSettingsStore(),
);

class WorkoutSettingsController extends Notifier<WorkoutSettings> {
  bool _chosen = false;

  @override
  WorkoutSettings build() {
    unawaited(_restore());
    return const WorkoutSettings();
  }

  WorkoutSettingsStore get _store => ref.read(workoutSettingsStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (stored != null && !_chosen) state = stored;
    } on Object {
      // Keep the defaults; a missing store is not a failure.
    }
  }

  /// A chosen length is the rest sheet's "Custom" tab (RP3b, `p036`).
  Future<void> setRestSeconds(int seconds) =>
      _save(state.copyWith(restSeconds: seconds, restCustom: true));

  /// The rest sheet's "Default" | "Custom" tabs.
  Future<void> setRestCustom(bool custom) =>
      _save(state.copyWith(restCustom: custom));

  /// The rest sheet's "Enable rest" switch.
  Future<void> setRestEnabled(bool enabled) =>
      _save(state.copyWith(restEnabled: enabled));

  /// The player's "Choose mode" sheet (RP3b, `p140`).
  Future<void> setTimeMode(bool timeMode) =>
      _save(state.copyWith(timeMode: timeMode));

  Future<void> setGetReadySeconds(int seconds) =>
      _save(state.copyWith(getReadySeconds: seconds));

  /// The voice guide's switch. Turning it on while [WorkoutSettings.muteAll]
  /// is on also ends the mute (PF3-D02).
  Future<void> setVoiceEnabled(bool enabled) => _save(
    state.copyWith(voiceEnabled: enabled, muteAll: enabled ? false : null),
  );

  /// PF3 (`p120` "Mute"): silences every sound without touching the
  /// switches, so turning it off restores them.
  Future<void> setMuteAll(bool muted) => _save(state.copyWith(muteAll: muted));

  /// PF3 (REA4 C12): the coach tips' switch; on also ends a mute.
  Future<void> setCoachTips(bool enabled) => _save(
    state.copyWith(coachTips: enabled, muteAll: enabled ? false : null),
  );

  /// PF3 (REA4 C14): tick the last seconds under the voice too.
  Future<void> setTicksWithVoice(bool enabled) =>
      _save(state.copyWith(ticksWithVoice: enabled));

  /// A volume slider while it moves: applied at once, not stored.
  void previewVolumes({double? voice, double? effects}) {
    _chosen = true;
    state = state.copyWith(voiceVolume: voice, effectsVolume: effects);
  }

  /// The voice slider's final value, stored.
  Future<void> setVoiceVolume(double volume) =>
      _save(state.copyWith(voiceVolume: volume));

  /// The effects slider's final value, stored.
  Future<void> setEffectsVolume(double volume) =>
      _save(state.copyWith(effectsVolume: volume));

  Future<void> setKeepScreenOn(bool enabled) =>
      _save(state.copyWith(keepScreenOn: enabled));

  Future<void> _save(WorkoutSettings next) async {
    _chosen = true;
    state = next;
    try {
      await _store.write(next);
    } on Object {
      // The choice still applies to this run.
    }
  }
}

final workoutSettingsControllerProvider =
    NotifierProvider<WorkoutSettingsController, WorkoutSettings>(
      WorkoutSettingsController.new,
    );

/// Where the preview's "Edit" targets are persisted (RP3b). Overridden in
/// tests.
final workoutEditsStoreProvider = Provider<WorkoutEditsStore>(
  (ref) => const SharedPreferencesWorkoutEditsStore(),
);

/// RP3b (1.8.0 `p026`): the user's own target per workout item, by scope
/// ([workoutEditsScope]). Applied when a workout starts; the published
/// content and the server's prescription are never changed.
class WorkoutEditsController extends Notifier<WorkoutEdits> {
  bool _chosen = false;

  @override
  WorkoutEdits build() {
    unawaited(_restore());
    return const <String, Map<String, num>>{};
  }

  WorkoutEditsStore get _store => ref.read(workoutEditsStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (!_chosen) state = stored;
    } on Object {
      // No edits on this device.
    }
  }

  /// Sets [itemId]'s target in [scope]; null goes back to the plan's.
  Future<void> setTarget(String scope, String itemId, num? value) {
    final items = <String, num>{...?state[scope]};
    if (value == null) {
      items.remove(itemId);
    } else {
      items[itemId] = value;
    }
    final next = <String, Map<String, num>>{...state};
    if (items.isEmpty) {
      next.remove(scope);
    } else {
      next[scope] = items;
    }
    return _save(next);
  }

  /// "Reset": every item of [scope] plays the plan's target again.
  Future<void> reset(String scope) {
    if (!state.containsKey(scope)) return Future<void>.value();
    return _save(<String, Map<String, num>>{...state}..remove(scope));
  }

  Future<void> clear() async {
    _chosen = true;
    state = const <String, Map<String, num>>{};
    try {
      await _store.clear();
    } on Object {
      // Unreachable storage: nothing more can be removed from here.
    }
  }

  Future<void> _save(WorkoutEdits next) async {
    _chosen = true;
    state = next;
    try {
      await _store.write(next);
    } on Object {
      // Kept for this run.
    }
  }
}

final workoutEditsControllerProvider =
    NotifierProvider<WorkoutEditsController, WorkoutEdits>(
      WorkoutEditsController.new,
    );

/// The edits of one scope, by workout item id.
final workoutEditsForScopeProvider = Provider.family<Map<String, num>, String>(
  (ref, scope) =>
      ref.watch(workoutEditsControllerProvider)[scope] ?? const <String, num>{},
);

/// Where the replaced exercises are persisted (RX1). Overridden in tests.
final workoutReplacementsStoreProvider = Provider<WorkoutReplacementsStore>(
  (ref) => const SharedPreferencesWorkoutReplacementsStore(),
);

/// RX1 (1.8.0 `p027`): the exercise the user chose in place of a workout
/// item's, by scope ([workoutEditsScope]) and item id, kept like the "Edit"
/// targets: on this device, per enrolment and workout release, applied when
/// the workout starts.
class WorkoutReplacementsController extends Notifier<WorkoutReplacements> {
  bool _chosen = false;

  @override
  WorkoutReplacements build() {
    unawaited(_restore());
    return const <String, Map<String, ExerciseReleaseSummary>>{};
  }

  WorkoutReplacementsStore get _store =>
      ref.read(workoutReplacementsStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (!_chosen) state = stored;
    } on Object {
      // No replacement on this device.
    }
  }

  /// Puts [exercise] in [itemId]'s place in [scope]; null plays the
  /// planned exercise again.
  Future<void> setReplacement(
    String scope,
    String itemId,
    ExerciseReleaseSummary? exercise,
  ) {
    final items = <String, ExerciseReleaseSummary>{...?state[scope]};
    if (exercise == null) {
      if (!items.containsKey(itemId)) return Future<void>.value();
      items.remove(itemId);
    } else {
      items[itemId] = exercise;
    }
    final next = <String, Map<String, ExerciseReleaseSummary>>{...state};
    if (items.isEmpty) {
      next.remove(scope);
    } else {
      next[scope] = items;
    }
    return _save(next);
  }

  /// "Reset" on the edit page: every item of [scope] plays its planned
  /// exercise again.
  Future<void> reset(String scope) {
    if (!state.containsKey(scope)) return Future<void>.value();
    return _save(
      <String, Map<String, ExerciseReleaseSummary>>{...state}..remove(scope),
    );
  }

  Future<void> clear() async {
    _chosen = true;
    state = const <String, Map<String, ExerciseReleaseSummary>>{};
    try {
      await _store.clear();
    } on Object {
      // Unreachable storage: nothing more can be removed from here.
    }
  }

  Future<void> _save(WorkoutReplacements next) async {
    _chosen = true;
    state = next;
    try {
      await _store.write(next);
    } on Object {
      // Kept for this run.
    }
  }
}

final workoutReplacementsControllerProvider =
    NotifierProvider<WorkoutReplacementsController, WorkoutReplacements>(
      WorkoutReplacementsController.new,
    );

/// The replacements of one scope, by workout item id.
final workoutReplacementsForScopeProvider =
    Provider.family<Map<String, ExerciseReleaseSummary>, String>(
      (ref, scope) =>
          ref.watch(workoutReplacementsControllerProvider)[scope] ??
          const <String, ExerciseReleaseSummary>{},
    );

/// Where the weight and height are persisted. Overridden in tests.
final bodyMetricsStoreProvider = Provider<BodyMetricsStore>(
  (ref) => const SharedPreferencesBodyMetricsStore(),
);

/// What became of a weight or height entered on the result screen.
enum BodyMetricsWriteOutcome {
  /// Stored: on this device (a guest) or in the account (BEP1c).
  saved,

  /// A permanent account whose health notice is not in force: nothing was
  /// stored; the card points to Privacy & your data (RFC-0005 §C.5).
  notRecording,

  /// Refused (out of range) or not stored (offline, server error, consent
  /// status unknown); nothing changed.
  failed,
}

/// The result screen's weight and height (RP3), routed by
/// [bodyMetricsAccessProvider] (BEP1c, RFC-0007 §C.1): a guest's stay in
/// [bodyMetricsStoreProvider] on this device; a permanent account with an
/// in-force health notice writes through [bodyMetricsSourceProvider] and
/// shows the account's latest values; otherwise nothing is stored.
class BodyMetricsController extends Notifier<BodyMetrics> {
  bool _chosen = false;
  late BodyMetricsAccess _access;

  /// The account's latest values while [_access] is server, kept across the
  /// re-read a write triggers so the card does not blink empty.
  BodyMetrics? _account;

  @override
  BodyMetrics build() {
    _access = ref.watch(bodyMetricsAccessProvider);
    _chosen = false;
    switch (_access) {
      case BodyMetricsAccess.device:
        _account = null;
        unawaited(_restore());
      case BodyMetricsAccess.server:
        // Re-read after every account write (the Report's sheets too).
        ref.watch(bodyMetricsRefreshTickProvider);
        unawaited(_restoreFromAccount());
        return _account ?? const BodyMetrics();
      case BodyMetricsAccess.notRecording:
      case BodyMetricsAccess.pending:
        _account = null;
    }
    return const BodyMetrics();
  }

  BodyMetricsStore get _store => ref.read(bodyMetricsStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (stored != null && !_chosen) state = stored;
    } on Object {
      // Nothing entered on this device is the same as nothing stored.
    }
  }

  Future<void> _restoreFromAccount() async {
    try {
      // Q-6: started, not awaited; an upload bumps the tick and re-reads.
      ref.read(bodyMetricsDeviceCopyProvider);
      final account = await ref.read(bodyMetricsSourceProvider).read();
      if (_chosen || _access != BodyMetricsAccess.server) return;
      state = _account = BodyMetrics(
        weightKg: account.latestKg,
        heightCm: account.heightCm,
      );
    } on Object {
      // The card shows its empty state; the Report has the read's own error.
    }
  }

  /// Records [kg] entered now; refused outside [BodyMetrics.minWeightKg]..
  /// [BodyMetrics.maxWeightKg]. Rounded to 0.1 kg, the precision shown.
  Future<BodyMetricsWriteOutcome> setWeightKg(double kg, DateTime now) async {
    if (!BodyMetrics.validWeight(kg)) return BodyMetricsWriteOutcome.failed;
    final rounded = (kg * 10).round() / 10;
    return _save(
      state.withWeight(rounded, now),
      (source) => source.logWeight(day: now.toLocal(), kg: rounded),
    );
  }

  /// Records [cm]; refused outside the accepted range. Rounded to 0.1 cm.
  Future<BodyMetricsWriteOutcome> setHeightCm(double cm) async {
    if (!BodyMetrics.validHeight(cm)) return BodyMetricsWriteOutcome.failed;
    final rounded = (cm * 10).round() / 10;
    return _save(
      state.withHeight(rounded),
      (source) => source.setHeight(cm: rounded),
    );
  }

  /// Drops both values from memory and the device (sign-out, withdrawal).
  Future<void> clear() async {
    _chosen = true;
    _account = null;
    state = const BodyMetrics();
    try {
      await _store.clear();
    } on Object {
      // Unreachable storage: nothing more can be removed from here.
    }
  }

  Future<BodyMetricsWriteOutcome> _save(
    BodyMetrics next,
    Future<void> Function(BodyMetricsSource source) write,
  ) async {
    switch (_access) {
      case BodyMetricsAccess.device:
        _chosen = true;
        state = next;
        try {
          await _store.write(next);
        } on Object {
          // Kept for this run.
        }
        return BodyMetricsWriteOutcome.saved;
      case BodyMetricsAccess.server:
        try {
          await write(ref.read(bodyMetricsSourceProvider));
        } on AzmFailure catch (failure) {
          return failure.kind == AzmErrorKind.forbidden
              ? BodyMetricsWriteOutcome.notRecording
              : BodyMetricsWriteOutcome.failed;
        } on Object {
          return BodyMetricsWriteOutcome.failed;
        }
        state = _account = next;
        ref.read(bodyMetricsRefreshTickProvider.notifier).state++;
        return BodyMetricsWriteOutcome.saved;
      case BodyMetricsAccess.notRecording:
        return BodyMetricsWriteOutcome.notRecording;
      case BodyMetricsAccess.pending:
        // Ask again; the next try may know.
        ref.invalidate(healthNoticeInForceProvider);
        return BodyMetricsWriteOutcome.failed;
    }
  }
}

final bodyMetricsControllerProvider =
    NotifierProvider<BodyMetricsController, BodyMetrics>(
      BodyMetricsController.new,
    );

/// Where the exercise reactions are persisted. Overridden in tests.
final exerciseReactionStoreProvider = Provider<ExerciseReactionStore>(
  (ref) => const SharedPreferencesExerciseReactionStore(),
);

/// Like/dislike per exercise (reference F29), by catalog exercise id. A
/// second tap on the same thumb clears it; the other thumb replaces it.
class ExerciseReactionsController
    extends Notifier<Map<String, ExerciseReaction>> {
  bool _chosen = false;

  @override
  Map<String, ExerciseReaction> build() {
    unawaited(_restore());
    return const <String, ExerciseReaction>{};
  }

  ExerciseReactionStore get _store => ref.read(exerciseReactionStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (!_chosen) state = stored;
    } on Object {
      // No reactions on this device.
    }
  }

  Future<void> toggle(String exerciseId, ExerciseReaction reaction) async {
    _chosen = true;
    final next = <String, ExerciseReaction>{...state};
    if (next[exerciseId] == reaction) {
      next.remove(exerciseId);
    } else {
      next[exerciseId] = reaction;
    }
    state = next;
    try {
      await _store.write(next);
    } on Object {
      // Kept for this run.
    }
  }

  Future<void> clear() async {
    _chosen = true;
    state = const <String, ExerciseReaction>{};
    try {
      await _store.clear();
    } on Object {
      // Same.
    }
  }
}

final exerciseReactionsControllerProvider =
    NotifierProvider<
      ExerciseReactionsController,
      Map<String, ExerciseReaction>
    >(ExerciseReactionsController.new);
