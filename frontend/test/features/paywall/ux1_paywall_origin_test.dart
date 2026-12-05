import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/discover_test_helpers.dart';
import '../../support/workout_test_harness.dart';

/// UX1 (FW2a finding): the paywall opened from a Premium free workout names
/// workouts; opened from a Premium programme it keeps SP1's programme copy.
/// Both origins in Arabic RTL and English LTR, through the real router.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String to) => h.container.read(routerProvider).go(to);

  Finder inPaywall(String text) => find.descendant(
    of: find.byKey(const Key('paywall')),
    matching: find.text(text),
  );

  for (final (locale, direction, workoutCopy, programCopy)
      in <(Locale, TextDirection, List<String>, List<String>)>[
        (
          AzmLocales.english,
          TextDirection.ltr,
          <String>[
            'This workout is part of Premium, along with every other '
                'Premium workout and programme.',
            'All Premium workouts and programmes, including dumbbell and '
                'kettlebell training',
            'New workouts and programmes as they are released',
            'The exercise library, the free workouts and programmes and your '
                'history stay free',
          ],
          <String>[
            'Every programme, now and as new ones arrive.',
            'All Premium programmes, including dumbbell strength and advanced '
                'conditioning',
            'New programmes as they are released',
            'The exercise library, the free programmes and your history stay '
                'free',
          ],
        ),
        (
          AzmLocales.arabic,
          TextDirection.rtl,
          <String>[
            'هذا التمرين ضمن بريميوم، مع كل التمارين الجاهزة والبرامج '
                'المميّزة الأخرى.',
            'كل التمارين الجاهزة والبرامج في بريميوم، ومنها تمارين الدمبل '
                'والكيتلبل',
            'التمارين الجاهزة والبرامج الجديدة فور صدورها',
            'مكتبة التمارين والتمارين الجاهزة والبرامج المجانية وسجلّك تبقى '
                'مجانية',
          ],
          <String>[
            'كل البرامج، الحالية والجديدة عند صدورها.',
            'كل برامج بريميوم، ومنها القوة بالدمبل واللياقة المتقدمة',
            'البرامج الجديدة فور صدورها',
            'مكتبة التمارين والبرامج المجانية وسجلّك تبقى مجانية',
          ],
        ),
      ]) {
    final lang = locale.languageCode;

    testWidgets('from a Premium free workout the paywall names workouts '
        '($lang)', (tester) async {
      await pumpApp(tester, locale);
      go('${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}');
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('free-workout-full-body-circuit'));
      await scrollFreeWorkoutListTo(tester, row);
      await tester.tap(row);
      await tester.pumpAndSettle();

      final paywall = find.byKey(const Key('paywall'));
      expect(paywall, findsOneWidget);
      expect(Directionality.of(tester.element(paywall)), direction);
      for (final text in workoutCopy) {
        expect(inPaywall(text), findsOneWidget, reason: text);
      }
      for (final text in programCopy) {
        expect(inPaywall(text), findsNothing, reason: text);
      }
    });

    testWidgets('from a Premium programme the paywall keeps the programme '
        'copy ($lang)', (tester) async {
      await pumpApp(tester, locale);
      go(programDetailLocation(MockBackend.gatedProgramReleaseId));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('program-paywall')),
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('program-detail')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.byKey(const Key('program-paywall')));
      await tester.pumpAndSettle();

      final paywall = find.byKey(const Key('paywall'));
      expect(paywall, findsOneWidget);
      expect(Directionality.of(tester.element(paywall)), direction);
      for (final text in programCopy) {
        expect(inPaywall(text), findsOneWidget, reason: text);
      }
      for (final text in workoutCopy) {
        expect(inPaywall(text), findsNothing, reason: text);
      }
    });
  }
}
