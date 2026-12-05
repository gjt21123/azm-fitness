import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/privacy/presentation/privacy_data_screen.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// PF5 (D-056): the Report for every caller (Q10), the week from the
/// user's first day (Q12) and the «تقرير» nav label (X3).
final DateTime _now = DateTime.utc(2026, 10, 20, 9);

void main() {
  late WorkoutHarness h;

  setUp(() {
    h = WorkoutHarness(
      backend: MockBackend(clock: () => _now),
      overrides: <Override>[nowProvider.overrideWithValue(_now.toLocal())],
    );
  });
  tearDown(() => h.dispose());

  /// Replaces the harness with one whose weight-log access is [access].
  void useAccess(BodyMetricsAccess access) {
    h.dispose();
    h = WorkoutHarness(
      backend: MockBackend(clock: () => _now),
      overrides: <Override>[
        nowProvider.overrideWithValue(_now.toLocal()),
        bodyMetricsAccessProvider.overrideWithValue(access),
      ],
    );
  }

  Future<void> pumpReport(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    bool signIn = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    if (signIn) {
      await h.container.read(sessionControllerProvider.notifier).signIn();
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
  }

  group('Q10: Weight and BMI for everyone', () {
    testWidgets('a guest logs a weight and a height kept on this phone '
        '(BOD1a, RFC-0007 A1 §2)', (tester) async {
      // A guest's access (ADR-0008 §2): the device only.
      useAccess(BodyMetricsAccess.device);
      await pumpReport(tester);
      expect(find.byKey(const Key('report-weight-card')), findsOneWidget);
      expect(find.byKey(const Key('report-bmi-card')), findsOneWidget);
      expect(
        find.text(
          'Kept on this phone only. Save your progress to keep them in an '
          'account.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('body-metric-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weight-log-sheet')), findsNothing);

      await tester.tap(find.byKey(const Key('report-height-row')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('height-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('body-metric-save')));
      await tester.pumpAndSettle();

      expect(h.bodyMetricsStore.value?.weightKg, 75);
      expect(h.bodyMetricsStore.value?.heightCm, 170);
      expect(h.backend.bodyMeasurementWrites, isEmpty);
      final current = tester.widget<Text>(
        find.byKey(const Key('report-weight-current')),
      );
      expect(current.textSpan!.toPlainText(), startsWith('75'));
      // 75 kg at 170 cm.
      expect(find.text('26.0'), findsOneWidget);
    });

    testWidgets('withdrawn: the sheets explain that nothing is kept and '
        'point to Resume recording (RFC-0007 A1 §2)', (tester) async {
      useAccess(BodyMetricsAccess.notRecording);
      await pumpReport(tester);
      expect(
        find.text(
          'Weight and BMI are kept only while training recording is on in '
          'Privacy & your data.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('report-bmi-edit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('height-sheet')), findsNothing);
      expect(
        find.byKey(const Key('body-metric-recording-stopped')),
        findsOneWidget,
      );
      expect(
        find.text('Recording of training and body data is stopped'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('body-metric-close')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('body-metric-recording-stopped')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
      await tester.tap(find.byKey(const Key('body-metric-resume-recording')));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyDataScreen), findsOneWidget);
      expect(h.backend.bodyMeasurementWrites, isEmpty);
      expect(h.bodyMetricsStore.value, isNull);
    });

    testWidgets('withdrawn, Arabic RTL at 200 %: the explanation fits', (
      tester,
    ) async {
      useAccess(BodyMetricsAccess.notRecording);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpReport(tester, locale: AzmLocales.arabic);
      // The header no longer runs past the edge at 200 % (BOD1a).
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byKey(const Key('report-bmi-edit')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('progress-content')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.byKey(const Key('report-bmi-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('report-bmi-edit')));
      await tester.pumpAndSettle();
      final panel = find.byKey(const Key('body-metric-recording-stopped'));
      expect(Directionality.of(tester.element(panel)), TextDirection.rtl);
      expect(find.text('تسجيل بيانات التمرين والجسم متوقف'), findsOneWidget);
      expect(find.text('استئناف التسجيل'), findsOneWidget);
      expect(find.text('إغلاق'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"--", the height row and the empty chart read as no value', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpReport(tester);
      expect(find.bySemanticsLabel('No weight recorded yet'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('BMI: no value yet')), findsWidgets);
      expect(
        find.bySemanticsLabel(RegExp('Edit height, No value yet')),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('report-bmi-card')),
          matching: find.text('--'),
        ),
        findsNWidgets(2),
      );
      semantics.dispose();
    });

    testWidgets('Arabic RTL: "--" and the nav label «تقرير»', (tester) async {
      await pumpReport(tester, locale: AzmLocales.arabic);
      expect(find.text('تقرير'), findsWidgets);
      expect(find.text('تقارير'), findsNothing);
      final weight = find.byKey(const Key('report-weight-card'));
      expect(Directionality.of(tester.element(weight)), TextDirection.rtl);
      expect(
        find.descendant(of: weight, matching: find.text('--')),
        findsNWidgets(3),
      );
    });

    testWidgets('English nav label "Report"', (tester) async {
      await pumpReport(tester);
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Reports'), findsNothing);
    });
  });

  group('Q12: the week starts on the user first day', () {
    // Today is Tuesday 20 October 2026.
    testWidgets('Arabic with no choice starts on Sunday', (tester) async {
      await pumpReport(tester, locale: AzmLocales.arabic);
      final sunday = tester.getRect(
        find.byKey(const Key('report-day-2026-10-18')),
      );
      final saturday = tester.getRect(
        find.byKey(const Key('report-day-2026-10-24')),
      );
      // RTL: the first day is at the right.
      expect(sunday.left, greaterThan(saturday.left));
      expect(find.byKey(const Key('report-day-2026-10-17')), findsNothing);
    });

    testWidgets("the profile's week_starts_on moves the strip and History", (
      tester,
    ) async {
      await h.backend.updateWeekStartsOn(DateTime.monday);
      await pumpReport(tester);
      expect(find.byKey(const Key('report-day-2026-10-19')), findsOneWidget);
      expect(find.byKey(const Key('report-day-2026-10-25')), findsOneWidget);
      expect(find.byKey(const Key('report-day-2026-10-18')), findsNothing);

      h.container
          .read(routerProvider)
          .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
      // October 2026 begins on a Thursday: three blanks before the 1st
      // when the week starts on Monday.
      final first = tester.getRect(find.byKey(const Key('history-day-1')));
      final fifth = tester.getRect(find.byKey(const Key('history-day-5')));
      expect(fifth.top, greaterThan(first.top), reason: 'Mon 5 opens row 2');
    });
  });
}
