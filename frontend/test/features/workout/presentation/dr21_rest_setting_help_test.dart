import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:azm_app/features/workout/presentation/workout_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

class _CountingStore extends InMemoryWorkoutSettingsStore {
  int writes = 0;

  @override
  Future<void> write(WorkoutSettings settings) async {
    writes++;
    await super.write(settings);
  }
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final language in ['ar', 'en']) {
    for (final width in [360.0, 425.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('rest help $language width=$width text=$scale', (
          tester,
        ) async {
          await tester.binding.setSurfaceSize(Size(width, 920));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final store = _CountingStore();
          final h = WorkoutHarness(
            overrides: [workoutSettingsStoreProvider.overrideWithValue(store)],
          );
          addTearDown(h.dispose);
          final semantics = tester.ensureSemantics();
          try {
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: h.container,
                child: MaterialApp(
                  theme: AzmTheme.light(locale: Locale(language)),
                  locale: Locale(language),
                  localizationsDelegates: AppL10n.localizationsDelegates,
                  supportedLocales: AppL10n.supportedLocales,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const WorkoutSettingsScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final row = find.byKey(const Key('workout-settings-rest'));
            final info = find.byKey(const Key('workout-settings-rest-info'));
            final help = find.byKey(const Key('workout-settings-rest-help'));
            final picker = find.byKey(const Key('rest-timer-sheet'));
            final l10n = AppL10n.of(tester.element(row));
            final label = l10n.cw1bExerciseInfo(l10n.rp3bRestTimer);
            final infoSize = tester.getSize(info);
            debugPrint(
              'DR21 $language width=$width text=$scale '
              'row=${tester.getSize(row).height} info=$infoSize',
            );
            if (language == 'en' && width == 425 && scale == 1) {
              final titles = <String, Rect>{};
              for (final entry in {
                'music': l10n.mus1Music,
                'rest': l10n.rp3bRestTimer,
                'countdown': l10n.rp3bGetReadyTimer,
              }.entries) {
                final tile = find.byKey(Key('workout-settings-${entry.key}'));
                final title = find.descendant(
                  of: tile,
                  matching: find.text(entry.value),
                );
                final bounds = tester.getRect(title);
                titles[entry.key] = bounds;
                debugPrint(
                  'DR21 metric ${entry.key} title=$bounds '
                  'centre=${bounds.center.dy} width=${bounds.width} '
                  'tile=${tester.getRect(tile)} '
                  'titleRegion=${tester.getRect(find.ancestor(of: title, matching: find.byType(Column)).first)}',
                );
                // The row-only padding override must leave sibling sizes
                // and appearance unchanged (only their list position moves).
                expect(tester.getSize(tile).height, 63);
                expect(tester.widget<Text>(title).style?.fontFamily, 'Outfit');
              }
              final music = titles['music']!;
              final rest = titles['rest']!;
              final prep = titles['countdown']!;
              const referencePitch = 188 / 2.975;
              expect(
                rest.center.dy - music.center.dy,
                closeTo(referencePitch, 0.25),
              );
              expect(
                prep.center.dy - rest.center.dy,
                closeTo(referencePitch, 0.25),
              );
              // Compare text to text, not the title's allocated flex region.
              expect(rest.width, closeTo(232 / 2.975, 1));
              expect(music.width, closeTo(127 / 2.975, 1));
            }
            expect(infoSize.width, greaterThanOrEqualTo(48));
            expect(infoSize.height, greaterThanOrEqualTo(48));
            expect(
              tester.getSemantics(info),
              matchesSemantics(
                tooltip: label,
                isButton: true,
                isFocusable: true,
                isEnabled: true,
                hasEnabledState: true,
                hasTapAction: true,
                hasFocusAction: true,
              ),
            );
            expect(find.text(l10n.rp3SettingsRestHint), findsNothing);
            expect(
              find.descendant(
                of: row,
                matching: find.text(l10n.rp3SecondsValue(25)),
              ),
              findsOneWidget,
            );
            if (scale == 1) expect(tester.getSize(row).height, 63);
            // Preserve the default and a deliberate custom value through each
            // dismissal; compare identity and the store's write count as well.
            for (final seconds in [25, 30]) {
              if (seconds == 30) {
                await h.container
                    .read(workoutSettingsControllerProvider.notifier)
                    .setRestSeconds(30);
                await tester.pumpAndSettle();
              }
              final before = h.container.read(
                workoutSettingsControllerProvider,
              );
              final writes = store.writes;
              for (final dismissal in ['done', 'back', 'barrier']) {
                await tester.tap(info);
                await tester.pumpAndSettle();
                expect(help, findsOneWidget);
                expect(picker, findsNothing);
                expect(find.text(l10n.rp3SettingsRestHint), findsOneWidget);
                expect(tester.takeException(), isNull);
                if (dismissal == 'done') {
                  await tester.tap(
                    find.byKey(const Key('workout-settings-rest-help-done')),
                  );
                } else if (dismissal == 'back') {
                  await tester.binding.handlePopRoute();
                } else {
                  await tester.tapAt(const Offset(4, 4));
                }
                await tester.pumpAndSettle();
                expect(help, findsNothing);
                expect(
                  h.container.read(workoutSettingsControllerProvider),
                  same(before),
                );
                expect(store.writes, writes);
                expect(
                  find.descendant(
                    of: row,
                    matching: find.text(l10n.rp3SecondsValue(seconds)),
                  ),
                  findsOneWidget,
                );
              }
            }
            // Title and value remain part of the row's picker action.
            for (final target in [
              l10n.rp3bRestTimer,
              l10n.rp3SecondsValue(30),
            ]) {
              await tester.tap(
                find.descendant(of: row, matching: find.text(target)),
              );
              await tester.pumpAndSettle();
              expect(picker, findsOneWidget);
              expect(help, findsNothing);
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            }
            expect(store.writes, 1);
            expect(tester.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }
}
