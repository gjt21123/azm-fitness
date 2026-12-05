import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_edits_store.dart';
import 'package:azm_app/features/workout/data/workout_replacements_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// RX1 on the device (awaiting device: DV3): replace exercise from the
/// edit page, on the real SharedPreferences stores and the contract mocks,
/// in Arabic RTL.
///
///   flutter test integration_test/rx1_replace_exercise_test.dart -d DEVICE
///
/// The warm-up's squat is replaced by the push-up from "All" (the contract
/// catalog has two exercises, so nothing is recommended); the choice is on
/// the device, read back by a second container (an app restart), shown on
/// the preview and played by the player, while the server's snapshot keeps
/// the squat.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const squatRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
  const pushUpRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const sessions = SharedPreferencesWorkoutSessionStore();
  const editsStore = SharedPreferencesWorkoutEditsStore();
  const replacementsStore = SharedPreferencesWorkoutReplacementsStore();

  ProviderContainer containerOn(MockBackend backend) {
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
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
      ],
    );
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    return container;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('RX1: replace on the edit page, kept on the device, played', (
    tester,
  ) async {
    await sessions.clear();
    await editsStore.clear();
    await replacementsStore.clear();
    final backend = MockBackend();
    final first = containerOn(backend);
    await first.read(sessionControllerProvider.notifier).signIn();
    await backend.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: first, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    first.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    await tap(tester, 'workout-preview-edit');
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    expect(find.text('الاستبدال بـ…'), findsOneWidget);
    await tap(tester, 'replace-clear');
    await tap(tester, 'replace-all-$pushUpRelease');
    expect(
      find.byKey(const Key('workout-edit-replaced-$warmUpItem')),
      findsOneWidget,
    );
    final kept = await replacementsStore.read();
    expect(kept.values.single[warmUpItem]!.id, pushUpRelease);

    // An app restart reads the choice back from the device.
    await tester.pumpWidget(const SizedBox());
    first.dispose();
    final second = containerOn(backend);
    addTearDown(second.dispose);
    await second.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: second, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    second.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('workout-preview-replaced-$warmUpItem')),
      findsOneWidget,
    );

    await tap(tester, 'workout-start');
    await tester.pump(const Duration(seconds: 2));
    final workout = second.read(activeWorkoutControllerProvider)!;
    final warmUp = workout.session.plan.exercises.first;
    expect(warmUp.exercise!.id, pushUpRelease);
    expect(warmUp.exerciseReleaseId, squatRelease, reason: 'never sent');
    expect(find.byKey(const Key('player-exercise-name')), findsOneWidget);

    await second.read(activeWorkoutControllerProvider.notifier).discard();
    await replacementsStore.clear();
  });
}
