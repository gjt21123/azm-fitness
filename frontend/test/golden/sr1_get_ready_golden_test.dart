import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// SR1: the WKO-11 "get ready" card (`9:2`) three seconds into its ten-second
/// countdown, in Arabic RTL and English LTR at 100% and 200% text scale, the
/// convention every player golden follows.
void main() {
  setUpAll(loadAzmGoldenFonts);

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';

    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('player get ready ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final h = WorkoutHarness(getReadySeconds: 10);
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await h.enroll();
        await h.controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: await h.release(
            MockBackend.workoutReleaseTwoId,
            locale: localeLabel,
          ),
          contentLocale: localeLabel,
        );
        h.tick(const Duration(seconds: 3));

        tester.view.physicalSize = const Size(1080, 3200);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MediaQuery(
            // DR9 (PAR2 X10): sized from the test view, so the player's media is
            // laid out at the screen's size, not clamped to its minimum.
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: UncontrolledProviderScope(
              container: h.container,
              child: const AzmApp(),
            ),
          ),
        );
        h.container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('player-get-ready')),
          matchesGoldenFile(
            'goldens/sr1_player_get_ready_${localeLabel}_$scaleLabel.png',
          ),
        );
        // Disposed before the body ends so the player's ticker is cancelled
        // before the binding checks for pending timers.
        h.dispose();
      });
    }
  }
}
