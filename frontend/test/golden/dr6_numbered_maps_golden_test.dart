import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/content_backed.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR6 goldens (PARITY-AUDIT-2 p043/p044, p055, p040/p045; RFC-0011 §E.2):
/// the day-list map over the content AZM publishes (core-burn-14, a 14-day
/// list with rest on days 4 and 11; dumbbell-30, DR12's 30-day list with
/// rest on 4, 11, 18 and 25), before enrolment, scrolled, and enrolled after
/// day 3 (the rest day 4 passed); and a grid's numbered rest cells
/// (dumbbell-strength, 12 days in 4 weeks: DR12 gave full-body-28 no rest).
///
/// Rendered at the 425 dp test phone, 425 × 944 dp (D-060 Q2), in Arabic RTL
/// and English LTR at 100 %; the 14-day list also at 360 dp (the width
/// rule shrinks the row geometry by 360/425) and at 200 % text. Rendered on
/// Windows (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  final content = AzmContent.load();
  late WorkoutHarness h;

  /// 425 × 944 dp, the reference capture's size.
  const phone = Size(1275, 2832);

  /// 360 × 800 dp, a narrow phone.
  const narrow = Size(1080, 2400);

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    Size size = phone,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.backend.freeAccessUntil = DateTime.utc(2099);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr6_$name.png'),
  );

  /// An enrolment in [slug] with the first [doneDays] workout days done.
  List<Override> enrolledIn(String slug, String locale, int doneDays) {
    final release = content
        .programListings(locale)
        .firstWhere(
          (listing) => listing.release.id == content.programReleaseId(slug),
        )
        .release;
    final enrollment = ProgramEnrollmentView(
      id: 'e0000000-0000-4000-8000-0000000000d6',
      status: EnrollmentStatus.active,
      startedOn: '2026-11-01',
      release: release,
    );
    final days = sortedProgramDays(release);
    final sessions = <WorkoutSessionSummary>[
      for (final day in days.take(doneDays))
        WorkoutSessionSummary(
          id: 's-${day.id}',
          clientSessionId: 'c-${day.id}',
          planDayId: day.id,
          status: WorkoutSessionStatus.completed,
          startedAt: DateTime.utc(2026, 11, 1),
          finishedAt: DateTime.utc(2026, 11, 1, 1),
          finishedLocalDate: '2026-11-01',
        ),
    ];
    return <Override>[
      activeEnrollmentProvider.overrideWith((ref) async => enrollment),
      programScheduleProvider.overrideWith(
        (ref) async => ProgramSchedule.build(
          enrollment: enrollment,
          sessions: sessions,
          today: DateTime(2026, 11, 5),
        ),
      ),
    ];
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR6 ($l)', () {
      WorkoutHarness harness([List<Override> overrides = const <Override>[]]) {
        final clock = ManualWorkoutClock();
        return WorkoutHarness(
          clock: clock,
          backend: ContentMockBackend(content, clock: () => clock.now()),
          overrides: overrides,
        );
      }

      setUp(() => h = harness());
      tearDown(() => h.dispose());

      testWidgets('the 14-day list before enrolment (p043)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(
            content.programReleaseId('core-burn-14-beginner'),
          ),
        );
        await shot('day_list_${l}_425');
      });

      testWidgets('the 14-day list scrolled (p044)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(
            content.programReleaseId('core-burn-14-beginner'),
          ),
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
        await tester.pumpAndSettle();
        await shot('day_list_scrolled_${l}_425');
      });

      testWidgets('the 14-day list on a 360 dp phone', (tester) async {
        await pumpApp(tester, locale, size: narrow);
        await go(
          tester,
          programDetailLocation(
            content.programReleaseId('core-burn-14-beginner'),
          ),
        );
        await shot('day_list_${l}_360');
      });

      testWidgets('the 14-day list at 200 %', (tester) async {
        await pumpApp(tester, locale, textScale: 2);
        await go(
          tester,
          programDetailLocation(
            content.programReleaseId('core-burn-14-beginner'),
          ),
        );
        // Past the hero and the coach line, to the rows.
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -1400),
        );
        await tester.pumpAndSettle();
        await shot('day_list_${l}_425_200');
      });

      testWidgets('the 30-day dumbbell list (p055)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(
            content.programReleaseId('dumbbell-30-beginner'),
          ),
        );
        await shot('day_list_dumbbell_${l}_425');
      });

      testWidgets('enrolled after day 3: rest day 4 passed', (tester) async {
        h.dispose();
        h = harness(enrolledIn('core-burn-14-beginner', l, 3));
        await pumpApp(tester, locale);
        await go(
          tester,
          programScheduleLocation(
            content.programReleaseId('core-burn-14-beginner'),
          ),
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await shot('day_list_enrolled_${l}_425');
      });

      testWidgets('second week frontier at large text', (tester) async {
        h.dispose();
        h = harness(enrolledIn('full-body-28', l, 7));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpApp(tester, locale, textScale: 2);
        await go(
          tester,
          programScheduleLocation(content.programReleaseId('full-body-28')),
        );
        final current = find.byKey(const Key('plan-week-2-progress'));
        await tester.scrollUntilVisible(
          current,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(current), alignment: 0.4);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(current).textSpan!.toPlainText(), '1/7');
        expect(MediaQuery.textScalerOf(tester.element(current)).scale(10), 20);
        expect(find.byKey(const Key('plan-week-1-progress')), findsNothing);
        await shot('current_week_2_${l}_200');
      });

      testWidgets('a grid with numbered rest cells (p045)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(content.programReleaseId('dumbbell-strength')),
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
        await tester.pumpAndSettle();
        await shot('grid_rest_${l}_425');
      });
    });
  }
}
