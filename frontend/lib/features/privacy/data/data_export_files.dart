import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// The two export files on the device (RFC-0005 §D.4): written to the app's
/// **cache** directory only, never external storage, and deleted when the
/// share sheet returns and, as a backstop, by [deleteAll] at the next export
/// or the next visit to Settings → Privacy & your data.
class DataExportFiles {
  DataExportFiles({Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? getTemporaryDirectory;

  final Future<Directory> Function() _cacheDirectory;

  /// Our own folder inside the cache directory.
  static const String folderName = 'azm_data_export';

  /// `share_plus` copies a shared file into `<cache>/share_plus/` on Android
  /// before handing it to the receiving app; its copies are swept too.
  static const String sharePlusFolderName = 'share_plus';

  /// `azm-data-<yyyy-mm-dd>` (data-export.v1.md, "What the file is").
  static String baseName(DateTime localDate) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'azm-data-${localDate.year}-${two(localDate.month)}-'
        '${two(localDate.day)}';
  }

  /// Writes the JSON and the HTML summary and returns their paths, JSON
  /// first. Any earlier export left on the device is removed first.
  Future<List<String>> write({
    required Map<String, Object?> export,
    required String summaryHtml,
    required DateTime localDate,
  }) async {
    await deleteAll();
    final folder = Directory('${(await _cacheDirectory()).path}/$folderName');
    await folder.create(recursive: true);
    final name = baseName(localDate);
    final json = File('${folder.path}/$name.json');
    final html = File('${folder.path}/$name.html');
    await json.writeAsString(
      const JsonEncoder.withIndent('  ').convert(export),
      flush: true,
    );
    await html.writeAsString(summaryHtml, flush: true);
    return <String>[json.path, html.path];
  }

  /// Removes every export file this app wrote, and the share plugin's copies
  /// of them. Never throws.
  Future<void> deleteAll() async {
    try {
      final cache = await _cacheDirectory();
      final folder = Directory('${cache.path}/$folderName');
      if (await folder.exists()) await folder.delete(recursive: true);
      final shared = Directory('${cache.path}/$sharePlusFolderName');
      if (await shared.exists()) {
        await for (final entity in shared.list(recursive: true)) {
          final name = entity.uri.pathSegments.lastWhere(
            (segment) => segment.isNotEmpty,
            orElse: () => '',
          );
          if (entity is File && name.startsWith('azm-data-')) {
            await entity.delete();
          }
        }
      }
    } on Object {
      // Unreachable storage: the operating system clears the cache itself.
    }
  }
}

/// How the system share sheet ended.
enum ExportShareOutcome { shared, dismissed, unavailable }

/// The system share sheet, behind an interface so tests use a fake. The user
/// picks the destination; AZM sends and uploads nothing (RFC-0005 §D.4).
abstract interface class ExportSharer {
  Future<ExportShareOutcome> share(List<String> paths, {String? subject});
}

/// `share_plus` (D-042, Q-9). Android's `FileProvider` is the plugin's own
/// manifest entry; the app manifest needs nothing.
class SharePlusExportSharer implements ExportSharer {
  const SharePlusExportSharer();

  @override
  Future<ExportShareOutcome> share(
    List<String> paths, {
    String? subject,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          for (final path in paths)
            XFile(
              path,
              mimeType: path.endsWith('.json')
                  ? 'application/json'
                  : 'text/html',
            ),
        ],
        subject: subject,
      ),
    );
    switch (result.status) {
      case ShareResultStatus.success:
        return ExportShareOutcome.shared;
      case ShareResultStatus.dismissed:
        return ExportShareOutcome.dismissed;
      case ShareResultStatus.unavailable:
        return ExportShareOutcome.unavailable;
    }
  }
}

final dataExportFilesProvider = Provider<DataExportFiles>(
  (ref) => DataExportFiles(),
);

final exportSharerProvider = Provider<ExportSharer>(
  (ref) => const SharePlusExportSharer(),
);
