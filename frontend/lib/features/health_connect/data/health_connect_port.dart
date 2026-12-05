import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import '../domain/health_connect_document.dart';

/// `HealthConnectClient.getSdkStatus` (RFC-0006 §C.1).
enum HealthConnectAvailability {
  /// `SDK_UNAVAILABLE` (1), and every platform but Android: the rows are
  /// hidden.
  unavailable,

  /// `SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED` (2): the Play Store page.
  updateRequired,

  /// `SDK_AVAILABLE` (3).
  available,
}

/// The six permissions, nothing else (RFC-0006 A1 §C.1, D-057): the two
/// workout writes of HC1 plus weight and height, read and write.
abstract final class HealthConnectPermissions {
  static const String exercise = 'android.permission.health.WRITE_EXERCISE';
  static const String calories =
      'android.permission.health.WRITE_ACTIVE_CALORIES_BURNED';
  static const String readWeight = 'android.permission.health.READ_WEIGHT';
  static const String writeWeight = 'android.permission.health.WRITE_WEIGHT';
  static const String readHeight = 'android.permission.health.READ_HEIGHT';
  static const String writeHeight = 'android.permission.health.WRITE_HEIGHT';

  /// HC1's two; what an HC1 user granted.
  static const Set<String> workouts = <String>{exercise, calories};

  /// The four the one-time card asks for (§C.2).
  static const Set<String> body = <String>{
    readWeight,
    writeWeight,
    readHeight,
    writeHeight,
  };
  static const Set<String> all = <String>{...workouts, ...body};

  static String read(HealthConnectBodyType type) => switch (type) {
    HealthConnectBodyType.weight => readWeight,
    HealthConnectBodyType.height => readHeight,
  };

  static String write(HealthConnectBodyType type) => switch (type) {
    HealthConnectBodyType.weight => writeWeight,
    HealthConnectBodyType.height => writeHeight,
  };
}

/// AZM's application id (`build.gradle.kts`): every read drops records of
/// this origin (§C.4). The channel filters too; this is the Dart half.
const String azmApplicationId = 'com.azm.fit';

/// How far back the first read goes: Health Connect's default window, 30
/// days before the first grant, without `READ_HEALTH_DATA_HISTORY` (§C.3,
/// verified by HC2 on the "Read data" guide).
const Duration healthConnectDefaultReadWindow = Duration(days: 30);

/// One weight (kg) or height (m) another app saved in Health Connect.
class HealthConnectBodyRecord {
  const HealthConnectBodyRecord({
    required this.id,
    required this.time,
    required this.value,
    required this.origin,
  });

  /// Health Connect's record id, the key of a later deletion change.
  final String id;
  final DateTime time;

  /// Kilograms for a weight, metres for a height.
  final double value;

  /// `metadata.dataOrigin.packageName`.
  final String origin;

  static HealthConnectBodyRecord? fromChannel(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final time = raw['timeEpochMillis'];
    final value = raw['value'];
    final origin = raw['origin'];
    if (id is! String || time is! int || value is! num || origin is! String) {
      return null;
    }
    return HealthConnectBodyRecord(
      id: id,
      time: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
      value: value.toDouble(),
      origin: origin,
    );
  }
}

/// One `getChanges` page (§C.3).
class HealthConnectBodyChanges {
  const HealthConnectBodyChanges({
    this.upserts = const <HealthConnectBodyRecord>[],
    this.deletedIds = const <String>[],
    this.nextToken = '',
    this.hasMore = false,
    this.tokenExpired = false,
  });

  final List<HealthConnectBodyRecord> upserts;
  final List<String> deletedIds;
  final String nextToken;
  final bool hasMore;

  /// `changesTokenExpired`: the token went unused for about 30 days.
  final bool tokenExpired;
}

/// Why a Health Connect call failed (§E.2, the write guide's exceptions).
enum HealthConnectFailureKind {
  /// `SecurityException`: the permission is missing or was revoked.
  permission,

  /// The SDK is unavailable or needs an update.
  unavailable,

  /// `IllegalStateException`, `IOException`, `RemoteException`, or anything
  /// the channel did not recognise: retried at the next trigger.
  transient,

  /// The entry itself cannot be written (end not after start): dropped.
  invalid,
}

class HealthConnectFailure implements Exception {
  const HealthConnectFailure(this.kind, [this.message]);

  final HealthConnectFailureKind kind;
  final String? message;

  @override
  String toString() => 'HealthConnectFailure(${kind.name})';
}

/// RFC-0006 HC1 criterion 1 and A1 HC2 criterion 1: AZM's only door to
/// Health Connect. The app
/// uses [MethodChannelHealthConnectPort]; every Dart test uses the fake in
/// `test/support/fake_health_connect_port.dart`.
///
/// Every call is a local IPC call to the Health Connect service on the
/// phone; nothing goes to the network (§B, D-009).
abstract interface class HealthConnectPort {
  Future<HealthConnectAvailability> availability();

  /// The subset of [HealthConnectPermissions.all] granted to AZM now.
  Future<Set<String>> grantedPermissions();

  /// Health Connect's own permission screen for [permissions] (all six by
  /// default; the one-time card asks for the four body ones); answers with
  /// everything granted after it closes.
  Future<Set<String>> requestPermissions({
    Set<String> permissions = HealthConnectPermissions.all,
  });

  /// One `insertRecords` call: the session record and, when
  /// [HealthConnectEntry.activeKcal] is set, the calorie record (§B.1).
  /// Throws [HealthConnectFailure].
  Future<void> write(HealthConnectEntry entry);

  /// Deletes every session and calorie record AZM wrote, all time, on this
  /// phone (§F.1) and, with [includeBody], every weight and height record
  /// AZM wrote (A1 §F). Never another app's. Throws [HealthConnectFailure].
  Future<void> deleteAllRecords({bool includeBody = true});

  /// A1 §C.3 first read: the weights other apps saved since [since], paged
  /// by the channel. Throws [HealthConnectFailure].
  Future<List<HealthConnectBodyRecord>> readWeights({required DateTime since});

  /// The same for heights.
  Future<List<HealthConnectBodyRecord>> readHeights({required DateTime since});

  /// A Changes token for one type (one per type, so a revoked type never
  /// fails the other). Throws [HealthConnectFailure].
  Future<String> getChangesToken(HealthConnectBodyType type);

  /// One page of changes since [token]. Throws [HealthConnectFailure].
  Future<HealthConnectBodyChanges> getChanges(String token);

  /// A1 §D.1: the versioned upsert of one day's weight or height. Throws
  /// [HealthConnectFailure].
  Future<void> insertBody(HealthConnectBodyEntry entry);

  /// A1 §D.1 removal: AZM's own record of [type] keyed [clientRecordId].
  /// Throws [HealthConnectFailure].
  Future<void> deleteBodyByClientId(
    HealthConnectBodyType type,
    String clientRecordId,
  );

  /// `PermissionController.revokeAllPermissions()` (§C.3 step 7).
  Future<void> revokeAllPermissions();

  /// Health Connect's manage-data screen for AZM (§C.3 step 5).
  Future<void> openHealthConnect();

  /// The Play Store page of `com.google.android.apps.healthdata` (§C.3
  /// step 3, Health Connect test case 02-01).
  Future<void> openPlayStore();
}

/// The Android implementation over `com.azm.fit/health_connect`
/// (`HealthConnectChannel.kt`). Anywhere else Health Connect does not exist,
/// so it reports [HealthConnectAvailability.unavailable] and does nothing.
class MethodChannelHealthConnectPort implements HealthConnectPort {
  MethodChannelHealthConnectPort({MethodChannel? channel, bool? isAndroid})
    : _channel = channel ?? const MethodChannel('com.azm.fit/health_connect'),
      _android = isAndroid ?? Platform.isAndroid;

  final MethodChannel _channel;
  final bool _android;

  @override
  Future<HealthConnectAvailability> availability() async {
    if (!_android) return HealthConnectAvailability.unavailable;
    final status = await _invoke<int>('sdkStatus');
    return switch (status) {
      3 => HealthConnectAvailability.available,
      2 => HealthConnectAvailability.updateRequired,
      _ => HealthConnectAvailability.unavailable,
    };
  }

  @override
  Future<Set<String>> grantedPermissions() async {
    if (!_android) return const <String>{};
    return _permissions(await _invoke<List<Object?>>('grantedPermissions'));
  }

  @override
  Future<Set<String>> requestPermissions({
    Set<String> permissions = HealthConnectPermissions.all,
  }) async {
    if (!_android) return const <String>{};
    return _permissions(
      await _invoke<List<Object?>>('requestPermissions', <String, Object?>{
        'permissions': permissions.toList(),
      }),
    );
  }

  @override
  Future<void> write(HealthConnectEntry entry) async {
    if (!_android) {
      throw const HealthConnectFailure(HealthConnectFailureKind.unavailable);
    }
    await _invoke<Object?>('write', <String, Object?>{
      'sessionRecordId': entry.sessionRecordId,
      'caloriesRecordId': entry.caloriesRecordId,
      'startEpochMillis': entry.startedAt.millisecondsSinceEpoch,
      'endEpochMillis': entry.finishedAt.millisecondsSinceEpoch,
      'title': entry.title,
      'activeKcal': entry.activeKcal,
    });
  }

  @override
  Future<void> deleteAllRecords({bool includeBody = true}) async {
    _requireAndroid();
    await _invoke<Object?>('deleteAllRecords', <String, Object?>{
      'includeBody': includeBody,
    });
  }

  @override
  Future<List<HealthConnectBodyRecord>> readWeights({
    required DateTime since,
  }) => _readBody(HealthConnectBodyType.weight, since);

  @override
  Future<List<HealthConnectBodyRecord>> readHeights({
    required DateTime since,
  }) => _readBody(HealthConnectBodyType.height, since);

  Future<List<HealthConnectBodyRecord>> _readBody(
    HealthConnectBodyType type,
    DateTime since,
  ) async {
    _requireAndroid();
    final raw = await _invoke<List<Object?>>('readBody', <String, Object?>{
      'type': type.name,
      'sinceEpochMillis': since.millisecondsSinceEpoch,
    });
    return _records(raw);
  }

  @override
  Future<String> getChangesToken(HealthConnectBodyType type) async {
    _requireAndroid();
    final token = await _invoke<String>('getChangesToken', <String, Object?>{
      'type': type.name,
    });
    if (token == null || token.isEmpty) {
      throw const HealthConnectFailure(HealthConnectFailureKind.transient);
    }
    return token;
  }

  @override
  Future<HealthConnectBodyChanges> getChanges(String token) async {
    _requireAndroid();
    final raw = await _invoke<Map<Object?, Object?>>(
      'getChanges',
      <String, Object?>{'token': token},
    );
    final next = raw?['nextToken'];
    final deleted = raw?['deletedIds'];
    return HealthConnectBodyChanges(
      upserts: _records(raw?['upserts']),
      deletedIds: <String>[
        if (deleted is List)
          for (final id in deleted)
            if (id is String) id,
      ],
      nextToken: next is String ? next : '',
      hasMore: raw?['hasMore'] == true,
      tokenExpired: raw?['tokenExpired'] == true,
    );
  }

  @override
  Future<void> insertBody(HealthConnectBodyEntry entry) async {
    _requireAndroid();
    await _invoke<Object?>('insertBody', <String, Object?>{
      'type': entry.type.name,
      'clientRecordId': entry.clientRecordId,
      'version': entry.version,
      'timeEpochMillis': entry.time.millisecondsSinceEpoch,
      'value': entry.value,
    });
  }

  @override
  Future<void> deleteBodyByClientId(
    HealthConnectBodyType type,
    String clientRecordId,
  ) async {
    _requireAndroid();
    await _invoke<Object?>('deleteBodyByClientId', <String, Object?>{
      'type': type.name,
      'clientRecordId': clientRecordId,
    });
  }

  void _requireAndroid() {
    if (!_android) {
      throw const HealthConnectFailure(HealthConnectFailureKind.unavailable);
    }
  }

  static List<HealthConnectBodyRecord> _records(Object? raw) =>
      <HealthConnectBodyRecord>[
        if (raw is List)
          for (final item in raw) ?HealthConnectBodyRecord.fromChannel(item),
      ];

  @override
  Future<void> revokeAllPermissions() async {
    if (_android) await _invoke<Object?>('revokeAllPermissions');
  }

  @override
  Future<void> openHealthConnect() async {
    if (_android) await _invoke<Object?>('openHealthConnect');
  }

  @override
  Future<void> openPlayStore() async {
    if (_android) await _invoke<Object?>('openPlayStore');
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw HealthConnectFailure(_kindOf(error.code), error.message);
    } on MissingPluginException catch (error) {
      throw HealthConnectFailure(
        HealthConnectFailureKind.unavailable,
        error.message,
      );
    }
  }

  static Set<String> _permissions(List<Object?>? raw) => <String>{
    for (final value in raw ?? const <Object?>[])
      if (value is String && HealthConnectPermissions.all.contains(value))
        value,
  };

  static HealthConnectFailureKind _kindOf(String code) => switch (code) {
    'permission' => HealthConnectFailureKind.permission,
    'unavailable' => HealthConnectFailureKind.unavailable,
    'invalid' => HealthConnectFailureKind.invalid,
    _ => HealthConnectFailureKind.transient,
  };
}
