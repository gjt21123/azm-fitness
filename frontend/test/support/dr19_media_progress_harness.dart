import 'dart:convert';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';
import 'workout_test_harness.dart';

/// Synthetic flat 20-item plan for comparing only the reference bar ratio.
/// AZM fixture prescriptions, no reference code or media. Each item is one set.
WorkoutPlan referenceMediaPlan({int duration = 30, int count = 20}) {
  final json = jsonDecode(
    ContractFixtures.workoutReleaseTwoEnglishJson,
  ) as Map<String, dynamic>;
  final block = (json['blocks'] as List).first as Map<String, dynamic>;
  final item = (block['items'] as List).first as Map<String, dynamic>;
  json['blocks'] = [
    {
      ...block,
      'items': [
        for (var i = 0; i < count; i++)
          {
            ...item,
            'id': 'dr19-media-item-$i',
            'sort_order': i + 1,
            'target_min': duration,
          },
      ],
    },
  ];
  return WorkoutPlan.fromRelease(WorkoutReleaseView.fromJson(json));
}

ActiveWorkout mediaWorkout({
  WorkoutPlan? plan,
  int index = 0,
  int elapsed = 0,
  WorkoutPhase phase = WorkoutPhase.activeWork,
}) {
  final session = LocalWorkoutSession(
    clientSessionId: 'dr19-media-synthetic',
    enrollmentId: null,
    programDayId: null,
    startedAt: DateTime.utc(2026, 9, 2),
    plan: plan ?? referenceMediaPlan(),
    startSynced: true,
    stepIndex: index,
    stepElapsedSeconds: elapsed,
    accumulatedActiveSeconds: elapsed,
    isPaused: phase == WorkoutPhase.paused,
  );
  return ActiveWorkout(
    session: session,
    phase: phase,
    syncState: WorkoutSyncState.synced,
    activeSeconds: elapsed,
    stepElapsedSeconds: elapsed,
  );
}

Future<void> pumpMediaApp(
  WidgetTester tester,
  WorkoutHarness h,
  Locale locale, {
  bool preview = true,
}) async {
  useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: h.container, child: const AzmApp()),
  );
  await tester.pumpAndSettle();
  h.container
      .read(routerProvider)
      .go(
        preview
            ? workoutPreviewLocation(Fixture.dayTwo)
            : workoutPlayerLocation,
      );
  await tester.pumpAndSettle();
}

Future<void> mediaTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> mediaSeconds(
  WidgetTester tester,
  WorkoutHarness h,
  int seconds,
) async {
  for (var i = 0; i < seconds; i++) {
    h.clock.advance(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pump();
}
