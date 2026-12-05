import 'dart:convert';

import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/personal_plan.dart';
import 'package:azm_app/features/programs/application/program_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/ct24_membership.dart';
import '../../support/workout_test_harness.dart';

class NoPersonalWithChallenge extends MockBackend {
  @override
  Future<List<ProgramListing>> fetchProgramListings({
    required String locale,
  }) async {
    final original = (await super.fetchProgramListings(locale: locale)).first;
    final wire = ct24Wire({
      'id': 'fallback',
      'goal': 'muscle_gain',
      'focus': 'full_body',
    }, base: original);
    ((wire['program'] as Map)['listing'] as Map)['family_key'] =
        personalPlanChallengeFamilyKey;
    return [ProgramListing.fromReleaseRow(wire)!];
  }
}

void main() {
  final fixture = ct24Fixture();
  for (final raw in fixture['cases'] as List) {
    final c = raw as Map<String, dynamic>;
    test('contract through real decoder/filter: ${c['name']}', () {
      List<ProgramListing> decode() => [
        for (final row in (c['rows'] ?? fixture['rows']) as List)
          ProgramListing.fromReleaseRow(
            ct24Wire(Map<String, dynamic>.from(row as Map)),
          )!,
      ];
      if (c.containsKey('error')) {
        expect(decode, throwsFormatException);
        return;
      }
      final rows = decode();
      final personal = rows
          .where((r) => r.programId == c['personal'])
          .firstOrNull;
      final tab = ProgramTab.values.singleWhere(
        (t) => (t.wireValue ?? 'all') == c['tab'],
      );
      final cards = challengeCards(
        families: ProgramFamily.group(rows.where((r) => !r.isPersonalPlan)),
        forYou: personal == null
            ? null
            : ForYouPick(listing: personal, personalised: true),
        profile: null,
        tab: tab,
      );
      expect(cards.map((r) => r.listing.programId), c['expected']);
    });
  }
  test(
    'confirmed no personal match still resolves the genuine challenge fallback',
    () async {
      final backend = NoPersonalWithChallenge();
      final h = WorkoutHarness(backend: backend);
      addTearDown(h.dispose);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      final pick = await h.container.read(forYouPickProvider.future);
      expect(pick, isNotNull);
      expect(pick!.personalised, isFalse);
      expect(pick.listing.familyKey, personalPlanChallengeFamilyKey);
    },
  );

  test(
    'order cannot change eligibility and programme identities deduplicate',
    () {
      final rows = [
        for (final row in ct24Fixture()['rows'] as List)
          ProgramListing.fromReleaseRow(
            ct24Wire(Map<String, dynamic>.from(row as Map)),
          )!,
      ];
      final personal = rows[2];
      for (final ordered in [rows, rows.reversed.toList()]) {
        final cards = challengeCards(
          families: ProgramFamily.group([
            ...ordered.where((r) => !r.isPersonalPlan),
            rows[1],
          ]),
          forYou: ForYouPick(listing: personal, personalised: true),
          profile: null,
          tab: ProgramTab.muscleBuilding,
          order: rows.map((r) => r.programId).toList().reversed.toList(),
        );
        expect(cards.map((c) => c.listing.programId), [
          personal.programId,
          rows[1].programId,
        ]);
      }
    },
  );

  test(
    'old serialized payload, duplicate wire keys and absent modern embed',
    () {
      final row = ct24Wire({
        'id': 'old',
        'goal': 'muscle_gain',
        'focus': 'full_body',
      });
      final cached = jsonDecode(jsonEncode(row)) as Map<String, dynamic>;
      expect(
        ProgramTab.muscleBuilding.matches(
          ProgramListing.fromReleaseRow(cached)!,
        ),
        isTrue,
      );
      expect(
        () => ProgramListing.fromReleaseRow(cached, requireMembership: true),
        throwsFormatException,
      );
      final listing = (row['program'] as Map)['listing'] as Map;
      listing['tab_membership_version'] = 1;
      listing['tab_memberships'] = [
        for (var i = 0; i < 2; i++)
          {'tab': 'muscle_building', 'decision': 'include'},
      ];
      expect(() => ProgramListing.fromReleaseRow(row), throwsFormatException);
    },
  );
}
