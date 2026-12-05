import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/progress/presentation/report_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

void main() => runDr18HistoryWeekTests();

/// The same real History route and assertions feed the Windows-only captures.
/// No baselines are generated on Linux; the coordinator owns image acceptance.
void runDr18HistoryWeekTests({bool goldens = false}) {
  setUpAll(loadAzmGoldenFonts);
  final now = DateTime.utc(2026, 10, 21, 12);
  for (final locale in AzmLocales.supported) {
    for (final width in <double>[425, 320]) {
      for (final scale in <double>[1, 2]) {
        for (final state in <String>['weighted', 'none', 'future', 'mixed']) {
          final name =
              '${state}_${locale.languageCode}_${width.toInt()}_${(scale * 100).toInt()}';
          testWidgets('DR18 week $name', (tester) async {
            final backend = MockBackend(clock: () => now);
            final h = WorkoutHarness(
              backend: backend,
              overrides: <Override>[nowProvider.overrideWithValue(now)],
            );
            addTearDown(h.dispose);
            Future<void> seed(
              String id,
              DateTime start,
              int seconds, {
              bool abandon = false,
              bool set = true,
            }) async {
              final session = await backend.startFreeWorkout(
                clientSessionId: id,
                workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
                startedAt: start,
              );
              if (set) {
                await backend.recordSetLogs(
                  clientSessionId: id,
                  sets: <SetLogInput>[
                    SetLogInput(
                      clientSetId: '$id-set',
                      sessionExerciseId:
                          session.exercises.first.sessionExerciseId,
                      setNumber: 1,
                      completionState: SetCompletionState.completed,
                      reps: 10,
                      performedAt: start,
                    ),
                  ],
                );
              }
              if (abandon) {
                await backend.abandonWorkout(
                  clientSessionId: id,
                  finishedAt: start.add(Duration(seconds: seconds + 60)),
                  activeDurationSeconds: seconds,
                );
              } else {
                await backend.completeWorkout(
                  clientSessionId: id,
                  finishedAt: start.add(Duration(seconds: seconds + 60)),
                  activeDurationSeconds: seconds,
                );
              }
            }

            await seed('completed', DateTime.utc(2026, 10, 20, 9), 901);
            if (state == 'mixed') {
              await seed('unweighted', DateTime.utc(2026, 10, 19, 9), 300);
              await seed(
                'partial',
                DateTime.utc(2026, 10, 20, 10),
                601,
                abandon: true,
              );
              await seed(
                'abandoned',
                DateTime.utc(2026, 10, 20, 11),
                700,
                abandon: true,
                set: false,
              );
              final rows = await backend.fetchSessionHistory();
              expect(
                rows.map((s) => s.status),
                containsAll(<WorkoutSessionStatus>[
                  WorkoutSessionStatus.completed,
                  WorkoutSessionStatus.partial,
                  WorkoutSessionStatus.abandoned,
                ]),
              );
            }
            if (state != 'none') {
              await backend.upsertBodyMeasurement(
                clientMeasurementId: 'entered-weight',
                measuredAt: state == 'future'
                    ? DateTime.utc(2026, 10, 21, 9)
                    : DateTime.utc(2026, 10, 20, 8),
                weightKg: 70,
              );
            }
            tester.view.physicalSize = Size(width * 3, 1000 * 3);
            tester.view.devicePixelRatio = 3;
            addTearDown(tester.view.reset);
            h.container.read(localeControllerProvider.notifier).select(locale);
            await h.container.read(sessionControllerProvider.notifier).signIn();
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: h.container,
                child: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: const AzmApp(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            h.container
                .read(routerProvider)
                .go(
                  '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}?after=1',
                );
            await tester.pumpAndSettle();
            final header = find.byKey(const Key('history-week-2026-10-18'));
            await tester.ensureVisible(header);
            await tester.pumpAndSettle();
            expect(header, findsOneWidget);
            expect(
              MediaQuery.textScalerOf(tester.element(header)).scale(10),
              scale * 10,
            );
            expect(find.byKey(const Key('history-done')), findsOneWidget);
            final l10n = AppL10n.of(tester.element(header));
            void checkWeeklyAnnouncement() {
              final context = tester.element(header);
              final data = tester.getSemantics(header).getSemanticsData();
              expect(data.textDirection, Directionality.of(context));
              // Flutter separates merged child announcements with newlines.
              expect(data.label.split('\n'), [
                l10n.rp4WeekRange(
                  formatShortDate(context, DateTime(2026, 10, 18)),
                  formatShortDate(context, DateTime(2026, 10, 24)),
                ),
                l10n.rp4WeekWorkouts(state == 'mixed' ? 3 : 1),
                l10n.summaryActiveDuration(
                  state == 'mixed' ? '30:02' : '15:01',
                ),
                if (state == 'weighted' || state == 'mixed')
                  l10n.bep1cHistoryKcal(state == 'mixed' ? 82 : 49),
              ]);
            }

            checkWeeklyAnnouncement();

            expect(
              find.descendant(
                of: header,
                matching: find.text(
                  l10n.rp4WeekWorkouts(state == 'mixed' ? 3 : 1),
                ),
              ),
              findsOneWidget,
            );
            final time = find.descendant(
              of: header,
              matching: find.text(state == 'mixed' ? '30:02' : '15:01'),
            );
            expect(time, findsOneWidget);
            final clock = find.descendant(
              of: header,
              matching: find.byIcon(Icons.schedule),
            );
            expect(clock, findsOneWidget);
            if (locale.languageCode == 'ar') {
              expect(
                tester.getRect(clock).left,
                greaterThanOrEqualTo(tester.getRect(time).right),
              );
            } else {
              expect(
                tester.getRect(clock).right,
                lessThanOrEqualTo(tester.getRect(time).left),
              );
            }
            final kcal = find.byKey(const Key('history-week-kcal'));
            if (state == 'none' || state == 'future') {
              expect(kcal, findsNothing);
              expect(
                find.descendant(
                  of: header,
                  matching: find.byIcon(Icons.local_fire_department_outlined),
                ),
                findsNothing,
              );
            } else {
              expect(
                tester.widget<Text>(kcal).data,
                l10n.bep1cHistoryKcal(state == 'mixed' ? 82 : 49),
              );
              expect(
                tester.getRect(time).bottom,
                lessThanOrEqualTo(tester.getRect(kcal).top),
              );
              final flame = find.descendant(
                of: header,
                matching: find.byIcon(Icons.local_fire_department_outlined),
              );
              final icon = tester.getRect(flame);
              final value = tester.getRect(kcal);
              if (locale.languageCode == 'ar') {
                expect(icon.left, greaterThanOrEqualTo(value.right));
              } else {
                expect(icon.right, lessThanOrEqualTo(value.left));
              }
              expect(value.left, greaterThanOrEqualTo(0));
              expect(value.right, lessThanOrEqualTo(width));
            }
            expect(tester.takeException(), isNull);
            // Exercise the bounded raster capture on every platform, even
            // when only Windows compares/updates the accepted PNGs.
            final image = await _captureHeader(tester, header);
            try {
              if (goldens) {
                await expectLater(
                  image,
                  matchesGoldenFile('goldens/dr18_week_$name.png'),
                );
              }
            } finally {
              image.dispose();
            }
            // p072 uses the same week header without p112's Done footer.
            h.container
                .read(routerProvider)
                .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
            await tester.pumpAndSettle();
            await tester.ensureVisible(header);
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('history-done')), findsNothing);
            checkWeeklyAnnouncement();
            expect(time, findsOneWidget);
            expect(
              kcal,
              state == 'none' || state == 'future'
                  ? findsNothing
                  : findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          }, skip: goldens && !Platform.isWindows);
        }
      }
    }
  }
}

/// Flutter 3.47.2's captureImage(Element) has no bounds argument and captures
/// the entire nearest repaint boundary (here, including the week's rows).
/// OffsetLayer.toImage accepts bounds in that boundary's local coordinates.
/// Capture at one pixel per logical dp, independent of the fixture's DPR.
Future<ui.Image> _captureHeader(WidgetTester tester, Finder header) async {
  final size = tester.getSize(header);
  final box = tester.renderObject<RenderBox>(header);
  RenderObject boundary = box;
  while (!boundary.isRepaintBoundary) {
    boundary = boundary.parent!;
  }
  expect(boundary.debugNeedsPaint, isFalse);
  final bounds = MatrixUtils.transformRect(
    box.getTransformTo(boundary),
    Offset.zero & size,
  );
  expect(bounds.width, closeTo(size.width, 0.000001));
  expect(bounds.height, closeTo(size.height, 0.000001));
  final layer = boundary.debugLayer! as OffsetLayer;
  final image = (await tester.runAsync(
    () => layer.toImage(bounds, pixelRatio: 1),
  ))!;
  // toImage rounds each logical dimension up to the next whole pixel.
  // Assert BEFORE golden comparison: mixed rows must never enlarge the crop.
  expect(image.width, size.width.ceil());
  expect(image.height, size.height.ceil());
  return image;
}
