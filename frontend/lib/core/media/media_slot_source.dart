import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../ui/azm_media_slot.dart';
import 'media_selection.dart';

/// Where the resolver reads slot rows and signs Storage paths (RFC-0011
/// §C.5). A subject's id is the one an [AzmMediaKey] carries: the stable
/// exercise id, a workout or programme **release** id, or a section key
/// (DR2-D01); the source maps it to the slot table's subject.
abstract class MediaSlotSource {
  const MediaSlotSource();

  /// True when this source can never answer a slot (mock builds and tests):
  /// the resolver then answers null at once and reads nothing.
  bool get isEmpty => false;

  /// Every approved file of each subject in [ids], every variant and role.
  /// A subject with no slot maps to an empty list; a subject the source
  /// could not map (an unknown release, a section that is not listed) is
  /// also empty. Throws when the read fails (offline): the resolver keeps
  /// its last known rows.
  Future<Map<String, List<MediaSlotFile>>> fetchSlots(
    AzmMediaSubject subject,
    List<String> ids,
  );

  /// A short-lived signed URL for [objectPath] in bucket `exercise-media`,
  /// read with the user's JWT (data-access 1.12.0). Never stored.
  Future<String> signedUrl(String objectPath);
}

/// Mock builds and tests: nothing is bound, so every slot is the light
/// placeholder.
class EmptyMediaSlotSource extends MediaSlotSource {
  const EmptyMediaSlotSource();

  @override
  bool get isEmpty => true;

  @override
  Future<Map<String, List<MediaSlotFile>>> fetchSlots(
    AzmMediaSubject subject,
    List<String> ids,
  ) async => <String, List<MediaSlotFile>>{
    for (final id in ids) id: const <MediaSlotFile>[],
  };

  @override
  Future<String> signedUrl(String objectPath) =>
      Future<String>.error(StateError('No media source in this build.'));
}

/// The development and production source: PostgREST reads under RLS and
/// Storage signing with the signed-in user's JWT (guests included; `anon`
/// reads nothing, P-001).
class SupabaseMediaSlotSource extends MediaSlotSource {
  const SupabaseMediaSlotSource(this._client);

  final SupabaseClient _client;

  /// data-access 1.8.0 "Media keys and slots", with `exercise_id` so one
  /// read serves several exercises.
  static const String exerciseSelect =
      'exercise_id,model_variant,media_role,'
      'asset:media_assets(object_path,media_kind,mime_type)';

  /// data-access 1.12.0 "Content media slots".
  static const String contentSelect =
      'workout_id,program_id,section_id,media_role,model_variant,'
      'asset:media_assets(object_path,media_kind,mime_type)';

  @override
  Future<Map<String, List<MediaSlotFile>>> fetchSlots(
    AzmMediaSubject subject,
    List<String> ids,
  ) async {
    final out = <String, List<MediaSlotFile>>{
      for (final id in ids) id: <MediaSlotFile>[],
    };
    if (ids.isEmpty) return out;
    switch (subject) {
      case AzmMediaSubject.exercise:
        final rows = await _client
            .from('exercise_media_slots')
            .select(exerciseSelect)
            .inFilter('exercise_id', ids);
        _collect(rows, (row) => row['exercise_id'], out, (id) => <String>[id]);
      case AzmMediaSubject.workout:
      case AzmMediaSubject.program:
        // The screens hold release ids; slots bind the stable subject.
        final workout = subject == AzmMediaSubject.workout;
        final table = workout ? 'workout_releases' : 'program_releases';
        final column = workout ? 'workout_id' : 'program_id';
        final releases = await _client
            .from(table)
            .select('id,$column')
            .inFilter('id', ids);
        final byStable = <String, List<String>>{};
        for (final row in releases) {
          final stable = row[column];
          final release = row['id'];
          if (stable is String && release is String) {
            (byStable[stable] ??= <String>[]).add(release);
          }
        }
        if (byStable.isEmpty) return out;
        final rows = await _client
            .from('content_media_slots')
            .select(contentSelect)
            .inFilter(column, byStable.keys.toList());
        _collect(
          rows,
          (row) => row[column],
          out,
          (stable) => byStable[stable] ?? const <String>[],
        );
      case AzmMediaSubject.section:
        final sections = await _client
            .from('content_sections')
            .select('id,key')
            .inFilter('key', ids);
        final byId = <String, String>{
          for (final row in sections)
            if (row['id'] is String && row['key'] is String)
              row['id'] as String: row['key'] as String,
        };
        if (byId.isEmpty) return out;
        final rows = await _client
            .from('content_media_slots')
            .select(contentSelect)
            .inFilter('section_id', byId.keys.toList());
        _collect(
          rows,
          (row) => row['section_id'],
          out,
          (id) => <String>[?byId[id]],
        );
    }
    return out;
  }

  static void _collect(
    List<Map<String, dynamic>> rows,
    Object? Function(Map<String, dynamic>) subjectOf,
    Map<String, List<MediaSlotFile>> out,
    List<String> Function(String) keysOf,
  ) {
    for (final row in rows) {
      final subject = subjectOf(row);
      final file = MediaSlotFile.fromRow(row);
      if (subject is! String || file == null) continue;
      for (final key in keysOf(subject)) {
        out[key]?.add(file);
      }
    }
  }

  @override
  Future<String> signedUrl(String objectPath) => _client.storage
      .from('exercise-media')
      .createSignedUrl(objectPath, AppConfig.signedUrlTtl.inSeconds);
}
