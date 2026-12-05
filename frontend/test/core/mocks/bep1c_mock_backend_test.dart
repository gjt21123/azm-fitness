import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// BEP1c: the mock reproduces RFC-0007's server behaviour as data-access
/// 1.5.0, metrics 1.2.0 and data-export 1.2.0 state it, so the client is
/// built against the same rules as development.
void main() {
  late MockBackend backend;
  late DateTime now;

  setUp(() {
    // A Friday: 2026-10-23 12:00 UTC is 15:00 in Asia/Riyadh.
    now = DateTime.utc(2026, 10, 23, 12);
    backend = MockBackend(clock: () => now)
      ..addConfirmedAccount('mock@example.test');
  });

  Future<void> signIn() => backend.signInWithPassword(
    email: 'mock@example.test',
    password: 'password-123',
  );

  var sessions = 0;
  Future<void> trainOn(DateTime day) async {
    final saved = now;
    now = DateTime.utc(day.year, day.month, day.day, 9);
    final id = 'bep1c-${sessions++}';
    await backend.startFreeWorkout(
      clientSessionId: id,
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: now.subtract(const Duration(minutes: 20)),
    );
    await backend.completeWorkout(
      clientSessionId: id,
      finishedAt: now,
      activeDurationSeconds: 900,
    );
    now = saved;
  }

  group('body measurements (data-access 1.5.0)', () {
    test('one row per local day: insert, then merge; 22:30 UTC is the next '
        'day in Asia/Riyadh', () async {
      await signIn();
      final first = await backend.upsertBodyMeasurement(
        clientMeasurementId: 'a',
        measuredAt: DateTime.utc(2026, 10, 22, 22, 30),
        weightKg: 72.5,
      );
      final merged = await backend.upsertBodyMeasurement(
        clientMeasurementId: 'b',
        measuredAt: DateTime.utc(2026, 10, 23, 8),
        heightM: 1.78,
      );
      expect(first.localDate, DateTime(2026, 10, 23));
      expect(merged.id, first.id);
      expect(merged.weightKg, 72.5);
      expect(merged.heightM, 1.78);
      expect(await backend.fetchWeightMeasurements(), hasLength(1));
      expect((await backend.fetchLatestHeightMeasurement())!.heightM, 1.78);
    });

    test('measured_at bounds answer INVALID_ARGUMENT', () async {
      await signIn();
      for (final at in <DateTime>[
        now.add(const Duration(minutes: 11)),
        DateTime.utc(1999, 12, 31),
      ]) {
        await expectLater(
          backend.upsertBodyMeasurement(
            clientMeasurementId: 'x',
            measuredAt: at,
            weightKg: 70,
          ),
          throwsA(
            isA<AzmFailure>()
                .having((f) => f.code, 'code', AzmErrorCode.invalidArgument)
                .having((f) => f.details['field'], 'field', 'measured_at'),
          ),
        );
      }
    });

    test('a guest is refused and reads nothing', () async {
      await backend.signInAsGuest();
      await expectLater(
        backend.upsertBodyMeasurement(
          clientMeasurementId: 'g',
          measuredAt: now,
          weightKg: 70,
        ),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.kind,
            'kind',
            AzmErrorKind.forbidden,
          ),
        ),
      );
      expect(await backend.fetchWeightMeasurements(), isEmpty);
    });

    test('a withdrawal destroys the rows and counts them; the export carries '
        'local_date', () async {
      await signIn();
      await backend.upsertBodyMeasurement(
        clientMeasurementId: 'a',
        measuredAt: now,
        weightKg: 70,
      );
      final page = await backend.exportMyDataPage(
        clientRequestId: 'e-1',
        sections: dataExportSections,
      );
      final rows = page.body['body_measurements']! as List<Object?>;
      expect((rows.single! as Map)['local_date'], '2026-10-23');
      final result = await backend.changeHealthNoticeConsent(
        clientChangeId: 'w',
        change: ConsentChangeKind.withdrawn,
      );
      expect(result.deleted!.bodyMeasurements, 1);
      expect(backend.bodyMeasurementRows, isEmpty);
    });
  });

  group('week_starts_on (metrics 1.2.0)', () {
    test('Saturday moves the weekly-goal week; 1 is the ISO week', () async {
      await signIn();
      expect((await backend.fetchMetricsWeeklyGoal())!.weekStart, '2026-10-19');
      await backend.updateWeekStartsOn(DateTime.saturday);
      final goal = (await backend.fetchMetricsWeeklyGoal())!;
      expect(goal.weekStart, '2026-10-17');
      expect(goal.weekEnd, '2026-10-23');
      expect((await backend.fetchProfile())!.weekStartsOn, DateTime.saturday);
    });

    test('0 and 8 answer 23514', () async {
      await signIn();
      for (final value in <int>[0, 8]) {
        await expectLater(
          backend.updateWeekStartsOn(value),
          throwsA(isA<AzmFailure>().having((f) => f.sqlState, 'sql', '23514')),
        );
      }
    });

    test('the profile upsert keeps the value unless it sends one', () async {
      await signIn();
      await backend.updateWeekStartsOn(DateTime.sunday);
      await backend.upsertProfilePreferences(
        locale: 'ar',
        timezone: 'Asia/Riyadh',
        unitSystem: UnitSystem.metric,
        fitnessLevel: FitnessLevel.beginner,
        trainingDaysPerWeek: 4,
        preferredSessionDurationSeconds: 1800,
      );
      expect((await backend.fetchProfile())!.weekStartsOn, DateTime.sunday);
      await backend.upsertProfilePreferences(
        locale: 'ar',
        timezone: 'Asia/Riyadh',
        unitSystem: UnitSystem.metric,
        fitnessLevel: FitnessLevel.beginner,
        trainingDaysPerWeek: 4,
        preferredSessionDurationSeconds: 1800,
        weekStartsOn: DateTime.saturday,
      );
      expect((await backend.fetchProfile())!.weekStartsOn, DateTime.saturday);
    });
  });

  group('metrics_best_streak (metrics 1.2.0)', () {
    test('no history: 0, null, 0', () async {
      await signIn();
      final best = await backend.fetchBestStreak();
      expect(best.bestStreakDays, 0);
      expect(best.bestEndedOn, isNull);
      expect(best.currentStreakDays, 0);
      expect(best.asOfDate, '2026-10-23');
    });

    test('M2: three untrained days break, two do not; best >= current and '
        'current equals metrics_current_streak', () async {
      await signIn();
      // A run of 5 (10-05..10-09), three untrained days (10-10..10-12)
      // break it; 10-13 and 10-16 (two untrained days between do not
      // break), then 10-17..10-19 break again; 10-20, 10-21 and today make
      // the current run of 3.
      for (var day = 5; day <= 9; day++) {
        await trainOn(DateTime(2026, 10, day));
      }
      for (final day in <int>[13, 16, 20, 21, 23]) {
        await trainOn(DateTime(2026, 10, day));
      }
      final best = await backend.fetchBestStreak();
      final current = await backend.fetchCurrentStreak();
      expect(best.bestStreakDays, 5);
      expect(best.bestEndedOn, '2026-10-09');
      expect(best.currentStreakDays, current.streakDays);
      expect(current.streakDays, 3);
    });

    test('the latest run wins a tie', () async {
      await signIn();
      await trainOn(DateTime(2026, 10, 10));
      await trainOn(DateTime(2026, 10, 11));
      await trainOn(DateTime(2026, 10, 22));
      await trainOn(DateTime(2026, 10, 23));
      final best = await backend.fetchBestStreak();
      expect(best.bestStreakDays, 2);
      expect(best.bestEndedOn, '2026-10-23');
      expect(best.currentStreakDays, 2);
    });
  });

  group('listing and history reads (data-access 1.5.0)', () {
    test(
      'the listing carries the item count; the 1.0.0 rows have no area',
      () async {
        final rows = await backend.fetchFreeWorkoutListings(locale: 'en');
        expect(rows, isNotEmpty);
        expect(rows.every((row) => row.area == null), isTrue);
        expect(rows.every((row) => (row.exerciseCount ?? 0) > 0), isTrue);
      },
    );

    test('history names active seconds and the release workout', () async {
      await signIn();
      await trainOn(DateTime(2026, 10, 22));
      final history = await backend.fetchSessionHistory();
      expect(history.single.activeDurationSeconds, 900);
      expect(
        history.single.workoutRelease!.workoutId,
        FreeWorkoutFixtures.workoutIdAt(0),
      );
    });
  });

  test('the onboarding consent alone lets a permanent account write', () async {
    final fresh = MockBackend(clock: () => now, onboarded: false)
      ..addConfirmedAccount('new@example.test');
    await fresh.signInWithPassword(
      email: 'new@example.test',
      password: 'password-123',
    );
    await expectLater(
      fresh.upsertBodyMeasurement(
        clientMeasurementId: 'n',
        measuredAt: now,
        weightKg: 70,
      ),
      throwsA(isA<AzmFailure>()),
    );
    final docs = await fresh.fetchCurrentLegalDocuments(locale: 'ar');
    await fresh.insertConsents(<String>[
      for (final doc in docs)
        if (doc.documentKind == LegalDocumentKind.healthNotice) doc.id,
    ]);
    final row = await fresh.upsertBodyMeasurement(
      clientMeasurementId: 'n',
      measuredAt: now,
      weightKg: 70,
    );
    expect(row.weightKg, 70);
  });
}
