import 'dart:convert';

import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// SB3b: the wire shape of the RFC-0005 calls, captured from a real
/// `SupabaseClient` over a recording HTTP client, pinned to
/// `data-access.v1.md` 1.3.0 and `rpc-account.v1.md` 1.1.0, plus the error
/// answers SB3a measured (`429 RATE_LIMITED`, `500 57014`).
void main() {
  late List<http.Request> requests;
  late http.Response Function() respond;
  late SupabaseClient client;
  late SupabaseBackend backend;

  http.Request? current;
  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    request: current,
    headers: <String, String>{'content-type': 'application/json'},
  );

  setUp(() {
    requests = <http.Request>[];
    respond = () => json(<Object>[]);
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      httpClient: MockClient((request) async {
        requests.add(request);
        current = request;
        return respond();
      }),
    );
    backend = SupabaseBackend(client);
  });

  tearDown(() async {
    await backend.dispose();
    await client.dispose();
  });

  Map<String, Object?> body() =>
      jsonDecode(requests.single.body) as Map<String, Object?>;

  test('the consent status read is the contract query', () async {
    await backend.fetchConsentStatus();
    final uri = requests.single.url;
    expect(uri.path, endsWith('/rest/v1/user_consents'));
    expect(
      uri.queryParameters['select'],
      'id,accepted_at,'
      'version:legal_document_versions(document_kind,locale,version_label,'
      'is_current),'
      'changes:user_consent_changes(change,sequence_number,changed_at)',
    );
    // postgrest-dart appends `nullslast`; both columns are `not null`.
    expect(
      uri.queryParameters['changes.order'],
      'sequence_number.desc.nullslast',
    );
    expect(uri.queryParameters['order'], 'accepted_at.asc.nullslast');
  });

  test('a withdrawal sends the fixed token; a renewal sends none', () async {
    respond = () => json(<String, Object?>{
      'change': 'withdrawn',
      'created': true,
      'client_change_id': 'w-1',
      'deleted': <String, int>{
        'sessions': 0,
        'enrollments': 0,
        'body_measurements': 0,
      },
    });
    await backend.changeHealthNoticeConsent(
      clientChangeId: 'w-1',
      change: ConsentChangeKind.withdrawn,
    );
    expect(requests.single.url.path, endsWith('/rest/v1/rpc/change_consent'));
    expect(body(), <String, Object?>{
      'p_client_change_id': 'w-1',
      'p_document_kind': 'health_notice',
      'p_change': 'withdrawn',
      'p_confirm': 'WITHDRAW_HEALTH_NOTICE',
    });

    requests.clear();
    respond = () => json(<String, Object?>{
      'change': 'renewed',
      'created': false,
      'client_change_id': 'r-1',
      'change_id': null,
      'changed_at': null,
      'deleted': null,
    });
    final renewed = await backend.changeHealthNoticeConsent(
      clientChangeId: 'r-1',
      change: ConsentChangeKind.renewed,
    );
    expect(body(), <String, Object?>{
      'p_client_change_id': 'r-1',
      'p_document_kind': 'health_notice',
      'p_change': 'renewed',
    });
    expect(renewed.created, isFalse);
  });

  test(
    'delete_training_history sends its token and reads the counts',
    () async {
      respond = () => json(<String, Object?>{
        'deleted': <String, int>{
          'sessions': 3,
          'enrollments': 1,
          'body_measurements': 0,
        },
      });
      final counts = await backend.deleteTrainingHistory();
      expect(
        requests.single.url.path,
        endsWith('/rest/v1/rpc/delete_training_history'),
      );
      expect(body(), <String, Object?>{'p_confirm': 'DELETE_TRAINING_HISTORY'});
      expect(counts.sessions, 3);
    },
  );

  test('the first export_my_data page sends the request id and every '
      'section', () async {
    respond = () => json(<String, Object?>{
      'format': 'azm-data-export',
      'format_version': 1,
      'workout_sessions': <Object?>[],
      'page': <String, Object?>{
        'sections': dataExportSections,
        'session_page_size': 100,
        'after_session_id': null,
        'next_after_session_id': 's-100',
      },
    });
    final page = await backend.exportMyDataPage(
      clientRequestId: 'e-1',
      sections: dataExportSections,
    );
    expect(requests.single.url.path, endsWith('/rest/v1/rpc/export_my_data'));
    expect(body(), <String, Object?>{
      'p_client_request_id': 'e-1',
      'p_sections': dataExportSections,
    });
    expect(page.body['format'], 'azm-data-export');
    expect(page.body.containsKey('page'), isFalse);
    expect(page.nextAfterSessionId, 's-100');
  });

  test('a later page sends the same request id and the cursor', () async {
    respond = () => json(<String, Object?>{
      'format': 'azm-data-export',
      'workout_sessions': <Object?>[
        <String, Object?>{'id': 's-101'},
      ],
      'page': <String, Object?>{
        'sections': <String>['workout_sessions'],
        'session_page_size': 100,
        'after_session_id': 's-100',
        'next_after_session_id': null,
      },
    });
    final page = await backend.exportMyDataPage(
      clientRequestId: 'e-1',
      sections: const <String>['workout_sessions'],
      afterSessionId: 's-100',
    );
    expect(body(), <String, Object?>{
      'p_client_request_id': 'e-1',
      'p_sections': <String>['workout_sessions'],
      'p_after_session_id': 's-100',
    });
    expect(page.sessions, hasLength(1));
    expect(page.nextAfterSessionId, isNull);
  });

  test('a 429 RATE_LIMITED carries retry_after_seconds', () async {
    respond = () => json(<String, Object?>{
      'code': 'PT429',
      'details': '{"retry_after_seconds": 86399}',
      'hint': null,
      'message': 'RATE_LIMITED',
    }, 429);
    await expectLater(
      backend.exportMyDataPage(
        clientRequestId: 'e-4',
        sections: dataExportSections,
      ),
      throwsA(
        isA<AzmFailure>()
            .having((f) => f.code, 'code', AzmErrorCode.rateLimited)
            .having(
              (f) => f.retryAfter,
              'retry after',
              const Duration(seconds: 86399),
            ),
      ),
    );
  });

  test('a 500 57014 statement timeout is a retryable server error', () async {
    // SB3a-F01: what 2 of 3 one-call exports of a 1 000-session user answered;
    // still possible for one page (SB3c's timing margin).
    respond = () => json(<String, Object?>{
      'code': '57014',
      'details': null,
      'hint': null,
      'message': 'canceling statement due to statement timeout',
    }, 500);
    await expectLater(
      backend.exportMyDataPage(
        clientRequestId: 'e-1',
        sections: const <String>['workout_sessions'],
        afterSessionId: 's-500',
      ),
      throwsA(
        isA<AzmFailure>()
            .having((f) => f.kind, 'kind', AzmErrorKind.server)
            .having((f) => f.isRetryable, 'retryable', isTrue)
            .having((f) => f.sqlState, 'sqlState', '57014'),
      ),
    );
  });
}
