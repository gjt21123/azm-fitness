import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/presentation/home_week.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/workout/presentation/result_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// BEP1c (RFC-0007 §I.2): the screens that read the parity server support —
/// History's time and calories (Q-5), the streak screen's best streak, the
/// result card's account note and "not recording" answer, and the first day
/// of the week from the profile.
final DateTime _now = DateTime.utc(2026, 10, 20, 9);

void main() {
  late WorkoutHarness h;

  setUp(() {
    h = WorkoutHarness(
      backend: MockBackend(clock: () => _now),
      overrides: <Override>[nowProvider.overrideWithValue(_now.toLocal())],
    );
  });
  tearDown(() => h.dispose());

  Future<void> seedFree() async {
    await h.backend.startFreeWorkout(
      clientSessionId: 'bep1c-free',
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: _now.subtract(const Duration(minutes: 30)),
    );
    await h.backend.completeWorkout(
      clientSessionId: 'bep1c-free',
      finishedAt: _now.subtract(const Duration(minutes: 10)),
      activeDurationSeconds: 900,
    );
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    String? go,
  }) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    if (go != null) {
      h.container.read(routerProvider).go(go);
      await tester.pumpAndSettle();
    }
  }

  const historyPath = '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}';

  group('History (Q-5)', () {
    testWidgets('the calorie estimate uses the weight logged on or before '
        "the session's day", (tester) async {
      await seedFree();
      // Two days before the session, then a later one that must not count.
      await h.backend.upsertBodyMeasurement(
        clientMeasurementId: 'w-1',
        measuredAt: DateTime.utc(2026, 10, 18, 9),
        weightKg: 70,
      );
      await pumpApp(tester, go: historyPath);

      final session = (await h.backend.fetchSessionHistory()).single;
      // round((3.8 − 1) × 70 × 900 / 3600) = 49
      expect(
        tester.widget<Text>(find.byKey(Key('history-kcal-${session.id}'))).data,
        '49 kcal',
      );
      expect(find.text('15:00'), findsWidgets);
      // PF2 (p072, p112): the week header sums the week's estimates.
      expect(
        tester.widget<Text>(find.byKey(const Key('history-week-kcal'))).data,
        '49 kcal',
      );
    });

    testWidgets('no weight on or before the day reads "—" (Arabic)', (
      tester,
    ) async {
      await seedFree();
      await pumpApp(tester, locale: AzmLocales.arabic, go: historyPath);
      final session = (await h.backend.fetchSessionHistory()).single;
      final kcal = find.byKey(Key('history-kcal-${session.id}'));
      expect(tester.widget<Text>(kcal).data, '—');
      // PF2: no estimate, so no week total is made up.
      expect(find.byKey(const Key('history-week-kcal')), findsNothing);
      expect(Directionality.of(tester.element(kcal)), TextDirection.rtl);
    });
  });

  group('best streak', () {
    testWidgets("the streak screen's best is metrics_best_streak", (
      tester,
    ) async {
      h = WorkoutHarness(
        backend: MockBackend(clock: () => _now),
        overrides: <Override>[
          nowProvider.overrideWithValue(_now.toLocal()),
          bestStreakProvider.overrideWith(
            (ref) async => const BestStreak(
              bestStreakDays: 6,
              bestEndedOn: '2026-10-12',
              currentStreakDays: 0,
              asOfDate: '2026-10-20',
            ),
          ),
        ],
      );
      await pumpApp(tester, go: AzmRoutes.homePath);
      await tester.tap(find.byKey(const Key('home-streak')));
      await tester.pumpAndSettle();
      expect(find.text('Best: 6 days'), findsOneWidget);
    });

    testWidgets('the mock answers from the history: one day today', (
      tester,
    ) async {
      await seedFree();
      await pumpApp(tester, go: AzmRoutes.homePath);
      await tester.tap(find.byKey(const Key('home-streak')));
      await tester.pumpAndSettle();
      expect(find.text('Best: 1 day'), findsOneWidget);
    });
  });

  group('result card', () {
    Future<void> pumpCard(WidgetTester tester) async {
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await h.container.read(healthNoticeInForceProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: MaterialApp(
            theme: AzmTheme.light(),
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            locale: AzmLocales.english,
            home: const Scaffold(
              body: SingleChildScrollView(child: WeightBmiCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a permanent account sees where the value is kept', (
      tester,
    ) async {
      await pumpCard(tester);
      expect(
        find.text(
          'Saved to your AZM account under the health notice. You can '
          'delete it in Privacy & your data.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('without the health notice the card and the weight sheet '
        'say nothing is kept (BOD1a-F01, PF2)', (tester) async {
      h.backend.addConfirmedAccount('card@example.test');
      await h.backend.signInWithPassword(
        email: 'card@example.test',
        password: 'password-123',
      );
      await h.backend.changeHealthNoticeConsent(
        clientChangeId: 'w-card',
        change: ConsentChangeKind.withdrawn,
      );
      await pumpCard(tester);
      expect(
        find.text(
          'Weight and BMI are kept only while training recording is on in '
          'Privacy & your data.',
        ),
        findsOneWidget,
      );
      expect(find.text('Kept on this phone only.'), findsNothing);
      await tester.tap(find.byKey(const Key('summary-weight-field')));
      await tester.pumpAndSettle();
      // PF2 (p108): the Report's weight sheet, which shows the
      // recording-stopped panel instead of the ruler.
      expect(
        find.byKey(const Key('body-metric-recording-stopped')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('measure-ruler')), findsNothing);
      await tester.tap(find.byKey(const Key('body-metric-close')));
      await tester.pumpAndSettle();
      expect(h.backend.bodyMeasurementWrites, isEmpty);
      expect(h.bodyMetricsStore.value, isNull);
    });
  });

  group('first day of the week', () {
    test("the profile's week_starts_on drives Home's week", () async {
      await h.backend.updateWeekStartsOn(DateTime.saturday);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      expect(h.container.read(homeFirstWeekdayProvider), DateTime.saturday);
    });

    test('a first day kept on this device is copied to the profile once, '
        'then dropped', () async {
      await h.container.read(sessionControllerProvider.notifier).signIn();
      final userId = h.container
          .read(sessionControllerProvider)
          .profile!
          .userId;
      h.deviceProfileStore.entries[userId] = const DeviceProfile(
        gender: AzmGender.male,
        firstDayOfWeek: DateTime.sunday,
      );
      h.container.listen(homeFirstWeekdayProvider, (_, _) {});
      await pumpEventQueue();
      expect(h.container.read(homeFirstWeekdayProvider), DateTime.sunday);
      await h.container.read(weekStartDeviceCopyProvider.future);
      await pumpEventQueue();

      expect((await h.backend.fetchProfile())!.weekStartsOn, DateTime.sunday);
      expect(
        h.container.read(sessionControllerProvider).profile!.weekStartsOn,
        DateTime.sunday,
      );
      expect(h.deviceProfileStore.entries[userId]!.firstDayOfWeek, isNull);
      expect(h.deviceProfileStore.entries[userId]!.gender, AzmGender.male);
      expect(h.container.read(homeFirstWeekdayProvider), DateTime.sunday);
    });
  });
}
