import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// The two budgets of RFC-0011 §C.5.
enum MediaCacheBucket {
  /// Exercise loops (`primary_video`): 150 MB.
  loops(150 * 1024 * 1024),

  /// Posters, thumbnails and content stills: 30 MB.
  images(30 * 1024 * 1024);

  const MediaCacheBucket(this.budgetBytes);

  final int budgetBytes;
}

/// Where downloaded media live (RFC-0011 §C.5): an on-disk LRU per bucket,
/// keyed by the Storage object path. Paths carry `-vNN`, so a cached file is
/// never revalidated. Media are not user data: `reset_progress` and a data
/// deletion leave them; a guest's sign-out clears them ([clear]).
abstract class MediaCache {
  /// The cached file of [objectPath], marked as just used; null when absent.
  Future<File?> lookup(String objectPath, MediaCacheBucket bucket);

  /// Stores [bytes] for [objectPath], then evicts the least recently used
  /// files of [bucket] until it is within its budget.
  Future<File> put(String objectPath, MediaCacheBucket bucket, Uint8List bytes);

  /// Reads the small last-known slot index ([MediaResolverController]
  /// keeps it so a cached file plays offline); null when none.
  Future<String?> readIndex();

  Future<void> writeIndex(String json);

  /// Deletes every cached file and the index.
  Future<void> clear();
}

/// The on-disk implementation under the app's cache directory
/// (`<cache>/azm_media/{loops,images}/`).
class DiskMediaCache implements MediaCache {
  DiskMediaCache({Future<Directory> Function()? root})
    : _root = root ?? _defaultRoot;

  final Future<Directory> Function() _root;
  Directory? _resolved;

  static Future<Directory> _defaultRoot() async =>
      Directory('${(await getApplicationCacheDirectory()).path}/azm_media');

  Future<Directory> _dir(MediaCacheBucket bucket) async {
    final root = _resolved ??= await _root();
    final dir = Directory('${root.path}/${bucket.name}');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  /// A flat, reversible-enough file name for an object path
  /// (`exercises/ex-0001/female/poster-v01.webp` →
  /// `exercises__ex-0001__female__poster-v01.webp`).
  static String fileNameOf(String objectPath) =>
      objectPath.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '__');

  @override
  Future<File?> lookup(String objectPath, MediaCacheBucket bucket) async {
    final file = File('${(await _dir(bucket)).path}/${fileNameOf(objectPath)}');
    if (!file.existsSync()) return null;
    try {
      await file.setLastModified(DateTime.now());
    } on FileSystemException {
      // Still usable; the LRU order is only a little off.
    }
    return file;
  }

  @override
  Future<File> put(
    String objectPath,
    MediaCacheBucket bucket,
    Uint8List bytes,
  ) async {
    final dir = await _dir(bucket);
    final file = File('${dir.path}/${fileNameOf(objectPath)}');
    // Write beside, then rename, so a killed write never leaves a torn file.
    final partial = File('${file.path}.part');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(file.path);
    await evict(dir, bucket.budgetBytes, keep: file.path);
    return file;
  }

  /// Deletes the least recently used files of [dir] until the rest fit in
  /// [budget]; [keep] (the file just written) is deleted last.
  static Future<void> evict(Directory dir, int budget, {String? keep}) async {
    final files = <File>[];
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is! File || entity.path.endsWith('.part')) continue;
      files.add(entity);
      total += await entity.length();
    }
    if (total <= budget) return;
    files.sort((a, b) {
      if (a.path == keep) return 1;
      if (b.path == keep) return -1;
      return a.lastModifiedSync().compareTo(b.lastModifiedSync());
    });
    for (final file in files) {
      if (total <= budget) break;
      total -= await file.length();
      await file.delete();
    }
  }

  Future<File> _indexFile() async {
    final root = _resolved ??= await _root();
    if (!root.existsSync()) await root.create(recursive: true);
    return File('${root.path}/index.v1.json');
  }

  @override
  Future<String?> readIndex() async {
    final file = await _indexFile();
    return file.existsSync() ? file.readAsString() : null;
  }

  @override
  Future<void> writeIndex(String json) async {
    final file = await _indexFile();
    await file.writeAsString(json, flush: true);
  }

  @override
  Future<void> clear() async {
    final root = _resolved ??= await _root();
    if (root.existsSync()) await root.delete(recursive: true);
  }
}

/// The test double: files stay in memory as [File] stand-ins are not
/// needed; [lookup] answers the bytes' presence.
class InMemoryMediaCache implements MediaCache {
  final Map<String, Uint8List> entries = <String, Uint8List>{};
  String? index;
  int clears = 0;

  @override
  Future<File?> lookup(String objectPath, MediaCacheBucket bucket) async =>
      entries.containsKey(objectPath) ? File(objectPath) : null;

  @override
  Future<File> put(
    String objectPath,
    MediaCacheBucket bucket,
    Uint8List bytes,
  ) async {
    entries[objectPath] = bytes;
    return File(objectPath);
  }

  @override
  Future<String?> readIndex() async => index;

  @override
  Future<void> writeIndex(String json) async => index = json;

  @override
  Future<void> clear() async {
    clears++;
    entries.clear();
    index = null;
  }
}
