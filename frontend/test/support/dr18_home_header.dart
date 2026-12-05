import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/metrics.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'content_backed.dart';
import 'golden_harness.dart';
import 'workout_test_harness.dart';

/// Same mounted production Home for behavioral checks and Windows image pairs.
Future<void> exerciseDr18HomeHeader(
  WidgetTester tester,
  Locale locale,
  AzmGoldenWidth width,
  double textScale, {
  Future<void> Function(String phase)? capture,
  double topInset = 0,
  double? logicalWidth,
  int? streakDays,
}) async {
  useAzmGoldenWidth(tester, width);
  if (logicalWidth != null) {
    tester.view.physicalSize = Size(
      logicalWidth * tester.view.devicePixelRatio,
      tester.view.physicalSize.height,
    );
  }
  // Physical view metrics supply SafeArea. Production never knows this inset.
  tester.view.padding = FakeViewPadding(
    top: topInset * tester.view.devicePixelRatio,
  );
  tester.view.viewPadding = FakeViewPadding(
    top: topInset * tester.view.devicePixelRatio,
  );
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final h = WorkoutHarness(
    backend: ContentMockBackend(AzmContent.load())
      ..freeAccessUntil = DateTime.utc(2099),
    overrides: <Override>[
      launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
      if (streakDays != null)
        currentStreakProvider.overrideWith(
          (ref) async => CurrentStreak(
            streakDays: streakDays,
            asOfDate: '2026-09-02',
            completedToday: true,
          ),
        ),
    ],
  );
  addTearDown(h.dispose);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: h.container, child: const AzmApp()),
  );
  await tester.pumpAndSettle();
  final close = find.byKey(const Key('home-promo-close'));
  if (close.evaluate().isNotEmpty) {
    await tester.tap(close);
    await tester.pumpAndSettle();
  }
  final home = find.byKey(const Key('home'));
  final header = find.byKey(const Key('home-header'));
  final flame = find.byKey(const Key('home-streak'));
  final title = find.descendant(of: header, matching: find.byType(Text)).first;
  final semantics = tester.ensureSemantics();

  expect(
    tester.getSemantics(title).label,
    AppL10n.of(tester.element(header)).homeHeaderTitle,
  );
  expect(tester.getSemantics(title).flagsCollection.isHeader, isTrue);
  expect(tester.getSemantics(flame).flagsCollection.isButton, isTrue);
  expect(tester.widget<IconButton>(flame).tooltip, isNotEmpty);
  expect(
    Directionality.of(tester.element(header)),
    locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
  );
  semantics.dispose();
  final rect = tester.getRect(header);
  final target = tester.getRect(flame);
  final titleBox = tester.getRect(title);
  final iconFrame = find
      .descendant(of: flame, matching: find.byType(Stack))
      .first;
  String box(Rect value) => <double>[
    value.left,
    value.top - topInset,
    value.right,
    value.bottom - topInset,
  ].map((v) => v.toStringAsFixed(3)).join(', ');
  debugPrint(
    'DR18 ${locale.languageCode} ${width.name} text=$textScale '
    'inset=$topInset relative LTRB: header=[${box(rect)}] '
    'title=[${box(titleBox)}] target=[${box(target)}] '
    'glyphFrame=[${box(tester.getRect(iconFrame))}] bodyTop='
    '${(tester.getRect(home).top - topInset).toStringAsFixed(3)}',
  );
  expect(rect.top, closeTo(topInset, 0.001));
  expect(rect.left, 0);
  expect(
    rect.right,
    closeTo(
      tester.view.physicalSize.width / tester.view.devicePixelRatio,
      0.001,
    ),
  );
  expect(titleBox.center.dy, closeTo(target.center.dy, 0.001));
  expect(tester.getRect(iconFrame).center.dy, closeTo(target.center.dy, 0.001));
  // Independent reference anchors: subtract the XML's sibling strip bottom
  // (138 px), never guess an OS inset. 0.1 dp permits the nominal 425 dp
  // capture's 424.874 dp physical viewport and width-rule rounding.
  if (width == AzmGoldenWidth.capture && textScale == 1) {
    expect(rect.height, closeTo(61.8487, 0.1));
    expect(tester.getRect(home).top - topInset, closeTo(61.8487, 0.1));
    expect(target.top - topInset, closeTo(5.3782, 0.1));
    expect(target.size.width, closeTo(51.0924, 0.1));
    expect(target.size.height, closeTo(51.0924, 0.1));
    expect(titleBox.center.dy - topInset, closeTo(30.9244, 0.1));
    final arabic = locale.languageCode == 'ar';
    final start = arabic ? rect.right - titleBox.right : titleBox.left;
    final end = arabic ? target.left : rect.right - target.right;
    final gap = arabic
        ? titleBox.left - target.right
        : target.left - titleBox.right;
    expect(start, closeTo(16.1345, 0.1));
    expect(end, closeTo(9.7479, 0.1));
    expect(gap, closeTo(14.7899, 0.1));
  }
  if (textScale > 1) {
    expect(
      rect.height,
      greaterThan(width == AzmGoldenWidth.capture ? 61.8487 : 57),
    );
    expect(titleBox.top, greaterThanOrEqualTo(rect.top));
    expect(titleBox.bottom, lessThanOrEqualTo(rect.bottom));
  }
  expect(target.width, greaterThanOrEqualTo(48));
  expect(target.height, greaterThanOrEqualTo(48));
  expect(tester.getRect(title).right, lessThanOrEqualTo(rect.right));
  expect(tester.getRect(title).left, greaterThanOrEqualTo(rect.left));
  expect(tester.getRect(home).top, closeTo(rect.bottom, 0.01));
  expect(find.byKey(const Key('home-search')).hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
  await capture?.call('before');
  final scroll = tester.state<ScrollableState>(
    find.descendant(of: home, matching: find.byType(Scrollable)).first,
  );
  await tester.drag(home, const Offset(0, -650));
  await tester.pumpAndSettle();
  final offset = scroll.position.pixels;
  expect(offset, greaterThan(400));
  expect(tester.getRect(header), rect);
  expect(tester.getRect(flame), target);
  expect(tester.getRect(title), titleBox);
  expect(flame.hitTestable(), findsOneWidget);
  expect(tester.getRect(home).top, closeTo(rect.bottom, 0.01));
  expect(tester.takeException(), isNull);
  await capture?.call('after');
  // A pinned decoration could pass screenshots; the real action must work.
  await tester.tap(flame);
  await tester.pumpAndSettle();
  expect(h.container.read(routerProvider).canPop(), isTrue);
  expect(find.byKey(const Key('home-streak-screen')), findsOneWidget);
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(scroll.position.pixels, closeTo(offset, 0.01));
  expect(tester.getRect(header), rect);
  expect(tester.getRect(title), titleBox);
  expect(tester.getRect(flame), target);
  expect(tester.takeException(), isNull);
}
