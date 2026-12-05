import 'dart:convert';
import 'dart:io';

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/core/media/media_disk_cache.dart';
import 'package:azm_app/core/media/media_resolver.dart';
import 'package:azm_app/core/media/media_selection.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/workout/domain/workout_edits.dart';
import 'package:azm_app/features/workout/presentation/exercise_info_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_media_slot_source.dart';
import 'workout_test_harness.dart';

// Read AZM's own published-content inputs, never the reference's exercise text,
// muscles or media bindings. Null media deliberately exercises the local well.
List<ExerciseInfoEntry> dr20Entries(String locale) {
  Map<String, dynamic> read(String path) =>
      jsonDecode(File('../backend/content/$path').readAsStringSync())
          as Map<String, dynamic>;
  final rows = <Map<String, dynamic>>[
    ...(read('exercises/shoulder.v2.json')['entries'] as List)
        .cast<Map<String, dynamic>>(),
    ...(read('exercises/chest.v2.json')['entries'] as List)
        .cast<Map<String, dynamic>>(),
  ];
  return <ExerciseInfoEntry>[
    for (final slug in <String>['arm-circles', 'wall-push-up'])
      for (final row in rows.where((row) => row['slug'] == slug))
        ExerciseInfoEntry(
          exercise: ExerciseReleaseSummary.fromJson(<String, dynamic>{
            'id': row['release_id'],
            'exercise_id': row['exercise_id'],
            'release_number': 1,
            'difficulty': row['difficulty'],
            'exercise': <String, dynamic>{
              'slug': row['slug'],
              'media_key': row['media_key'],
            },
            'translations': <dynamic>[row['translations'][locale]],
            'muscles': <dynamic>[
              for (final muscle
                  in (row['muscles'] as List<dynamic>)
                      .cast<Map<String, dynamic>>())
                <String, dynamic>{
                  'role': muscle['role'],
                  'muscle_group': <String, dynamic>{'code': muscle['code']},
                },
            ],
          }),
          item: const ItemSnapshot(
            sortOrder: 1,
            targetKind: TargetKind.duration,
            targetMin: 30,
            sets: 1,
            restSeconds: 15,
          ),
        ),
  ];
}

CatalogReferenceLabels dr20Labels(String locale) {
  final seed = File('../backend/supabase/seed.sql').readAsStringSync();
  final codes = <String, String>{
    for (final m in RegExp(
      r"\('(30000000-[^']+)', '([^']+)', \d+\)",
    ).allMatches(seed))
      m[1]!: m[2]!,
  };
  return CatalogReferenceLabels(
    muscles: <String, String>{
      for (final m in RegExp(
        r"\('(30000000-[^']+)', '(ar|en)', '([^']+)'\)",
      ).allMatches(seed))
        if (m[2] == locale && codes.containsKey(m[1])) codes[m[1]]!: m[3]!,
    },
    equipment: const <String, String>{},
  );
}

final dr20TargetProvider = StateProvider<int>((ref) => 30);
final dr20ReplacementProvider = StateProvider<bool>((ref) => false);

class Dr20Harness {
  Dr20Harness(this.locale, {bool offline = false, bool missingLabels = false})
    : entries = dr20Entries(locale.languageCode),
      source = FakeMediaSlotSource(<String, List<MediaSlotFile>>{}) {
    source.offline = offline;
    h = WorkoutHarness(
      overrides: <Override>[
        mediaSlotSourceProvider.overrideWithValue(source),
        mediaCacheProvider.overrideWithValue(InMemoryMediaCache()),
        mediaDownloaderProvider.overrideWithValue((url) async {
          downloads++;
          throw StateError('DR20 must not download unbound media');
        }),
        if (missingLabels)
          catalogMuscleOptionsProvider(
            locale.languageCode,
          ).overrideWith((ref) async => throw const SocketException('offline'))
        else
          catalogReferenceLabelsProvider(locale.languageCode)
              .overrideWithValue(dr20Labels(locale.languageCode)),
      ],
    );
    h.container.read(localeControllerProvider.notifier).select(locale);
  }

  final Locale locale;
  final List<ExerciseInfoEntry> entries;
  final FakeMediaSlotSource source;
  late final WorkoutHarness h;
  int downloads = 0;
  int replaces = 0;
  final navigator = GlobalKey<NavigatorState>();

  Future<void> pump(
    WidgetTester tester, {
    double width = 425,
    double height = 920,
    double scale = 1,
    bool noExercise = false,
    bool editing = false,
    bool navigable = true,
    int initialIndex = 0,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(h.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: navigator,
          locale: locale,
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          theme: AzmTheme.light(),
          builder: (context, child) => AzmScriptTheme(
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const Key('dr20-open'),
                  onPressed: () => showExerciseInfoSheet(
                    context,
                    entries: noExercise
                        ? <ExerciseInfoEntry>[
                            ExerciseInfoEntry(
                              exercise: null,
                              item: entries.first.item,
                            ),
                          ]
                        : entries,
                    index: initialIndex,
                    navigable: navigable && !noExercise,
                    editing: !editing
                        ? null
                        : ExerciseInfoEditing(
                            watchEntry: (ref, index) => ExerciseInfoEntry(
                              exercise: ref.watch(dr20ReplacementProvider)
                                  ? entries.last.exercise
                                  : entries[index].exercise,
                              item: effectiveItem(
                                entries[index].item,
                                target: ref.watch(dr20TargetProvider),
                              ),
                            ),
                            rangeOf: (_) =>
                                TargetEditRange.forKind(TargetKind.duration),
                            onTarget: (ref, index, value) =>
                                ref.read(dr20TargetProvider.notifier).state =
                                    value,
                            onReplace: (context, ref, index) async {
                              replaces++;
                              await navigator.currentState!.push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => const Scaffold(
                                    appBar: null,
                                    body: Text('DR20 route'),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  child: const Text('DR20'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'dr20-open');
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }
}
