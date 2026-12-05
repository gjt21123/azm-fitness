import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

void main() {
  for (final locale in [AzmLocales.arabic, AzmLocales.english]) {
    for (final keyboard in [false, true]) {
      testWidgets(
        '${locale.languageCode} rename scalars, correction, cancel ${keyboard ? "keyboard" : "save"}',
        (tester) async {
          final h = WorkoutHarness();
          addTearDown(h.dispose);
          CustomWorkout stored(String id, String name) => CustomWorkout(
            id: id,
            name: name,
            restSeconds: 20,
            revision: 1,
            updatedAt: DateTime.utc(2026),
            items: [
              CustomWorkoutItem(
                sortOrder: 1,
                exerciseId: CustomWorkoutFixtures.exerciseIdOf('jumping-jack')!,
                targetKind: TargetKind.duration,
                targetValue: 30,
              ),
            ],
          );
          h.backend.putCustomWorkout(stored('w-1', 'Original'));
          h.backend.putCustomWorkout(stored('w-2', 'Taken'));
          h.container.read(localeControllerProvider.notifier).select(locale);
          await h.container.read(sessionControllerProvider.notifier).signIn();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: h.container,
              child: const AzmApp(),
            ),
          );
          await tester.pumpAndSettle();
          h.container.read(routerProvider).go(AzmRoutes.customWorkoutsPath);
          await tester.pumpAndSettle();
          Future<void> tap(String key) async {
            await tester.tap(find.byKey(Key(key)));
            await tester.pumpAndSettle();
          }

          await tap('custom-card-w-1');
          await tap('custom-preview-edit');
          final field = find.byKey(const Key('custom-rename-field'));
          TextEditingController controller() =>
              tester.widget<TextField>(field).controller!;
          Future<void> submit() async {
            if (keyboard) {
              await tester.testTextInput.receiveAction(TextInputAction.done);
              await tester.pumpAndSettle();
            } else {
              await tap('custom-rename-save');
            }
          }

          for (final raw in [
            'بَ' * 26,
            '👨‍👩‍👧‍👦' * 8,
            'a' * 51,
            '',
            '   ',
            'bad\u0001name',
          ]) {
            await tap('custom-builder-rename');
            await tester.enterText(field, raw);
            await tester.pump();
            expect(find.text('${raw.trim().runes.length}/50'), findsOneWidget);
            expect(controller().text, raw);
            final beforeSubmit = controller().value;
            await submit();
            expect(field, findsOneWidget);
            expect(controller().value, beforeSubmit);
            expect(controller().text, raw);
            expect(
              find.text(AppL10n.of(tester.element(field)).cw1bNameInvalid),
              findsOneWidget,
            );
            expect(
              (await h.backend.fetchCustomWorkouts())
                  .firstWhere((w) => w.id == 'w-1')
                  .name,
              'Original',
            );
            // Both submission paths allow correction without reopening the dialog.
            final valid = '  ${'بَ' * 25}  ';
            await tester.enterText(field, valid);
            await tester.pump();
            expect(find.text('50/50'), findsOneWidget);
            await submit();
            expect(field, findsNothing);
            expect(find.text(valid.trim()), findsOneWidget);
          }
          for (final raw in [
            'A',
            'a' * 49,
            'a' * 50,
            '👨‍👩‍👧‍👦' * 7 + '😀',
            '  Trimmed  ',
          ]) {
            await tap('custom-builder-rename');
            await tester.enterText(field, raw);
            await submit();
            expect(field, findsNothing);
            expect(find.text(raw.trim()), findsOneWidget);
          }
          await tap('custom-builder-rename');
          final composing = TextEditingValue(
            text: 'بَ' * 26,
            selection: const TextSelection.collapsed(offset: 52),
            composing: const TextRange(start: 0, end: 52),
          );
          tester.testTextInput.updateEditingValue(composing);
          await tester.pump();
          expect(controller().value, composing);
          await tap('custom-rename-save');
          expect(controller().value, composing);
          // A valid unfinished composition is also kept intact on Save.
          final validComposition = composing.copyWith(
            text: 'بَ',
            selection: const TextSelection.collapsed(offset: 2),
            composing: const TextRange(start: 0, end: 2),
          );
          tester.testTextInput.updateEditingValue(validComposition);
          await tester.pump();
          await tap('custom-rename-save');
          expect(controller().value, validComposition);
          await tester.tap(
            find.text(AppL10n.of(tester.element(field)).cw1bCancel),
          );
          await tester.pumpAndSettle();
          expect(find.text('Trimmed'), findsOneWidget);
          await tap('custom-builder-rename');
          await tester.enterText(field, ' taken ');
          await submit();
          expect(find.byKey(const Key('custom-name-taken')), findsOneWidget);
          expect(find.text('Trimmed'), findsOneWidget);
          expect(
            (await h.backend.fetchCustomWorkouts())
                .firstWhere((w) => w.id == 'w-1')
                .name,
            'Original',
          );
          // Two physical Save taps before the next frame must not pop the builder.
          await tap('custom-builder-rename');
          await tester.enterText(field, 'Trimmed');
          final savePoint = tester.getCenter(
            find.byKey(const Key('custom-rename-save')),
          );
          await tester.tapAt(savePoint);
          await tester.tapAt(savePoint);
          await tester.pumpAndSettle();
          expect(field, findsNothing);
          expect(find.byKey(const Key('custom-builder-save')), findsOneWidget);
          expect(find.text('Trimmed'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await h.customWorkoutsStore.writeSafetyAcknowledged();
          await tap('custom-builder-save');
          expect(find.byKey(const Key('custom-preview')), findsOneWidget);
          expect(
            (await h.backend.fetchCustomWorkouts())
                .firstWhere((w) => w.id == 'w-1')
                .name,
            'Trimmed',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
