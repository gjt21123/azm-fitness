/// RFC-0006 §E.1 (D-047), amended by A1 (D-057): the device-only Health
/// Connect document. One versioned `shared_preferences` key, never synced,
/// never backed up (SEC1-D04): the switch, the last permission answers, the
/// outbox of confirmed workouts and body values still to be written, and
/// (version 2) the Changes tokens and the map of imported days.
library;

/// The most outbox entries kept; the oldest is dropped first (§E.1).
const int maxOutboxEntries = 50;

/// The most written session ids remembered to skip a redundant call (§E.1).
const int maxWrittenSessionIds = 50;

/// How long an entry may wait for a write (§E.1, §E.2).
const Duration outboxEntryLifetime = Duration(days: 30);

/// Failed attempts after which an entry is dropped with one notice (§E.2).
const int maxWriteAttempts = 5;

/// How many local days the import map keeps (A1 §E.2).
const int maxImportedDays = 400;

/// How many written body record ids are remembered (A1 §D.1).
const int maxWrittenBodyIds = 50;

/// The two body types AZM syncs (A1 §B). Their names are the wire values of
/// the channel and the document.
enum HealthConnectBodyType { weight, height }

/// The outbox `kind` values (A1 §D.1): [session] is HC1's workout entry.
enum HealthConnectOutboxKind { session, weight, height, delete }

/// `YYYY-MM-DD` of a local calendar day.
String healthConnectLocalDate(DateTime day) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-'
      '${two(day.day)}';
}

/// A1 §D.1: one weight or height AZM saves to Health Connect, or the
/// deletion of AZM's own record of a day ([HealthConnectOutboxKind.delete]).
class HealthConnectBodyEntry {
  const HealthConnectBodyEntry({
    required this.kind,
    required this.type,
    required this.localDate,
    required this.time,
    required this.version,
    required this.queuedAt,
    this.value = 0,
    this.attempts = 0,
  });

  /// Throws [FormatException] for anything but a well-formed entry.
  static HealthConnectBodyEntry fromJson(Map<Object?, Object?> json) {
    final kind = _byName(HealthConnectOutboxKind.values, json['kind']);
    final type = _byName(HealthConnectBodyType.values, json['type']);
    final date = json['localDate'];
    final value = json['value'] ?? 0;
    final version = json['version'];
    final attempts = json['attempts'] ?? 0;
    if (kind == null ||
        kind == HealthConnectOutboxKind.session ||
        type == null ||
        date is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        value is! num ||
        version is! int ||
        attempts is! int ||
        attempts < 0) {
      throw const FormatException('health connect body entry');
    }
    return HealthConnectBodyEntry(
      kind: kind,
      type: type,
      localDate: date,
      time: _instant(json['time']),
      version: version,
      queuedAt: _instant(json['queuedAt']),
      value: value.toDouble(),
      attempts: attempts,
    );
  }

  final HealthConnectOutboxKind kind;
  final HealthConnectBodyType type;

  /// The local day the value is for (one value per day, RFC-0007 §C.1).
  final String localDate;

  /// The record's instant: the save for today, else 23:59:59 local of the
  /// day (B.9).
  final DateTime time;

  /// `clientRecordVersion`: the save's epoch milliseconds, so a later edit
  /// of the day replaces it and an older replay is ignored.
  final int version;

  /// Kilograms (two decimals) or metres; unused by a deletion.
  final double value;
  final DateTime queuedAt;
  final int attempts;

  bool get isDelete => kind == HealthConnectOutboxKind.delete;

  /// The upsert key: one per type and local day.
  String get clientRecordId => healthConnectBodyRecordId(type, localDate);

  bool expiredAt(DateTime now) =>
      now.toUtc().difference(queuedAt) > outboxEntryLifetime;

  HealthConnectBodyEntry withAttempt() => HealthConnectBodyEntry(
    kind: kind,
    type: type,
    localDate: localDate,
    time: time,
    version: version,
    queuedAt: queuedAt,
    value: value,
    attempts: attempts + 1,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'type': type.name,
    'localDate': localDate,
    'time': time.toUtc().toIso8601String(),
    'version': version,
    'value': value,
    'queuedAt': queuedAt.toUtc().toIso8601String(),
    'attempts': attempts,
  };
}

/// `azm-weight-<local_date>` / `azm-height-<local_date>` (A1 §D.1).
String healthConnectBodyRecordId(HealthConnectBodyType type, String date) =>
    'azm-${type.name}-$date';

/// The last value AZM wrote or imported for a type, so a value that is
/// already there (a restore of the device store, or an import read back by
/// the app) is not written again under AZM's name (A1 §D.1).
class HealthConnectBodyMark {
  const HealthConnectBodyMark({required this.localDate, required this.value});

  static HealthConnectBodyMark? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = json['localDate'];
    final value = json['value'];
    if (date is! String || value is! num) {
      throw const FormatException('health connect body mark');
    }
    return HealthConnectBodyMark(localDate: date, value: value.toDouble());
  }

  final String localDate;
  final double value;

  Map<String, Object?> toJson() => <String, Object?>{
    'localDate': localDate,
    'value': value,
  };
}

/// One confirmed workout waiting to be written: a frozen snapshot, so a later
/// weight or language change never rewrites what is sent (§E.1). Completed
/// sessions, and from HC2 partial ones (A1 §D.2); `kind: session` in the
/// stored outbox.
class HealthConnectEntry {
  const HealthConnectEntry({
    required this.clientSessionId,
    required this.startedAt,
    required this.finishedAt,
    required this.activeSeconds,
    required this.title,
    required this.queuedAt,
    this.activeKcal,
    this.attempts = 0,
  });

  /// Throws [FormatException] for anything but a well-formed entry.
  static HealthConnectEntry fromJson(Object? json) {
    if (json is! Map) throw const FormatException('health connect entry');
    final id = json['clientSessionId'];
    final title = json['title'];
    final active = json['activeSeconds'];
    final kcal = json['activeKcal'];
    final attempts = json['attempts'] ?? 0;
    if (id is! String || id.isEmpty || title is! String) {
      throw const FormatException('health connect entry');
    }
    if (active is! int || active < 0 || attempts is! int || attempts < 0) {
      throw const FormatException('health connect entry');
    }
    if (kcal != null && kcal is! int) {
      throw const FormatException('health connect entry');
    }
    final kind = json['kind'] ?? HealthConnectOutboxKind.session.name;
    if (kind != HealthConnectOutboxKind.session.name) {
      throw const FormatException('health connect entry');
    }
    return HealthConnectEntry(
      clientSessionId: id,
      startedAt: _instant(json['startedAt']),
      finishedAt: _instant(json['finishedAt']),
      activeSeconds: active,
      title: title,
      queuedAt: _instant(json['queuedAt']),
      activeKcal: kcal as int?,
      attempts: attempts,
    );
  }

  final String clientSessionId;
  final DateTime startedAt;
  final DateTime finishedAt;
  final int activeSeconds;

  /// The workout title in the in-app language at completion, or the ARB
  /// fallback ("AZM workout", Q-4).
  final String title;

  /// RFC-0006 §B.4, computed once at confirmation; null without a weight the
  /// user entered, and dropped when the calories permission is missing.
  final int? activeKcal;
  final DateTime queuedAt;
  final int attempts;

  /// §E.3: the Health Connect upsert keys.
  String get sessionRecordId => 'azm-session-$clientSessionId';
  String get caloriesRecordId => 'azm-kcal-$clientSessionId';

  bool expiredAt(DateTime now) =>
      now.toUtc().difference(queuedAt) > outboxEntryLifetime;

  HealthConnectEntry withoutCalories() => HealthConnectEntry(
    clientSessionId: clientSessionId,
    startedAt: startedAt,
    finishedAt: finishedAt,
    activeSeconds: activeSeconds,
    title: title,
    queuedAt: queuedAt,
    attempts: attempts,
  );

  HealthConnectEntry withAttempt() => HealthConnectEntry(
    clientSessionId: clientSessionId,
    startedAt: startedAt,
    finishedAt: finishedAt,
    activeSeconds: activeSeconds,
    title: title,
    queuedAt: queuedAt,
    activeKcal: activeKcal,
    attempts: attempts + 1,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': HealthConnectOutboxKind.session.name,
    'clientSessionId': clientSessionId,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'finishedAt': finishedAt.toUtc().toIso8601String(),
    'activeSeconds': activeSeconds,
    'title': title,
    'activeKcal': activeKcal,
    'queuedAt': queuedAt.toUtc().toIso8601String(),
    'attempts': attempts,
  };
}

/// The whole stored document (§E.1, A1 §Data), immutable.
class HealthConnectDocument {
  HealthConnectDocument({
    this.enabled = false,
    this.caloriesGranted = false,
    this.cancelCount = 0,
    Iterable<HealthConnectEntry> outbox = const <HealthConnectEntry>[],
    Iterable<HealthConnectBodyEntry> bodyOutbox =
        const <HealthConnectBodyEntry>[],
    Iterable<String> writtenSessionIds = const <String>[],
    Map<String, int> writtenBody = const <String, int>{},
    Map<HealthConnectBodyType, String> changeTokens =
        const <HealthConnectBodyType, String>{},
    Map<String, Map<HealthConnectBodyType, String>> importedDays =
        const <String, Map<HealthConnectBodyType, String>>{},
    Map<HealthConnectBodyType, HealthConnectBodyMark> bodyMarks =
        const <HealthConnectBodyType, HealthConnectBodyMark>{},
    this.bodyAsked = false,
    this.lastSavedAt,
    this.failedNotice = false,
  }) : outbox = List<HealthConnectEntry>.unmodifiable(outbox),
       bodyOutbox = List<HealthConnectBodyEntry>.unmodifiable(bodyOutbox),
       writtenSessionIds = List<String>.unmodifiable(writtenSessionIds),
       writtenBody = Map<String, int>.unmodifiable(writtenBody),
       changeTokens = Map<HealthConnectBodyType, String>.unmodifiable(
         changeTokens,
       ),
       importedDays =
           Map<String, Map<HealthConnectBodyType, String>>.unmodifiable(
             <String, Map<HealthConnectBodyType, String>>{
               for (final MapEntry(:key, :value) in importedDays.entries)
                 if (value.isNotEmpty)
                   key: Map<HealthConnectBodyType, String>.unmodifiable(value),
             },
           ),
       bodyMarks =
           Map<HealthConnectBodyType, HealthConnectBodyMark>.unmodifiable(
             bodyMarks,
           );

  /// A1 §Data: 2 adds `outbox[].kind`, `changeTokens` and `importedDays`.
  static const int version = 2;

  /// Throws [FormatException] for anything but a well-formed version-1 or
  /// version-2 document. A version-1 document is migrated: each outbox entry
  /// becomes `kind: session`, and nothing is imported yet.
  static HealthConnectDocument fromJson(Object? json) {
    if (json is! Map || (json['version'] != 1 && json['version'] != version)) {
      throw const FormatException('health connect document');
    }
    final enabled = json['enabled'];
    final calories = json['caloriesGranted'];
    final cancels = json['cancelCount'];
    final outbox = json['outbox'];
    final written = json['writtenSessionIds'];
    final failed = json['failedNotice'] ?? false;
    final asked = json['bodyAsked'] ?? false;
    if (enabled is! bool ||
        calories is! bool ||
        cancels is! int ||
        cancels < 0 ||
        outbox is! List ||
        written is! List ||
        failed is! bool ||
        asked is! bool) {
      throw const FormatException('health connect document');
    }
    if (written.any((id) => id is! String)) {
      throw const FormatException('health connect written ids');
    }
    final sessions = <HealthConnectEntry>[];
    final body = <HealthConnectBodyEntry>[];
    for (final raw in outbox) {
      if (raw is! Map) throw const FormatException('health connect entry');
      final kind = raw['kind'] ?? HealthConnectOutboxKind.session.name;
      if (kind == HealthConnectOutboxKind.session.name) {
        sessions.add(HealthConnectEntry.fromJson(raw));
      } else {
        body.add(HealthConnectBodyEntry.fromJson(raw));
      }
    }
    final saved = json['lastSavedAt'];
    return HealthConnectDocument(
      enabled: enabled,
      caloriesGranted: calories,
      cancelCount: cancels,
      outbox: sessions,
      bodyOutbox: body,
      writtenSessionIds: written.cast<String>(),
      writtenBody: _intMap(json['writtenBody']),
      changeTokens: _typeMap(json['changeTokens'], (v) => v is String, (v) {
        return v as String;
      }),
      importedDays: _importedDays(json['importedDays']),
      bodyMarks: _typeMap(
        json['bodyMarks'],
        (v) => v is Map,
        (v) => HealthConnectBodyMark.fromJson(v)!,
      ),
      bodyAsked: asked,
      lastSavedAt: saved == null ? null : _instant(saved),
      failedNotice: failed,
    );
  }

  /// The user's switch. Stays true while a permission is revoked, so a later
  /// grant drains what is pending (§E.2).
  final bool enabled;

  /// The last answer for `WRITE_ACTIVE_CALORIES_BURNED`.
  final bool caloriesGranted;

  /// Health Connect's request answered without the exercise permission, in a
  /// row. At 2 the request is never repeated: the user is sent to Health
  /// Connect's own settings (§C.3 step 5).
  final int cancelCount;

  /// Workouts waiting to be written (`kind: session`).
  final List<HealthConnectEntry> outbox;

  /// Weights, heights and deletions waiting (A1 §D.1), in the same serial
  /// outbox and under the same limits.
  final List<HealthConnectBodyEntry> bodyOutbox;
  final List<String> writtenSessionIds;

  /// Written body record ids and their versions (A1 §D.1).
  final Map<String, int> writtenBody;

  /// One Changes token per type (A1 §C.3).
  final Map<HealthConnectBodyType, String> changeTokens;

  /// `{ "<local_date>": { weight: "<recordId>", height: "<recordId>" } }`:
  /// the days whose value came from Health Connect (A1 §E.2).
  final Map<String, Map<HealthConnectBodyType, String>> importedDays;

  /// The last value written or imported per type (see
  /// [HealthConnectBodyMark]).
  final Map<HealthConnectBodyType, HealthConnectBodyMark> bodyMarks;

  /// The four body permissions were asked for, or the one-time card was
  /// answered (A1 §C.2): the card never shows again.
  final bool bodyAsked;
  final DateTime? lastSavedAt;

  /// "A workout couldn't be saved", shown once until dismissed (§E.2).
  final bool failedNotice;

  int get outboxLength => outbox.length + bodyOutbox.length;

  bool knows(String clientSessionId) =>
      writtenSessionIds.contains(clientSessionId) ||
      outbox.any((e) => e.clientSessionId == clientSessionId);

  bool imported(String localDate, HealthConnectBodyType type) =>
      importedDays[localDate]?.containsKey(type) ?? false;

  /// Adds [entry] unless its session is already known; keeps the newest
  /// [maxOutboxEntries] across both kinds.
  HealthConnectDocument enqueue(HealthConnectEntry entry) {
    if (knows(entry.clientSessionId)) return this;
    return copyWith(outbox: <HealthConnectEntry>[...outbox, entry])._capped();
  }

  /// Adds [entry], replacing a pending entry of the same day and type (the
  /// newer save wins); keeps the newest [maxOutboxEntries].
  HealthConnectDocument enqueueBody(HealthConnectBodyEntry entry) {
    return copyWith(
      bodyOutbox: <HealthConnectBodyEntry>[
        ...bodyOutbox.where((e) => e.clientRecordId != entry.clientRecordId),
        entry,
      ],
    )._capped();
  }

  HealthConnectDocument _capped() {
    var overflow = outboxLength - maxOutboxEntries;
    if (overflow <= 0) return this;
    final sessions = List<HealthConnectEntry>.of(outbox);
    final body = List<HealthConnectBodyEntry>.of(bodyOutbox);
    while (overflow-- > 0) {
      final dropSession =
          body.isEmpty ||
          (sessions.isNotEmpty &&
              !sessions.first.queuedAt.isAfter(body.first.queuedAt));
      if (dropSession) {
        sessions.removeAt(0);
      } else {
        body.removeAt(0);
      }
    }
    return copyWith(outbox: sessions, bodyOutbox: body);
  }

  /// Drops every entry older than [outboxEntryLifetime].
  HealthConnectDocument pruned(DateTime now) {
    final kept = outbox.where((e) => !e.expiredAt(now)).toList();
    final keptBody = bodyOutbox.where((e) => !e.expiredAt(now)).toList();
    return kept.length == outbox.length && keptBody.length == bodyOutbox.length
        ? this
        : copyWith(outbox: kept, bodyOutbox: keptBody);
  }

  HealthConnectDocument markWritten(String clientSessionId, DateTime at) {
    final ids = <String>[
      ...writtenSessionIds.where((id) => id != clientSessionId),
      clientSessionId,
    ];
    final overflow = ids.length - maxWrittenSessionIds;
    return copyWith(
      outbox: outbox.where((e) => e.clientSessionId != clientSessionId),
      writtenSessionIds: overflow > 0 ? ids.sublist(overflow) : ids,
      lastSavedAt: at.toUtc(),
    );
  }

  /// [entry] was written (or its deletion done): it leaves the outbox and its
  /// version is remembered.
  HealthConnectDocument markBodyWritten(HealthConnectBodyEntry entry) {
    final written = <String, int>{
      for (final MapEntry(:key, :value) in writtenBody.entries)
        if (key != entry.clientRecordId) key: value,
      if (!entry.isDelete) entry.clientRecordId: entry.version,
    };
    final keys = written.keys.toList();
    for (var i = 0; i < keys.length - maxWrittenBodyIds; i++) {
      written.remove(keys[i]);
    }
    return copyWith(
      bodyOutbox: bodyOutbox.where((e) => !identical(e, entry)),
      writtenBody: written,
    );
  }

  HealthConnectDocument replace(HealthConnectEntry entry) => copyWith(
    outbox: outbox.map(
      (e) => e.clientSessionId == entry.clientSessionId ? entry : e,
    ),
  );

  HealthConnectDocument replaceBody(
    HealthConnectBodyEntry old,
    HealthConnectBodyEntry entry,
  ) => copyWith(
    bodyOutbox: bodyOutbox.map((e) => identical(e, old) ? entry : e),
  );

  HealthConnectDocument drop(String clientSessionId) => copyWith(
    outbox: outbox.where((e) => e.clientSessionId != clientSessionId),
  );

  HealthConnectDocument dropBody(HealthConnectBodyEntry entry) =>
      copyWith(bodyOutbox: bodyOutbox.where((e) => !identical(e, entry)));

  /// The day [localDate] of [type] now holds the import [recordId]; keeps
  /// the newest [maxImportedDays] days.
  HealthConnectDocument withImport(
    String localDate,
    HealthConnectBodyType type,
    String recordId,
  ) {
    final days = <String, Map<HealthConnectBodyType, String>>{
      ...importedDays,
      localDate: <HealthConnectBodyType, String>{
        ...?importedDays[localDate],
        type: recordId,
      },
    };
    final sorted = days.keys.toList()..sort();
    for (var i = 0; i < sorted.length - maxImportedDays; i++) {
      days.remove(sorted[i]);
    }
    return copyWith(importedDays: days);
  }

  /// The day is no longer an import of [type] (a typed save, or its record
  /// was deleted in Health Connect).
  HealthConnectDocument withoutImport(
    String localDate,
    HealthConnectBodyType type,
  ) {
    if (!imported(localDate, type)) return this;
    return copyWith(
      importedDays: <String, Map<HealthConnectBodyType, String>>{
        ...importedDays,
        localDate: <HealthConnectBodyType, String>{
          for (final MapEntry(:key, :value) in importedDays[localDate]!.entries)
            if (key != type) key: value,
        },
      },
    );
  }

  HealthConnectDocument withMark(
    HealthConnectBodyType type,
    HealthConnectBodyMark mark,
  ) => copyWith(
    bodyMarks: <HealthConnectBodyType, HealthConnectBodyMark>{
      ...bodyMarks,
      type: mark,
    },
  );

  HealthConnectDocument withToken(HealthConnectBodyType type, String? token) =>
      copyWith(
        changeTokens: <HealthConnectBodyType, String>{
          for (final MapEntry(:key, :value) in changeTokens.entries)
            if (key != type) key: value,
          if (token != null && token.isNotEmpty) type: token,
        },
      );

  HealthConnectDocument copyWith({
    bool? enabled,
    bool? caloriesGranted,
    int? cancelCount,
    Iterable<HealthConnectEntry>? outbox,
    Iterable<HealthConnectBodyEntry>? bodyOutbox,
    Iterable<String>? writtenSessionIds,
    Map<String, int>? writtenBody,
    Map<HealthConnectBodyType, String>? changeTokens,
    Map<String, Map<HealthConnectBodyType, String>>? importedDays,
    Map<HealthConnectBodyType, HealthConnectBodyMark>? bodyMarks,
    bool? bodyAsked,
    DateTime? lastSavedAt,
    bool? failedNotice,
  }) {
    return HealthConnectDocument(
      enabled: enabled ?? this.enabled,
      caloriesGranted: caloriesGranted ?? this.caloriesGranted,
      cancelCount: cancelCount ?? this.cancelCount,
      outbox: outbox ?? this.outbox,
      bodyOutbox: bodyOutbox ?? this.bodyOutbox,
      writtenSessionIds: writtenSessionIds ?? this.writtenSessionIds,
      writtenBody: writtenBody ?? this.writtenBody,
      changeTokens: changeTokens ?? this.changeTokens,
      importedDays: importedDays ?? this.importedDays,
      bodyMarks: bodyMarks ?? this.bodyMarks,
      bodyAsked: bodyAsked ?? this.bodyAsked,
      lastSavedAt: lastSavedAt ?? this.lastSavedAt,
      failedNotice: failedNotice ?? this.failedNotice,
    );
  }

  Map<String, Object?> toJson() {
    final entries = <({DateTime at, Map<String, Object?> json})>[
      for (final e in outbox) (at: e.queuedAt, json: e.toJson()),
      for (final e in bodyOutbox) (at: e.queuedAt, json: e.toJson()),
    ]..sort((a, b) => a.at.compareTo(b.at));
    return <String, Object?>{
      'version': version,
      'enabled': enabled,
      'caloriesGranted': caloriesGranted,
      'cancelCount': cancelCount,
      'outbox': entries.map((e) => e.json).toList(),
      'writtenSessionIds': writtenSessionIds,
      'writtenBody': writtenBody,
      'changeTokens': <String, String>{
        for (final MapEntry(:key, :value) in changeTokens.entries)
          key.name: value,
      },
      'importedDays': <String, Map<String, String>>{
        for (final MapEntry(key: day, value: types) in importedDays.entries)
          day: <String, String>{
            for (final MapEntry(:key, :value) in types.entries) key.name: value,
          },
      },
      'bodyMarks': <String, Object?>{
        for (final MapEntry(:key, :value) in bodyMarks.entries)
          key.name: value.toJson(),
      },
      'bodyAsked': bodyAsked,
      'lastSavedAt': lastSavedAt?.toUtc().toIso8601String(),
      'failedNotice': failedNotice,
    };
  }
}

T? _byName<T extends Enum>(List<T> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}

Map<String, int> _intMap(Object? json) {
  if (json == null) return const <String, int>{};
  if (json is! Map) throw const FormatException('health connect map');
  final result = <String, int>{};
  for (final MapEntry(:key, :value) in json.entries) {
    if (key is! String || value is! int) {
      throw const FormatException('health connect map');
    }
    result[key] = value;
  }
  return result;
}

Map<HealthConnectBodyType, V> _typeMap<V>(
  Object? json,
  bool Function(Object? value) valid,
  V Function(Object? value) read,
) {
  if (json == null) return <HealthConnectBodyType, V>{};
  if (json is! Map) throw const FormatException('health connect map');
  final result = <HealthConnectBodyType, V>{};
  for (final MapEntry(:key, :value) in json.entries) {
    final type = _byName(HealthConnectBodyType.values, key);
    if (type == null || !valid(value)) {
      throw const FormatException('health connect map');
    }
    result[type] = read(value);
  }
  return result;
}

Map<String, Map<HealthConnectBodyType, String>> _importedDays(Object? json) {
  if (json == null) return const <String, Map<HealthConnectBodyType, String>>{};
  if (json is! Map) throw const FormatException('health connect imports');
  final result = <String, Map<HealthConnectBodyType, String>>{};
  for (final MapEntry(:key, :value) in json.entries) {
    if (key is! String) throw const FormatException('health connect imports');
    result[key] = _typeMap(value, (v) => v is String, (v) => v as String);
  }
  return result;
}

DateTime _instant(Object? value) {
  if (value is! String) throw const FormatException('instant');
  final parsed = DateTime.tryParse(value);
  if (parsed == null) throw const FormatException('instant');
  return parsed.toUtc();
}
