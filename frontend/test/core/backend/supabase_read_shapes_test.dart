import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The wire shape of the four program/workout reads, captured from a real
/// `SupabaseClient` over a recording HTTP client, pinned to
/// `data-access.v1.md` 1.0.4 ("Program and workout query semantics").
///
/// S15 found that `postgrest` defaults `order()` to **descending**, so the
/// S13 nested orders (`days`, `blocks`, `blocks.items`) went out as `.desc`
/// while the client re-sorted them locally; the select-string tests in
/// `supabase_workout_query_test.dart` could not see that. These tests look at
/// the query string PostgREST receives, which is what the contract specifies.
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

  Future<Uri> capture(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {
      // An empty body is a valid answer for the list reads and a "no row"
      // answer for the single reads; anything else is irrelevant here, the
      // request is what is under test.
    }
    expect(requests, hasLength(1), reason: 'exactly one round trip');
    return requests.single.url;
  }

  test('the schedule read orders the embedded days in reading order', () async {
    final uri = await capture(
      () => backend.fetchActiveEnrollment(locale: 'en'),
    );
    final query = uri.queryParameters;
    expect(uri.path, endsWith('/rest/v1/program_enrollments'));
    expect(query['status'], 'eq.active');
    expect(query['program_releases.program_translations.locale'], 'eq.en');
    expect(
      query['release.days.order'],
      'week_number.asc.nullslast,day_number.asc.nullslast',
      reason:
          'data-access 1.0.4: release.days.order=week_number.asc,'
          'day_number.asc; without it the days arrive in heap order',
    );
    expect(query['select'], contains('release:program_releases(id,status,'));
    expect(query['select'], contains('days:program_days('));
    expect(query.keys.where((key) => key.endsWith('order')), <String>[
      'release.days.order',
    ]);
  });

  test(
    'the program catalog reads program_listings (1.10.0) with the day order',
    () async {
      final uri = await capture(
        () => backend.fetchPublishedProgramReleases(locale: 'ar'),
      );
      final query = uri.queryParameters;
      expect(uri.path, endsWith('/rest/v1/program_releases'));
      expect(query['status'], 'eq.published');
      expect(query['program_translations.locale'], 'eq.ar');
      // CL1b (CNT6-F2, PI1a-F01): only listed, unmarked programmes; the
      // list order is the listing's sort_order, applied on the client.
      expect(query['program.listing.personal_level'], 'is.null');
      expect(query['select'], contains('program:programs!inner('));
      expect(query['select'], contains('listing:program_listings!inner('));
      expect(
        query['order'],
        'id.asc.nullslast',
        reason: 'id for the total order; sort_order is applied client-side',
      );
      expect(
        query['days.order'],
        'week_number.asc.nullslast,day_number.asc.nullslast',
      );
      expect(query['select'], startsWith('id,status,duration_weeks,'));
      expect(
        requests.single.headers['Range'] ?? query['offset'],
        isNotNull,
        reason: 'the read is capped at the contract client page',
      );
    },
  );

  test('the workout detail orders blocks and items ascending', () async {
    final uri = await capture(
      () => backend.fetchWorkoutRelease(
        locale: 'en',
        workoutReleaseId: '71000000-0000-4000-8000-000000000001',
      ),
    );
    final query = uri.queryParameters;
    expect(uri.path, endsWith('/rest/v1/workout_releases'));
    expect(query['id'], 'eq.71000000-0000-4000-8000-000000000001');
    expect(query['workout_release_translations.locale'], 'eq.en');
    expect(query['blocks.items.exercise.translations.locale'], 'eq.en');
    expect(query['blocks.order'], 'sort_order.asc.nullslast');
    expect(query['blocks.items.order'], 'sort_order.asc.nullslast');
    expect(
      query['select'],
      contains('exercise:exercises!exercise_releases_exercise_id_fkey(slug)'),
      reason: 'the nested exercises embed needs the same hint as the catalog',
    );
    expect(query.values.any((value) => value.contains('.desc')), isFalse);
  });

  test('the enrollment history read keeps the contract total order', () async {
    final uri = await capture(
      () => backend.fetchEnrollmentSessions(
        enrollmentId: 'b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d',
      ),
    );
    final query = uri.queryParameters;
    expect(uri.path, endsWith('/rest/v1/workout_sessions'));
    expect(query['enrollment_id'], 'eq.b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d');
    expect(query['order'], 'started_at.desc.nullslast,id.asc.nullslast');
    expect(
      query['select'],
      'id,client_session_id,program_day_id,status,started_at,finished_at',
    );
  });
}
