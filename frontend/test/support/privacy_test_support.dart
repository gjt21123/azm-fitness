import 'dart:io';

import 'package:azm_app/features/privacy/data/data_export_files.dart';

/// SB3b: the export files without disk I/O, which a widget test's fake clock
/// cannot await. Records what would have been written and removed.
class FakeDataExportFiles extends DataExportFiles {
  FakeDataExportFiles()
    : super(cacheDirectory: () async => Directory('/fake-cache'));

  /// Every write, in order: the JSON object and the summary HTML.
  final List<({Map<String, Object?> export, String html})> writes =
      <({Map<String, Object?> export, String html})>[];

  /// The paths currently "on the device".
  final Set<String> present = <String>{};
  int deletes = 0;

  /// Thrown by the next [write] (a full disk), then cleared.
  Object? failNextWrite;

  @override
  Future<List<String>> write({
    required Map<String, Object?> export,
    required String summaryHtml,
    required DateTime localDate,
  }) async {
    final failure = failNextWrite;
    failNextWrite = null;
    if (failure != null) throw failure;
    writes.add((export: export, html: summaryHtml));
    final name = DataExportFiles.baseName(localDate);
    final paths = <String>[
      '/fake-cache/${DataExportFiles.folderName}/$name.json',
      '/fake-cache/${DataExportFiles.folderName}/$name.html',
    ];
    present
      ..clear()
      ..addAll(paths);
    return paths;
  }

  @override
  Future<void> deleteAll() async {
    deletes++;
    present.clear();
  }
}

/// The system share sheet: records each call and answers [next].
class FakeExportSharer implements ExportSharer {
  ExportShareOutcome next = ExportShareOutcome.shared;
  final List<List<String>> calls = <List<String>>[];

  @override
  Future<ExportShareOutcome> share(
    List<String> paths, {
    String? subject,
  }) async {
    calls.add(List<String>.of(paths));
    return next;
  }
}
