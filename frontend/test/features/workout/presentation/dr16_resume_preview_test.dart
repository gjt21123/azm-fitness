import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr16_resume_preview.dart';
import '../../../support/dr16_history_preview.dart';
import '../../../support/workout_test_harness.dart';

Finder heroBox() => find
    .descendant(
      of: find.byType(SliverPersistentHeader).first,
      matching: find.byType(DecoratedBox),
    )
    .first;

void main() {
  for (final locale in AzmLocales.supported) {
    testWidgets(
      '${locale.languageCode}: ordinary preview keeps 183 dp below inset',
      (tester) async {
        final h = await pumpDr16ResumePreview(tester, locale);
        h.container
            .read(routerProvider)
            .go(
              AzmRoutes.freeWorkoutPreviewLocation(
                FreeWorkoutFixtures.fullBodyAReleaseId,
              ),
            );
        await tester.pumpAndSettle();
        final layout = tester.widget<WorkoutPreviewLayout>(
          find.byType(WorkoutPreviewLayout),
        );
        expect(layout.alwaysPinned, isFalse);
        expect(layout.heroHeight, isNull);
        expect(tester.getBottomRight(heroBox()).dy, 207);
      },
    );

    for (final noteState in <String>['owned', 'missing', 'blank']) {
      final populated = noteState == 'owned';
      testWidgets('${locale.languageCode}: actual History route with '
          '$noteState notes', (tester) async {
        final notes = populated
            ? dr16OwnedHistoryNotes(locale)
            : noteState == 'blank'
            ? '   '
            : null;
        final h = await pumpDr16HistoryPreview(tester, locale, notes: notes);
        final intro = find.byKey(const Key('workout-preview-intro-text'));
        if (populated) {
          expect(tester.widget<Text>(intro).data, notes);
        } else {
          expect(intro, findsNothing);
          expect(find.byKey(const Key('workout-preview-intro')), findsNothing);
        }
        expect(tester.getBottomRight(heroBox()).dy, 230);
        expect(
          find.byKey(const Key('workout-history-continue')).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('workout-history-restart')).hitTestable(),
          findsOneWidget,
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('workout-preview')), findsNothing);
        expect(h.workout, isNull);
      });
    }

    for (final scale in <double>[1, 2]) {
      testWidgets('${locale.languageCode} $scale: footer stays accessible, '
          'last content reachable, Back preserves paused session', (
        tester,
      ) async {
        final h = await pumpDr16ResumePreview(tester, locale, textScale: scale);
        final before = h.workout!.session;
        final footer = find.byKey(const Key('workout-preview-footer'));
        final resume = find.byKey(const Key('workout-resume'));
        final restart = find.byKey(const Key('workout-restart'));
        final scroll = find.byKey(const Key('workout-preview'));
        expect(footer, findsOneWidget);
        expect(resume.hitTestable(), findsOneWidget);
        expect(restart.hitTestable(), findsOneWidget);
        final footerTop = tester.getTopLeft(footer).dy;
        expect(tester.getBottomRight(restart).dy, lessThanOrEqualTo(886));
        final context = tester.element(resume);
        expect(MediaQuery.textScalerOf(context).scale(16), 16 * scale);
        expect(
          Directionality.of(context),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(
          find.byKey(const Key('workout-preview-intro-text')),
          findsOneWidget,
        );
        final intro = tester
            .widget<Text>(find.byKey(const Key('workout-preview-intro-text')))
            .data!;
        expect(
          intro,
          locale.languageCode == 'ar'
              ? 'مجموعتان ودائرة قصيرة.'
              : 'Two blocks plus a short circuit.',
        );
        final title = tester.widget<Text>(
          find.byKey(const Key('workout-preview-title')),
        );
        expect(title.style!.fontWeight, FontWeight.bold);
        final layout = tester.widget<WorkoutPreviewLayout>(
          find.byType(WorkoutPreviewLayout),
        );
        expect(layout.heroHeight, 230);
        expect(tester.getBottomRight(heroBox()).dy, 230);
        expect(
          tester.getTopLeft(find.byType(BackButton)).dy,
          greaterThanOrEqualTo(24),
        );
        expect(find.byType(BackButton).hitTestable(), findsOneWidget);
        final scrollable = tester.state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        );
        // Reach the actual end, including the final exercise and padding.
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await tester.pumpAndSettle();
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(scrollable.position.extentAfter, 0);
        final release = await h.release(MockBackend.workoutReleaseTwoId);
        final lastItem = release.orderedBlocks.last.orderedItems.last;
        final lastRow = find.byKey(Key('workout-preview-item-${lastItem.id}'));
        expect(lastRow.hitTestable(), findsOneWidget);
        expect(tester.getBottomRight(lastRow).dy, lessThanOrEqualTo(footerTop));
        expect(tester.getTopLeft(footer).dy, footerTop);
        expect(tester.getBottomRight(scroll).dy, lessThanOrEqualTo(footerTop));
        expect(resume.hitTestable(), findsOneWidget);
        expect(restart.hitTestable(), findsOneWidget);
        expect(h.workout!.session.toJson(), before.toJson());
        if (scale == 1) {
          await tester.tap(find.byType(BackButton));
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
        expect(h.container.read(routerProvider).canPop(), isFalse);
        expect(h.workout!.session.toJson(), before.toJson());
        expect(find.byKey(const Key('workout-preview')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final restart in <bool>[false, true]) {
      testWidgets(
        '${locale.languageCode}: pinned ${restart ? 'Restart' : 'Continue'} '
        'preserves logs and session identity',
        (tester) async {
          final h = await pumpDr16ResumePreview(tester, locale);
          final before = h.workout!.session;
          expect(before.stepIndex, greaterThan(0));
          expect(before.heldQuitReason, isNotNull);
          await tester.tap(
            find.byKey(Key(restart ? 'workout-restart' : 'workout-resume')),
          );
          await tester.pumpAndSettle();
          final after = h.workout!.session;
          expect(after.clientSessionId, before.clientSessionId);
          expect(
            after.setLogs.map((s) => s.toJson()).toList(),
            before.setLogs.map((s) => s.toJson()).toList(),
          );
          expect(after.heldQuitReason, isNull);
          expect(after.stepIndex, restart ? 0 : before.stepIndex);
          expect(
            h.container
                .read(routerProvider)
                .routeInformationProvider
                .value
                .uri
                .path,
            workoutPlayerLocation,
          );
          await tester.pumpWidget(const SizedBox());
          h.dispose();
        },
      );
    }

    testWidgets(
      '${locale.languageCode}: programme description fills absent notes',
      (tester) async {
        final h = await pumpDr16ResumePreview(
          tester,
          locale,
          day: Fixture.dayOne,
        );
        final intro = tester
            .widget<Text>(find.byKey(const Key('workout-preview-intro-text')))
            .data;
        expect(
          intro,
          locale.languageCode == 'ar'
              ? 'حصتان قصيرتان لبناء العادة.'
              : 'Two short sessions to build the habit.',
        );
        expect(
          h.workout!.plan.workoutReleaseId,
          MockBackend.workoutReleaseOneId,
        );
      },
    );
  }
}
