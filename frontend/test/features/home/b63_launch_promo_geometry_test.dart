import 'dart:convert';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/golden_harness.dart';
import '../../support/workout_test_harness.dart';

// B63: real Home trigger/featured fixture, never a direct show-sheet call.
// Optional review images go only to an explicit external directory. They are
// diagnostic evidence, not replacements for any tracked Windows baseline.
const _reviewDirectory = String.fromEnvironment('B63_REVIEW_DIR');
const _promo = Key('home-promo');
const _card = Key('home-promo-workout');
const _go = Key('home-promo-go');
const _close = Key('home-promo-close');

Future<WorkoutHarness> _pump(
  WidgetTester tester,
  Locale locale,
  double scale, {
  bool narrow = false,
  bool insets = true,
}) async {
  final width = narrow ? 320.0 : 1264 / 2.975;
  final dpr = narrow ? 3.0 : 2.975;
  tester.view
    ..physicalSize = Size(width * dpr, (narrow ? 568 : 2736 / dpr) * dpr)
    ..devicePixelRatio = dpr
    ..padding = FakeViewPadding(top: insets ? 138 : 0, bottom: insets ? 66 : 0)
    ..viewPadding = FakeViewPadding(
      top: insets ? 138 : 0,
      bottom: insets ? 66 : 0,
    );
  addTearDown(tester.view.reset);
  final clock = ManualWorkoutClock();
  final h = WorkoutHarness(
    clock: clock,
    backend: MockBackend(clock: () => clock.now()),
    overrides: <Override>[
      launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
    ],
  );
  addTearDown(h.dispose);
  h.backend
    ..freeAccessUntil = DateTime.utc(2099)
    ..homeSections = <Map<String, dynamic>>[
      ...ProgramListingFixtures.homeSectionRows(),
      ...ProgramListingFixtures.curatedHomeSectionRows(),
    ]
    ..topicSections = ProgramListingFixtures.topicSectionRows()
    ..discoverSections = ProgramListingFixtures.discoverSectionRows();
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: UncontrolledProviderScope(
        container: h.container,
        child: const AzmApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byKey(_promo), findsOneWidget);
  final context = tester.element(find.byKey(_go));
  expect(MediaQuery.textScalerOf(context).scale(10), 10 * scale);
  expect(
    Directionality.of(context),
    locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
  );
  return h;
}

Rect _surface(WidgetTester tester) => tester.getRect(
  find
      .descendant(of: find.byKey(_promo), matching: find.byType(DecoratedBox))
      .first,
);

List<double> _rect(Rect r, double dpr) => <double>[
  r.left * dpr,
  r.top * dpr,
  r.right * dpr,
  r.bottom * dpr,
];

void _record(WidgetTester tester, String cell) {
  final dpr = tester.view.devicePixelRatio;
  final sheetContext = tester.element(find.byKey(_go));
  final l10n = AppL10n.of(sheetContext);
  final paragraphs = <Map<String, Object?>>[];
  for (final element
      in find
          .descendant(of: find.byKey(_promo), matching: find.byType(RichText))
          .evaluate()) {
    final p = element.renderObject! as RenderParagraph;
    final text = p.text.toPlainText();
    paragraphs.add(<String, Object?>{
      'text': text,
      'rectPx': _rect(p.localToGlobal(Offset.zero) & p.size, dpr),
      'selectionBoxTopsDp': p
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length),
          )
          .map((b) => b.top)
          .toSet()
          .toList(),
      'overflow': p.didExceedMaxLines,
      'font': p.text.style?.fontFamily,
    });
  }
  debugPrint(
    'B63 ${jsonEncode(<String, Object?>{
      'cell': cell,
      'dpr': dpr,
      'paddingPx': <double>[tester.view.padding.top, tester.view.padding.bottom],
      'sheetPx': _rect(_surface(tester), dpr),
      'outerWithMarginPx': _rect(tester.getRect(find.byKey(_promo)), dpr),
      'avatarPx': _rect(tester.getRect(find.byType(CircleAvatar).first), dpr),
      'cardPx': _rect(tester.getRect(find.byKey(_card)), dpr),
      'ctaPx': _rect(tester.getRect(find.byKey(_go)), dpr),
      'closePx': _rect(tester.getRect(find.byKey(_close)), dpr),
      'title': l10n.pi2PromoTitle,
      'paragraphs': paragraphs,
    })}',
  );
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    final lang = locale.languageCode;
    testWidgets('B63 calibrated normal geometry $lang', (tester) async {
      await _pump(tester, locale, 1);
      _record(tester, '${lang}_100_calibrated');
      final dpr = tester.view.devicePixelRatio;
      final sheet = _surface(tester);
      final cta = tester.getRect(find.byKey(_go));
      final card = tester.getRect(find.byKey(_card));
      // Original lossless PNG white edges/card edges and XML CTA, all in
      // uncropped device px. ±2 px permits raster/float and dp rounding.
      for (final pair in <(String, double, double)>[
        ('sheet left', sheet.left * dpr, 57),
        ('sheet right', sheet.right * dpr, 1207),
        ('sheet bottom', sheet.bottom * dpr, 2610),
        ('CTA left', cta.left * dpr, 114),
        ('CTA right', cta.right * dpr, 1150),
        ('CTA top', cta.top * dpr, 2360),
        ('CTA bottom', cta.bottom * dpr, 2531),
        ('card left', card.left * dpr, 158),
        ('card right', card.right * dpr, 1107),
        ('card top', card.top * dpr, 1929),
        ('card bottom', card.bottom * dpr, 2297),
        ('card to CTA gap', (cta.top - card.bottom) * dpr, 63),
      ]) {
        expect(pair.$2, closeTo(pair.$3, 2), reason: pair.$1);
      }
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byKey(_promo),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      final radius =
          decoration.borderRadius!.resolve(TextDirection.ltr).bottomLeft.x *
          dpr;
      // Circular fit is approximate/antialiasing-dependent (coordinator
      // lossless contour receipt); it is not exact pixel identity.
      expect(radius, closeTo(109, 2));
      expect(cta.height, greaterThanOrEqualTo(48));
    });
    for (final scale in <double>[1, 2]) {
      for (final mode in <String>['zero', 'calibrated', 'narrow']) {
        for (final action in <String>['start', 'close']) {
          final cell = '${lang}_${(scale * 100).toInt()}_${mode}_$action';
          testWidgets('B63 real Home $cell', (tester) async {
            final h = await _pump(
              tester,
              locale,
              scale,
              narrow: mode == 'narrow',
              insets: mode != 'zero',
            );
            _record(tester, cell);
            final cta = tester.getRect(find.byKey(_go));
            final close = tester.getRect(find.byKey(_close));
            expect(cta.height, greaterThanOrEqualTo(48));
            expect(close.width, closeTo(48, 1e-6));
            expect(close.height, closeTo(48, 1e-6));
            final sheetContext = tester.element(find.byKey(_go));
            final l10n = AppL10n.of(sheetContext);
            expect(find.text(l10n.pi2PromoTitle), findsOneWidget);
            expect(find.text(l10n.pi2PromoBody), findsOneWidget);
            if (mode != 'narrow') {
              expect(find.byKey(_go).hitTestable(), findsOneWidget);
              expect(find.byKey(_close).hitTestable(), findsOneWidget);
            }
            // Large text may scroll the entire sheet. Exercise the actual
            // target after scrolling, not a callback or a router jump.
            final target = find.byKey(action == 'start' ? _go : _close);
            var drags = 0;
            while (target.hitTestable().evaluate().isEmpty && drags < 8) {
              final size =
                  tester.view.physicalSize / tester.view.devicePixelRatio;
              await tester.dragFrom(
                Offset(size.width / 2, size.height - 80),
                const Offset(0, -180),
              );
              await tester.pumpAndSettle();
              drags++;
            }
            expect(target.hitTestable(), findsOneWidget);
            for (final element
                in find
                    .descendant(
                      of: find.byKey(_promo),
                      matching: find.byType(RichText),
                    )
                    .evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              expect(
                paragraph.didExceedMaxLines,
                isFalse,
                reason: paragraph.text.toPlainText(),
              );
            }
            debugPrint('B63 access $cell: $drags upward drags');
            if (_reviewDirectory.isNotEmpty && action == 'start') {
              await expectLater(
                find.byType(AzmApp),
                matchesGoldenFile(
                  '$_reviewDirectory/b63_${lang}_${(scale * 100).toInt()}_$mode.png',
                ),
              );
            }
            await tester.tap(target);
            await tester.pumpAndSettle();
            expect(find.byKey(_promo), findsNothing);
            final configuration = h.container
                .read(routerProvider)
                .routerDelegate
                .currentConfiguration;
            final top = configuration.last;
            final location = top is ImperativeRouteMatch
                ? top.matches.uri.toString()
                : configuration.uri.toString();
            expect(
              location,
              action == 'start'
                  ? AzmRoutes.freeWorkoutPreviewLocation(
                      FreeWorkoutFixtures.releaseIdAt(7),
                    )
                  : AzmRoutes.homePath,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }
}
