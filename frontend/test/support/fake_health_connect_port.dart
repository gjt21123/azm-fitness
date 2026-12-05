import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart'
    as progress;
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// HC1 (RFC-0006 criterion 1) and HC2 (A1 criterion 1): the
/// [HealthConnectPort] every Dart test uses. It behaves like Health
/// Connect's store on one phone: grants, an upsert keyed by client record id
/// (versioned for weight and height), deletion of AZM's own records only,
/// other apps' weights and heights, a change log read through tokens, and
/// scripted failures.
class FakeHealthConnectPort implements HealthConnectPort {
  FakeHealthConnectPort({
    this.availabilityValue = HealthConnectAvailability.available,
    Set<String>? granted,
    Set<String>? grantOnRequest,
  }) : granted = granted ?? <String>{},
       grantOnRequest = grantOnRequest ?? HealthConnectPermissions.all;

  HealthConnectAvailability availabilityValue;
  Set<String> granted;

  /// What the next permission screen grants (empty: denied or cancelled).
  Set<String> grantOnRequest;

  /// Records by client record id, as Health Connect would keep them.
  final Map<String, HealthConnectEntry> sessions =
      <String, HealthConnectEntry>{};
  final Map<String, int> calories = <String, int>{};

  /// Another app's records, which AZM's deletion must never touch.
  int foreignRecords = 1;

  /// Failures thrown by the next calls of [write], in order.
  final List<HealthConnectFailureKind> writeFailures =
      <HealthConnectFailureKind>[];
  HealthConnectFailureKind? deleteFailure;

  /// AZM's own weight and height records, by client record id.
  final Map<String, HealthConnectBodyEntry> bodyRecords =
      <String, HealthConnectBodyEntry>{};

  /// Every weight and height in the store, other apps' and AZM's (the
  /// latter with [azmApplicationId] as origin), by record id.
  final Map<HealthConnectBodyType, Map<String, HealthConnectBodyRecord>> store =
      <HealthConnectBodyType, Map<String, HealthConnectBodyRecord>>{
        for (final type in HealthConnectBodyType.values)
          type: <String, HealthConnectBodyRecord>{},
      };

  /// The change log per type: an upsert carries the record, a deletion only
  /// its id.
  final Map<HealthConnectBodyType, List<(HealthConnectBodyRecord?, String)>>
  changeLog = <HealthConnectBodyType, List<(HealthConnectBodyRecord?, String)>>{
    for (final type in HealthConnectBodyType.values)
      type: <(HealthConnectBodyRecord?, String)>[],
  };

  /// Tokens Health Connect reports as expired.
  final Set<String> expiredTokens = <String>{};

  /// Changes per `getChanges` page.
  int changesPageSize = 1000;

  /// Failures thrown by the next body calls (reads and writes), in order.
  final List<HealthConnectFailureKind> bodyFailures =
      <HealthConnectFailureKind>[];

  Set<String>? lastRequested;
  bool? lastDeleteIncludedBody;
  int readCount = 0;
  int changesCount = 0;
  int bodyWriteCount = 0;
  int _nextId = 0;

  /// Another app (a scale) saves a weight or height.
  HealthConnectBodyRecord addForeign(
    HealthConnectBodyType type, {
    required DateTime time,
    required double value,
    String origin = 'com.example.scale',
    String? id,
  }) {
    final record = HealthConnectBodyRecord(
      id: id ?? 'hc-${_nextId++}',
      time: time.toUtc(),
      value: value,
      origin: origin,
    );
    store[type]![record.id] = record;
    changeLog[type]!.add((record, record.id));
    return record;
  }

  /// The user deletes a record in the other app or in Health Connect.
  void deleteForeign(HealthConnectBodyType type, String id) {
    store[type]!.remove(id);
    changeLog[type]!.add((null, id));
  }

  void _throwBodyFailure() {
    if (bodyFailures.isNotEmpty) {
      throw HealthConnectFailure(bodyFailures.removeAt(0));
    }
  }

  void _requireRead(HealthConnectBodyType type) {
    if (!granted.contains(HealthConnectPermissions.read(type))) {
      throw const HealthConnectFailure(HealthConnectFailureKind.permission);
    }
  }

  int requestCount = 0;
  int writeCount = 0;
  int deleteCount = 0;
  int revokeCount = 0;
  int openHealthConnectCount = 0;
  int openPlayStoreCount = 0;

  /// Calls to [write] in flight, to prove the drain is serial.
  int _inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<HealthConnectAvailability> availability() async => availabilityValue;

  @override
  Future<Set<String>> grantedPermissions() async => Set<String>.of(granted);

  @override
  Future<Set<String>> requestPermissions({
    Set<String> permissions = HealthConnectPermissions.all,
  }) async {
    requestCount++;
    lastRequested = permissions;
    granted = {...granted, ...grantOnRequest.intersection(permissions)};
    return Set<String>.of(granted);
  }

  @override
  Future<void> write(HealthConnectEntry entry) async {
    _inFlight++;
    if (_inFlight > maxInFlight) maxInFlight = _inFlight;
    try {
      await Future<void>.value();
      writeCount++;
      if (writeFailures.isNotEmpty) {
        throw HealthConnectFailure(writeFailures.removeAt(0));
      }
      if (!granted.contains(HealthConnectPermissions.exercise)) {
        throw const HealthConnectFailure(HealthConnectFailureKind.permission);
      }
      sessions[entry.sessionRecordId] = entry;
      final kcal = entry.activeKcal;
      if (kcal != null) {
        if (!granted.contains(HealthConnectPermissions.calories)) {
          throw const HealthConnectFailure(HealthConnectFailureKind.permission);
        }
        calories[entry.caloriesRecordId] = kcal;
      }
    } finally {
      _inFlight--;
    }
  }

  @override
  Future<void> deleteAllRecords({bool includeBody = true}) async {
    deleteCount++;
    lastDeleteIncludedBody = includeBody;
    final failure = deleteFailure;
    if (failure != null) throw HealthConnectFailure(failure);
    if (!granted.contains(HealthConnectPermissions.exercise)) {
      throw const HealthConnectFailure(HealthConnectFailureKind.permission);
    }
    sessions.clear();
    calories.clear();
    if (includeBody) {
      bodyRecords.clear();
      for (final records in store.values) {
        records.removeWhere((_, r) => r.origin == azmApplicationId);
      }
    }
  }

  @override
  Future<List<HealthConnectBodyRecord>> readWeights({
    required DateTime since,
  }) => _read(HealthConnectBodyType.weight, since);

  @override
  Future<List<HealthConnectBodyRecord>> readHeights({
    required DateTime since,
  }) => _read(HealthConnectBodyType.height, since);

  Future<List<HealthConnectBodyRecord>> _read(
    HealthConnectBodyType type,
    DateTime since,
  ) async {
    readCount++;
    _throwBodyFailure();
    _requireRead(type);
    // Like the channel without its filter: AZM's own records come back too,
    // so the Dart origin filter is what drops them.
    return store[type]!.values.where((r) => !r.time.isBefore(since)).toList();
  }

  @override
  Future<String> getChangesToken(HealthConnectBodyType type) async {
    _throwBodyFailure();
    _requireRead(type);
    return '${type.name}:${changeLog[type]!.length}';
  }

  @override
  Future<HealthConnectBodyChanges> getChanges(String token) async {
    changesCount++;
    _throwBodyFailure();
    if (expiredTokens.contains(token)) {
      return const HealthConnectBodyChanges(tokenExpired: true);
    }
    final parts = token.split(':');
    final type = HealthConnectBodyType.values.byName(parts[0]);
    _requireRead(type);
    final from = int.parse(parts[1]);
    final log = changeLog[type]!;
    final to = (from + changesPageSize).clamp(0, log.length);
    final page = log.sublist(from, to);
    return HealthConnectBodyChanges(
      upserts: <HealthConnectBodyRecord>[
        for (final (record, _) in page) ?record,
      ],
      deletedIds: <String>[
        for (final (record, id) in page)
          if (record == null) id,
      ],
      nextToken: '${type.name}:$to',
      hasMore: to < log.length,
    );
  }

  @override
  Future<void> insertBody(HealthConnectBodyEntry entry) async {
    bodyWriteCount++;
    await Future<void>.value();
    _throwBodyFailure();
    if (!granted.contains(HealthConnectPermissions.write(entry.type))) {
      throw const HealthConnectFailure(HealthConnectFailureKind.permission);
    }
    final existing = bodyRecords[entry.clientRecordId];
    // The versioned upsert: an older or equal version is ignored.
    if (existing != null && existing.version >= entry.version) return;
    bodyRecords[entry.clientRecordId] = entry;
    final id = 'azm-record-${entry.clientRecordId}';
    final record = HealthConnectBodyRecord(
      id: id,
      time: entry.time,
      value: entry.value,
      origin: azmApplicationId,
    );
    store[entry.type]![id] = record;
    changeLog[entry.type]!.add((record, id));
  }

  @override
  Future<void> deleteBodyByClientId(
    HealthConnectBodyType type,
    String clientRecordId,
  ) async {
    bodyWriteCount++;
    _throwBodyFailure();
    if (!granted.contains(HealthConnectPermissions.write(type))) {
      throw const HealthConnectFailure(HealthConnectFailureKind.permission);
    }
    bodyRecords.remove(clientRecordId);
    final id = 'azm-record-$clientRecordId';
    if (store[type]!.remove(id) != null) changeLog[type]!.add((null, id));
  }

  @override
  Future<void> revokeAllPermissions() async {
    revokeCount++;
    granted = <String>{};
  }

  @override
  Future<void> openHealthConnect() async => openHealthConnectCount++;

  @override
  Future<void> openPlayStore() async => openPlayStoreCount++;
}

/// A fixed clock for `queuedAt` and the 30-day lifetime.
final DateTime hcTestNow = DateTime.utc(2026, 10, 23, 15, 32);

/// Overrides for a container or a widget test: the flag on, the fake port,
/// an in-memory store, a fixed clock and an optional device weight.
List<Override> healthConnectOverrides({
  required FakeHealthConnectPort port,
  required InMemoryHealthConnectStore store,
  bool flag = true,
  double? weightKg,
  DateTime Function()? now,
  FakeBodyImportSink? sink,
}) {
  return <Override>[
    appConfigProvider.overrideWithValue(
      AppConfig(
        backendMode: BackendMode.mock,
        supabaseUrl: '',
        supabasePublishableKey: '',
        healthConnectEnabled: flag,
      ),
    ),
    healthConnectPortProvider.overrideWithValue(port),
    healthConnectStoreProvider.overrideWithValue(store),
    healthConnectNowProvider.overrideWithValue(now ?? () => hcTestNow),
    bodyMetricsControllerProvider.overrideWith(
      () => FixedBodyMetricsController(BodyMetrics(weightKg: weightKg)),
    ),
    progress.bodyMetricsImportSinkProvider.overrideWithValue(
      sink ?? FakeBodyImportSink(),
    ),
  ];
}

/// HC2 (RFC-0006 A1 §E.1): where imports land, in memory: one value per
/// local day, like `body_measurements`.
class FakeBodyImportSink implements progress.BodyMetricsImportSink {
  FakeBodyImportSink({Map<DateTime, double>? weights, this.heightCm})
    : weights = weights ?? <DateTime, double>{};

  /// Weights by local day (typed and imported alike).
  final Map<DateTime, double> weights;
  double? heightCm;

  final List<({DateTime at, double kg})> importedWeights =
      <({DateTime at, double kg})>[];
  final List<({DateTime at, double cm})> importedHeights =
      <({DateTime at, double cm})>[];
  final List<DateTime> cleared = <DateTime>[];

  /// False stands in for a store that cannot clear one value (the server).
  bool canClear = true;

  /// When set, the next import fails with it and the flag clears.
  Object? failNextImport;

  static DateTime _day(DateTime at) {
    final local = at.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  @override
  Future<progress.BodyMetrics> read() async {
    final days = weights.keys.toList()..sort();
    return progress.BodyMetrics(
      weights: <progress.WeightEntry>[
        for (final day in days)
          progress.WeightEntry(day: day, kg: weights[day]!),
      ],
      heightCm: heightCm,
    );
  }

  @override
  Future<void> importWeight({required DateTime at, required double kg}) async {
    final failure = failNextImport;
    if (failure != null) {
      failNextImport = null;
      throw failure;
    }
    importedWeights.add((at: at, kg: kg));
    weights[_day(at)] = kg;
  }

  @override
  Future<void> importHeight({required DateTime at, required double cm}) async {
    importedHeights.add((at: at, cm: cm));
    heightCm = cm;
  }

  @override
  Future<bool> clearImported({
    required progress.BodyMetricKind kind,
    required DateTime day,
  }) async {
    if (!canClear) return false;
    cleared.add(day);
    if (kind == progress.BodyMetricKind.weight) weights.remove(day);
    return true;
  }
}

class FixedBodyMetricsController extends BodyMetricsController {
  FixedBodyMetricsController(this.initial);

  final BodyMetrics initial;

  @override
  BodyMetrics build() => initial;
}

/// A workout in the given [phase]/[sync] state, 25 active minutes long
/// (the RFC-0006 §B.4 example: 70 kg → 82 kcal).
ActiveWorkout hcWorkout({
  String clientSessionId = 'cs-1',
  WorkoutPhase phase = WorkoutPhase.completed,
  WorkoutSyncState sync = WorkoutSyncState.synced,
  bool closedByServer = false,
  String? title = 'Full body · Day 3',
  int activeSeconds = 1500,
  DateTime? startedAt,
  DateTime? finishedAt,
}) {
  final start = startedAt ?? DateTime.utc(2026, 10, 23, 15, 2, 11);
  final end = finishedAt ?? DateTime.utc(2026, 10, 23, 15, 31, 40);
  final confirmed = sync == WorkoutSyncState.synced;
  return ActiveWorkout(
    session: LocalWorkoutSession(
      clientSessionId: clientSessionId,
      enrollmentId: null,
      programDayId: null,
      startedAt: start,
      plan: WorkoutPlan(
        workoutReleaseId: 'release-1',
        exercises: const <PlannedExercise>[],
        title: title,
      ),
      status: phase == WorkoutPhase.abandoned
          ? LocalSessionStatus.abandoned
          : LocalSessionStatus.completed,
      pendingCompletion: PendingCompletion(
        kind: phase == WorkoutPhase.abandoned
            ? CompletionKind.abandon
            : CompletionKind.complete,
        finishedAt: end,
        activeDurationSeconds: activeSeconds,
      ),
      completionSynced: confirmed,
      closedByServer: closedByServer,
      completionResult: confirmed && phase == WorkoutPhase.completed
          ? CompleteWorkoutResult(
              sessionId: 'server-$clientSessionId',
              clientSessionId: clientSessionId,
              status: WorkoutSessionStatus.completed,
              startedAt: start,
              finishedAt: end,
              finishedLocalDate: '2026-10-23',
              activeDurationSeconds: activeSeconds,
              alreadyCompleted: false,
              totals: const WorkoutTotals(
                completedSets: 3,
                skippedSets: 0,
                totalReps: 30,
                totalVolumeKg: 0,
                totalDurationSeconds: 1500,
              ),
            )
          : null,
    ),
    phase: phase,
    syncState: sync,
    activeSeconds: activeSeconds,
    stepElapsedSeconds: 0,
  );
}
