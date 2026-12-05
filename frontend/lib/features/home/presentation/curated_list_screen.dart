import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../catalog/application/discover_sections.dart';
import '../../catalog/application/exercise_catalog_controller.dart'
    show activeContentLocaleProvider;
import '../../catalog/presentation/free_workout_screens.dart'
    show freeWorkoutListingsProvider;
import '../../programs/application/program_catalog.dart'
    show programListingsProvider;
import '../../catalog/presentation/discover_screen.dart'
    show discoverGlyph, discoverMediaFigure;
import '../../catalog/presentation/exercise_screens.dart' show difficultyLabel;
import '../../programs/presentation/program_screens.dart'
    show programDetailLocation, programFactsLine;
import '../../search/presentation/search_screen.dart'
    show SearchResultRow, searchWorkoutMeta;
import '../application/home_curation.dart';

/// Opens [entry]: a workout's preview or a programme's page.
void openCuratedEntry(BuildContext context, CuratedEntry entry) {
  final workout = entry.workout;
  if (workout != null) {
    context.push(
      AzmRoutes.freeWorkoutPreviewLocation(workout.workoutReleaseId),
    );
  } else {
    context.push(programDetailLocation(entry.program!.release.id));
  }
}

/// The entry's title in the reader's locale (the reads filter by locale).
String curatedEntryTitle(AppL10n l10n, CuratedEntry entry) {
  final workout = entry.workout;
  if (workout != null) return workout.title;
  final translations = entry.program!.release.translations;
  return translations.isEmpty
      ? l10n.screenProgramDetail
      : translations.first.title;
}

/// The glyph in an entry's image well (AZM's own; the reference's photos
/// are brand assets, D-043).
IconData curatedEntryGlyph(CuratedEntry entry) {
  final workout = entry.workout;
  if (workout == null) return Icons.calendar_month_outlined;
  return discoverGlyph(focus: workout.focus, area: DiscoverArea.of(workout));
}

/// DR2: the area figure of a workout entry in its light slot; a programme
/// keeps its glyph.
AzmMediaFigure curatedEntryFigure(CuratedEntry entry) {
  final workout = entry.workout;
  if (workout == null) return AzmMediaFigure.icon(curatedEntryGlyph(entry));
  return discoverMediaFigure(
    focus: workout.focus,
    area: DiscoverArea.of(workout),
  );
}

/// DR2: the entry's row image for MEDIA1's resolver (RFC-0011 §C.5).
AzmMediaKey curatedEntryMediaKey(CuratedEntry entry) {
  final workout = entry.workout;
  if (workout != null) return AzmMediaKey.workout(workout.workoutReleaseId);
  return AzmMediaKey.program(
    entry.program!.release.id,
    role: AzmMediaRole.rowImage,
  );
}

/// `p005`/`p084`: "N min · level" under a Home row.
String curatedEntryLevelMeta(AppL10n l10n, CuratedEntry entry) {
  final workout = entry.workout;
  if (workout == null) return programFactsLine(l10n, entry.program!.release);
  return l10n.freeWorkoutRowMeta(
    workout.minutes,
    difficultyLabel(l10n, workout.difficulty),
  );
}

/// Pushes a list page (`p076`, `p081`, `p083`) for [query] under [title].
Future<void> openCuratedList(
  BuildContext context, {
  required String title,
  required CuratedListQuery query,
  String keyName = 'curated-list',
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        CuratedListScreen(key: Key(keyName), title: title, query: query),
  ),
);

/// PI2a: a "More" list, a topic page or a chip page (1.8.0 `p076`, `p081`,
/// `p082`, `p083`; dumps `ui/p076`, `ui/p081`, dp = px × 160 / 476): the
/// back arrow and the title, then one grey row per entry (radius 12, the
/// image well at the start, the title and "N min · N exercises", or the
/// programme's facts). Loading, error with retry, empty and success.
class CuratedListScreen extends ConsumerWidget {
  const CuratedListScreen({
    required this.title,
    required this.query,
    super.key,
  });

  final String title;
  final CuratedListQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final entries = ref.watch(curatedListProvider(query));
    return Scaffold(
      backgroundColor: context.azmSurfaces.card,
      appBar: AppBar(
        backgroundColor: context.azmSurfaces.card,
        title: Text(title),
      ),
      body: entries.when(
        loading: () => const Center(
          key: Key('curated-list-loading'),
          child: CircularProgressIndicator(),
        ),
        error: (error, _) {
          final failure = error is AzmFailure
              ? error
              : const AzmFailure(kind: AzmErrorKind.unknown);
          return AzmStateView(
            key: const Key('curated-list-error'),
            icon: failure.kind == AzmErrorKind.network
                ? Icons.cloud_off_outlined
                : Icons.error_outline,
            title: failure.kind == AzmErrorKind.network
                ? l10n.stateOffline
                : l10n.error_kind_unknown,
            message: failure.localizedMessage(l10n),
            primaryActionLabel: l10n.actionRetry,
            onPrimaryAction: () {
              // The cached reads behind the catalog, not only the catalog.
              ref.invalidate(
                freeWorkoutListingsProvider(
                  ref.read(activeContentLocaleProvider),
                ),
              );
              ref.invalidate(programListingsProvider);
              ref.invalidate(curatedSectionsProvider(query.surface));
            },
          );
        },
        data: (rows) => rows.isEmpty
            ? AzmStateView(
                key: const Key('curated-list-empty'),
                icon: Icons.inbox_outlined,
                title: l10n.stateEmpty,
                message: l10n.pi2ListEmpty,
              )
            : ListView(
                key: const Key('curated-list-rows'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: <Widget>[
                  for (final entry in rows)
                    SearchResultRow(
                      key: Key('curated-row-${entry.id}'),
                      title: curatedEntryTitle(l10n, entry),
                      meta: entry.workout == null
                          ? programFactsLine(l10n, entry.program!.release)
                          : searchWorkoutMeta(l10n, entry.workout!),
                      icon: curatedEntryGlyph(entry),
                      figure: curatedEntryFigure(entry),
                      mediaKey: curatedEntryMediaKey(entry),
                      onTap: () => openCuratedEntry(context, entry),
                    ),
                ],
              ),
      ),
    );
  }
}
