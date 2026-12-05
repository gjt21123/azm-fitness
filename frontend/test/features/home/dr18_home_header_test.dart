import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/metrics.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../support/workout_test_harness.dart';

import 'package:azm_app/app/state/app_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/dr18_home_header.dart';
import '../../support/golden_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    testWidgets(
      'DR18 ${locale.languageCode} loading, offline, refresh and streak update',
      (tester) async {
        useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
        final pending = Completer<CurrentStreak>();
        var phase = 0;
        var reads = 0;
        final backend = MockBackend()..freeAccessUntil = DateTime.utc(2099);
        backend.failNextWithKind(
          MockOperation.fetchActiveEnrollment,
          AzmErrorKind.network,
        );
        final h = WorkoutHarness(
          backend: backend,
          overrides: <Override>[
            launchPromoStoreProvider.overrideWithValue(
              MemoryLaunchPromoStore(),
            ),
            currentStreakProvider.overrideWith((ref) async {
              reads++;
              if (phase == 0) return pending.future;
              if (phase == 1) throw StateError('streak unavailable');
              return const CurrentStreak(
                streakDays: 1,
                asOfDate: '2026-09-02',
                completedToday: true,
              );
            }),
          ],
        );
        addTearDown(h.dispose);
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: const AzmApp(),
          ),
        );
        await tester.pumpAndSettle();
        final header = find.byKey(const Key('home-header'));
        final flame = find.byKey(const Key('home-streak'));
        final count = find.descendant(
          of: header,
          matching: find.byKey(const Key('home-streak-count')),
        );
        final rect = tester.getRect(header);
        expect(flame.hitTestable(), findsOneWidget);
        expect(count, findsNothing);
        expect(find.byKey(const Key('home-error')), findsOneWidget);
        // A real downward drag must still reach the existing refresh callback.
        phase = 1;
        final before = reads;
        await tester.drag(find.byKey(const Key('home')), const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(reads, greaterThan(before));
        expect(find.byKey(const Key('home-error')), findsNothing);
        expect(count, findsNothing);
        expect(tester.getRect(header), rect);
        expect(flame.hitTestable(), findsOneWidget);
        phase = 2;
        await tester.drag(find.byKey(const Key('home')), const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(count, findsOneWidget);
        expect(tester.widget<Text>(count).data, '1');
        final targetCenter = tester.getCenter(flame);
        final countCenter = tester.getCenter(count);
        expect(countCenter.dx, closeTo(targetCenter.dx, .01));
        expect(countCenter.dy, closeTo(targetCenter.dy + 4.5, .01));
        expect(
          tester.widget<IconButton>(flame).tooltip,
          AppL10n.of(tester.element(flame)).rp2bStreakTooltip(1),
        );
        expect(tester.getRect(header), rect);
        await tester.tap(flame);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('home-streak-screen')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final locale in AzmLocales.supported) {
    testWidgets(
      'DR18 ${locale.languageCode} relative anchors with 47 dp top inset',
      (tester) => exerciseDr18HomeHeader(
        tester,
        locale,
        AzmGoldenWidth.capture,
        1,
        topInset: 47,
      ),
    );
  }
  // Capture PNGs are 424.874 dp at density 476. Also measure precisely
  // 425 dp at the width-rule boundary without changing Windows image sizes.
  for (final locale in AzmLocales.supported) {
    for (final inset in <double>[0, 47]) {
      testWidgets(
        'DR18 ${locale.languageCode} exact 425 dp anchors inset $inset',
        (tester) => exerciseDr18HomeHeader(
          tester,
          locale,
          AzmGoldenWidth.capture,
          1,
          logicalWidth: 425,
          topInset: inset,
        ),
      );
    }
  }
  for (final locale in AzmLocales.supported) {
    for (final width in AzmGoldenWidth.values) {
      for (final scale in <double>[1, 2]) {
        testWidgets(
          'DR18 header ${locale.languageCode} ${width.name} $scale',
          (tester) => exerciseDr18HomeHeader(tester, locale, width, scale),
        );
      }
    }
  }
}
