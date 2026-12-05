import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/media/media_variant.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/reference_option.dart';

/// The locale the data layer filters translation embeds by.
final activeContentLocaleProvider = Provider<String>((ref) {
  final chosen = ref.watch(localeControllerProvider);
  if (chosen != null) return chosen.languageCode;
  return AzmLocales.resolve(
    PlatformDispatcher.instance.locale,
    AzmLocales.supported,
  ).languageCode;
});

enum CatalogLoadStatus { loading, empty, success, error, offline }

class CatalogFilter {
  const CatalogFilter({
    this.search = '',
    this.difficulty,
    this.muscle,
    this.equipment,
  });

  final String search;
  final ExerciseDifficulty? difficulty;
  final String? muscle;
  final String? equipment;

  bool get hasActiveFilters =>
      search.trim().isNotEmpty ||
      difficulty != null ||
      muscle != null ||
      equipment != null;

  CatalogFilter copyWith({
    String? search,
    Object? difficulty = _unset,
    Object? muscle = _unset,
    Object? equipment = _unset,
  }) {
    return CatalogFilter(
      search: search ?? this.search,
      difficulty: identical(difficulty, _unset)
          ? this.difficulty
          : difficulty as ExerciseDifficulty?,
      muscle: identical(muscle, _unset) ? this.muscle : muscle as String?,
      equipment: identical(equipment, _unset)
          ? this.equipment
          : equipment as String?,
    );
  }
}

const Object _unset = Object();

class ExerciseCatalogState {
  const ExerciseCatalogState({
    this.status = CatalogLoadStatus.loading,
    this.releases = const <ExerciseReleaseSummary>[],
    this.hasMore = false,
    this.total = 0,
    this.filter = const CatalogFilter(),
    this.error,
  });

  final CatalogLoadStatus status;

  /// Every row loaded so far for the current filter. Since S12 the server
  /// applies the search and all three filters, so these rows are already the
  /// result: there is no second, client-side narrowing pass, which is what
  /// made S10's paging incomplete beyond the first page.
  final List<ExerciseReleaseSummary> releases;
  final bool hasMore;

  /// Rows matching the current filter on the server, not rows loaded.
  final int total;
  final CatalogFilter filter;
  final Object? error;

  ExerciseCatalogState copyWith({
    CatalogLoadStatus? status,
    List<ExerciseReleaseSummary>? releases,
    bool? hasMore,
    int? total,
    CatalogFilter? filter,
    Object? error = _unset,
  }) {
    return ExerciseCatalogState(
      status: status ?? this.status,
      releases: releases ?? this.releases,
      hasMore: hasMore ?? this.hasMore,
      total: total ?? this.total,
      filter: filter ?? this.filter,
      error: identical(error, _unset) ? this.error : error,
    );
  }
}

class ExerciseCatalogController
    extends AutoDisposeNotifier<ExerciseCatalogState> {
  int _requestId = 0;
  Timer? _searchDebounce;

  @override
  ExerciseCatalogState build() {
    ref.onDispose(() => _searchDebounce?.cancel());
    scheduleMicrotask(() => load());
    return const ExerciseCatalogState();
  }

  /// Search now costs a round trip per change, so keystrokes are coalesced.
  /// The in-flight guard below still protects against an out-of-order
  /// response; the debounce only stops the app from asking at all.
  void setSearch(String value) {
    state = state.copyWith(filter: state.filter.copyWith(search: value));
    _searchDebounce?.cancel();
    _searchDebounce = Timer(AppConfig.searchDebounce, load);
  }

  void setDifficulty(ExerciseDifficulty? value) {
    state = state.copyWith(filter: state.filter.copyWith(difficulty: value));
    load();
  }

  void setMuscle(String? value) {
    state = state.copyWith(filter: state.filter.copyWith(muscle: value));
    load();
  }

  void setEquipment(String? value) {
    state = state.copyWith(filter: state.filter.copyWith(equipment: value));
    load();
  }

  void clearFilters() {
    _searchDebounce?.cancel();
    state = state.copyWith(filter: const CatalogFilter());
    load();
  }

  Future<void> refresh() {
    _searchDebounce?.cancel();
    return load();
  }

  Future<void> load({bool loadMore = false}) async {
    final requestId = ++_requestId;
    final previous = state;
    if (loadMore && !previous.hasMore) return;
    final offset = loadMore ? previous.releases.length : 0;

    state = previous.copyWith(status: CatalogLoadStatus.loading, error: null);

    try {
      final page = await ref
          .read(backendProvider)
          .fetchExerciseReleases(
            CatalogQuery(
              locale: ref.read(activeContentLocaleProvider),
              search: previous.filter.search,
              difficulty: previous.filter.difficulty,
              muscleCode: previous.filter.muscle,
              equipmentCode: previous.filter.equipment,
              offset: offset,
              limit: AppConfig.catalogPageSize,
            ),
          );
      if (requestId != _requestId) return;

      final releases = loadMore
          ? <ExerciseReleaseSummary>[...previous.releases, ...page.releases]
          : page.releases;
      state = ExerciseCatalogState(
        status: releases.isEmpty
            ? CatalogLoadStatus.empty
            : CatalogLoadStatus.success,
        releases: releases,
        // `hasMore` is the server's answer for this page. Recomputed against
        // the accumulated rows so a load-more that returns the tail is final.
        hasMore: releases.length < page.total,
        total: page.total,
        filter: previous.filter,
      );
    } catch (error) {
      if (requestId != _requestId) return;
      final isOffline =
          error is AzmFailure &&
          error.kind == AzmErrorKind.network &&
          previous.releases.isNotEmpty;
      state = previous.copyWith(
        status: isOffline ? CatalogLoadStatus.offline : CatalogLoadStatus.error,
        error: error,
      );
    }
  }

  Future<void> loadMore() => load(loadMore: true);
}

final exerciseCatalogControllerProvider =
    NotifierProvider.autoDispose<
      ExerciseCatalogController,
      ExerciseCatalogState
    >(ExerciseCatalogController.new);

/// The detail route reads one release by id rather than relying on the
/// currently loaded catalog page.
final exerciseReleaseProvider = FutureProvider.autoDispose
    .family<ExerciseReleaseSummary?, String>((ref, id) async {
      final backend = ref.watch(backendProvider);
      return backend.fetchExerciseRelease(
        locale: ref.watch(activeContentLocaleProvider),
        exerciseReleaseId: id,
      );
    });

/// D-028 (SF2b, DEF-08): the published workouts containing one exercise
/// release, for the detail's "workouts with this exercise" action. Online
/// only, like the detail itself.
final workoutsWithExerciseProvider = FutureProvider.autoDispose
    .family<List<ExerciseWorkoutView>, String>((ref, exerciseReleaseId) {
      return ref
          .watch(backendProvider)
          .fetchWorkoutsWithExercise(
            locale: ref.watch(activeContentLocaleProvider),
            exerciseReleaseId: exerciseReleaseId,
          );
    });

/// The viewer's model variant for slotted media (RFC-0009 §F; RFC-0001 §E
/// keeps the preference on the device). MEDIA1 (CL1a-F03, D-061 Q-5): the
/// Workout-settings choice, else the onboarding gender, else `female`.
final exerciseModelVariantProvider = Provider<ModelVariant>(
  (ref) => ref.watch(mediaModelVariantProvider),
);

/// The still image the detail shows for [release] (RFC-0009 §F): an
/// approved slot for the viewer's variant, then the `neutral` slot, then
/// the release's placeholder. A slot read that fails or is still loading
/// shows the placeholder, so media never block the detail.
final exerciseImageProvider = Provider.autoDispose
    .family<ExerciseMedia?, ExerciseReleaseSummary>((ref, release) {
      final slots = ref
          .watch(exerciseMediaSlotsProvider(release.exerciseId))
          .maybeWhen(
            data: (rows) => rows,
            orElse: () => const <ExerciseMediaSlot>[],
          );
      return resolveExerciseImage(
        release,
        slots: slots,
        variant: ref.watch(exerciseModelVariantProvider),
      );
    });

/// The approved media slots of one stable exercise (data-access 1.8.0).
final exerciseMediaSlotsProvider = FutureProvider.autoDispose
    .family<List<ExerciseMediaSlot>, String>((ref, exerciseId) {
      return ref
          .watch(backendProvider)
          .fetchExerciseMediaSlots(exerciseId: exerciseId);
    });

final exerciseMediaUrlProvider = FutureProvider.autoDispose
    .family<String?, MediaAsset>((ref, asset) {
      return ref.watch(backendProvider).resolveMediaUrl(asset);
    });

/// The muscle and equipment filter options and their labels.
///
/// They come from the reference tables, not from the rows of the current page:
/// once the server applies the filters, the current page no longer contains
/// the values being filtered away, so deriving the chips from it would make
/// every filter a one-way door (`data-access.v1.md` 1.0.3, "Filters").
final catalogMuscleOptionsProvider = FutureProvider.autoDispose
    .family<List<MuscleGroupOption>, String>((ref, locale) {
      return ref.watch(backendProvider).fetchMuscleGroups(locale: locale);
    });

final catalogEquipmentOptionsProvider = FutureProvider.autoDispose
    .family<List<EquipmentOption>, String>((ref, locale) {
      return ref.watch(backendProvider).fetchEquipment(locale: locale);
    });

/// Code -> localized name for the muscle groups and equipment a card or a
/// detail screen has to label.
///
/// Until S12 these labels were a four-entry `switch` in the widget, which
/// rendered a localized "Other" for 7 of the 11 muscle groups and for all 8
/// equipment codes the real catalog uses. They are reference data with their
/// own translations, so they are read, not hard-coded.
class CatalogReferenceLabels {
  const CatalogReferenceLabels({
    required this.muscles,
    required this.equipment,
  });

  final Map<String, String> muscles;
  final Map<String, String> equipment;

  /// Shown where no label for any of the codes has ever loaded: neutral,
  /// language-free, and never the raw code (DEF-12).
  static const String placeholder = '—';

  /// The localized names of [codes] joined with " · ". A code with no
  /// loaded label is left out rather than printed raw — a code is data, not
  /// copy — and when none resolves the result is [placeholder].
  String muscleNames(Iterable<String> codes) => _join(codes, muscles);

  String equipmentNames(Iterable<String> codes) => _join(codes, equipment);

  static String _join(Iterable<String> codes, Map<String, String> labels) {
    final names = <String>[for (final code in codes) ?labels[code]];
    return names.isEmpty ? placeholder : names.join(' · ');
  }
}

/// The last labels that loaded, per locale, for the life of the app.
///
/// DEF-12: the option providers are `autoDispose`, so a screen opened while
/// offline (or after a failed refresh) used to read an empty list and print
/// raw codes such as `quadriceps`. Reference labels change only with a
/// content release, so the last good translation is the right thing to
/// show until a refresh succeeds.
class _ReferenceLabelCache {
  final Map<String, Map<String, String>> muscles =
      <String, Map<String, String>>{};
  final Map<String, Map<String, String>> equipment =
      <String, Map<String, String>>{};
}

final _referenceLabelCacheProvider = Provider<_ReferenceLabelCache>(
  (ref) => _ReferenceLabelCache(),
);

final catalogReferenceLabelsProvider = Provider.autoDispose
    .family<CatalogReferenceLabels, String>((ref, locale) {
      final cache = ref.watch(_referenceLabelCacheProvider);
      final muscles = ref
          .watch(catalogMuscleOptionsProvider(locale))
          .valueOrNull;
      final equipment = ref
          .watch(catalogEquipmentOptionsProvider(locale))
          .valueOrNull;
      if (muscles != null && muscles.isNotEmpty) {
        cache.muscles[locale] = <String, String>{
          for (final option in muscles) option.code: option.name,
        };
      }
      if (equipment != null && equipment.isNotEmpty) {
        cache.equipment[locale] = <String, String>{
          for (final option in equipment) option.code: option.name,
        };
      }
      return CatalogReferenceLabels(
        muscles: cache.muscles[locale] ?? const <String, String>{},
        equipment: cache.equipment[locale] ?? const <String, String>{},
      );
    });
