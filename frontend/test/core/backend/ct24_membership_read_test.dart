import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/ct24_membership.dart';

void main() {
  for (final personal in [false, true]) {
    for (final failure in [
      'PGRST200',
      'PGRST204',
      '42703',
      '42501',
      'network',
      'unrelated',
      'malformed',
      'missing',
      'success',
    ]) {
      test(
        '${personal ? 'personal' : 'ordinary'} real HTTP $failure',
        () async {
          final requests = <http.Request>[];
          final row = ct24Wire(
            Map<String, dynamic>.from(
              (ct24Fixture()['rows'] as List)[personal ? 2 : 1] as Map,
            ),
          );
          final client = SupabaseClient(
            'https://example.supabase.co',
            'sb_publishable_test',
            httpClient: MockClient((r) async {
              requests.add(r);
              final modern = r.url.queryParameters['select']!.contains(
                'tab_membership_version',
              );
              if (modern && failure == 'network') {
                throw const SocketException('offline');
              }
              if (modern &&
                  [
                    'PGRST200',
                    'PGRST204',
                    '42703',
                    '42501',
                    'unrelated',
                  ].contains(failure)) {
                return http.Response(
                  jsonEncode({
                    'code': failure == 'unrelated' ? '42703' : failure,
                    'message': failure == 'unrelated'
                        ? 'column unrelated does not exist'
                        : 'missing tab_membership_version or program_listing_tab_memberships',
                    'details': null,
                    'hint': null,
                  }),
                  failure == '42501' ? 403 : 400,
                  headers: {'content-type': 'application/json'},
                  request: r,
                );
              }
              final data = jsonDecode(jsonEncode(row)) as Map<String, dynamic>;
              final listing = (data['program'] as Map)['listing'] as Map;
              if (!modern || failure == 'missing') {
                listing.remove('tab_membership_version');
                listing.remove('tab_memberships');
              }
              if (failure == 'malformed') listing['tab_memberships'] = null;
              return http.Response(
                jsonEncode([data]),
                200,
                headers: {'content-type': 'application/json'},
                request: r,
              );
            }),
          );
          final backend = SupabaseBackend(client);
          addTearDown(() async {
            await backend.dispose();
            await client.dispose();
          });
          Future<Object?> read() => personal
              ? backend.fetchPersonalPlanListing(
                  locale: 'ar',
                  level: 'beginner',
                  focus: 'full_body',
                )
              : backend.fetchProgramListings(locale: 'ar');
          final downgrade = ['PGRST200', 'PGRST204', '42703'].contains(failure);
          if (downgrade || failure == 'success') {
            try {
              expect(await read(), isNotNull);
            } on AzmFailure catch (e) {
              fail('cause: ${e.cause} requests: ${requests.map((r) => r.url)}');
            }
          } else {
            await expectLater(read(), throwsA(isA<AzmFailure>()));
          }
          if (failure == 'network') {
            expect(requests, isNotEmpty);
            expect(
              requests.every(
                (r) => r.url.queryParameters['select']!.contains(
                  'tab_membership_version',
                ),
              ),
              isTrue,
            );
          } else {
            expect(requests.length, downgrade ? 2 : 1);
          }
          final q = requests.first.url.queryParameters;
          expect(q['status'], 'eq.published');
          expect(
            q[personal
                ? 'program.listing.personal_level'
                : 'program.listing.personal_level'],
            personal ? 'eq.beginner' : 'is.null',
          );
          expect(
            q['select'],
            contains(
              'tab_memberships:program_listing_tab_memberships(tab,decision)',
            ),
          );
          expect(
            q['select'],
            isNot(contains('program_listing_tab_memberships!inner')),
          );
          if (downgrade) {
            expect(
              requests.last.url.queryParameters['select'],
              SupabaseBackend.programListingSelect.replaceAll(
                RegExp(r'\s+'),
                '',
              ),
            );
            // A confirmed downgrade is not sticky across subsequent requests.
            await read();
            expect(
              requests[2].url.queryParameters['select'],
              contains('tab_membership_version'),
            );
          }
        },
      );
    }
  }
}
