import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/health_connect_document.dart';

/// What the store read.
class HealthConnectStoreRead {
  const HealthConnectStoreRead(this.document, {this.unreadable = false});

  final HealthConnectDocument document;

  /// The stored document was corrupt or of an unknown version. It is treated
  /// as empty and switched off, and left untouched until the user acts
  /// (RFC-0006 §E.1, the RFC-0002 §2 rule).
  final bool unreadable;
}

/// RFC-0006 §E.1: one versioned key, never synced.
abstract interface class HealthConnectStore {
  /// Throws only when the device store itself fails, never for a bad
  /// document.
  Future<HealthConnectStoreRead> read();

  Future<void> write(HealthConnectDocument document);

  /// Sign-out and account deletion (§F.2, §F.4).
  Future<void> clear();
}

HealthConnectStoreRead decodeHealthConnectDocument(String? raw) {
  if (raw == null) return HealthConnectStoreRead(HealthConnectDocument());
  try {
    return HealthConnectStoreRead(
      HealthConnectDocument.fromJson(jsonDecode(raw)),
    );
  } on FormatException {
    return HealthConnectStoreRead(HealthConnectDocument(), unreadable: true);
  }
}

String encodeHealthConnectDocument(HealthConnectDocument document) =>
    jsonEncode(document.toJson());

class SharedPreferencesHealthConnectStore implements HealthConnectStore {
  const SharedPreferencesHealthConnectStore();

  static const String key = 'azm.health_connect.v1';

  @override
  Future<HealthConnectStoreRead> read() async {
    final preferences = await SharedPreferences.getInstance();
    final Object? raw = preferences.get(key);
    if (raw != null && raw is! String) {
      return HealthConnectStoreRead(HealthConnectDocument(), unreadable: true);
    }
    return decodeHealthConnectDocument(raw as String?);
  }

  @override
  Future<void> write(HealthConnectDocument document) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, encodeHealthConnectDocument(document));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

/// The test double: holds the raw JSON string, like the device store.
class InMemoryHealthConnectStore implements HealthConnectStore {
  InMemoryHealthConnectStore([this.raw]);

  String? raw;
  int writeCount = 0;

  HealthConnectDocument get document =>
      decodeHealthConnectDocument(raw).document;

  @override
  Future<HealthConnectStoreRead> read() async =>
      decodeHealthConnectDocument(raw);

  @override
  Future<void> write(HealthConnectDocument document) async {
    writeCount++;
    raw = encodeHealthConnectDocument(document);
  }

  @override
  Future<void> clear() async {
    raw = null;
  }
}
