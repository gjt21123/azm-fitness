import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// SF2b (`data-access.v1.md` 1.2.2): the wire shape of the day-summary embed
/// (DEF-13) on the schedule and catalog reads, and of the D-028 read
/// (DEF-08), captured from a real `SupabaseClient` over a recording HTTP
/// client. The same query strings were executed against the development
/// project (`docs/handoffs/evidence/sf2b/`).
void main() {
  late List<http.Request> requests;
  late SupabaseClient client;
  late SupabaseBackend backend;

  setUp(() {
    requests = <http.Request>[];
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          '[]',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    backend = SupabaseBackend(client);
  });

  tearDown(() async {
    await backend.dispose();
    await client.dispose();
  });

  Future<Map<String, String>> capture(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {
      // Only the request is under test.
    }
    expect(requests, hasLength(1), reason: 'exactly one round trip');
    return requests.single.url.queryParameters;
  }

  const dayWorkoutEmbed =
      'workout:workout_releases!program_days_workout_release_id_fkey('
      'estimated_duration_seconds,'
      'translations:workout_release_translations(title),'
      'blocks:workout_blocks(block_kind,items:workout_items(count)))';

  test('the schedule read embeds each day workout summary', () async {
    final query = await capture(
      () => backend.fetchActiveEnrollment(locale: 'ar'),
    );
    expect(query['select'], contains(dayWorkoutEmbed));
    expect(query['release.days.workout.translations.locale'], 'eq.ar');
    expect(query['program_releases.program_translations.locale'], 'eq.ar');
  });

  test('the programme catalog read embeds each day workout summary', () async {
    final query = await capture(
      () => backend.fetchPublishedProgramReleases(locale: 'en'),
    );
    expect(query['select'], contains(dayWorkoutEmbed));
    expect(query['days.workout.translations.locale'], 'eq.en');
    expect(query['program_translations.locale'], 'eq.en');
  });

  test('the D-028 read selects parents through two inner embeds', () async {
    final query = await capture(
      () => backend.fetchWorkoutsWithExercise(
        locale: 'ar',
        exerciseReleaseId: '61000000-0000-4000-8000-000000000001',
      ),
    );
    expect(requests.single.url.path, endsWith('/rest/v1/workout_releases'));
    expect(query['status'], 'eq.published');
    expect(
      query['blocks.items.exercise_release_id'],
      'eq.61000000-0000-4000-8000-000000000001',
    );
    expect(query['translations.locale'], 'eq.ar');
    expect(query['days.program.status'], 'eq.published');
    expect(query['order'], 'id.asc.nullslast');
    expect(query['offset'], '0');
    expect(query['limit'], '50');
    expect(
      query['select'],
      'id,estimated_duration_seconds,'
      'translations:workout_release_translations(title),'
      'blocks:workout_blocks!inner(items:workout_items!inner(id)),'
      'days:program_days(program_release_id,'
      'program:program_releases!inner(status))',
    );
  });
}
