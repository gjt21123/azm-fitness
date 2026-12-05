import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// When the §D.4 suggestion card was last shown, per enrolment, so it
/// appears at most once per enrolment per 7 days (RFC-0004 §D.4). Holds ids
/// and timestamps only, never an answer.
abstract interface class FeedbackSuggestionStore {
  Future<DateTime?> lastShownAt(String enrollmentId);

  Future<void> markShown(String enrollmentId, DateTime at);

  /// Forgets every mark, on sign-out (S19-F05): the enrolment ids belong to
  /// the outgoing account.
  Future<void> clear();
}

class SharedPreferencesFeedbackSuggestionStore
    implements FeedbackSuggestionStore {
  const SharedPreferencesFeedbackSuggestionStore();

  static const String key = 'azm.feedback_suggestion.v1';

  Future<Map<String, dynamic>> _read(SharedPreferences preferences) async {
    final raw = preferences.getString(key);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      return <String, dynamic>{};
    }
  }

  @override
  Future<DateTime?> lastShownAt(String enrollmentId) async {
    final preferences = await SharedPreferences.getInstance();
    final value = (await _read(preferences))[enrollmentId];
    return value is String ? DateTime.tryParse(value)?.toUtc() : null;
  }

  @override
  Future<void> markShown(String enrollmentId, DateTime at) async {
    final preferences = await SharedPreferences.getInstance();
    final map = await _read(preferences);
    map[enrollmentId] = at.toUtc().toIso8601String();
    await preferences.setString(key, jsonEncode(map));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

class InMemoryFeedbackSuggestionStore implements FeedbackSuggestionStore {
  final Map<String, DateTime> shown = <String, DateTime>{};

  @override
  Future<DateTime?> lastShownAt(String enrollmentId) async =>
      shown[enrollmentId];

  @override
  Future<void> markShown(String enrollmentId, DateTime at) async =>
      shown[enrollmentId] = at.toUtc();

  @override
  Future<void> clear() async => shown.clear();
}
