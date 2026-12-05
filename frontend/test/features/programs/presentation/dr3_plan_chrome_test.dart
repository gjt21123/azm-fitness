import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/plan_widgets.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// DR3 (PARITY-AUDIT-2 X6, p040/p045/p063): the programme map is a pushed
/// page with no bottom bar; its toolbar turns white and titled once the
/// hero collapses; the Go pill floats; the coach avatar sits inside the
/// bubble at about 45 dp. Both locales.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpMap(WidgetTester tester, Locale locale) async {
    // A short window (360 × 400 dp), so the mock's small plan scrolls past
    // its hero.
    tester.view.physicalSize = const Size(1080, 1200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container
        .read(routerProvider)
        .go(programDetailLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
  }

  SliverAppBar toolbar(WidgetTester tester) =>
      tester.widget<SliverAppBar>(find.byKey(const Key('plan-toolbar')));

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    testWidgets('no bottom bar, floating Go, untitled dark hero ($l)', (
      tester,
    ) async {
      await pumpMap(tester, locale);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byKey(const Key('program-enroll')), findsOneWidget);

      final footer = tester.widget<DecoratedBox>(
        find.byKey(const Key('program-action-footer')),
      );
      expect((footer.decoration as BoxDecoration).color, isNull);
      expect((footer.decoration as BoxDecoration).border, isNull);
      // The pill floats over the list, at the foot of the screen.
      final screen = tester.getSize(find.byType(Scaffold).last);
      final pill = tester.getRect(find.byKey(const Key('program-enroll')));
      expect(pill.bottom, lessThanOrEqualTo(screen.height));
      expect(pill.bottom, greaterThan(screen.height - 2 * pill.height));

      expect(toolbar(tester).backgroundColor, AzmTokens.ink);
      expect(find.byKey(const Key('plan-toolbar-title')), findsNothing);
    });

    testWidgets('collapsed toolbar is white and titled ($l)', (tester) async {
      await pumpMap(tester, locale);
      await tester.drag(
        find.byKey(const Key('program-detail')),
        const Offset(0, -1500),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byKey(const Key('plan-toolbar')));
      expect(toolbar(tester).backgroundColor, context.azmSurfaces.card);
      expect(find.byKey(const Key('plan-toolbar-title')), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('program-detail')),
        const Offset(0, 3000),
      );
      await tester.pumpAndSettle();
      expect(toolbar(tester).backgroundColor, AzmTokens.ink);
      expect(find.byKey(const Key('plan-toolbar-title')), findsNothing);
    });

    testWidgets('coach avatar sits inside the bubble ($l)', (tester) async {
      await pumpMap(tester, locale);
      final avatar = find.byKey(const Key('coach-bubble-avatar'));
      expect(avatar, findsOneWidget);
      expect(
        tester.getSize(avatar),
        const Size.square(AzmCoachBubble.avatarSize),
      );
      expect(tester.widget<AzmCoachAvatar>(avatar).ringed, isFalse);
      final bubble = tester.getRect(
        find.ancestor(of: avatar, matching: find.byType(Container)).first,
      );
      final inner = tester.getRect(avatar);
      expect(inner.top, greaterThan(bubble.top));
      expect(inner.bottom, lessThan(bubble.bottom));
    });
  }
}
