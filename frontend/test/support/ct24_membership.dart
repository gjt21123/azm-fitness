import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/program_listing.dart';

Map<String, dynamic> ct24Fixture() => jsonDecode(
  File('../contracts/backend/fixtures/program-tab-membership.v1.json')
      .readAsStringSync(),
) as Map<String, dynamic>;

Map<String, dynamic> ct24Wire(
  Map<String, dynamic> row, {
  ProgramListing? base,
}) {
  final membership = row['tab_memberships'];
  return {
    ...(base?.release ??
            ProgramReleaseView(
              id: row['id'] as String,
              durationWeeks: 4,
              sessionsPerWeek: 3,
              difficulty: 'beginner',
              translations: [ProgramTranslation(title: row['id'] as String)],
            ))
        .toJson(),
    'program_id': base?.programId ?? row['id'],
    'goal': {'code': row['goal']},
    'program': {
      'id': base?.programId ?? row['id'],
      'slug': base?.slug ?? row['id'],
      'listing': {
        'family_key': base?.familyKey ?? row['id'],
        'level': row['level'] ?? 'beginner',
        'focus': row['focus'],
        'map_style': 'week_grid',
        'sort_order': row['order'] ?? 0,
        'personal_level': row['personal'] == true
            ? row['level'] ?? 'beginner'
            : null,
        'personal_focus': row['personal'] == true
            ? row['focus'] ?? 'full_body'
            : null,
        if (row.containsKey('tab_membership_version'))
          'tab_membership_version': row['tab_membership_version'],
        if (row.containsKey('tab_memberships'))
          'tab_memberships': membership is Map
              ? [
                  for (final entry in membership.entries)
                    {'tab': entry.key, 'decision': entry.value},
                ]
              : membership,
      },
    },
  };
}
