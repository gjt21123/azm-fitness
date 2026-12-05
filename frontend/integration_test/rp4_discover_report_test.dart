import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// RP4 and RP4b on the device, on contract mocks (D-043, D-048): Discover
/// (1.8.0 p087–p091) with its search and history clock, Report (p114/p115)
/// with a weight log held in memory (the real one is BEP1's), the weight
/// sheet, History (p112) and a session reopening its workout preview
/// (p074), in Arabic RTL and English LTR.
///
///   flutter test integration_test/rp4_discover_report_test.dart -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen for the side-by-side with the
/// reference.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<ProviderContainer> boot(MockBackend backend, Locale locale) async {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        bodyMetricsSourceProvider.overrideWithValue(_MemoryBodyMetrics()),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    return container;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('RP4 Discover, Report, weight, history ($code)', (
      tester,
    ) async {
      final backend = MockBackend();
      final now = DateTime.now().toUtc();
      await backend.startFreeWorkout(
        clientSessionId: 'rp4-device',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: now.subtract(const Duration(minutes: 30)),
      );
      await backend.completeWorkout(
        clientSessionId: 'rp4-device',
        finishedAt: now.subtract(const Duration(minutes: 10)),
        activeDurationSeconds: 900,
      );
      final container = await boot(backend, locale);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      final router = container.read(routerProvider);

      // Discover (d067/d068).
      router.go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('discover-featured')), findsOneWidget);
      await shot(tester, '${code}_rp4_discover_top');

      // RP4b: the search glyph (p087) and the history clock.
      await tapReliably(
        tester,
        find.byKey(const Key('discover-search')),
        until: () => find
            .byKey(const Key('discover-search-field'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.enterText(
        find.byKey(const Key('discover-search-field')),
        'zzzz',
      );
      await shot(tester, '${code}_rp4b_search_empty');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapReliably(
        tester,
        find.byKey(const Key('discover-recent')),
        until: () =>
            find.byKey(const Key('history-calendar')).evaluate().isNotEmpty,
      );
      // DR3 (p072): reached by the clock, History has its back arrow only.
      expect(find.byKey(const Key('history-done')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('discover-content')), findsOneWidget);
      await revealInDiscover(
        tester,
        find.byKey(const Key('discover-body-focus')),
      );
      await shot(tester, '${code}_rp4_discover_body_focus');
      await tapReliably(
        tester,
        find.byKey(const Key('discover-group-full_body')),
        until: () =>
            find.byKey(const Key('free-workouts-list')).evaluate().isNotEmpty,
      );
      await shot(tester, '${code}_rp4_list');

      // The banner opens the preview.
      router.go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      await tapReliably(
        tester,
        find.byKey(const Key('discover-featured')),
        until: () =>
            find.byKey(const Key('workout-preview')).evaluate().isNotEmpty,
      );
      await shot(tester, '${code}_rp4_preview');

      // Report (d063/d064) and the weight sheet (d066).
      router.go(AzmRoutes.progressPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('progress-streak-card')), findsOneWidget);
      await shot(tester, '${code}_rp4_report_top');
      await tapReliably(
        tester,
        find.byKey(const Key('report-weight-log')),
        until: () =>
            find.byKey(const Key('weight-log-sheet')).evaluate().isNotEmpty,
      );
      await tester.drag(
        find.byKey(const Key('measure-ruler')),
        const Offset(-120, 0),
      );
      await shot(tester, '${code}_rp4_weight_sheet');
      await tapReliably(
        tester,
        find.byKey(const Key('body-metric-save')),
        until: () =>
            find.byKey(const Key('weight-log-sheet')).evaluate().isEmpty,
      );
      expect(find.byKey(const Key('report-weight-current')), findsOneWidget);
      await tapReliably(
        tester,
        find.byKey(const Key('report-height-row')),
        until: () =>
            find.byKey(const Key('height-sheet')).evaluate().isNotEmpty,
      );
      await tapReliably(
        tester,
        find.byKey(const Key('body-metric-save')),
        until: () => find.byKey(const Key('height-sheet')).evaluate().isEmpty,
      );
      await tester.ensureVisible(find.byKey(const Key('report-bmi-card')));
      await shot(tester, '${code}_rp4_report_bmi');

      // History (p112); a row reopens its workout's preview (p074).
      await tester.ensureVisible(find.byKey(const Key('report-all-records')));
      await tapReliably(
        tester,
        find.byKey(const Key('report-all-records')),
        until: () =>
            find.byKey(const Key('history-calendar')).evaluate().isNotEmpty,
      );
      await shot(tester, '${code}_rp4_history');
      final session = (await backend.fetchSessionHistory()).single;
      await tapReliably(
        tester,
        find.byKey(Key('history-session-${session.id}')),
        until: () =>
            find.byKey(const Key('workout-preview')).evaluate().isNotEmpty,
      );
      await shot(tester, '${code}_rp4b_history_preview');
    });
  }
}

/// A weight log held in memory for the device run (BEP1 brings the real
/// one). One entry per day; a second log of a day replaces it.
class _MemoryBodyMetrics implements BodyMetricsSource {
  final Map<DateTime, double> _weights = <DateTime, double>{};
  double? _heightCm;

  @override
  bool get connected => true;

  @override
  Future<BodyMetrics> read() async {
    final days = _weights.keys.toList()..sort();
    return BodyMetrics(
      weights: <WeightEntry>[
        for (final day in days) WeightEntry(day: day, kg: _weights[day]!),
      ],
      heightCm: _heightCm,
    );
  }

  @override
  Future<void> logWeight({required DateTime day, required double kg}) async {
    _weights[DateTime(day.year, day.month, day.day)] = kg;
  }

  @override
  Future<void> setHeight({required double cm}) async => _heightCm = cm;
}
