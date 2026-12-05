import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'content_backed.dart';
import 'workout_test_harness.dart';

/// Real published full-body-28 presentation; synthetic enrollment/session reads.
/// Writes still use the ordinary mock's enrollment, never a remote service.
class B62MapHarness {
  B62MapHarness(
    AzmContent content,
    Locale locale, {
    int doneDays = 7,
    List<Override> overrides = const [],
  }) {
    final release = content
        .programListings(locale.languageCode)
        .firstWhere(
          (row) => row.release.id == content.programReleaseId('full-body-28'),
        )
        .release;
    title = release.translations.first.title;
    releaseId = release.id;
    h = WorkoutHarness(
      backend: ContentMockBackend(content),
      overrides: <Override>[
        activeEnrollmentProvider.overrideWith((ref) async => enrollment),
        programScheduleProvider.overrideWith(
          (ref) async => ProgramSchedule.build(
            enrollment: enrollment,
            sessions: <WorkoutSessionSummary>[
              for (final day in sortedProgramDays(release).take(doneDays))
                WorkoutSessionSummary(
                  id: 's-${day.id}',
                  clientSessionId: 'c-${day.id}',
                  planDayId: day.id,
                  status: WorkoutSessionStatus.completed,
                  startedAt: DateTime.utc(2026, 11, 1),
                  finishedAt: DateTime.utc(2026, 11, 1, 1),
                  finishedLocalDate: '2026-11-01',
                ),
            ],
            today: DateTime(2026, 11, 8),
          ),
        ),
        ...overrides,
      ],
    );
    _release = release;
    h.backend.freeAccessUntil = DateTime.utc(2099);
    h.container.read(localeControllerProvider.notifier).select(locale);
  }

  late final WorkoutHarness h;
  late final ProgramReleaseView _release;
  late final ProgramEnrollmentView enrollment;
  late final String title;
  late final String releaseId;

  Future<void> pump(WidgetTester tester, {double scale = 1}) async {
    tester.view.physicalSize = const Size(1275, 2832);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = FakeViewPadding(top: 141, bottom: 72);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(h.dispose);
    final enrolled = await h.enroll();
    enrollment = ProgramEnrollmentView(
      id: enrolled.enrollmentId,
      status: EnrollmentStatus.active,
      startedOn: '2026-11-01',
      release: _release,
    );
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(programScheduleLocation(releaseId));
    await tester.pumpAndSettle();
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const Key('program-schedule')),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  Future<void> collapse(WidgetTester tester) async {
    final scroll = position(tester);
    expect(scroll.maxScrollExtent, greaterThan(0));
    await tester.drag(
      find.byKey(const Key('program-schedule')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    expect(scroll.pixels, greaterThan(0));
    expect(find.byKey(const Key('plan-toolbar-title')), findsOneWidget);
  }
}

Future<void> openB62Controls(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('schedule-plan-controls')));
  await tester.pumpAndSettle();
}
