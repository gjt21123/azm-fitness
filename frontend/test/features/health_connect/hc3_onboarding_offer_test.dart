import 'dart:io' show Platform;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../golden/dr9_content_golden_test.dart' show answerTo;
import '../../support/fake_health_connect_port.dart';
import '../../support/golden_harness.dart';

void main() {
  runHc3OfferTests();
  for (final decision in [
    'alreadyGranted',
    'lateGrant',
    'update',
    'unavailable',
    'back',
    'later',
    'continue',
  ]) {
    testWidgets('passive onboarding existing grant: $decision', (tester) async {
      final port = FakeHealthConnectPort();
      if (decision == 'alreadyGranted') {
        port.granted = HealthConnectPermissions.all;
      }
      final c = ProviderContainer(
        overrides: [
          ...healthConnectOverrides(
            port: port,
            store: InMemoryHealthConnectStore(),
          ),
          mockBackendProvider.overrideWithValue(MockBackend(onboarded: false)),
          localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          deviceProfileStoreProvider.overrideWithValue(
            InMemoryDeviceProfileStore(),
          ),
        ],
      );
      addTearDown(c.dispose);
      await c
          .read(sessionControllerProvider.notifier)
          .startAsGuest(
            locale: 'en',
            consentedKinds: LegalDocumentKind.values.toSet(),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      await c.read(healthConnectControllerProvider.notifier).start();
      expect(c.read(healthConnectControllerProvider).document.enabled, isFalse);
      for (var i = 0; i < 6; i++) {
        if (i == 5) {
          if (decision == 'lateGrant') {
            port.granted = HealthConnectPermissions.all;
          }
          if (decision == 'update') {
            port.availabilityValue = HealthConnectAvailability.updateRequired;
          }
          if (decision == 'unavailable') {
            port.availabilityValue = HealthConnectAvailability.unavailable;
          }
        }
        final skip = find.byKey(const Key('onboarding-skip'));
        await tester.ensureVisible(skip);
        await tester.tap(skip);
        await tester.pumpAndSettle();
      }
      final sheet = find.byKey(const Key('health-connect-explanation'));
      expect(c.read(healthConnectControllerProvider).document.enabled, isFalse);
      if ([
        'alreadyGranted',
        'lateGrant',
        'update',
        'unavailable',
      ].contains(decision)) {
        expect(sheet, findsNothing);
      } else {
        expect(sheet, findsOneWidget);
        port.granted = HealthConnectPermissions.all;
        if (decision == 'back') {
          await tester.binding.handlePopRoute();
        } else {
          final button = find.byKey(
            Key(
              decision == 'continue'
                  ? 'health-connect-continue'
                  : 'health-connect-not-now',
            ),
          );
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
        }
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
      }
      expect(
        c.read(healthConnectControllerProvider).document.enabled,
        decision == 'continue',
      );
      expect(port.openPlayStoreCount, 0);
      expect(port.openHealthConnectCount, 0);
      expect(port.requestCount, 0);
    });
  }
}

void runHc3OfferTests({bool compare = false}) {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    for (final guest in [true, false]) {
      for (final large in [false, true]) {
        final fixture =
            '${locale.languageCode}_${guest ? "guest" : "account"}_${large ? "320_200" : "411_100"}';
        testWidgets('HC3 onboarding offer $fixture', (tester) async {
          final port = FakeHealthConnectPort();
          final c = ProviderContainer(
            overrides: [
              ...healthConnectOverrides(
                port: port,
                store: InMemoryHealthConnectStore(),
              ),
              mockBackendProvider.overrideWithValue(
                MockBackend(onboarded: false),
              ),
              localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
              themeModeStoreProvider.overrideWithValue(
                InMemoryThemeModeStore(),
              ),
              deviceProfileStoreProvider.overrideWithValue(
                InMemoryDeviceProfileStore(),
              ),
            ],
          );
          addTearDown(c.dispose);
          c.read(localeControllerProvider.notifier).select(locale);
          tester.view.devicePixelRatio = large ? 1 : 2.625;
          tester.view.physicalSize = large
              ? const Size(320, 640)
              : const Size(1080, 2400);
          tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final session = c.read(sessionControllerProvider.notifier);
          if (guest) {
            await session.startAsGuest(
              locale: locale.languageCode,
              consentedKinds: LegalDocumentKind.values.toSet(),
            );
          } else {
            await session.signIn();
          }
          await tester.pumpWidget(
            UncontrolledProviderScope(container: c, child: const AzmApp()),
          );
          await tester.pumpAndSettle();
          await c.read(healthConnectControllerProvider.notifier).start();
          if (guest) {
            for (var i = 0; i < 6; i++) {
              final skip = find.byKey(const Key('onboarding-skip'));
              await tester.ensureVisible(skip);
              await tester.tap(skip);
              await tester.pumpAndSettle();
            }
          } else {
            await answerTo(tester, c, OnboardingStep.bodyMetrics);
            await tester.pumpAndSettle();
          }
          final body = find.byKey(const Key('health-connect-explanation'));
          expect(body, findsOneWidget);
          final l = AppL10n.of(tester.element(body));
          final title = find.text(l.healthConnectExplainTitle);
          final marks = find.byKey(
            const Key('health-connect-connection-marks'),
          );
          final primary = find.byKey(const Key('health-connect-continue'));
          final later = find.byKey(const Key('health-connect-not-now'));
          final sheet = find
              .ancestor(of: body, matching: find.byType(BottomSheet))
              .first;
          final bounds = tester.getRect(sheet);
          expect(tester.widget<Text>(title).textAlign, TextAlign.center);
          expect(
            tester.getRect(title).center.dx,
            closeTo(bounds.center.dx, .01),
          );
          expect(port.requestCount, 0);
          final readings = [
            find.text(l.hc2ExplainBody),
            if (!guest) find.text(l.hc2ExplainServerNote),
            find.text(l.healthConnectExplainCalories),
            find.text(l.healthConnectKeepNote),
          ];
          expect(
            find.text(l.hc2ExplainServerNote),
            guest ? findsNothing : findsOneWidget,
          );
          var previous = tester.getRect(title).bottom;
          for (final text in readings) {
            expect(text, findsOneWidget);
            final rect = tester.getRect(text);
            expect(rect.top, greaterThanOrEqualTo(previous));
            previous = rect.bottom;
          }
          expect(tester.getRect(marks).top, greaterThan(previous));
          final glyph = find.descendant(
            of: marks,
            matching: find.byIcon(Icons.monitor_heart),
          );
          final logo = find.descendant(of: marks, matching: find.byType(Image));
          final logoContext = tester.element(logo);
          await tester.runAsync(
            () => precacheImage(tester.widget<Image>(logo).image, logoContext),
          );
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<RawImage>(
                  find.descendant(of: logo, matching: find.byType(RawImage)),
                )
                .image,
            isNotNull,
          );
          expect(tester.getSize(logo), const Size(75, 75));
          expect(
            tester.getCenter(logo).dx > tester.getCenter(glyph).dx,
            locale.languageCode == 'en',
          );
          final excluded = find
              .ancestor(of: marks, matching: find.byType(ExcludeSemantics))
              .first;
          expect(tester.widget<ExcludeSemantics>(excluded).excluding, isTrue);
          expect(tester.getRect(primary).height, greaterThanOrEqualTo(63));
          expect(
            tester.getRect(later).top - tester.getRect(primary).bottom,
            closeTo(16, .01),
          );
          if (!large) {
            expect(tester.getRect(primary).left, 27);
            if (guest) {
              expect(tester.getRect(primary).top * 2.625, closeTo(1903, 4));
              expect(tester.getRect(later).top * 2.625, closeTo(2110, 4));
            }
          } else {
            expect(bounds.height, greaterThan(550));
            await Scrollable.ensureVisible(
              tester.element(readings.last),
              alignment: 0,
            );
            await tester.pumpAndSettle();
            expect(
              tester.getRect(readings.last).top,
              greaterThanOrEqualTo(bounds.top - .01),
            );
            expect(
              tester.getRect(readings.last).bottom,
              lessThanOrEqualTo(bounds.bottom + .01),
            );
            expect(
              tester.getSemantics(readings.last).label,
              contains(l.healthConnectKeepNote),
            );
            await Scrollable.ensureVisible(tester.element(later), alignment: 1);
            await tester.pumpAndSettle();
          }
          if (compare) {
            await expectLater(
              find.byType(AzmApp),
              matchesGoldenFile('goldens/hc3_offer_$fixture.png'),
            );
          }
          // The large-type case explicitly reads the last disclosure, then
          // reaches the two controls in their original order.
          expect(port.requestCount, 0);
          if (!guest && !large) {
            await tester.binding.handlePopRoute();
          } else {
            final allow = guest && large;
            final chosen = allow ? primary : later;
            await tester.ensureVisible(chosen);
            await tester.pumpAndSettle();
            expect(chosen.hitTestable(), findsOneWidget);
            await tester.tap(chosen);
          }
          await tester.pumpAndSettle();
          expect(body, findsNothing);
          expect(port.requestCount, guest && large ? 1 : 0);
          expect(tester.takeException(), isNull);
        }, skip: compare && !Platform.isWindows);
      }
    }
  }
}
