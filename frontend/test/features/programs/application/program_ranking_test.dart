import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/programs/application/program_ranking.dart';
import 'package:flutter_test/flutter_test.dart';

/// DEF-14 / D-026: programs ranked by the onboarding answers, client-side,
/// from the list read alone.
void main() {
  ProgramReleaseView program(String id, String difficulty, int perWeek) =>
      ProgramReleaseView(
        id: id,
        durationWeeks: 4,
        sessionsPerWeek: perWeek,
        difficulty: difficulty,
      );

  Profile profile({FitnessLevel? level, int? days}) => Profile(
    userId: 'u',
    locale: 'ar',
    timezone: 'Asia/Riyadh',
    unitSystem: UnitSystem.metric,
    fitnessLevel: level,
    trainingDaysPerWeek: days,
  );

  // The server's own order (`difficulty.asc,id.asc`).
  final releases = <ProgramReleaseView>[
    program('b1', 'beginner', 2),
    program('b2', 'beginner', 4),
    program('i1', 'intermediate', 3),
    program('a1', 'advanced', 5),
    program('x1', 'expert', 3),
  ];

  List<String> ids(List<RankedProgram> ranked) =>
      ranked.map((entry) => entry.release.id).toList();

  test('level first, then the distance to the training days', () {
    final ranked = rankPrograms(
      releases,
      profile(level: FitnessLevel.intermediate, days: 4),
    );
    expect(ids(ranked), <String>['i1', 'b2', 'a1', 'b1', 'x1']);
    expect(
      ranked.where((entry) => entry.suitsYou).map((e) => e.release.id),
      <String>['i1'],
      reason: 'same level and within one session of the 4 days',
    );
  });

  test('a beginner training 4 days is offered the 4-day beginner plan', () {
    final ranked = rankPrograms(
      releases,
      profile(level: FitnessLevel.beginner, days: 4),
    );
    expect(ids(ranked).take(2), <String>['b2', 'b1']);
    expect(ranked.first.suitsYou, isTrue);
    expect(ranked[1].suitsYou, isFalse, reason: '2 is two away from 4');
  });

  test('ties keep the server order (the sort is stable)', () {
    final ranked = rankPrograms(
      releases,
      profile(level: FitnessLevel.beginner),
    );
    expect(ids(ranked).take(2), <String>['b1', 'b2']);
    expect(ranked.take(2).every((entry) => entry.suitsYou), isTrue);
  });

  test('only the days answered: ranked by days, no level evidence', () {
    final ranked = rankPrograms(releases, profile(days: 5));
    expect(ids(ranked).first, 'a1');
    expect(ranked.first.suitsYou, isTrue);
  });

  test('no answers (or no profile) leaves the list as read, untagged', () {
    for (final candidate in <Profile?>[null, profile()]) {
      final ranked = rankPrograms(releases, candidate);
      expect(ids(ranked), ids(rankPrograms(releases, null)));
      expect(ids(ranked), <String>['b1', 'b2', 'i1', 'a1', 'x1']);
      expect(ranked.any((entry) => entry.suitsYou), isFalse);
    }
  });

  test('an unknown difficulty sorts after every known level', () {
    final ranked = rankPrograms(
      releases,
      profile(level: FitnessLevel.advanced, days: 3),
    );
    expect(ids(ranked).last, 'x1');
  });
}
