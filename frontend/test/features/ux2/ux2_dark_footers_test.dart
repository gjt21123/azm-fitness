import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// QA2-F07: the pinned workout-preview footer draws its top edge with the
/// theme's card border, so dark mode has no bright light line above Start.
/// DR3: the programme's Go pill floats with no edge.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpAt(
    WidgetTester tester,
    String location, {
    required ThemeMode mode,
  }) async {
    await h.container.read(themeModeControllerProvider.notifier).select(mode);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Color topEdge(WidgetTester tester, String key) {
    final box = tester.widget<DecoratedBox>(find.byKey(Key(key)));
    final border = (box.decoration as BoxDecoration).border! as Border;
    return border.top.color;
  }

  for (final (mode, expected) in <(ThemeMode, Color)>[
    (ThemeMode.dark, AzmSurfaces.dark.cardBorder),
    (ThemeMode.light, AzmTokens.border),
  ]) {
    testWidgets('workout preview footer edge in ${mode.name}', (tester) async {
      await h.enroll();
      await pumpAt(tester, workoutPreviewLocation(Fixture.dayTwo), mode: mode);
      // PF1: Start is inline until it scrolls away, then pinned.
      expect(find.byKey(const Key('workout-preview-footer')), findsNothing);
      await tester.drag(
        find.byKey(const Key('workout-preview')),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(topEdge(tester, 'workout-preview-footer'), expected);
    });

    // DR3 (p040): the plan's Go pill floats, so there is no edge at all to
    // draw in either theme.
    testWidgets('programme footer has no edge in ${mode.name}', (tester) async {
      await pumpAt(
        tester,
        programDetailLocation(MockBackend.knownProgramReleaseId),
        mode: mode,
      );
      final box = tester.widget<DecoratedBox>(
        find.byKey(const Key('program-action-footer')),
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.border, isNull);
      expect(decoration.color, isNull);
    });
  }
}
