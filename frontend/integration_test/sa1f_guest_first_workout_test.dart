import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/e2e_support.dart';

/// SA1f on `azm_api35` against the development project (D-029, ADR-0008):
/// a fresh install reaches its first set as a guest with no email, and the
/// guest's progress survives a cold start. ONB2 (PAR1-Q1, D-056): the guest
/// now answers the seven onboarding questions (skipped here) and START NOW
/// opens Day 1's preview, so the SA1f-D02 8-tap budget becomes 15; awaiting
/// device (DV3). Two phases in two
/// processes, like the S15 pair; the real "get ready" countdown runs.
///
///   Phase A: flutter test integration_test/sa1f_guest_first_workout_test.dart \
///              -d emulator-5554 --no-uninstall \
///              --dart-define-from-file=config/development.json \
///              --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B,
///              AZM_E2E_EXPECT_USER=(the id phase A printed) and
///              AZM_E2E_CONFLICT_EMAIL=(a permanent account the host made)
///
/// Phase A taps through "before you start", the guest onboarding questions,
/// START NOW (and "Maybe later" on the notification primer when the OS has
/// not been asked) and the preview's "Start", counting every tap, then logs the
/// first set, plays the rest of the workout out on the controller, closes the
/// summary and checks the save-progress sheet appears. Phase B restores the
/// same guest without any credential, finds the completed session on the
/// server, and tries to save progress with an email that already has an
/// account: the real `422 email_exists` must show the conflict warning. Real
/// Google and email delivery are not exercised (owner OAuth setup, D-013).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const expectedUser = String.fromEnvironment('AZM_E2E_EXPECT_USER');
  const conflictEmail = String.fromEnvironment('AZM_E2E_CONFLICT_EMAIL');

  Future<ProviderContainer> boot() async {
    final config = AppConfig.fromEnvironment();
    if (config.usesMocks) {
      fail('this run needs --dart-define-from-file=config/development.json');
    }
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    // No `getReadySecondsProvider` override: the shipped countdown.
    final container = ProviderContainer(
      overrides: <Override>[appConfigProvider.overrideWithValue(config)],
    );
    await container.read(sessionControllerProvider.notifier).restore();
    await container.read(activeWorkoutControllerProvider.notifier).restore();
    return container;
  }

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;

  testWidgets('phase A: install → first set as a guest, then finish', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    final container = await boot();
    addTearDown(container.dispose);
    expect(
      Supabase.instance.client.auth.currentSession,
      isNull,
      reason: 'phase A needs a fresh install with no session on the device',
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.welcomePath);

    var taps = 0;
    Future<void> tap(Finder finder, {bool Function()? until}) async {
      await tapReliably(tester, finder, until: until);
      taps++;
      mark('TAP $taps $finder');
    }

    for (final kind in <String>[
      'ageEligibility',
      'healthNotice',
      'terms',
      'privacy',
    ]) {
      final box = find.byKey(Key('welcome-consent-$kind'));
      await tap(
        box,
        until: () => tester.widget<CheckboxListTile>(box).value == true,
      );
    }
    await tap(find.byKey(const Key('welcome-start')));
    await pumpUntil(
      tester,
      () => locationOf(container) == AzmRoutes.onboardingPath,
      reason: 'guest sign-in and the four consents',
    );
    final user = Supabase.instance.client.auth.currentUser!;
    expect(user.isAnonymous, isTrue);
    expect(container.read(sessionControllerProvider).isGuest, isTrue);
    mark('GUEST ${user.id}');

    // ONB2: the seven questions, each skipped (or left on its default).
    for (var step = 0; step < 12; step++) {
      await pumpUntil(
        tester,
        () =>
            find.byKey(const Key('onboarding-next')).evaluate().isNotEmpty ||
            find
                .byKey(const Key('onboarding-guest-continue'))
                .evaluate()
                .isNotEmpty,
        reason: 'the next question or the plan',
      );
      if (find
          .byKey(const Key('onboarding-guest-continue'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
      final skip = find.byKey(const Key('onboarding-skip'));
      await tap(
        skip.evaluate().isNotEmpty
            ? skip
            : find.byKey(const Key('onboarding-next')),
      );
    }
    // The plan card loads from `program_listings` (data-access 1.10.0).
    await pumpUntil(
      tester,
      () => find
          .byKey(const Key('onboarding-guest-continue'))
          .evaluate()
          .isNotEmpty,
      reason: 'the plan',
    );
    await tester.pumpAndSettle();
    await tap(find.byKey(const Key('onboarding-guest-continue')));
    // d020: the primer shows on a fresh install, where the OS was never
    // asked. "Maybe later" keeps the OS dialog away from this run.
    await tester.pumpAndSettle();
    final later = find.byKey(const Key('reminder-explain-not-now'));
    if (later.evaluate().isNotEmpty) await tap(later);
    await pumpUntil(
      tester,
      // The key sits on the loaded preview's list, after the release read.
      () => find.byKey(const Key('workout-preview')).evaluate().isNotEmpty,
      reason: 'onboarding, enrolment and Day 1 preview',
    );
    // "Start" is the last item of the preview's lazily built list (S15 does
    // the same scroll); a scroll is not a tap.
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tap(find.byKey(const Key('workout-start')));
    await pumpUntil(
      tester,
      () =>
          container.read(activeWorkoutControllerProvider)?.phase ==
          WorkoutPhase.activeWork,
      reason: 'the first set, after "get ready"',
      timeout: const Duration(seconds: 60),
    );
    mark('FIRST-SET taps=$taps');
    expect(taps, lessThanOrEqualTo(15));
    expect(find.byType(EditableText), findsNothing, reason: 'no email asked');

    // Log the first set, then play the rest out quickly on the controller.
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => container
          .read(activeWorkoutControllerProvider)!
          .session
          .setLogs
          .isNotEmpty,
    );
    for (var guard = 0; guard < 100; guard++) {
      final workout = container.read(activeWorkoutControllerProvider);
      if (workout == null || workout.isFinished) break;
      if (workout.phase == WorkoutPhase.activeRest) {
        controller.skipRest();
      } else if (workout.phase == WorkoutPhase.preparing) {
        controller.startNow();
      } else {
        await controller.skipExercise();
      }
      await tester.pumpAndSettle();
    }
    await pumpUntil(
      tester,
      () => container.read(activeWorkoutControllerProvider)?.isSynced ?? false,
      reason: 'complete_workout on the server',
    );
    expect(
      container.read(activeWorkoutControllerProvider)?.phase,
      WorkoutPhase.completed,
    );
    if (locationOf(container) != workoutSummaryLocation) {
      container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
    }
    await tapReliably(
      tester,
      find.byKey(const Key('summary-done')),
      until: () => locationOf(container) == AzmRoutes.homePath,
    );
    await pumpUntil(
      tester,
      () => find.byKey(const Key('save-progress')).evaluate().isNotEmpty,
      reason: 'the save-progress sheet after the first completed workout',
    );
    await tapReliably(
      tester,
      find.byKey(const Key('save-progress-not-now')),
      until: () => find.byKey(const Key('save-progress')).evaluate().isEmpty,
    );
    mark('PHASE-A-DONE ${user.id}');
  });

  testWidgets('phase B: a cold start keeps the guest and its history', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    if (expectedUser.isEmpty || conflictEmail.isEmpty) {
      fail('AZM_E2E_EXPECT_USER and AZM_E2E_CONFLICT_EMAIL are required');
    }
    final container = await boot();
    addTearDown(container.dispose);

    final session = container.read(sessionControllerProvider);
    expect(session.isSignedIn, isTrue, reason: 'restored, no credential');
    expect(session.isGuest, isTrue);
    expect(Supabase.instance.client.auth.currentUser?.id, expectedUser);

    final history = await container.read(backendProvider).fetchSessionHistory();
    expect(
      history.where((s) => s.status == WorkoutSessionStatus.completed),
      isNotEmpty,
    );
    mark('HISTORY ${history.length}');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.homePath);

    // The real server's `422 email_exists` drives the conflict warning.
    container
        .read(routerProvider)
        .go('${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}');
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('account-save-progress')),
      until: () => find.byKey(const Key('save-progress')).evaluate().isNotEmpty,
    );
    await tester.enterText(
      find.byKey(const Key('save-progress-email-field')),
      conflictEmail,
    );
    await tapReliably(tester, find.byKey(const Key('save-progress-email')));
    await pumpUntil(
      tester,
      () =>
          find.byKey(const Key('save-progress-conflict')).evaluate().isNotEmpty,
      reason: 'the conflict warning from 422 email_exists',
    );
    await tapReliably(
      tester,
      find.byKey(const Key('save-progress-conflict-keep')),
      until: () =>
          find.byKey(const Key('save-progress-email')).evaluate().isNotEmpty,
    );
    expect(container.read(sessionControllerProvider).isGuest, isTrue);
    mark('PHASE-B-DONE');
  });
}
