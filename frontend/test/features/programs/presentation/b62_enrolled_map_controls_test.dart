import 'dart:async';

import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/application/program_catalog.dart';
import 'package:azm_app/features/programs/presentation/schedule_controls.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/programs/application/plan_adjustment.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/b62_enrolled_map.dart';
import '../../../support/content_backed.dart';
import '../../../support/semantics_actions.dart';

void main() {
  final content = AzmContent.load();
  for (final locale in AzmLocales.supported) {
    for (final scale in <double>[1, 2]) {
      for (final collapsed in <bool>[false, true]) {
        testWidgets(
          'B62 ${locale.languageCode} $scale collapsed=$collapsed action/return matrix',
          (tester) async {
            final fixture = B62MapHarness(content, locale);
            await fixture.pump(tester, scale: scale);
            final semantics = tester.ensureSemantics();
            final controls = find.byKey(const Key('schedule-plan-controls'));
            final initial = tester.getRect(controls);
            expect(find.byKey(const Key('plan-toolbar-title')), findsNothing);
            expect(fixture.position(tester).maxScrollExtent, greaterThan(0));
            if (collapsed) await fixture.collapse(tester);
            expect(tester.getRect(controls), initial);
            expect(initial.height, greaterThanOrEqualTo(48));
            expect(initial.width, 393);
            final offset = fixture.position(tester).pixels;
            final menu = find.byKey(const Key('program-plan-menu'));
            final toolbar = tester.getRect(
              find.byKey(const Key('plan-toolbar')),
            );
            final back = find.byType(BackButton);
            expect(tester.getSize(menu).shortestSide, greaterThanOrEqualTo(48));
            expect(
              locale.languageCode == 'ar'
                  ? tester.getCenter(back).dx > tester.getCenter(menu).dx
                  : tester.getCenter(back).dx < tester.getCenter(menu).dx,
              isTrue,
            );
            expect(toolbar.bottom, lessThanOrEqualTo(initial.top));
            final label = locale.languageCode == 'ar'
                ? 'إدارة الخطة'
                : 'Plan controls';
            expect(
              tester.getSemantics(controls),
              isSemantics(
                isButton: true,
                hasEnabledState: true,
                isEnabled: true,
                label: label,
              ),
            );
            final menuName = lookupAppL10n(locale).rp2PlanMenu;
            final menuData = tester.getSemantics(menu).getSemanticsData();
            expect(menuData.label, menuName);
            expect(menuData.flagsCollection.isButton, isTrue);
            expect(namedTapNodes(tester, menuName), 1);
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await semanticsTap(tester, menu);
            expect(find.byType(PopupMenuItem<VoidCallback>), findsOneWidget);
            final restart = find.byKey(const Key('dr7c-restart-plan'));
            final rect = tester.getRect(restart);
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(425));
            expect(rect.top, greaterThanOrEqualTo(47));
            await tester.tap(restart);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('dr7c-restart-sheet')), findsOneWidget);
            expectPrimaryFocusWithin(tester, menu, expected: false);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(fixture.position(tester).pixels, offset);
            expectPrimaryFocusWithin(tester, menu);
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pumpAndSettle();
            expect(find.byType(PopupMenuItem<VoidCallback>), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expectPrimaryFocusWithin(tester, menu);
            // The same modal must restore the actual overflow focus on outside dismissal.
            await tester.tap(menu);
            await tester.pumpAndSettle();
            await tester.tap(restart);
            await tester.pumpAndSettle();
            await tester.tapAt(const Offset(4, 55));
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('dr7c-restart-sheet')), findsNothing);
            expectPrimaryFocusWithin(tester, menu);
            expect(fixture.position(tester).pixels, offset);
            await openB62Controls(tester);
            expect(
              find.byKey(const Key('adjust-plan-undo-last')),
              findsNothing,
            );
            final entry = find.byKey(const Key('adjust-plan-entry'));
            expect(
              tester.getSemantics(entry).label,
              contains(
                locale.languageCode == 'ar' ? 'كما صُممت' : 'As designed',
              ),
            );
            expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
            final close = find.byKey(const Key('schedule-controls-close'));
            expect(
              tester.getSize(close).shortestSide,
              greaterThanOrEqualTo(48),
            );
            await tester.tap(entry);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('adjust-plan-sheet')), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(fixture.position(tester).pixels, offset);
            expect(
              tester.widget<TextButton>(controls).focusNode!.hasFocus,
              isTrue,
            );
            expectPrimaryFocusWithin(tester, controls);
            await openB62Controls(tester);
            await tester.tap(find.byKey(const Key('schedule-leave')));
            await tester.pumpAndSettle();
            expect(find.byType(AlertDialog), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(fixture.position(tester).pixels, offset);
            await openB62Controls(tester);
            await tester.tap(
              find.byKey(const Key('schedule-workout-settings')),
            );
            await tester.pumpAndSettle();
            final global = find.byKey(
              const Key('workout-settings-restart-progress'),
            );
            await tester.scrollUntilVisible(
              global,
              150,
              scrollable: find.byType(Scrollable).last,
            );
            await tester.tap(global);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('dr7c-restart-sheet')), findsNothing);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(fixture.position(tester).pixels, offset);
            expect(
              tester.widget<TextButton>(controls).focusNode!.hasFocus,
              isTrue,
            );
            expectPrimaryFocusWithin(tester, controls);
            await openB62Controls(tester);
            await tester.tap(close);
            await tester.pumpAndSettle();
            expect(fixture.position(tester).pixels, offset);
            expect(fixture.h.backend.adjustmentCalls, isEmpty);
            expect(fixture.h.backend.restartProgramCalls, isEmpty);
            expect(tester.takeException(), isNull);
            await fixture.h.backend.adjustProgramDifficulty(
              clientAdjustmentId: 'b62-seed',
              enrollmentId: fixture.enrollment.id,
              level: 1,
              source: AdjustmentSource.userChoice,
            );
            fixture.h.container.invalidate(
              currentAdjustmentProvider(fixture.enrollment.id),
            );
            await openB62Controls(tester);
            final undo = find.byKey(const Key('adjust-plan-undo-last'));
            await tester.ensureVisible(undo);
            await tester.pumpAndSettle();
            expect(tester.getSize(undo).height, greaterThanOrEqualTo(48));
            await tester.tap(undo);
            await tester.pumpAndSettle();
            expect(fixture.h.backend.adjustmentCalls, hasLength(2));
            expect(fixture.h.backend.adjustmentCalls.last['p_source'], 'undo');
            expect(fixture.position(tester).pixels, offset);
            expect(
              tester.widget<TextButton>(controls).focusNode!.hasFocus,
              isTrue,
            );
            expectPrimaryFocusWithin(tester, controls);
            await openB62Controls(tester);
            expect(
              find.byKey(const Key('adjust-plan-undo-last')),
              findsNothing,
            );
            expect(
              tester.getSemantics(entry).label,
              contains(
                locale.languageCode == 'ar' ? 'كما صُممت' : 'As designed',
              ),
            );
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            fixture
                .position(tester)
                .jumpTo(fixture.position(tester).maxScrollExtent);
            await tester.pumpAndSettle();
            // Lazy sliver layout refines its estimated extent after a large jump.
            fixture
                .position(tester)
                .jumpTo(fixture.position(tester).maxScrollExtent);
            await tester.pumpAndSettle();
            expect(
              tester.getBottomRight(find.byKey(const Key('plan-week-4'))).dy,
              lessThanOrEqualTo(
                tester.getTopLeft(find.byKey(const Key('schedule-go'))).dy,
              ),
            );
            semantics.dispose();
          },
        );
      }
    }
    testWidgets(
      'B62 ${locale.languageCode} flag off preserves leave and settings',
      (tester) async {
        final fixture = B62MapHarness(
          content,
          locale,
          overrides: [
            scheduleAdjustmentEnabledProvider.overrideWithValue(false),
          ],
        );
        await fixture.pump(tester);
        await openB62Controls(tester);
        expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
        expect(find.byKey(const Key('adjust-plan-undo-last')), findsNothing);
        expect(find.byKey(const Key('schedule-leave')), findsOneWidget);
        expect(
          find.byKey(const Key('schedule-workout-settings')),
          findsOneWidget,
        );
      },
    );
    testWidgets(
      'B62 ${locale.languageCode} unavailable hides adjustment only',
      (tester) async {
        final fixture = B62MapHarness(content, locale);
        await fixture.pump(tester);
        fixture.h.container.read(adjustmentUnavailableProvider.notifier).state =
            true;
        await openB62Controls(tester);
        expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
        expect(find.byKey(const Key('adjust-plan-undo-last')), findsNothing);
        expect(find.byKey(const Key('schedule-leave')), findsOneWidget);
        expect(
          find.byKey(const Key('schedule-workout-settings')),
          findsOneWidget,
        );
      },
    );
    testWidgets('B62 ${locale.languageCode} all completed hides adjustment', (
      tester,
    ) async {
      final fixture = B62MapHarness(content, locale, doneDays: 28);
      await fixture.pump(tester);
      await openB62Controls(tester);
      expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
      expect(find.byKey(const Key('schedule-leave')), findsOneWidget);
    });
    testWidgets(
      'B62 ${locale.languageCode} loading/error/retry never invents zero',
      (tester) async {
        final pending = Completer<EnrollmentAdjustment?>();
        var reads = 0;
        final fixture = B62MapHarness(
          content,
          locale,
          overrides: [
            currentAdjustmentProvider.overrideWith((ref, id) {
              reads++;
              return reads == 1 ? pending.future : Future.value(null);
            }),
          ],
        );
        await fixture.pump(tester);
        await openB62Controls(tester);
        final entry = find.byKey(const Key('adjust-plan-entry'));
        expect(tester.widget<TextButton>(entry).onPressed, isNull);
        expect(
          find.textContaining(
            locale.languageCode == 'ar' ? 'كما صُممت' : 'As designed',
          ),
          findsNothing,
        );
        pending.completeError(const AzmFailure(kind: AzmErrorKind.network));
        await tester.pumpAndSettle();
        expect(tester.widget<TextButton>(entry).onPressed, isNull);
        await tester.tap(find.byKey(const Key('schedule-adjustment-retry')));
        await tester.pumpAndSettle();
        expect(reads, 2);
        expect(tester.widget<TextButton>(entry).onPressed, isNotNull);
      },
    );
    testWidgets(
      'B62 ${locale.languageCode} unavailable read hides difficulty',
      (tester) async {
        final fixture = B62MapHarness(
          content,
          locale,
          overrides: [
            currentAdjustmentProvider.overrideWith(
              (ref, id) async =>
                  throw AzmFailure.code(AzmErrorCode.adjustmentUnavailable),
            ),
          ],
        );
        await fixture.pump(tester);
        await openB62Controls(tester);
        expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
        expect(find.byKey(const Key('schedule-leave')), findsOneWidget);
      },
    );
    for (final switching in [false, true]) {
      testWidgets(
        'B62 ${locale.languageCode} busy switching=$switching keeps guards',
        (tester) async {
          final fixture = B62MapHarness(
            content,
            locale,
            overrides: [
              if (switching)
                levelSwitchControllerProvider.overrideWith(_BusySwitch.new)
              else
                enrollmentActionControllerProvider.overrideWith(
                  _BusyEnrollment.new,
                ),
            ],
          );
          await fixture.pump(tester);
          if (switching) {
            (fixture.h.container.read(
              levelSwitchControllerProvider.notifier,
            ) as _BusySwitch).markBusy();
          } else {
            (fixture.h.container.read(
              enrollmentActionControllerProvider.notifier,
            ) as _BusyEnrollment).markBusy();
          }
          await tester.pump();
          expect(find.byKey(const Key('program-plan-menu')), findsNothing);
          expect(
            tester
                .widget<TextButton>(
                  find.byKey(const Key('schedule-plan-controls')),
                )
                .onPressed,
            isNull,
          );
        },
      );
    }
  }
}

class _BusyEnrollment extends EnrollmentActionController {
  @override
  EnrollmentActionState build() => const EnrollmentActionState();
  void markBusy() => state = const EnrollmentActionState(busy: true);
}

class _BusySwitch extends LevelSwitchController {
  @override
  LevelSwitchState build() => const LevelSwitchState();
  void markBusy() => state = const LevelSwitchState(busy: true);
}

void expectPrimaryFocusWithin(
  WidgetTester tester,
  Finder target, {
  bool expected = true,
}) {
  final element = tester.element(target);
  final focusContext = FocusManager.instance.primaryFocus?.context;
  var within = identical(focusContext, element);
  focusContext?.visitAncestorElements((ancestor) {
    if (identical(ancestor, element)) within = true;
    return !within;
  });
  expect(
    within,
    expected,
    reason: 'Primary focus must be the actual action or a descendant, not the modal route scope.',
  );
}

int namedTapNodes(WidgetTester tester, String name) {
  var count = 0;
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.hasAction(SemanticsAction.tap) &&
        (data.label == name || data.tooltip == name)) {
      count++;
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester
        .getSemantics(find.byKey(const Key('program-plan-menu')))
        .owner!
        .rootSemanticsNode!,
  );
  return count;
}
