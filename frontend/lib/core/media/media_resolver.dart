import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../app/state/app_providers.dart';
import '../../features/auth/application/session_controller.dart';
import '../models/catalog.dart';
import '../ui/azm_media_slot.dart';
import 'media_disk_cache.dart';
import 'media_selection.dart';
import 'media_slot_source.dart';
import 'media_variant.dart';

/// Fetches the bytes behind a signed URL. Overridden in tests.
typedef MediaDownloader = Future<Uint8List> Function(String url);

Future<Uint8List> _httpDownload(String url) async {
  final response = await http.get(Uri.parse(url));
  if (response.statusCode != 200) {
    throw HttpException('media ${response.statusCode}', uri: Uri.parse(url));
  }
  return response.bodyBytes;
}

/// Plays a cached loop file, muted and repeating. This build ships no video
/// decoder (MEDIA1-D03), so the provider answers null and every loop slot
/// shows its poster; a later row supplies the builder with no change to the
/// resolver.
typedef MediaLoopBuilder = Widget Function(BuildContext context, File file);

/// Draws a resolved still. Overridden in tests, where a cached [File] has no
/// bytes on disk.
typedef MediaPictureBuilder = Widget Function(
  BuildContext context,
  ResolvedMedia media,
  VoidCallback onError,
);

/// One file the resolver can show now: the slot row it came from and the
/// cached file.
@immutable
class ResolvedMedia {
  const ResolvedMedia({
    required this.key,
    required this.slot,
    required this.file,
  });

  final AzmMediaKey key;
  final MediaSlotFile slot;
  final File file;

  bool get isLoop => slot.isVideo;
}

typedef _SubjectKey = (AzmMediaSubject, String);

/// RFC-0011 §C.5, the one resolver for every slot: an approved slot for the
/// viewer's variant, then `neutral`, then the caller's placeholder (the
/// release placeholder or a bundled figure), then DR2's light slot.
///
/// - **Synchronous answer.** [resolve] answers from memory: a file that is
///   cached now, or null (the slot shows its placeholder). Reads and
///   downloads it needs are started and batched; when one lands the
///   controller notifies and the slots rebuild. A missing or failing file
///   never blocks a screen or the player.
/// - **Cache.** Files are cached by object path with no revalidation
///   ([MediaCache]); the slot rows are re-read once per run (curation can
///   rebind a slot) and their last known copy is kept in the cache's index,
///   so a cached file still shows offline.
/// - **Offline.** A cached loop plays; otherwise the cached poster; otherwise
///   the placeholder. There is no error state for media alone.
/// - **Reduce motion.** With the system setting, a loop slot asks for its
///   poster.
class MediaResolverController extends ChangeNotifier {
  MediaResolverController({
    required this._source,
    required this._cache,
    required this._variant,
    this._download = _httpDownload,
    this.canPlayLoops = false,
  }) {
    if (!_source.isEmpty) unawaited(_loadIndex());
  }

  final MediaSlotSource _source;
  final MediaCache _cache;
  final ModelVariant Function() _variant;
  final MediaDownloader _download;

  /// Whether this build can play a loop at all (a [MediaLoopBuilder] is
  /// provided).
  final bool canPlayLoops;

  final Map<_SubjectKey, List<MediaSlotFile>> _slots =
      <_SubjectKey, List<MediaSlotFile>>{};
  final Set<_SubjectKey> _requested = <_SubjectKey>{};
  final Set<_SubjectKey> _pending = <_SubjectKey>{};
  final Map<String, File> _files = <String, File>{};
  final Set<String> _inFlight = <String>{};
  final Set<String> _failed = <String>{};
  bool _flushScheduled = false;
  bool _indexDirty = false;
  bool _disposed = false;

  /// The cached file [key] shows now, or null. Starts the slot read and the
  /// download of the best candidate when they are missing.
  ResolvedMedia? resolve(AzmMediaKey key, {bool reduceMotion = false}) {
    if (_source.isEmpty) return null;
    final subject = (key.subject, key.id);
    if (_requested.add(subject)) _enqueue(subject);
    final rows = _slots[subject];
    if (rows == null || rows.isEmpty) return null;
    final candidates = candidateFiles(
      rows,
      role: key.role,
      variant: _variant(),
      motion: mediaMayMove(
        reduceMotion: reduceMotion,
        canPlayLoops: canPlayLoops,
      ),
    );
    ResolvedMedia? shown;
    var shownAt = candidates.length;
    for (var i = 0; i < candidates.length; i++) {
      final file = _files[candidates[i].objectPath];
      if (file != null) {
        shown = ResolvedMedia(key: key, slot: candidates[i], file: file);
        shownAt = i;
        break;
      }
    }
    // Fetch the best candidate that is better than what shows now.
    for (var i = 0; i < shownAt; i++) {
      if (_failed.contains(candidates[i].objectPath)) continue;
      unawaited(_ensureFile(candidates[i]));
      break;
    }
    return shown;
  }

  /// Marks a file that failed to decode, so the slot falls back.
  void markBroken(String objectPath) {
    if (_files.remove(objectPath) != null) {
      _failed.add(objectPath);
      _notify();
    }
  }

  /// RFC-0011 §C.5 prefetch: when a workout starts, its exercises' best
  /// files for the viewer's variant (the loop when this build plays loops,
  /// with its poster; else the poster), in item order, next item first.
  /// Already cached files cost nothing; a failure is skipped.
  Future<void> prefetchExercises(
    List<String> exerciseIds, {
    bool reduceMotion = false,
  }) async {
    if (_source.isEmpty || exerciseIds.isEmpty) return;
    final ids = <String>[...LinkedHashSet<String>.of(exerciseIds)];
    final missing = <String>[
      for (final id in ids)
        if (_requested.add((AzmMediaSubject.exercise, id))) id,
    ];
    if (missing.isNotEmpty) {
      await _fetch(AzmMediaSubject.exercise, missing);
    }
    final motion = mediaMayMove(
      reduceMotion: reduceMotion,
      canPlayLoops: canPlayLoops,
    );
    for (final id in ids) {
      if (_disposed) return;
      final rows = _slots[(AzmMediaSubject.exercise, id)];
      if (rows == null || rows.isEmpty) continue;
      final candidates = candidateFiles(
        rows,
        role: AzmMediaRole.loop,
        variant: _variant(),
        motion: motion,
      );
      if (candidates.isEmpty) continue;
      await _ensureFile(candidates.first);
      if (candidates.first.isVideo) {
        final poster = candidates.where((c) => !c.isVideo).firstOrNull;
        if (poster != null) await _ensureFile(poster);
      }
    }
  }

  /// Called when the viewer's variant changes: the slots re-pick.
  void variantChanged() => _notify();

  /// Drops every cached file and the index (a guest's sign-out).
  Future<void> clear() async {
    _slots.clear();
    _requested.clear();
    _files.clear();
    _failed.clear();
    try {
      await _cache.clear();
    } on Object {
      // Best effort: the next run overwrites the index.
    }
    _notify();
  }

  void _enqueue(_SubjectKey subject) {
    _pending.add(subject);
    if (_flushScheduled) return;
    _flushScheduled = true;
    scheduleMicrotask(_flush);
  }

  void _flush() {
    _flushScheduled = false;
    final bySubject = <AzmMediaSubject, List<String>>{};
    for (final (subject, id) in _pending) {
      (bySubject[subject] ??= <String>[]).add(id);
    }
    _pending.clear();
    for (final entry in bySubject.entries) {
      unawaited(_fetch(entry.key, entry.value));
    }
  }

  Future<void> _fetch(AzmMediaSubject subject, List<String> ids) async {
    try {
      final rows = await _source.fetchSlots(subject, ids);
      for (final id in ids) {
        _slots[(subject, id)] = rows[id] ?? const <MediaSlotFile>[];
      }
      _indexDirty = true;
      unawaited(_saveIndex());
      _notify();
    } on Object {
      // Offline or refused: keep the last known rows (from the index).
    }
  }

  Future<void> _ensureFile(MediaSlotFile slot) async {
    final path = slot.objectPath;
    if (_files.containsKey(path) || !_inFlight.add(path)) return;
    final bucket = slot.isVideo
        ? MediaCacheBucket.loops
        : MediaCacheBucket.images;
    try {
      var file = await _cache.lookup(path, bucket);
      if (file == null) {
        final url = await _source.signedUrl(path);
        final bytes = await _download(url);
        file = await _cache.put(path, bucket, bytes);
      }
      _files[path] = file;
      _notify();
    } on Object {
      _failed.add(path);
    } finally {
      _inFlight.remove(path);
    }
  }

  Future<void> _loadIndex() async {
    try {
      final raw = await _cache.readIndex();
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      for (final entry in decoded.entries) {
        final split = entry.key.indexOf('|');
        if (split < 0 || entry.value is! List) continue;
        final subject = AzmMediaSubject.values
            .where((s) => s.name == entry.key.substring(0, split))
            .firstOrNull;
        if (subject == null) continue;
        final key = (subject, entry.key.substring(split + 1));
        // A fresh read this run wins over the stored copy.
        if (_slots.containsKey(key)) continue;
        _slots[key] = <MediaSlotFile>[
          for (final row in entry.value as List)
            if (row is Map<String, dynamic>) ?MediaSlotFile.fromRow(row),
        ];
      }
      _notify();
    } on Object {
      // A torn or missing index: start empty.
    }
  }

  Future<void> _saveIndex() async {
    if (!_indexDirty) return;
    _indexDirty = false;
    final json = <String, Object?>{
      for (final entry in _slots.entries)
        if (entry.value.isNotEmpty)
          '${entry.key.$1.name}|${entry.key.$2}': <Object?>[
            for (final file in entry.value) file.toJson(),
          ],
    };
    try {
      await _cache.writeIndex(jsonEncode(json));
    } on Object {
      // The next read rewrites it.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The slot source: Supabase on a configured build, nothing on mocks.
final mediaSlotSourceProvider = Provider<MediaSlotSource>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.usesMocks) return const EmptyMediaSlotSource();
  return SupabaseMediaSlotSource(ref.watch(supabaseClientProvider));
});

final mediaCacheProvider = Provider<MediaCache>((ref) => DiskMediaCache());

final mediaDownloaderProvider = Provider<MediaDownloader>(
  (ref) => _httpDownload,
);

/// No decoder ships in this build (MEDIA1-D03): null.
final mediaLoopBuilderProvider = Provider<MediaLoopBuilder?>((ref) => null);

final mediaPictureBuilderProvider = Provider<MediaPictureBuilder>(
  (ref) => defaultMediaPicture,
);

/// The default still: the cached file, covering the slot for content
/// pictures and contained for exercise media (a person must not be
/// cropped). A decode failure falls back to the placeholder.
Widget defaultMediaPicture(
  BuildContext context,
  ResolvedMedia media,
  VoidCallback onError,
) {
  final exercise = media.key.subject == AzmMediaSubject.exercise;
  return Image.file(
    media.file,
    fit: exercise || media.key.role == AzmMediaRole.cardFigure
        ? BoxFit.contain
        : BoxFit.cover,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onError());
      return const SizedBox.shrink();
    },
  );
}

final mediaResolverControllerProvider = Provider<MediaResolverController>((
  ref,
) {
  final source = ref.watch(mediaSlotSourceProvider);
  final controller = MediaResolverController(
    source: source,
    cache: ref.watch(mediaCacheProvider),
    download: ref.watch(mediaDownloaderProvider),
    canPlayLoops: ref.watch(mediaLoopBuilderProvider) != null,
    variant: () => ref.read(mediaModelVariantProvider),
  );
  ref.onDispose(controller.dispose);
  // Mock builds and tests read nothing, so they never build the session
  // or the device profile for media.
  if (!source.isEmpty) {
    ref.listen<ModelVariant>(
      mediaModelVariantProvider,
      (_, _) => controller.variantChanged(),
    );
    // RFC-0011 §C.5: a guest's sign-out clears the media cache; a
    // permanent account's sign-out keeps it (media are not user data).
    ref.listen<({bool signedIn, bool guest})>(
      sessionControllerProvider.select(
        (s) => (signedIn: s.profile != null, guest: s.isGuest),
      ),
      (previous, next) {
        if (previous != null &&
            previous.signedIn &&
            previous.guest &&
            !next.signedIn) {
          unawaited(controller.clear());
        }
      },
    );
  }
  return controller;
});

/// The [AzmMediaResolver] over [controller]: the picture of the cached file
/// that fits the slot now, or null.
AzmMediaResolver mediaResolverFor(
  MediaResolverController controller,
  ProviderContainer container,
) {
  return (context, key, size) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final media = controller.resolve(key, reduceMotion: reduceMotion);
    if (media == null) return null;
    if (media.isLoop) {
      final loop = container.read(mediaLoopBuilderProvider);
      if (loop == null) return null;
      return loop(context, media.file);
    }
    return container.read(mediaPictureBuilderProvider)(
      context,
      media,
      () => controller.markBroken(media.slot.objectPath),
    );
  };
}

/// The resolver the app's [AzmMediaSlot]s use when no explicit
/// [AzmMediaResolverScope] is above them: this app's
/// [MediaResolverController] (to listen to) and its [AzmMediaResolver],
/// found through the Riverpod container, so no shell change is needed
/// (MEDIA1-D01). Null with no [ProviderScope] above [context].
(Listenable, AzmMediaResolver)? appMediaResolverOf(BuildContext context) {
  final element = context
      .getElementForInheritedWidgetOfExactType<UncontrolledProviderScope>();
  if (element == null) return null;
  final container = (element.widget as UncontrolledProviderScope).container;
  final controller = container.read(mediaResolverControllerProvider);
  return (controller, mediaResolverFor(controller, container));
}
