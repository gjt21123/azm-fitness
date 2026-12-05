import 'dart:ui' show Tristate;

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/features/workout/presentation/exercise_info_tabs.dart';
import 'package:azm_app/features/workout/presentation/workout_media.dart';
import 'package:azm_app/features/workout/presentation/workout_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr20_info_sheet.dart';
import '../../../support/golden_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  Finder key(String value) => find.byKey(Key(value));

  void selected(WidgetTester tester, ExerciseInfoTab tab) {
    for (final candidate in ExerciseInfoTab.values) {
      final node = tester.getSemantics(
        key('exercise-info-tab-${candidate.name}'),
      );
      expect(node.flagsCollection.isButton, isTrue);
      expect(
        node.flagsCollection.isSelected == Tristate.isTrue,
        candidate == tab,
      );
      expect(node.label, isNotEmpty);
      final size = tester.getSize(key('exercise-info-tab-${candidate.name}'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    expect(key('exercise-info-${tab.name}-panel'), findsOneWidget);
    expect(
      find.byType(WorkoutExerciseMedia),
      tab == ExerciseInfoTab.video ? findsOneWidget : findsNothing,
    );
  }

  for (final locale in <Locale>[const Locale('ar'), const Locale('en')]) {
    final l = locale.languageCode;
    for (final tab in ExerciseInfoTab.values) {
      testWidgets('$l ${tab.name}: genuine content, semantics, close/back', (
        tester,
      ) async {
        final h = Dr20Harness(locale);
        await h.pump(tester);
        selected(tester, ExerciseInfoTab.video);
        expect(key('exercise-info-tabs-row'), findsOneWidget);
        expect(find.byType(CheckedModeBanner), findsNothing);
        await h.tap(tester, 'exercise-info-tab-${tab.name}');
        selected(tester, tab);
        final panelSize = tester.getSize(key('exercise-info-panel'));
        expect(panelSize.height, closeTo(283, 1));
        expect(
          Directionality.of(tester.element(key('player-instructions-sheet'))),
          l == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        final videoX = tester.getCenter(key('exercise-info-tab-video')).dx;
        final tutorialX = tester
            .getCenter(key('exercise-info-tab-tutorial'))
            .dx;
        expect(videoX > tutorialX, l == 'ar');
        final primary = dr20Labels(l).muscles['shoulders']!;
        final secondary = dr20Labels(l).muscles['upper_back']!;
        if (tab == ExerciseInfoTab.muscles) {
          final panel = key('exercise-info-muscles-panel');
          expect(
            find.descendant(of: panel, matching: find.text(primary)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: panel, matching: find.text(secondary)),
            findsOneWidget,
          );
          expect(find.text('upper_back'), findsNothing);
        }
        // Shared prescription and genuine prose survive every panel choice.
        await tester.ensureVisible(key('exercise-info-target'));
        expect(tester.widget<Text>(key('exercise-info-target')).data, '00:30');
        final steps = h.entries.first.exercise!.translation!.instructionSteps!;
        expect(find.text(steps.first), findsOneWidget);
        final cues = h.entries.first.exercise!.translation!.coachingCues!;
        expect(find.text(cues.first), findsNothing);
        await h.tap(tester, 'exercise-info-tips');
        expect(find.text(cues.first), findsOneWidget);
        await h.tap(tester, 'exercise-info-tips');
        expect(find.text(cues.first), findsNothing);
        await h.tap(tester, 'player-instructions-close');
        expect(key('player-instructions-sheet'), findsNothing);
        await h.tap(tester, 'dr20-open');
        selected(tester, ExerciseInfoTab.video);
        await h.tap(tester, 'exercise-info-tab-${tab.name}');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(key('player-instructions-sheet'), findsNothing);
        expect(key('dr20-open'), findsOneWidget);
        expect(h.downloads, 0);
        expect(h.source.signed, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      '$l player entry (p101) keeps a Close-only footer on all tabs',
      (tester) async {
        final h = Dr20Harness(locale);
        await h.pump(tester, navigable: false, initialIndex: 1);
        selected(tester, ExerciseInfoTab.video);
        expect(
          tester.widget<Text>(key('exercise-info-name')).data,
          displayExerciseName(h.entries.last.exercise!.displayName),
        );
        for (final tab in ExerciseInfoTab.values) {
          await h.tap(tester, 'exercise-info-tab-${tab.name}');
          selected(tester, tab);
          expect(key('exercise-info-position'), findsNothing);
          expect(key('exercise-info-replace'), findsNothing);
          expect(key('exercise-info-increase'), findsNothing);
        }
        await h.tap(tester, 'player-instructions-close');
        expect(key('dr20-open'), findsOneWidget);
      },
    );

    testWidgets(
      '$l selection survives edits/route return; other exercise resets',
      (tester) async {
        final h = Dr20Harness(locale);
        await h.pump(tester, editing: true);
        for (final tab in ExerciseInfoTab.values) {
          await h.tap(tester, 'exercise-info-tab-${tab.name}');
          await h.tap(tester, 'exercise-info-increase');
          selected(tester, tab);
          await h.tap(tester, 'exercise-info-replace');
          expect(find.text('DR20 route'), findsOneWidget);
          h.navigator.currentState!.pop();
          await tester.pumpAndSettle();
          selected(tester, tab);
        }
        expect(h.replaces, 3);
        expect(h.h.container.read(dr20TargetProvider), 45);
        await h.tap(tester, 'exercise-info-next');
        selected(tester, ExerciseInfoTab.video);
        expect(
          tester.widget<Text>(key('exercise-info-name')).data,
          displayExerciseName(h.entries.last.exercise!.displayName),
        );
        await h.tap(tester, 'exercise-info-tab-muscles');
        await h.tap(tester, 'exercise-info-previous');
        selected(tester, ExerciseInfoTab.video);
        await h.tap(tester, 'exercise-info-tab-tutorial');
        h.h.container.read(dr20ReplacementProvider.notifier).state = true;
        await tester.pumpAndSettle();
        selected(tester, ExerciseInfoTab.video);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '$l missing exercise/media/labels and offline use local fallbacks',
      (tester) async {
        final h = Dr20Harness(locale, offline: true, missingLabels: true);
        await h.pump(tester, noExercise: true);
        final l10n = AppL10n.of(
          tester.element(key('player-instructions-sheet')),
        );
        expect(find.byType(WorkoutExerciseMedia), findsOneWidget);
        await h.tap(tester, 'exercise-info-tab-muscles');
        expect(find.text(l10n.catalogNoMuscles), findsOneWidget);
        expect(find.text(l10n.dr20MuscleArtworkUnavailable), findsOneWidget);
        await h.tap(tester, 'exercise-info-tab-tutorial');
        expect(find.text(l10n.dr20TutorialUnavailable), findsOneWidget);
        expect(find.byType(WorkoutExerciseMedia), findsNothing);
        expect(h.source.reads, isEmpty);
        expect(h.downloads, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('$l untranslated muscles offline never expose raw codes', (
      tester,
    ) async {
      final h = Dr20Harness(locale, offline: true, missingLabels: true);
      await h.pump(tester);
      await h.tap(tester, 'exercise-info-tab-muscles');
      final l10n = AppL10n.of(tester.element(key('player-instructions-sheet')));
      expect(find.text(l10n.catalogNoMuscles), findsOneWidget);
      expect(find.text('shoulders'), findsNothing);
      expect(find.text('upper_back'), findsNothing);
      await h.tap(tester, 'exercise-info-tab-tutorial');
      expect(h.downloads, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '$l offline genuine exercise retains text without remote media',
      (tester) async {
        final h = Dr20Harness(locale, offline: true);
        await h.pump(tester);
        final reads = h.source.reads.length;
        await h.tap(tester, 'exercise-info-tab-muscles');
        expect(find.text(dr20Labels(l).muscles['upper_back']!), findsOneWidget);
        await h.tap(tester, 'exercise-info-tab-tutorial');
        expect(h.source.reads.length, reads);
        await h.tap(tester, 'exercise-info-tab-video');
        expect(find.byType(WorkoutExerciseMedia), findsOneWidget);
        expect(h.source.reads, isNotEmpty);
        expect(h.downloads, 0);
        expect(h.source.signed, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('$l 320×568 at 200% retains reachable tabs and Close', (
      tester,
    ) async {
      final h = Dr20Harness(locale);
      await h.pump(tester, width: 320, height: 568, scale: 2);
      expect(key('exercise-info-tabs-stacked'), findsOneWidget);
      for (final tab in ExerciseInfoTab.values) {
        await h.tap(tester, 'exercise-info-tab-${tab.name}');
        selected(tester, tab);
        // Prove actual full labels fit, not merely that RenderFlex is quiet.
        // The previous equal-width row wrapped Muscles/Tutorial into pieces.
        for (final choice in ExerciseInfoTab.values) {
          final text = find.descendant(
            of: key('exercise-info-tab-${choice.name}'),
            matching: find.byType(Text),
          );
          final widget = tester.widget<Text>(text);
          final paragraph = tester.renderObject<RenderParagraph>(text);
          final painter = TextPainter(
            text: TextSpan(text: widget.data, style: widget.style),
            textDirection: Directionality.of(tester.element(text)),
            textScaler: MediaQuery.textScalerOf(tester.element(text)),
          )..layout();
          expect(paragraph.size.width, greaterThanOrEqualTo(painter.width));
          expect(paragraph.size.height, closeTo(painter.height, 0.01));
          painter.dispose();
        }
        final choice = tester.widget<Semantics>(
          key('exercise-info-tab-${tab.name}'),
        );
        final material = choice.child! as Material;
        expect(
          material.color,
          Theme.of(tester.element(key('exercise-info-panel')))
              .colorScheme
              .primary,
        );
        expect(tester.takeException(), isNull);
      }
      await h.tap(tester, 'player-instructions-close');
      expect(key('dr20-open'), findsOneWidget);
    });
  }

  testWidgets('selector supports keyboard activation', (tester) async {
    final h = Dr20Harness(const Locale('en'));
    await h.pump(tester);
    final label = find.descendant(
      of: key('exercise-info-tab-muscles'),
      matching: find.byType(Text),
    );
    Focus.of(tester.element(label)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(key('exercise-info-muscles-panel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
