import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/reminder.dart';

/// What the store read.
class ReminderStoreRead {
  const ReminderStoreRead(this.document, {this.unreadable = false});

  final ReminderDocument document;

  /// The stored document was corrupt or of an unknown version. It is
  /// treated as empty (nothing scheduled) and left untouched until the user
  /// changes something (RFC-0002 §2).
  final bool unreadable;
}

/// The device store of RFC-0002 §2: one versioned key, never synced.
abstract interface class ReminderStore {
  /// Throws only when the device store itself fails (an I/O error), never
  /// for a bad document.
  Future<ReminderStoreRead> read();

  Future<void> write(ReminderDocument document);

  /// Sign-out and account deletion (RFC-0002 answer 3, TM-32).
  Future<void> clear();
}

ReminderStoreRead decodeReminderDocument(String? raw) {
  if (raw == null) return ReminderStoreRead(ReminderDocument());
  try {
    return ReminderStoreRead(ReminderDocument.fromJson(jsonDecode(raw)));
  } on FormatException {
    return ReminderStoreRead(ReminderDocument(), unreadable: true);
  }
}

String encodeReminderDocument(ReminderDocument document) =>
    jsonEncode(document.toJson());

class SharedPreferencesReminderStore implements ReminderStore {
  const SharedPreferencesReminderStore();

  static const String key = 'azm.reminders.v1';

  @override
  Future<ReminderStoreRead> read() async {
    final preferences = await SharedPreferences.getInstance();
    final Object? raw = preferences.get(key);
    if (raw != null && raw is! String) {
      return ReminderStoreRead(ReminderDocument(), unreadable: true);
    }
    return decodeReminderDocument(raw as String?);
  }

  @override
  Future<void> write(ReminderDocument document) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, encodeReminderDocument(document));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

/// The test double: holds the raw JSON string, like the device store.
class InMemoryReminderStore implements ReminderStore {
  InMemoryReminderStore([this.raw]);

  String? raw;

  /// Set to make the next calls fail like a broken device store.
  Object? failure;
  int writeCount = 0;

  @override
  Future<ReminderStoreRead> read() async {
    final toThrow = failure;
    if (toThrow != null) throw toThrow;
    return decodeReminderDocument(raw);
  }

  @override
  Future<void> write(ReminderDocument document) async {
    final toThrow = failure;
    if (toThrow != null) throw toThrow;
    writeCount++;
    raw = encodeReminderDocument(document);
  }

  @override
  Future<void> clear() async {
    raw = null;
  }
}
