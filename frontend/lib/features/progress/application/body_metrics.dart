import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/data_rights.dart';
import '../../auth/application/session_controller.dart';
import '../../profile/application/device_profile.dart';
import '../../workout/application/active_workout_controller.dart'
    show workoutClockProvider;
import '../../workout/application/workout_preferences.dart'
    show
        BodyMetricsController,
        BodyMetricsWriteOutcome,
        bodyMetricsControllerProvider,
        bodyMetricsStoreProvider;
import '../../workout/domain/body_metrics.dart' as device show BodyMetrics;

// ---------------------------------------------------------------------------
// RP4 (D-043, F18) and BEP1c (RFC-0007 §C.1, §E, D-049): the weight log and
// height behind the Report's Weight and BMI cards, the result screen's weight
// card and onboarding's rulers.
//
// Where they live depends on the account ([BodyMetricsAccess]):
//
// - a guest keeps them on this device only (ADR-0008 §2): RP3's
//   `azm.body_metrics.v1` and RP5's device profile;
// - a permanent account with an in-force health notice stores them in
//   `body_measurements` through [SupabaseBodyMetricsSource] (data-access
//   1.5.0), one row per local day; values entered on this device before are
//   copied up once and then dropped (Q-6, [bodyMetricsDeviceCopyProvider]);
// - a permanent account without one keeps nothing anywhere; a write asks
//   for the notice instead (RFC-0005 §C.5).
//
// BOD1a (RFC-0007 A1, D-057): seeing the cards is no longer tied to where
// values are kept. Everyone sees them ([reportBodyMetricsProvider]); what a
// save does is [bodyMetricsStorageFor] and [bodyMetricsWriterProvider], the
// one storage gate.
// ---------------------------------------------------------------------------

/// One logged body weight, canonical kilograms, on a local calendar day.
class WeightEntry {
  const WeightEntry({required this.day, required this.kg});

  /// The local day the weight is for (one entry per day, RP4-D04).
  final DateTime day;
  final double kg;
}

/// The caller's weight series (oldest first) and current height.
class BodyMetrics {
  const BodyMetrics({this.weights = const <WeightEntry>[], this.heightCm});

  static const BodyMetrics empty = BodyMetrics();

  final List<WeightEntry> weights;
  final double? heightCm;

  WeightEntry? get latest => weights.isEmpty ? null : weights.last;
  double? get latestKg => latest?.kg;

  double? get heaviestKg => weights.isEmpty
      ? null
      : weights.map((entry) => entry.kg).reduce((a, b) => a > b ? a : b);

  double? get lightestKg => weights.isEmpty
      ? null
      : weights.map((entry) => entry.kg).reduce((a, b) => a < b ? a : b);

  /// RFC-0007 Q-5: the latest weight logged on or before [day] (a local
  /// date), or null when there is none. A history row's calorie estimate
  /// uses it.
  double? weightOn(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    double? found;
    for (final entry in weights) {
      if (entry.day.isAfter(date)) break;
      found = entry.kg;
    }
    return found;
  }
}

/// Where the weight log lives. Writes are idempotent: logging a day that
/// already has a weight replaces it, so a retried save cannot add a second
/// row (AGENTS.md "All user writes must be idempotent").
abstract interface class BodyMetricsSource {
  /// True when this source stores and returns the user's values.
  bool get connected;

  Future<BodyMetrics> read();

  Future<void> logWeight({required DateTime day, required double kg});

  Future<void> setHeight({required double cm});
}

/// A guest's source, and a permanent account's while the health notice is
/// not in force: nothing stored, nothing accepted.
class UnconnectedBodyMetricsSource implements BodyMetricsSource {
  const UnconnectedBodyMetricsSource();

  @override
  bool get connected => false;

  @override
  Future<BodyMetrics> read() async => BodyMetrics.empty;

  @override
  Future<void> logWeight({required DateTime day, required double kg}) =>
      Future<void>.error(UnsupportedError('weight log not connected'));

  @override
  Future<void> setHeight({required double cm}) =>
      Future<void>.error(UnsupportedError('height not connected'));
}

/// `body_measurements` through the backend boundary (data-access 1.5.0,
/// RFC-0007 §C.1). With `SupabaseBackend` these are the contract's PostgREST
/// calls; with `MockBackend` (the mock) its in-memory rows under the same
/// policies.
///
/// Each write is the day upsert with only the one value named in `columns`,
/// so a weight and a height of one day merge into one row and a retry leaves
/// the same values; `201` and `200` are both success. A `forbidden` answer
/// (`403 42501`: the notice was withdrawn elsewhere) calls [onForbidden] so
/// the app re-reads the consent status, then rethrows.
class SupabaseBodyMetricsSource implements BodyMetricsSource {
  SupabaseBodyMetricsSource(
    this._backend, {
    required this.now,
    this.onForbidden,
    this.onSaved,
  });

  final AzmBackend _backend;

  /// Stamps `measured_at`.
  final DateTime Function() now;
  final void Function()? onForbidden;

  /// HC2's save hook ([BodyMetricsHooks]): told after each stored typed
  /// value, never for an import.
  final void Function(BodyMetricSave save)? onSaved;

  @override
  bool get connected => true;

  @override
  Future<BodyMetrics> read() async {
    final weights = await _backend.fetchWeightMeasurements();
    final height = await _backend.fetchLatestHeightMeasurement();
    return BodyMetrics(
      weights: <WeightEntry>[
        for (final row in weights)
          if (row.weightKg case final kg?)
            WeightEntry(day: row.localDate, kg: kg),
      ],
      heightCm: height?.heightM == null ? null : _cm(height!.heightM!),
    );
  }

  @override
  Future<void> logWeight({required DateTime day, required double kg}) async {
    final savedAt = now();
    final rounded = (kg * 100).round() / 100;
    await _write(
      () => _backend.upsertBodyMeasurement(
        clientMeasurementId: ClientIds.newId(),
        measuredAt: measuredAtFor(day, savedAt),
        weightKg: rounded,
      ),
    );
    onSaved?.call(
      BodyMetricSave(
        kind: BodyMetricKind.weight,
        day: DateTime(day.year, day.month, day.day),
        value: rounded,
        savedAt: savedAt.toUtc(),
      ),
    );
  }

  @override
  Future<void> setHeight({required double cm}) async {
    final savedAt = now();
    await _write(
      () => _backend.upsertBodyMeasurement(
        clientMeasurementId: ClientIds.newId(),
        measuredAt: savedAt.toUtc(),
        heightM: (cm * 10).round() / 1000,
      ),
    );
    final local = savedAt.toLocal();
    onSaved?.call(
      BodyMetricSave(
        kind: BodyMetricKind.height,
        day: DateTime(local.year, local.month, local.day),
        value: cm,
        savedAt: savedAt.toUtc(),
      ),
    );
  }

  Future<void> _write(Future<BodyMeasurementRow> Function() call) async {
    try {
      await call();
    } on AzmFailure catch (failure) {
      if (failure.kind == AzmErrorKind.forbidden) onForbidden?.call();
      rethrow;
    }
  }

  /// The instant sent for a weight logged for the local [day]: now for
  /// today, else local noon of that day, so the server's profile-timezone
  /// day is the same date unless the two zones are more than 12 hours apart.
  static DateTime measuredAtFor(DateTime day, DateTime now) {
    final local = now.toLocal();
    if (day.year == local.year &&
        day.month == local.month &&
        day.day == local.day) {
      return now.toUtc();
    }
    return DateTime(day.year, day.month, day.day, 12).toUtc();
  }

  /// Metres (three decimals stored) to centimetres, to 0.1 cm.
  static double _cm(double metres) => (metres * 1000).round() / 10;
}

/// The clock the source stamps `measured_at` with: the app's own workout
/// clock, so a weight entered on the result screen and the session it
/// follows read the same time (tests run both on one manual clock).
final bodyMetricsClockProvider = Provider<DateTime Function()>(
  (ref) => ref.watch(workoutClockProvider).now,
);

/// Whether the signed-in user's health notice is in force (the consent status
/// read, data-access 1.3.0). Re-read when the account changes and after a
/// withdrawal or renewal (`privacy_controller.dart` invalidates it).
final healthNoticeInForceProvider = FutureProvider<bool>((ref) async {
  ref.watch(sessionControllerProvider.select((s) => s.profile?.userId));
  final grants = await ref.watch(backendProvider).fetchConsentStatus();
  return ConsentOverview(grants).recordingTraining;
});

/// Where the signed-in user's weight and height live.
enum BodyMetricsAccess {
  /// A guest (or no session): this device only (ADR-0008 §2).
  device,

  /// A permanent account with an in-force health notice:
  /// `body_measurements`.
  server,

  /// A permanent account whose health notice is withdrawn or not accepted:
  /// nothing is stored; a write asks for the notice.
  notRecording,

  /// A permanent account whose consent status is still loading or could not
  /// be read: nothing is stored until it is known.
  pending,
}

final bodyMetricsAccessProvider = Provider<BodyMetricsAccess>((ref) {
  final (signedIn, guest) = ref.watch(
    sessionControllerProvider.select((s) => (s.isSignedIn, s.isGuest)),
  );
  if (!signedIn || guest) return BodyMetricsAccess.device;
  return switch (ref.watch(healthNoticeInForceProvider)) {
    AsyncData(value: true) => BodyMetricsAccess.server,
    AsyncData(value: false) => BodyMetricsAccess.notRecording,
    _ => BodyMetricsAccess.pending,
  };
});

final bodyMetricsSourceProvider = Provider<BodyMetricsSource>((ref) {
  if (ref.watch(bodyMetricsAccessProvider) != BodyMetricsAccess.server) {
    return const UnconnectedBodyMetricsSource();
  }
  final hooks = ref.watch(bodyMetricsHooksProvider);
  return SupabaseBodyMetricsSource(
    ref.watch(backendProvider),
    now: ref.watch(bodyMetricsClockProvider),
    onForbidden: () => ref.invalidate(healthNoticeInForceProvider),
    onSaved: hooks.saved,
  );
});

/// RFC-0007 §E / Q-6: once the health notice is confirmed in force for a
/// permanent account (including a guest who upgraded, SA1), the weight and
/// height entered on this device before — RP3's `azm.body_metrics.v1` and
/// RP5's device profile — are uploaded with the same day upsert, then the
/// device copies are removed so there is one source. Silent, no new prompt.
///
/// Runs at most once per account and app run (a provider, so concurrent
/// readers share one run); a failed upload keeps the device copies for the
/// next run. Completes with whether anything was uploaded; never throws.
final bodyMetricsDeviceCopyProvider = FutureProvider<bool>((ref) async {
  if (ref.watch(bodyMetricsAccessProvider) != BodyMetricsAccess.server) {
    return false;
  }
  final userId = ref.watch(
    sessionControllerProvider.select((s) => s.profile?.userId),
  );
  if (userId == null) return false;
  final source = ref.read(bodyMetricsSourceProvider);
  final store = ref.read(bodyMetricsStoreProvider);
  final profiles = ref.read(deviceProfileStoreProvider);
  final deviceProfile = ref.read(deviceProfileControllerProvider.notifier);
  final refreshTick = ref.read(bodyMetricsRefreshTickProvider.notifier);
  final now = ref.read(bodyMetricsClockProvider)();
  // An unreadable store holds nothing to copy; the other one still counts.
  Future<T?> orNull<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on Object {
      return null;
    }
  }

  try {
    final stored = await orNull(store.read);
    final profile = await orNull(() => profiles.read(userId));
    final weightKg = stored?.weightKg ?? profile?.weightKg;
    final heightCm = stored?.heightCm ?? profile?.heightCm;
    if (weightKg == null && heightCm == null) return false;
    if (weightKg != null) {
      // RP3 stamped when the weight was entered; onboarding did not.
      final at = stored?.weightKg != null ? stored?.weightRecordedAt : null;
      final day = (at == null || at.isAfter(now) ? now : at).toLocal();
      await source.logWeight(
        day: DateTime(day.year, day.month, day.day),
        kg: weightKg,
      );
    }
    if (heightCm != null) await source.setHeight(cm: heightCm);
    await store.clear();
    await deviceProfile.clearBodyFields();
    refreshTick.state++;
    return true;
  } on Object {
    return false;
  }
});

/// Bumped after each successful weight or height write so
/// [bodyMetricsProvider] re-reads.
final bodyMetricsRefreshTickProvider = StateProvider<int>((ref) => 0);

final bodyMetricsProvider = FutureProvider.autoDispose<BodyMetrics>((ref) {
  ref.watch(bodyMetricsRefreshTickProvider);
  ref.watch(enrollmentRefreshTickProvider);
  final source = ref.watch(bodyMetricsSourceProvider);
  // Starts the Q-6 copy without waiting for it: the read never depends on
  // the device stores, and a copy that uploads bumps the tick, so this
  // re-reads with the copied values.
  if (source.connected) ref.read(bodyMetricsDeviceCopyProvider);
  // HC2 (RFC-0006 A1 §C.3): opening the Report asks for a Health Connect
  // import; an import that lands bumps the tick.
  ref.read(bodyMetricsHooksProvider).requestImport();
  return source.read();
});

/// The weights a history row's calorie estimate looks up (RFC-0007 Q-5,
/// [BodyMetrics.weightOn]): the account's series for a permanent account,
/// a guest's one device weight on the day it was entered (RFC-0006 §B.4
/// allows it), otherwise none, so every estimate reads "—".
final calorieWeightsProvider = Provider.autoDispose<BodyMetrics>((ref) {
  switch (ref.watch(bodyMetricsAccessProvider)) {
    case BodyMetricsAccess.server:
      return ref.watch(bodyMetricsProvider).valueOrNull ?? BodyMetrics.empty;
    case BodyMetricsAccess.device:
      final device = ref.watch(bodyMetricsControllerProvider);
      final kg = device.weightKg;
      final at = device.weightRecordedAt?.toLocal();
      if (kg == null || at == null) return BodyMetrics.empty;
      return BodyMetrics(
        weights: <WeightEntry>[
          WeightEntry(day: DateTime(at.year, at.month, at.day), kg: kg),
        ],
      );
    case BodyMetricsAccess.notRecording:
    case BodyMetricsAccess.pending:
      return BodyMetrics.empty;
  }
});

/// Accepted ranges for an entry, kg and cm (the rulers' ends).
const double minWeightKg = 20;
const double maxWeightKg = 300;
const double minHeightCm = 100;
const double maxHeightCm = 250;

/// BOD1a (RFC-0007 A1 §2): where a weight or height entered now would be
/// kept, by [BodyMetricsAccess]. The storage half of the gate; the Report
/// shows its cards whatever this answers.
enum BodyMetricsStorage {
  /// A guest: `azm.body_metrics.v1` on this phone only (ADR-0008 §2).
  device,

  /// A permanent account with an in-force health notice:
  /// `body_measurements` (RFC-0007 §C.1).
  account,

  /// The health notice is withdrawn or not accepted: nothing anywhere; the
  /// sheets explain and point to "Resume recording" (RFC-0005 §C.5).
  none,

  /// A permanent account whose consent status is not known yet: a save
  /// reads it again first and keeps nothing until it is known.
  unknown,
}

BodyMetricsStorage bodyMetricsStorageFor(BodyMetricsAccess access) =>
    switch (access) {
      BodyMetricsAccess.device => BodyMetricsStorage.device,
      BodyMetricsAccess.server => BodyMetricsStorage.account,
      BodyMetricsAccess.notRecording => BodyMetricsStorage.none,
      BodyMetricsAccess.pending => BodyMetricsStorage.unknown,
    };

/// BOD1a (RFC-0007 A1 §2): the values the Report's Weight and BMI cards
/// show, for every caller. A permanent account with the notice reads its
/// series ([bodyMetricsProvider], loading and errors included); a guest
/// reads the one weight and height kept on this phone; anyone else reads
/// nothing, so the cards show their "--" empty states.
final reportBodyMetricsProvider = Provider.autoDispose<AsyncValue<BodyMetrics>>(
  (ref) {
    switch (ref.watch(bodyMetricsAccessProvider)) {
      case BodyMetricsAccess.server:
        return ref.watch(bodyMetricsProvider);
      case BodyMetricsAccess.device:
        final device = ref.watch(bodyMetricsControllerProvider);
        final kg = device.weightKg;
        final at =
            (device.weightRecordedAt ?? ref.read(bodyMetricsClockProvider)())
                .toLocal();
        return AsyncData<BodyMetrics>(
          BodyMetrics(
            weights: <WeightEntry>[
              if (kg != null)
                WeightEntry(day: DateTime(at.year, at.month, at.day), kg: kg),
            ],
            heightCm: device.heightCm,
          ),
        );
      case BodyMetricsAccess.notRecording:
      case BodyMetricsAccess.pending:
        return const AsyncData<BodyMetrics>(BodyMetrics.empty);
    }
  },
);

/// What became of a weight or height entered in a Report sheet.
enum BodyMetricsSaveResult {
  /// Kept where [BodyMetricsStorage] says.
  saved,

  /// The health notice is not in force: nothing was kept anywhere.
  notRecording,

  /// Not kept (offline, server error, consent status still unknown); the
  /// sheet shows its failure line and nothing is queued.
  failed,
}

/// BOD1a: the one write path behind the Report's sheets. It asks
/// [bodyMetricsStorageFor] at the moment of saving, so no value reaches the
/// device or the account without the gate: a guest's goes to the phone
/// through RP3's [bodyMetricsControllerProvider], an account's through
/// [bodyMetricsSourceProvider] (the day upsert, idempotent), and nothing is
/// written while the notice is withdrawn or unknown.
class BodyMetricsWriter {
  BodyMetricsWriter(this._ref);

  final Ref _ref;

  Future<BodyMetricsSaveResult> logWeight({
    required DateTime day,
    required double kg,
  }) async {
    if (kg < minWeightKg || kg > maxWeightKg) {
      return BodyMetricsSaveResult.failed;
    }
    return _save(
      device: (controller) => controller.setWeightKg(
        kg,
        SupabaseBodyMetricsSource.measuredAtFor(
          day,
          _ref.read(bodyMetricsClockProvider)(),
        ),
      ),
      account: (source) => source.logWeight(day: day, kg: kg),
    );
  }

  Future<BodyMetricsSaveResult> setHeight({required double cm}) async {
    if (cm < minHeightCm || cm > maxHeightCm) {
      return BodyMetricsSaveResult.failed;
    }
    return _save(
      device: (controller) => controller.setHeightCm(cm),
      account: (source) => source.setHeight(cm: cm),
    );
  }

  Future<BodyMetricsSaveResult> _save({
    required Future<BodyMetricsWriteOutcome> Function(
      BodyMetricsController controller,
    )
    device,
    required Future<void> Function(BodyMetricsSource source) account,
  }) async {
    switch (bodyMetricsStorageFor(_ref.read(bodyMetricsAccessProvider))) {
      case BodyMetricsStorage.device:
        final outcome = await device(
          _ref.read(bodyMetricsControllerProvider.notifier),
        );
        return outcome == BodyMetricsWriteOutcome.saved
            ? BodyMetricsSaveResult.saved
            : BodyMetricsSaveResult.failed;
      case BodyMetricsStorage.account:
        final source = _ref.read(bodyMetricsSourceProvider);
        if (!source.connected) return BodyMetricsSaveResult.failed;
        try {
          await account(source);
        } on AzmFailure catch (failure) {
          return failure.kind == AzmErrorKind.forbidden
              ? BodyMetricsSaveResult.notRecording
              : BodyMetricsSaveResult.failed;
        } on Object {
          return BodyMetricsSaveResult.failed;
        }
        _ref.read(bodyMetricsRefreshTickProvider.notifier).state++;
        return BodyMetricsSaveResult.saved;
      case BodyMetricsStorage.none:
        return BodyMetricsSaveResult.notRecording;
      case BodyMetricsStorage.unknown:
        // Ask again; the next save may know. Nothing is kept meanwhile.
        _ref.invalidate(healthNoticeInForceProvider);
        return BodyMetricsSaveResult.failed;
    }
  }
}

final bodyMetricsWriterProvider = Provider<BodyMetricsWriter>(
  BodyMetricsWriter.new,
);
// ---------------------------------------------------------------------------
// HC2 (RFC-0006 A1 §D.1, §E, D-057): the save and import hooks. Health
// Connect (`features/health_connect`) listens to [BodyMetricsHooks] through
// `app/state/health_connect_triggers.dart` and lands what it imports through
// [bodyMetricsImportSinkProvider]; nothing here knows Health Connect.
// ---------------------------------------------------------------------------

enum BodyMetricKind { weight, height }

/// A weight or height the user saved in AZM (never an import).
class BodyMetricSave {
  const BodyMetricSave({
    required this.kind,
    required this.day,
    required this.value,
    required this.savedAt,
  });

  final BodyMetricKind kind;

  /// The local day the value is for.
  final DateTime day;

  /// Kilograms for a weight, centimetres for a height.
  final double value;

  /// The save instant (UTC).
  final DateTime savedAt;
}

/// The two hook streams. Synchronous broadcasts: a listener runs inside the
/// save, before the caller re-reads.
class BodyMetricsHooks {
  final StreamController<BodyMetricSave> _saves =
      StreamController<BodyMetricSave>.broadcast(sync: true);
  final StreamController<void> _imports = StreamController<void>.broadcast(
    sync: true,
  );

  Stream<BodyMetricSave> get saves => _saves.stream;

  /// The Report opened (or re-read): a good moment to import.
  Stream<void> get importRequests => _imports.stream;

  void saved(BodyMetricSave save) {
    if (!_saves.isClosed) _saves.add(save);
  }

  void requestImport() {
    if (!_imports.isClosed) _imports.add(null);
  }

  void close() {
    unawaited(_saves.close());
    unawaited(_imports.close());
  }
}

final bodyMetricsHooksProvider = Provider<BodyMetricsHooks>((ref) {
  final hooks = BodyMetricsHooks();
  ref.onDispose(hooks.close);
  return hooks;
});

/// A1 §E.1: where a value imported from Health Connect lands, routed like a
/// typed value but never through [BodyMetricsHooks] (so it is never written
/// back under AZM's name).
abstract interface class BodyMetricsImportSink {
  /// The values AZM holds now, for the day rule (A1 §E.2).
  Future<BodyMetrics> read();

  Future<void> importWeight({required DateTime at, required double kg});

  Future<void> importHeight({required DateTime at, required double cm});

  /// Clears the imported value of the local [day] (A1 §E.2 deletion; the
  /// caller knows the day still holds the import). False when this store
  /// cannot clear one value.
  Future<bool> clearImported({
    required BodyMetricKind kind,
    required DateTime day,
  });
}

/// A permanent account with an in-force notice: `body_measurements` through
/// the same day upsert as a typed value (data-access 1.5.0), with
/// `measured_at` the record's time.
class ServerBodyMetricsImportSink implements BodyMetricsImportSink {
  ServerBodyMetricsImportSink(this._backend, this._source, this._changed);

  final AzmBackend _backend;
  final BodyMetricsSource _source;
  final void Function() _changed;

  @override
  Future<BodyMetrics> read() => _source.read();

  @override
  Future<void> importWeight({required DateTime at, required double kg}) async {
    await _backend.upsertBodyMeasurement(
      clientMeasurementId: ClientIds.newId(),
      measuredAt: at.toUtc(),
      weightKg: (kg * 100).round() / 100,
    );
    _changed();
  }

  @override
  Future<void> importHeight({required DateTime at, required double cm}) async {
    await _backend.upsertBodyMeasurement(
      clientMeasurementId: ClientIds.newId(),
      measuredAt: at.toUtc(),
      heightM: (cm * 10).round() / 1000,
    );
    _changed();
  }

  /// Data-access 1.5.0 has no call that clears one value of a day
  /// (HC2-F01): the imported value stays until the user edits it.
  @override
  Future<bool> clearImported({
    required BodyMetricKind kind,
    required DateTime day,
  }) async => false;
}

/// A guest: RP3's one device weight and height (`azm.body_metrics.v1`,
/// ADR-0008 §2). A newer import replaces the weight; an older one is
/// skipped, because the device keeps only the latest.
class DeviceBodyMetricsImportSink implements BodyMetricsImportSink {
  DeviceBodyMetricsImportSink(this._ref);

  final Ref _ref;

  Future<device.BodyMetrics> _stored() async =>
      await _ref.read(bodyMetricsStoreProvider).read() ??
      const device.BodyMetrics();

  Future<void> _store(device.BodyMetrics next) async {
    await _ref.read(bodyMetricsStoreProvider).write(next);
    _ref.invalidate(bodyMetricsControllerProvider);
    _ref.read(bodyMetricsRefreshTickProvider.notifier).state++;
  }

  @override
  Future<BodyMetrics> read() async {
    final stored = await _stored();
    final kg = stored.weightKg;
    final at = stored.weightRecordedAt?.toLocal();
    return BodyMetrics(
      weights: <WeightEntry>[
        if (kg != null && at != null)
          WeightEntry(day: DateTime(at.year, at.month, at.day), kg: kg),
      ],
      heightCm: stored.heightCm,
    );
  }

  @override
  Future<void> importWeight({required DateTime at, required double kg}) async {
    final stored = await _stored();
    final current = stored.weightRecordedAt;
    if (current != null && !at.isAfter(current)) return;
    await _store(stored.withWeight((kg * 10).round() / 10, at));
  }

  @override
  Future<void> importHeight({required DateTime at, required double cm}) async {
    final stored = await _stored();
    await _store(stored.withHeight((cm * 10).round() / 10));
  }

  @override
  Future<bool> clearImported({
    required BodyMetricKind kind,
    required DateTime day,
  }) async {
    final stored = await _stored();
    switch (kind) {
      case BodyMetricKind.weight:
        final at = stored.weightRecordedAt?.toLocal();
        if (stored.weightKg == null ||
            at == null ||
            DateTime(at.year, at.month, at.day) != day) {
          return true;
        }
        await _store(device.BodyMetrics(heightCm: stored.heightCm));
      case BodyMetricKind.height:
        if (stored.heightCm == null) return true;
        await _store(
          device.BodyMetrics(
            weightKg: stored.weightKg,
            weightRecordedAt: stored.weightRecordedAt,
          ),
        );
    }
    return true;
  }
}

/// A1 §E.1 routing: the account for a permanent user with an in-force
/// notice, the device for a guest, and nothing (null: nothing is read) for a
/// withdrawn or still-unknown notice.
final bodyMetricsImportSinkProvider = Provider<BodyMetricsImportSink?>((ref) {
  switch (ref.watch(bodyMetricsAccessProvider)) {
    case BodyMetricsAccess.server:
      return ServerBodyMetricsImportSink(
        ref.watch(backendProvider),
        ref.watch(bodyMetricsSourceProvider),
        () => ref.read(bodyMetricsRefreshTickProvider.notifier).state++,
      );
    case BodyMetricsAccess.device:
      return DeviceBodyMetricsImportSink(ref);
    case BodyMetricsAccess.notRecording:
    case BodyMetricsAccess.pending:
      return null;
  }
});
