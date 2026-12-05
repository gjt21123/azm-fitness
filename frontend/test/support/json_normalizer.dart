import 'dart:convert';

/// Round-trips a value through JSON and normalises every timestamp-looking
/// string to a `DateTime`.
///
/// The DTOs decode `timestamptz` to `DateTime` and re-encode it in Dart's own
/// ISO form (`…T18:30:00.000Z`), which is the same instant as the contract's
/// `…T18:30:00Z` but not the same string. Normalising both sides compares the
/// meaning instead of the formatting.
Object? normalizeJson(Object? value) {
  if (value is Map) {
    return value.map((key, dynamic v) => MapEntry('$key', normalizeJson(v)));
  }
  if (value is List) {
    return value.map(normalizeJson).toList();
  }
  if (value is String && value.contains('T') && value.endsWith('Z')) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  return value;
}

/// Decodes [raw] and normalises it, for comparison against a model's
/// `toJson()` output.
Object? normalizedContract(String raw) => normalizeJson(jsonDecode(raw));

/// Normalises a model's `toJson()` map the same way.
Object? normalizedModel(Map<String, dynamic> json) =>
    normalizeJson(jsonDecode(jsonEncode(json)));
