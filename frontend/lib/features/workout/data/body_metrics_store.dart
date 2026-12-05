import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/body_metrics.dart';

/// Where the weight and height entered on the result screen live (RP3).
/// Device-local, for a guest (ADR-0008 §2); a permanent account's values go
/// to `body_measurements` and this copy is uploaded once and cleared (BEP1c,
/// RFC-0007 Q-6).
abstract interface class BodyMetricsStore {
  Future<BodyMetrics?> read();

  Future<void> write(BodyMetrics metrics);

  /// Removes them (sign-out, S19-F05: they belong to the outgoing user).
  Future<void> clear();
}

class SharedPreferencesBodyMetricsStore implements BodyMetricsStore {
  const SharedPreferencesBodyMetricsStore();

  static const String key = 'azm.body_metrics.v1';

  @override
  Future<BodyMetrics?> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? BodyMetrics.fromJson(decoded)
          : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(BodyMetrics metrics) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, jsonEncode(metrics.toJson()));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

class InMemoryBodyMetricsStore implements BodyMetricsStore {
  InMemoryBodyMetricsStore([this.value]);

  BodyMetrics? value;

  @override
  Future<BodyMetrics?> read() async => value;

  @override
  Future<void> write(BodyMetrics metrics) async => value = metrics;

  @override
  Future<void> clear() async => value = null;
}
