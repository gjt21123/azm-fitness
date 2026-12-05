import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/app_providers.dart';
import '../../progress/application/body_metrics.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/application/workout_preferences.dart';
import '../../workout/domain/calorie_estimate.dart';
import '../data/health_connect_port.dart';
import '../data/health_connect_store.dart';
import '../domain/health_connect_document.dart';

/// The `AZM_HEALTH_CONNECT` flag (RFC-0006 §H.3). False hides every row and
/// makes every trigger a no-op.
final healthConnectFlagProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).healthConnectEnabled,
);

/// Where [HealthConnectPort] comes from. Overridden in tests.
final healthConnectPortProvider = Provider<HealthConnectPort>(
  (ref) => MethodChannelHealthConnectPort(),
);

/// Where [HealthConnectStore] comes from. Overridden in tests.
final healthConnectStoreProvider = Provider<HealthConnectStore>(
  (ref) => const SharedPreferencesHealthConnectStore(),
);

/// The clock for `queuedAt`, the 30-day lifetime and "last saved".
final healthConnectNowProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// A1 §D.2: whether the server answered `abandon_workout` with
/// `status: partial` for this device's workout (RFC-0010 §C.3). Until PRG1
/// adds that status to the model the answer cannot occur, so partial writes
/// stay dormant; tests override this to stand in for the server.
final healthConnectPartialAnswerProvider =
    Provider<bool Function(ActiveWorkout workout)>(
      (ref) => isServerPartialAnswer,
    );

bool isServerPartialAnswer(ActiveWorkout workout) =>
    workout.syncState == WorkoutSyncState.synced &&
    !workout.session.closedByServer &&
    workout.session.abandonResult?.status.name == 'partial';

/// A1 §E.3: the local days whose weight came from Health Connect, for the
/// weight sheet's "From Health Connect" line.
final healthConnectImportedWeightDaysProvider = Provider<Set<String>>((ref) {
  final days = ref.watch(
    healthConnectControllerProvider.select((s) => s.document.importedDays),
  );
  return <String>{
    for (final MapEntry(:key, :value) in days.entries)
      if (value.containsKey(HealthConnectBodyType.weight)) key,
  };
});

/// How long a Report-triggered import waits after the last one (A1 §C.3).
const Duration bodyImportThrottle = Duration(seconds: 30);

/// AZM's accepted import ranges (A1 §E.1): the server's 20–300 kg, and for a
/// height the server's 0.5–2.8 m narrowed to the ruler's 100–250 cm.
const double importMinKg = 20;
const double importMaxKg = 300;
const double importMinMetres = 1;
const double importMaxMetres = 2.5;

enum HealthConnectLoad { loading, ready }

/// What a row shows (§G.2). [hidden] covers both the flag and
/// `SDK_UNAVAILABLE`.
enum HealthConnectRowState {
  hidden,
  loading,
  installOrUpdate,
  off,
  on,
  onWithoutCalories,
  pending,
  revoked,
  cancelledTwice,
  writeFailed,
}

class HealthConnectState {
  HealthConnectState({
    required this.load,
    required this.availability,
    HealthConnectDocument? document,
    this.granted = const <String>{},
    this.unreadable = false,
    this.busy = false,
  }) : document = document ?? HealthConnectDocument();

  HealthConnectState.loading()
    : this(
        load: HealthConnectLoad.loading,
        availability: HealthConnectAvailability.unavailable,
      );

  final HealthConnectLoad load;
  final HealthConnectAvailability availability;
  final HealthConnectDocument document;

  /// What Health Connect reported granted at the last check.
  final Set<String> granted;

  /// The stored document could not be read (§E.1).
  final bool unreadable;

  /// A permission request or a disconnect is in flight.
  final bool busy;

  bool get exerciseGranted =>
      granted.contains(HealthConnectPermissions.exercise);
  bool get caloriesGranted =>
      granted.contains(HealthConnectPermissions.calories);

  bool canRead(HealthConnectBodyType type) =>
      granted.contains(HealthConnectPermissions.read(type));
  bool canWrite(HealthConnectBodyType type) =>
      granted.contains(HealthConnectPermissions.write(type));

  /// A1 §C.2: a type is shared when either direction is granted.
  bool shares(HealthConnectBodyType type) => canRead(type) || canWrite(type);

  /// A1 §C.2: the one-time card for an HC1 user (switch on, workouts only):
  /// shown until it is answered or the six were asked for.
  bool get showsBodyCard =>
      syncing &&
      !unreadable &&
      !document.bodyAsked &&
      !granted.any(HealthConnectPermissions.body.contains);

  /// The switch is on and AZM may write (§D.1).
  bool get syncing =>
      availability == HealthConnectAvailability.available &&
      document.enabled &&
      exerciseGranted;

  /// §F.2: the removal checkbox is offered only while it can work.
  bool get offersRemoval => syncing;

  HealthConnectRowState get row {
    if (load == HealthConnectLoad.loading) return HealthConnectRowState.loading;
    switch (availability) {
      case HealthConnectAvailability.unavailable:
        return HealthConnectRowState.hidden;
      case HealthConnectAvailability.updateRequired:
        return HealthConnectRowState.installOrUpdate;
      case HealthConnectAvailability.available:
        break;
    }
    if (document.enabled && !exerciseGranted) {
      return HealthConnectRowState.revoked;
    }
    if (!document.enabled) {
      return document.cancelCount >= 2
          ? HealthConnectRowState.cancelledTwice
          : HealthConnectRowState.off;
    }
    if (document.failedNotice) return HealthConnectRowState.writeFailed;
    if (document.outbox.isNotEmpty) return HealthConnectRowState.pending;
    if (!caloriesGranted) return HealthConnectRowState.onWithoutCalories;
    return HealthConnectRowState.on;
  }

  HealthConnectState copyWith({
    HealthConnectLoad? load,
    HealthConnectAvailability? availability,
    HealthConnectDocument? document,
    Set<String>? granted,
    bool? unreadable,
    bool? busy,
  }) {
    return HealthConnectState(
      load: load ?? this.load,
      availability: availability ?? this.availability,
      document: document ?? this.document,
      granted: granted ?? this.granted,
      unreadable: unreadable ?? this.unreadable,
      busy: busy ?? this.busy,
    );
  }
}

/// What turning the switch on led to, for the row to react (§C.3).
enum HealthConnectEnableResult {
  /// The switch is on.
  enabled,

  /// The explanation must be shown first; nothing was requested.
  needsExplanation,

  /// Health Connect must be installed or updated: the Play Store was opened.
  openedPlayStore,

  /// Two cancels in a row: Health Connect's settings were opened instead of
  /// a third request.
  openedHealthConnect,

  /// The exercise permission was not granted; the switch stays off.
  denied,

  /// The permission request itself failed.
  failed,
}

/// What a removal at account deletion, reset or withdrawal did (§F.2, §F.3).
enum HealthConnectRemoval {
  /// Nothing was connected on this phone.
  notConnected,

  /// The user kept the records (the default).
  kept,
  removed,

  /// Health Connect refused or failed; the records may remain.
  failed,
}

/// RFC-0006 (D-047): Health Connect workout writes. Owns the device document
/// (§E.1), the permission flow (§C.3), the enqueue rule (§D), the serial
/// drain (§E.2) and the cleanup around deletion and sign-out (§F).
///
/// HC2 (RFC-0006 A1, D-057) adds weight and height: writes on save through
/// the same serial outbox (§D.1), partial sessions (§D.2), and imports with
/// Changes tokens, the origin filter and the day rule (§C.3, §C.4, §E).
///
/// Every operation runs through one queue, so two triggers never interleave
/// their Health Connect calls and a drain is never re-entered.
class HealthConnectController extends Notifier<HealthConnectState> {
  Future<void> _queue = Future<void>.value();
  bool _started = false;

  @override
  HealthConnectState build() => HealthConnectState.loading();

  bool get _flag => ref.read(healthConnectFlagProvider);
  HealthConnectPort get _port => ref.read(healthConnectPortProvider);
  HealthConnectStore get _store => ref.read(healthConnectStoreProvider);
  DateTime _now() => ref.read(healthConnectNowProvider)().toUtc();

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// App start: the first read and a drain. Safe to call more than once.
  Future<void> start() {
    if (_started) return _queue;
    _started = true;
    return _serial(() async {
      if (!_flag) return;
      HealthConnectStoreRead read;
      try {
        read = await _store.read();
      } on Object {
        read = HealthConnectStoreRead(HealthConnectDocument());
      }
      state = state.copyWith(
        document: read.document,
        unreadable: read.unreadable,
      );
      await _refresh();
      await _drain();
      await _syncBody(force: true);
    });
  }

  /// App resume (and with it any change made in Health Connect's settings):
  /// re-read the status and the grants, then drain.
  Future<void> refresh() => _serial(() async {
    if (!_flag || !_started) return;
    await _refresh();
    await _drain();
    await _syncBody(force: true);
  });

  /// A1 §C.3 "opening Report": an import unless one ran in the last
  /// [bodyImportThrottle].
  Future<void> importBody() => _serial(() async {
    if (!_flag || !_started) return;
    await _syncBody(force: false);
  });

  /// A1 §C.2: "Allow weight and height" on the one-time card. Asks for the
  /// four body permissions only; the card never shows again either way.
  Future<void> allowBody() => _serial(() async {
    if (!_flag) return;
    await _refresh();
    if (!state.syncing) return;
    state = state.copyWith(busy: true);
    try {
      final granted = await _port.requestPermissions(
        permissions: HealthConnectPermissions.body,
      );
      state = state.copyWith(granted: granted);
    } on Object {
      // The request failed; the user can turn the switch off and on again.
    } finally {
      state = state.copyWith(busy: false);
    }
    await _save(state.document.copyWith(bodyAsked: true));
    await _syncBody(force: true);
  });

  /// A1 §C.2: "Not now" keeps workouts only and never asks again.
  Future<void> dismissBodyCard() => _serial(() async {
    if (state.document.bodyAsked) return;
    await _save(state.document.copyWith(bodyAsked: true));
  });

  /// Check the current native state without opting in or opening another app.
  Future<bool> canOfferOnboarding() => _serial(() async {
    if (!_flag || !_started) return false;
    await _refresh();
    return state.row == HealthConnectRowState.off && !state.exerciseGranted;
  });

  Future<void> _refresh() async {
    HealthConnectAvailability availability;
    var granted = const <String>{};
    try {
      availability = await _port.availability();
      if (availability == HealthConnectAvailability.available) {
        granted = await _port.grantedPermissions();
      }
    } on Object {
      availability = HealthConnectAvailability.unavailable;
    }
    state = state.copyWith(
      load: HealthConnectLoad.ready,
      availability: availability,
      granted: granted,
    );
  }

  /// The switch was turned on. With [explained] false this only reports
  /// whether the explanation must come first (§C.3 step 2): it never shows a
  /// system screen without that user action.
  Future<HealthConnectEnableResult> enable({required bool explained}) =>
      _serial(() async {
        if (!_flag) return HealthConnectEnableResult.failed;
        await _refresh();
        if (state.availability == HealthConnectAvailability.updateRequired) {
          await _quietly(_port.openPlayStore);
          return HealthConnectEnableResult.openedPlayStore;
        }
        if (state.availability != HealthConnectAvailability.available) {
          return HealthConnectEnableResult.failed;
        }
        if (state.exerciseGranted) {
          // Already granted (a re-enable before Health Connect reflects a
          // revocation, or a grant made in its settings): no prompt.
          await _save(
            state.document.copyWith(
              enabled: true,
              cancelCount: 0,
              caloriesGranted: state.caloriesGranted,
            ),
          );
          await _drain();
          return HealthConnectEnableResult.enabled;
        }
        if (state.document.cancelCount >= 2) {
          await _quietly(_port.openHealthConnect);
          return HealthConnectEnableResult.openedHealthConnect;
        }
        if (!explained) return HealthConnectEnableResult.needsExplanation;

        state = state.copyWith(busy: true);
        final Set<String> granted;
        try {
          granted = await _port.requestPermissions();
        } on Object {
          return HealthConnectEnableResult.failed;
        } finally {
          state = state.copyWith(busy: false);
        }
        state = state.copyWith(granted: granted);
        if (!granted.contains(HealthConnectPermissions.exercise)) {
          // Denied or cancelled: Health Connect cannot tell them apart. A
          // calories-only (or body-only) grant is useless on its own (§C.3
          // step 5, A1 §C.2).
          await _save(
            state.document.copyWith(
              enabled: false,
              cancelCount: state.document.cancelCount + 1,
            ),
          );
          return HealthConnectEnableResult.denied;
        }
        // A1 §C.2: all six were asked at once; partial grants are honoured
        // per type and the one-time card never shows.
        await _save(
          state.document.copyWith(
            enabled: true,
            cancelCount: 0,
            caloriesGranted: granted.contains(
              HealthConnectPermissions.calories,
            ),
            bodyAsked: true,
          ),
        );
        await _drain();
        await _syncBody(force: true);
        return HealthConnectEnableResult.enabled;
      });

  /// "Disconnect" (§C.3 step 7): optionally delete AZM's records while the
  /// permission is still held, then revoke, clear the outbox and switch off.
  Future<HealthConnectRemoval> disconnect({required bool removeRecords}) =>
      _serial(() async {
        final removal = await _removeIfAsked(removeRecords);
        await _quietly(_port.revokeAllPermissions);
        await _save(
          HealthConnectDocument(
            caloriesGranted: state.document.caloriesGranted,
          ),
        );
        // What Health Connect reports now: a programmatic revocation may show
        // only after its restart, and the off row then offers its settings.
        await _refresh();
        return removal;
      });

  /// "Manage in Health Connect" / "Open Health Connect".
  Future<void> openHealthConnect() => _quietly(_port.openHealthConnect);

  /// "Install or update Health Connect".
  Future<void> openPlayStore() => _quietly(_port.openPlayStore);

  /// The write-failed notice was dismissed (§G.2).
  Future<void> dismissFailure() => _serial(() async {
    if (!state.document.failedNotice) return;
    await _save(state.document.copyWith(failedNotice: false));
  });

  /// §D: a workout the server confirmed as completed on this device. The
  /// caller (`app/state/health_connect_triggers.dart`) applies the
  /// confirmation rule; this applies the switch and permission rules.
  Future<void> recordCompletion(ActiveWorkout workout) => _serial(() async {
    if (!_flag || !_started) return;
    final entry = _entryFor(workout);
    if (entry == null) return;
    await _refresh();
    if (!state.syncing || state.unreadable) return;
    final next = state.document.enqueue(
      state.caloriesGranted ? entry : entry.withoutCalories(),
    );
    if (identical(next, state.document)) return;
    await _save(next);
    await _drain();
  });

  /// A1 §D.2: a workout ended early that the server recorded as `partial`
  /// (at least one completed set). The caller
  /// (`app/state/health_connect_triggers.dart`) applies the server-answer
  /// rule; written like a completed one, with its own client session id.
  Future<void> recordPartial(ActiveWorkout workout) => _serial(() async {
    if (!_flag || !_started) return;
    if (!ref.read(healthConnectPartialAnswerProvider)(workout)) return;
    final entry = _partialEntryFor(workout);
    if (entry == null) return;
    await _refresh();
    if (!state.syncing || state.unreadable) return;
    final next = state.document.enqueue(
      state.caloriesGranted ? entry : entry.withoutCalories(),
    );
    if (identical(next, state.document)) return;
    await _save(next);
    await _drain();
  });

  HealthConnectEntry? _partialEntryFor(ActiveWorkout workout) {
    final session = workout.session;
    final finishedAt =
        session.abandonResult?.finishedAt ??
        session.pendingCompletion?.finishedAt;
    if (finishedAt == null) return null;
    final activeSeconds =
        session.pendingCompletion?.activeDurationSeconds ??
        workout.activeSeconds;
    final title = session.plan.title;
    return HealthConnectEntry(
      clientSessionId: session.clientSessionId,
      startedAt: session.startedAt,
      finishedAt: finishedAt,
      activeSeconds: activeSeconds,
      title: title == null || title.trim().isEmpty ? _fallbackTitle() : title,
      activeKcal: CalorieEstimate.activeKcal(
        weightKg: ref.read(bodyMetricsControllerProvider).weightKg,
        activeSeconds: activeSeconds,
      ),
      queuedAt: _now(),
    );
  }

  HealthConnectEntry? _entryFor(ActiveWorkout workout) {
    if (workout.phase != WorkoutPhase.completed ||
        workout.syncState != WorkoutSyncState.synced ||
        workout.session.closedByServer) {
      return null;
    }
    final session = workout.session;
    final result = session.completionResult;
    final startedAt = result?.startedAt ?? session.startedAt;
    final finishedAt =
        result?.finishedAt ?? session.pendingCompletion?.finishedAt;
    if (finishedAt == null) return null;
    final activeSeconds =
        result?.activeDurationSeconds ??
        session.pendingCompletion?.activeDurationSeconds ??
        workout.activeSeconds;
    final title = session.plan.title;
    return HealthConnectEntry(
      clientSessionId: session.clientSessionId,
      startedAt: startedAt,
      finishedAt: finishedAt,
      activeSeconds: activeSeconds,
      title: title == null || title.trim().isEmpty ? _fallbackTitle() : title,
      activeKcal: CalorieEstimate.activeKcal(
        weightKg: ref.read(bodyMetricsControllerProvider).weightKg,
        activeSeconds: activeSeconds,
      ),
      queuedAt: _now(),
    );
  }

  String _fallbackTitle() {
    final locale = AzmLocales.resolve(
      ref.read(localeControllerProvider) ?? PlatformDispatcher.instance.locale,
      AzmLocales.supported,
    );
    return lookupAppL10n(locale).healthConnectFallbackTitle;
  }

  /// §E.2, serial: one entry at a time, oldest first, stopping at the first
  /// permission or availability failure.
  Future<void> _drain() async {
    if (state.unreadable || !state.document.enabled) return;
    final document = state.document.pruned(_now());
    if (!identical(document, state.document)) await _save(document);
    if (document.outboxLength == 0) return;
    if (!state.syncing) return;
    if (!await _drainSessions(document)) return;
    await _drainBody();
  }

  /// The workout half of the drain; false when it stopped at a failure.
  Future<bool> _drainSessions(HealthConnectDocument document) async {
    var written = 0;
    var dropped = 0;
    for (final queued in List<HealthConnectEntry>.of(document.outbox)) {
      final entry = state.caloriesGranted ? queued : queued.withoutCalories();
      if (!entry.finishedAt.isAfter(entry.startedAt)) {
        document = document.drop(entry.clientSessionId);
        dropped++;
        await _save(document);
        continue;
      }
      try {
        await _port.write(entry);
        written++;
        document = document.markWritten(entry.clientSessionId, _now());
        await _save(document);
      } on HealthConnectFailure catch (failure) {
        switch (failure.kind) {
          case HealthConnectFailureKind.permission:
            state = state.copyWith(granted: const <String>{});
            _log(written, dropped, 'permission');
            return false;
          case HealthConnectFailureKind.unavailable:
            await _refresh();
            _log(written, dropped, 'unavailable');
            return false;
          case HealthConnectFailureKind.invalid:
            document = document.drop(entry.clientSessionId);
            dropped++;
            await _save(document);
          case HealthConnectFailureKind.transient:
            final retried = queued.withAttempt();
            document = retried.attempts >= maxWriteAttempts
                ? document
                      .drop(entry.clientSessionId)
                      .copyWith(failedNotice: true)
                : document.replace(retried);
            await _save(document);
            _log(written, dropped, 'transient');
            return false;
        }
      }
    }
    if (written + dropped > 0) _log(written, dropped, null);
    return true;
  }

  /// A1 §D.1: the body half, serial, oldest first. An entry whose write
  /// permission is no longer granted is dropped (partial grants are
  /// honoured per type); after [maxWriteAttempts] transient failures an
  /// entry is dropped silently (the workout notice names workouts only).
  Future<void> _drainBody() async {
    var document = state.document;
    var written = 0;
    var dropped = 0;
    for (final entry in List<HealthConnectBodyEntry>.of(document.bodyOutbox)) {
      if (!state.canWrite(entry.type)) {
        document = document.dropBody(entry);
        dropped++;
        await _save(document);
        continue;
      }
      try {
        if (entry.isDelete) {
          await _port.deleteBodyByClientId(entry.type, entry.clientRecordId);
        } else {
          await _port.insertBody(entry);
        }
        written++;
        document = document.markBodyWritten(entry);
        await _save(document);
      } on HealthConnectFailure catch (failure) {
        switch (failure.kind) {
          case HealthConnectFailureKind.permission:
          case HealthConnectFailureKind.unavailable:
            await _refresh();
            _logBody('write', written, dropped, failure.kind.name);
            return;
          case HealthConnectFailureKind.invalid:
            document = document.dropBody(entry);
            dropped++;
            await _save(document);
          case HealthConnectFailureKind.transient:
            final retried = entry.withAttempt();
            document = retried.attempts >= maxWriteAttempts
                ? document.dropBody(entry)
                : document.replaceBody(entry, retried);
            await _save(document);
            _logBody('write', written, dropped, 'transient');
            return;
        }
      }
    }
    if (written + dropped > 0) _logBody('write', written, dropped, null);
  }

  /// A1 §D.1: a weight or height the user saved in AZM (never an import:
  /// [BodyMetricsHooks] carries typed values only). The day stops being an
  /// import (the user's value rules, §E.2); the value is written when the
  /// switch is on and that type's write permission is granted. A value that
  /// is already the last one written or imported (a restore of the device
  /// store, an import read back) is not written again.
  Future<void> recordBodySave(BodyMetricSave save) => _serial(() async {
    if (!_flag || !_started || state.unreadable) return;
    final type = _typeOf(save.kind);
    final date = healthConnectLocalDate(save.day);
    final value = switch (type) {
      HealthConnectBodyType.weight => (save.value * 100).round() / 100,
      HealthConnectBodyType.height => (save.value * 10).round() / 1000,
    };
    final mark = state.document.bodyMarks[type];
    if (mark != null && _sameValue(type, mark, date, value)) return;
    var document = state.document.withoutImport(date, type);
    await _refresh();
    if (state.syncing && state.canWrite(type)) {
      document = document
          .enqueueBody(
            HealthConnectBodyEntry(
              kind: switch (type) {
                HealthConnectBodyType.weight => HealthConnectOutboxKind.weight,
                HealthConnectBodyType.height => HealthConnectOutboxKind.height,
              },
              type: type,
              localDate: date,
              time: bodyRecordTime(save.day, save.savedAt),
              version: save.savedAt.millisecondsSinceEpoch,
              queuedAt: _now(),
              value: value,
            ),
          )
          .withMark(type, HealthConnectBodyMark(localDate: date, value: value));
    }
    if (identical(document, state.document)) return;
    await _save(document);
    await _drain();
  });

  /// A1 §D.1 removal: the user cleared [kind] of the local [day] in AZM, so
  /// AZM's own record of that day is deleted (never another app's).
  Future<void> recordBodyRemoval(BodyMetricKind kind, DateTime day) =>
      _serial(() async {
        if (!_flag || !_started || state.unreadable) return;
        final type = _typeOf(kind);
        final date = healthConnectLocalDate(day);
        var document = state.document.withoutImport(date, type);
        await _refresh();
        if (state.syncing && state.canWrite(type)) {
          final now = _now();
          document = document.enqueueBody(
            HealthConnectBodyEntry(
              kind: HealthConnectOutboxKind.delete,
              type: type,
              localDate: date,
              time: now,
              version: now.millisecondsSinceEpoch,
              queuedAt: now,
            ),
          );
        }
        if (identical(document, state.document)) return;
        await _save(document);
        await _drain();
      });

  /// A1 §D.1 (B.9): the entry instant for today, else 23:59:59 local of the
  /// chosen day.
  static DateTime bodyRecordTime(DateTime day, DateTime savedAt) {
    final local = savedAt.toLocal();
    if (local.year == day.year &&
        local.month == day.month &&
        local.day == day.day) {
      return savedAt.toUtc();
    }
    return DateTime(day.year, day.month, day.day, 23, 59, 59).toUtc();
  }

  static HealthConnectBodyType _typeOf(BodyMetricKind kind) => switch (kind) {
    BodyMetricKind.weight => HealthConnectBodyType.weight,
    BodyMetricKind.height => HealthConnectBodyType.height,
  };

  /// A height has no day of its own in AZM's device store, so only its
  /// value is compared. The tolerances cover the device store's 0.1 kg and
  /// 0.1 cm rounding.
  static bool _sameValue(
    HealthConnectBodyType type,
    HealthConnectBodyMark mark,
    String date,
    double value,
  ) => switch (type) {
    HealthConnectBodyType.weight =>
      mark.localDate == date && (mark.value - value).abs() < 0.06,
    HealthConnectBodyType.height => (mark.value - value).abs() < 0.0015,
  };

  DateTime? _lastBodySync;

  /// A1 §C.3: imports for each type whose read permission is granted. Only
  /// while the switch is on, the document readable and the values have a
  /// home (§E.1: nothing is read for a withdrawn or unknown notice).
  Future<void> _syncBody({required bool force}) async {
    if (state.unreadable || !state.syncing) return;
    final now = _now();
    final last = _lastBodySync;
    if (!force && last != null && now.difference(last) < bodyImportThrottle) {
      return;
    }
    final sink = ref.read(bodyMetricsImportSinkProvider);
    if (sink == null) return;
    _lastBodySync = now;
    for (final type in HealthConnectBodyType.values) {
      if (!state.canRead(type)) continue;
      try {
        await _importType(type, sink);
      } on HealthConnectFailure catch (failure) {
        _logBody('read', 0, 0, failure.kind.name);
        if (failure.kind == HealthConnectFailureKind.unavailable) return;
      } on Object {
        // The store refused (offline, a withdrawn notice): the token was
        // not advanced, so the next trigger re-applies the same page.
        _logBody('read', 0, 0, 'store');
      }
    }
  }

  Future<void> _importType(
    HealthConnectBodyType type,
    BodyMetricsImportSink sink,
  ) async {
    var token = state.document.changeTokens[type];
    if (token == null) return _firstRead(type, sink);
    while (true) {
      final page = await _port.getChanges(token!);
      if (page.tokenExpired || page.nextToken.isEmpty) {
        // About 30 days unused: start again over the default window.
        await _save(state.document.withToken(type, null));
        return _firstRead(type, sink);
      }
      await _apply(type, sink, page.upserts, page.deletedIds);
      // Only after the page was applied: a crash re-applies it (§E.2).
      await _save(state.document.withToken(type, page.nextToken));
      token = page.nextToken;
      if (!page.hasMore) return;
    }
  }

  /// The token is taken before the read, so a record saved between the two
  /// arrives as a change too (applied twice, which is harmless).
  Future<void> _firstRead(
    HealthConnectBodyType type,
    BodyMetricsImportSink sink,
  ) async {
    final token = await _port.getChangesToken(type);
    final since = _now().subtract(healthConnectDefaultReadWindow);
    final records = switch (type) {
      HealthConnectBodyType.weight => await _port.readWeights(since: since),
      HealthConnectBodyType.height => await _port.readHeights(since: since),
    };
    await _apply(type, sink, records, const <String>[]);
    await _save(state.document.withToken(type, token));
  }

  /// §C.4 origin filter, §E.1 ranges and §E.2's day rule.
  Future<void> _apply(
    HealthConnectBodyType type,
    BodyMetricsImportSink sink,
    List<HealthConnectBodyRecord> records,
    List<String> deletedIds,
  ) async {
    var skipped = 0;
    final latest = <String, HealthConnectBodyRecord>{};
    for (final record in records) {
      if (record.origin == azmApplicationId || !_inRange(type, record.value)) {
        skipped++;
        continue;
      }
      final date = healthConnectLocalDate(record.time.toLocal());
      final held = latest[date];
      if (held == null || record.time.isAfter(held.time)) {
        latest[date] = record;
      }
    }
    var document = state.document;
    var applied = 0;
    if (latest.isNotEmpty) {
      final held = await sink.read();
      final azmDays = <String>{
        for (final entry in held.weights) healthConnectLocalDate(entry.day),
      };
      for (final date in latest.keys.toList()..sort()) {
        final record = latest[date]!;
        final typedByAzm = switch (type) {
          HealthConnectBodyType.weight => azmDays.contains(date),
          HealthConnectBodyType.height => document.writtenBody.containsKey(
            healthConnectBodyRecordId(type, date),
          ),
        };
        if (typedByAzm && !document.imported(date, type)) {
          skipped++;
          continue;
        }
        switch (type) {
          case HealthConnectBodyType.weight:
            await sink.importWeight(at: record.time, kg: record.value);
          case HealthConnectBodyType.height:
            await sink.importHeight(at: record.time, cm: record.value * 100);
        }
        applied++;
        final value = switch (type) {
          HealthConnectBodyType.weight => (record.value * 100).round() / 100,
          HealthConnectBodyType.height => (record.value * 1000).round() / 1000,
        };
        document = document
            .withImport(date, type, record.id)
            .withMark(
              type,
              HealthConnectBodyMark(localDate: date, value: value),
            );
        state = state.copyWith(document: document);
      }
    }
    var cleared = 0;
    for (final id in deletedIds) {
      for (final MapEntry(key: date, value: types)
          in document.importedDays.entries.toList()) {
        if (types[type] != id) continue;
        final parts = date.split('-').map(int.parse).toList();
        final done = await sink.clearImported(
          kind: switch (type) {
            HealthConnectBodyType.weight => BodyMetricKind.weight,
            HealthConnectBodyType.height => BodyMetricKind.height,
          },
          day: DateTime(parts[0], parts[1], parts[2]),
        );
        // A store that cannot clear one value keeps the day marked, so a
        // newer import still replaces it (HC2-F01).
        if (done) {
          document = document.withoutImport(date, type);
          cleared++;
        }
      }
    }
    if (!identical(document, state.document) || applied + cleared > 0) {
      await _save(document);
    }
    if (applied + skipped + cleared > 0) {
      _logBody('read', applied, skipped, null, cleared: cleared);
    }
  }

  static bool _inRange(HealthConnectBodyType type, double value) =>
      switch (type) {
        HealthConnectBodyType.weight =>
          value >= importMinKg && value <= importMaxKg,
        HealthConnectBodyType.height =>
          value >= importMinMetres && value <= importMaxMetres,
      };

  /// §F.4: sign-out turns the switch off and clears the outbox, so a second
  /// account on a shared phone never writes into the first person's store.
  /// The permission is kept and nothing in Health Connect is deleted.
  Future<void> signOut() => _serial(() async {
    _lastBodySync = null;
    await _clearStore();
    state = state.copyWith(
      document: HealthConnectDocument(),
      unreadable: false,
    );
  });

  /// §F.2: after `delete_my_account` succeeded. Optionally deletes AZM's
  /// records, always revokes when connected; the store goes with the local
  /// wipe (and is cleared here too). Never throws.
  Future<HealthConnectRemoval> afterAccountDeletion({
    required bool removeRecords,
  }) => _serial(() async {
    if (!_flag) return HealthConnectRemoval.notConnected;
    final connected = state.syncing;
    final removal = await _removeIfAsked(removeRecords && connected);
    if (connected) await _quietly(_port.revokeAllPermissions);
    await _clearStore();
    state = state.copyWith(document: HealthConnectDocument());
    return connected ? removal : HealthConnectRemoval.notConnected;
  });

  /// §F.3: after `delete_training_history` succeeded. The switch stays as it
  /// was; the outbox holds workouts the server just destroyed and is
  /// emptied.
  Future<HealthConnectRemoval> afterTrainingReset({
    required bool removeRecords,
  }) => _serial(() async {
    if (!_flag) return HealthConnectRemoval.notConnected;
    final connected = state.syncing;
    final removal = await _removeIfAsked(removeRecords && connected);
    if (!state.unreadable) {
      // A1 §F: delete_training_history destroys AZM's body data too, so the
      // pending body writes and the import map go with it. The tokens stay:
      // what was imported before is not imported again.
      await _save(
        state.document.copyWith(
          outbox: const <HealthConnectEntry>[],
          bodyOutbox: const <HealthConnectBodyEntry>[],
          importedDays: const <String, Map<HealthConnectBodyType, String>>{},
          bodyMarks: const <HealthConnectBodyType, HealthConnectBodyMark>{},
        ),
      );
    }
    return connected ? removal : HealthConnectRemoval.notConnected;
  });

  /// A1 §F, RFC-0010 §F: after `reset_progress` succeeded. Weight and height
  /// stay in AZM and in Health Connect, so the checkbox removes workouts
  /// only and only the workout outbox is emptied. PRG2 calls it.
  Future<HealthConnectRemoval> afterProgressReset({
    required bool removeRecords,
  }) => _serial(() async {
    if (!_flag) return HealthConnectRemoval.notConnected;
    final connected = state.syncing;
    final removal = await _removeIfAsked(
      removeRecords && connected,
      includeBody: false,
    );
    if (!state.unreadable) {
      await _save(
        state.document.copyWith(outbox: const <HealthConnectEntry>[]),
      );
    }
    return connected ? removal : HealthConnectRemoval.notConnected;
  });

  /// §F.3: after the health notice was withdrawn. There will be nothing to
  /// write, so the switch goes off, the outbox is cleared and the
  /// permissions are revoked.
  Future<HealthConnectRemoval> afterHealthNoticeWithdrawn({
    required bool removeRecords,
  }) => _serial(() async {
    if (!_flag) return HealthConnectRemoval.notConnected;
    final connected = state.syncing;
    final removal = await _removeIfAsked(removeRecords && connected);
    if (connected) await _quietly(_port.revokeAllPermissions);
    await _save(HealthConnectDocument());
    return connected ? removal : HealthConnectRemoval.notConnected;
  });

  Future<HealthConnectRemoval> _removeIfAsked(
    bool remove, {
    bool includeBody = true,
  }) async {
    if (!remove) return HealthConnectRemoval.kept;
    try {
      await _port.deleteAllRecords(includeBody: includeBody);
      return HealthConnectRemoval.removed;
    } on Object {
      return HealthConnectRemoval.failed;
    }
  }

  Future<void> _save(HealthConnectDocument next) async {
    state = state.copyWith(document: next, unreadable: false);
    try {
      await _store.write(next);
    } on Object {
      // Kept for this run; the next write tries again.
    }
  }

  Future<void> _clearStore() async {
    try {
      await _store.clear();
    } on Object {
      // Unreachable storage: the account wipe's prefix sweep tries again.
    }
  }

  Future<void> _quietly(Future<void> Function() call) async {
    try {
      await call();
    } on Object {
      // Best effort: Health Connect may be missing or busy.
    }
  }

  /// RFC-0006 observability: counts and the failure class only, debug
  /// builds only (S19-F20). No titles, times or ids.
  void _logBody(
    String direction,
    int done,
    int skipped,
    String? failure, {
    int cleared = 0,
  }) {
    if (kDebugMode) {
      debugPrint(
        'health_connect body $direction: done=$done skipped=$skipped '
        'cleared=$cleared failure=${failure ?? 'none'}',
      );
    }
  }

  void _log(int written, int dropped, String? failure) {
    if (kDebugMode) {
      debugPrint(
        'health_connect drain: written=$written dropped=$dropped '
        'failure=${failure ?? 'none'}',
      );
    }
  }
}

final healthConnectControllerProvider =
    NotifierProvider<HealthConnectController, HealthConnectState>(
      HealthConnectController.new,
    );
