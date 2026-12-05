import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// Holds the programs read open until [release], so Home's no-enrollment
/// section stays in its loading state.
class _HeldProgramsBackend extends MockBackend {
  final Completer<void> gate = Completer<void>();

  // CL1b: the programme list is the `program_listings` catalog read.
  @override
  Future<List<ProgramListing>> fetchProgramListings({
    required String locale,
  }) async {
    await gate.future;
    return super.fetchProgramListings(locale: locale);
  }
}

/// UX1, RFC-0003 §3.4: Home without an enrolment keeps the suggested
/// programme card and adds a secondary "or try a free workout" link that
/// opens Discover's free-workout list. Every state of the section: loading,
/// suggested (AR/EN), the "no program yet" fallback, the completed card, and
/// an active enrolment (no link).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  const link = Key('home-try-free-workout');

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    bool settle = true,
  }) async {
    // PF4 (PAR1-Q2): AZM's state cards sit under the challenge carousel
    // now; a tall view (360 × 2000 dp) builds the whole lazy Home.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  for (final (locale, label, direction) in <(Locale, String, TextDirection)>[
    (AzmLocales.english, 'Or try a free workout', TextDirection.ltr),
    (AzmLocales.arabic, 'أو جرّب تمرينًا جاهزًا', TextDirection.rtl),
  ]) {
    testWidgets('no enrolment: the suggested programme and the link, which '
        'opens the free-workout list (${locale.languageCode})', (tester) async {
      await pumpApp(tester, locale: locale);

      expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
      final found = find.byKey(link);
      expect(found, findsOneWidget);
      expect(
        find.descendant(of: found, matching: find.text(label)),
        findsOneWidget,
      );
      expect(Directionality.of(tester.element(found)), direction);
      // Secondary: it sits under the suggested programme, not above it.
      expect(
        tester.getTopLeft(found).dy,
        greaterThanOrEqualTo(
          tester
              .getBottomLeft(find.byKey(const Key('home-suggested-program')))
              .dy,
        ),
      );
      await tester.ensureVisible(found);
      await tester.pumpAndSettle();
      // A tappable control of at least 48 dp, announced as a button.
      expect(tester.getSize(found).height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(found),
        matchesSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          hasFocusAction: true,
        ),
      );

      await tester.tap(found);
      await tester.pumpAndSettle();
      expect(
        location(),
        '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}',
      );
      expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
    });
  }

  testWidgets('while the section loads, no link yet', (tester) async {
    h.dispose();
    final backend = _HeldProgramsBackend();
    h = WorkoutHarness(backend: backend);
    await pumpApp(tester, settle: false);
    expect(find.byKey(link), findsNothing);
    expect(find.byKey(const Key('home-suggested-program')), findsNothing);

    backend.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(link), findsOneWidget);
  });

  testWidgets('a programs read that fails: "no program yet" and the link', (
    tester,
  ) async {
    h.backend.failNext(
      MockOperation.fetchPublishedProgramReleases,
      AzmErrorCode.sessionNotFound,
    );
    await pumpApp(tester);
    expect(find.byKey(const Key('home-no-enrollment')), findsOneWidget);
    expect(find.byKey(link), findsOneWidget);
  });

  testWidgets('a completed programme: congratulations and the link', (
    tester,
  ) async {
    final enrollment = await h.enroll();
    for (final (index, day) in <String>[
      Fixture.dayOne,
      Fixture.dayTwo,
    ].indexed) {
      final started = await h.backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-00000000020$index',
        enrollmentId: enrollment.enrollmentId,
        programDayId: day,
        startedAt: h.clock.now(),
      );
      h.clock.advance(const Duration(minutes: 5));
      await h.backend.completeWorkout(
        clientSessionId: started.clientSessionId,
        finishedAt: h.clock.now(),
        activeDurationSeconds: 240,
      );
    }
    await pumpApp(tester);
    expect(find.byKey(const Key('home-program-completed')), findsOneWidget);
    expect(find.byKey(link), findsOneWidget);
  });

  testWidgets('an active enrolment: today’s card, no link', (tester) async {
    await h.enroll();
    await pumpApp(tester);
    expect(find.byKey(const Key('home-suggested-program')), findsNothing);
    expect(find.byKey(link), findsNothing);
  });
}
