import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/deeplinks/azm_deep_links.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// SEC1 / S19-F12: under PKCE an auth deep link carrying an implicit-flow
/// `#access_token` fragment must not sign anyone in. A real `SupabaseClient`
/// runs over a recording HTTP client, so the test sees whether gotrue was
/// asked to install the token (it calls `GET /auth/v1/user` with it first).
void main() {
  late List<http.Request> requests;
  late SupabaseClient client;
  late SupabaseBackend backend;

  const attackerToken = 'attacker-access-token';
  final implicitLink = Uri.parse(
    '${AzmDeepLinks.base}/#access_token=$attackerToken'
    '&refresh_token=attacker-refresh&expires_in=3600&token_type=bearer'
    '&type=recovery',
  );

  setUp(() {
    requests = <http.Request>[];
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.pkce),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          '{"message":"not under test"}',
          400,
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

  bool askedForUserWith(String token) => requests.any(
    (request) =>
        request.url.path.endsWith('/auth/v1/user') &&
        (request.headers['Authorization'] ??
                request.headers['authorization']) ==
            'Bearer $token',
  );

  test('why the app must refuse it: gotrue under PKCE still tries to install '
      'a fragment access_token', () async {
    try {
      await client.auth.getSessionFromUrl(implicitLink);
    } on Object {
      // The recording client answers 400; the request is what matters.
    }
    expect(
      askedForUserWith(attackerToken),
      isTrue,
      reason:
          'if this starts failing, gotrue refuses the fragment itself; the '
          'app-side refusal stays as defence in depth',
    );
  });

  test('handleAuthDeepLink refuses the implicit link before gotrue sees '
      'it', () async {
    await backend.handleAuthDeepLink(implicitLink);

    expect(requests, isEmpty);
    expect(client.auth.currentSession, isNull);
    expect(backend.hasCurrentSession, isFalse);
  });

  test('a PKCE link is exchanged without its fragment', () async {
    await backend.handleAuthDeepLink(
      Uri.parse(
        '${AzmDeepLinks.confirm}?code=pkce-code-123'
        '#access_token=$attackerToken',
      ),
    );

    expect(askedForUserWith(attackerToken), isFalse);
    expect(client.auth.currentSession, isNull);
  });
}
