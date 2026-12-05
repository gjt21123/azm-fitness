import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/ids/client_ids.dart';
import '../domain/workout_music.dart';

/// Brings the user's own audio files into the workout playlist (MUS1).
///
/// The device implementation opens the system file picker for audio files
/// only (the Storage Access Framework on Android, so AZM asks for no storage
/// permission) and copies each picked file into AZM's private application
/// support storage, so the playlist keeps working after the picker's cache
/// is cleared. Nothing is uploaded.
abstract interface class MusicFileImporter {
  /// The tracks the user picked, already copied; empty when they cancelled.
  /// Throws [MusicImportException] when the picker or a copy failed.
  Future<List<MusicTrack>> pick();

  /// Removes AZM's copy of a track that left the playlist.
  Future<void> delete(MusicTrack track);
}

class MusicImportException implements Exception {
  const MusicImportException(this.cause);

  final Object cause;

  @override
  String toString() => 'MusicImportException($cause)';
}

/// [MusicFileImporter] on `file_picker` (the one picker dependency MUS1
/// adds) and `path_provider`.
class DeviceMusicFileImporter implements MusicFileImporter {
  const DeviceMusicFileImporter();

  /// The folder under application support that holds the copies.
  static const String folder = 'workout_music';

  @override
  Future<List<MusicTrack>> pick() async {
    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(type: FileType.audio);
    } on Object catch (error) {
      throw MusicImportException(error);
    }
    if (picked.isEmpty) return const <MusicTrack>[];
    try {
      final support = await getApplicationSupportDirectory();
      final target = Directory('${support.path}/$folder');
      await target.create(recursive: true);
      final tracks = <MusicTrack>[];
      for (final file in picked) {
        final id = ClientIds.newId();
        final extension = file.extension;
        final copy = File(
          '${target.path}/$id${extension == null ? '' : '.$extension'}',
        );
        // A stream copy: the picked file may be a `content://` document
        // rather than a path on disk.
        final sink = copy.openWrite();
        try {
          await sink.addStream(file.readAsByteStream());
        } finally {
          await sink.close();
        }
        tracks.add(
          MusicTrack(id: id, name: musicTrackName(file.name), path: copy.path),
        );
      }
      return tracks;
    } on Object catch (error) {
      throw MusicImportException(error);
    } finally {
      // The picker's own cached copies are no longer needed.
      try {
        await FilePicker.clearTemporaryFiles();
      } on Object catch (error) {
        debugPrint('music picker cache: $error');
      }
    }
  }

  @override
  Future<void> delete(MusicTrack track) async {
    try {
      final file = File(track.path);
      if (await file.exists()) await file.delete();
    } on Object catch (error) {
      debugPrint('music track delete failed: $error');
    }
  }
}

/// Test double: hands back the queued picks and records deletions.
class FakeMusicFileImporter implements MusicFileImporter {
  FakeMusicFileImporter({List<List<MusicTrack>>? picks})
    : picks = picks ?? <List<MusicTrack>>[];

  /// Each [pick] takes the first entry; an empty queue is a cancel.
  final List<List<MusicTrack>> picks;
  final List<MusicTrack> deleted = <MusicTrack>[];

  /// Set to make the next [pick] fail.
  Object? failWith;
  int pickCalls = 0;

  @override
  Future<List<MusicTrack>> pick() async {
    pickCalls++;
    final failure = failWith;
    if (failure != null) {
      failWith = null;
      throw MusicImportException(failure);
    }
    if (picks.isEmpty) return const <MusicTrack>[];
    return picks.removeAt(0);
  }

  @override
  Future<void> delete(MusicTrack track) async => deleted.add(track);
}
