import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// FW2b on the device, on contract mocks: Discover's ready-workout entry and
/// list in Arabic RTL and English LTR, a Premium row's lock, the free
/// preview, and the history with a free row next to a programme row.
///
///   flutter test integration_test/fw2b_free_workout_discover_test.dart \
///     -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen.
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

    testWidgets('Discover list, lock, preview and history ($code)', (
      tester,
    ) async {
      final backend = MockBackend();
      final now = DateTime.now().toUtc();
      final enrollment = await backend.enrollInProgram(
        clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
      await backend.startWorkout(
        clientSessionId: 'fw2b-programme',
        enrollmentId: enrollment.enrollmentId,
        programDayId: 'd1000000-0000-4000-8000-000000000001',
        startedAt: now.subtract(const Duration(minutes: 50)),
      );
      await backend.completeWorkout(
        clientSessionId: 'fw2b-programme',
        finishedAt: now.subtract(const Duration(minutes: 40)),
        activeDurationSeconds: 600,
      );
      await backend.startFreeWorkout(
        clientSessionId: 'fw2b-free',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: now.subtract(const Duration(minutes: 25)),
      );
      await backend.completeWorkout(
        clientSessionId: 'fw2b-free',
        finishedAt: now.subtract(const Duration(minutes: 5)),
        activeDurationSeconds: 900,
      );

      final container = await boot(backend, locale);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      final router = container.read(routerProvider);

      router.go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      await shot(tester, '${code}_discover');
      await revealInDiscover(
        tester,
        find.byKey(const Key('free-workouts-entry')),
      );
      expect(find.byKey(const Key('free-workouts-entry')), findsOneWidget);

      await tester.tap(find.byKey(const Key('free-workouts-entry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
      expect(
        find.byKey(const Key('free-workout-lock-full-body-circuit')),
        findsOneWidget,
      );
      await shot(tester, '${code}_list');

      await tester.tap(find.byKey(const Key('free-workout-full-body-circuit')));
      await tester.pumpAndSettle();
      // FW2a: the Premium row opens SP1's paywall.
      expect(find.byKey(const Key('paywall')), findsOneWidget);
      await shot(tester, '${code}_premium_lock');
      await tester.tap(find.byKey(const Key('paywall-close')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('free-workout-full-body-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);
      await shot(tester, '${code}_preview');

      router.go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining(code == 'ar' ? 'تمرين حر' : 'Free workout'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await shot(tester, '${code}_history');

      router.go(AzmRoutes.progressPath);
      await shot(tester, '${code}_progress');
    });
  }
}
