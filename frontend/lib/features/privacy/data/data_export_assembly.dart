import '../../../core/models/data_rights.dart';

/// Joins the pages of one paged export into the `data-export.v1.md` file
/// ("Assembly", 1.1.0): the envelope and sections of the first call, then
/// each later page's `workout_sessions` appended in order, without `page`.
/// The result is the 1.0.0 file the JSON and the summary are written from.
class DataExportAssembly {
  DataExportAssembly(DataExportPage first)
    : _body = Map<String, Object?>.of(first.body),
      _sessions = <Object?>[...first.sessions],
      _next = first.nextAfterSessionId;

  final Map<String, Object?> _body;
  final List<Object?> _sessions;
  String? _next;

  /// The cursor of the next `workout_sessions` page; null when complete.
  String? get nextAfterSessionId => _next;

  bool get complete => _next == null;

  /// Sessions received so far, for the progress line.
  int get sessionCount => _sessions.length;

  /// Appends a later page, which must answer [nextAfterSessionId].
  void add(DataExportPage page) {
    if (complete) throw StateError('the export is already complete');
    _sessions.addAll(page.sessions);
    _next = page.nextAfterSessionId;
  }

  /// The assembled file. Only valid once [complete].
  Map<String, Object?> build() {
    if (!complete) throw StateError('session pages are still missing');
    return <String, Object?>{
      ..._body,
      dataExportSessionsSection: List<Object?>.unmodifiable(_sessions),
    };
  }
}
