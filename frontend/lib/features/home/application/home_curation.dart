import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/content_section.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/models/program_listing.dart';
import '../../auth/application/session_controller.dart';
import '../../catalog/application/exercise_catalog_controller.dart'
    show activeContentLocaleProvider;
import '../../catalog/presentation/free_workout_screens.dart'
    show freeWorkoutListingsProvider;
import '../../paywall/application/premium_providers.dart';
import '../../profile/application/device_profile.dart';
import '../../programs/application/personal_plan.dart';
import '../../programs/application/program_catalog.dart';
import '../../programs/application/program_controller.dart' show todayProvider;

// ---------------------------------------------------------------------------
// PI2a (RFC-0009 §B.4, §C.3.2, §C.3.4; data-access 1.8.0 "Sections" and
// "Topics"; CNT5d-F07): Home's curated sections over `content_sections`.
// One resolver serves every layout; the "More" lists, the topic pages and
// the chip pages read through the same entries.
// ---------------------------------------------------------------------------

/// The section keys Home draws (CNT6's import, `content-sections.v1.json`).
abstract final class HomeSectionKeys {
  static const String recommended = 'home-recommended';
  static const String justForYou = 'home-just-for-you';
  static const String stretchWarmUp = 'home-stretch-warm-up';
  static const String popularGoals = 'home-popular-goals';

  /// Discover's sections Home also reads: the launch promo's workout and
  /// the "With equipment" chip's list.
  static const String discoverFeatured = 'discover-featured';
  static const String discoverWithEquipment = 'discover-with-equipment';

  /// A topic page: `topic-<topic with dashes>` (`topic-fat-burn`).
  static String topic(WorkoutTopic topic) =>
      'topic-${topic.wireValue.replaceAll('_', '-')}';
}

/// One visible item of a curated section: a listed free workout or a listed
/// programme (a `workout_area` item is a tab, not an entry).
class CuratedEntry {
  const CuratedEntry.workout(FreeWorkoutListing this.workout) : program = null;

  const CuratedEntry.program(ProgramListing this.program) : workout = null;

  final FreeWorkoutListing? workout;
  final ProgramListing? program;

  /// A stable id for keys: the workout's slug or the programme's id.
  String get id => workout?.slug ?? program!.slug ?? program!.programId;
}

/// What a section's items may point at, as the client has read them: the
/// listed free workouts (by workout id) and the listed, unmarked programmes
/// (by programme id). A workout or programme absent here is not listed and
/// is hidden (data-access 1.8.0).
class CuratedCatalog {
  CuratedCatalog({
    required Iterable<FreeWorkoutListing> workouts,
    required Iterable<ProgramListing> programs,
  }) : workouts = List<FreeWorkoutListing>.unmodifiable(workouts),
       _workouts = <String, FreeWorkoutListing>{
         for (final workout in workouts) workout.workoutId: workout,
       },
       _programs = <String, ProgramListing>{
         for (final program in programs) program.programId: program,
       };

  static final CuratedCatalog empty = CuratedCatalog(
    workouts: const <FreeWorkoutListing>[],
    programs: const <ProgramListing>[],
  );

  /// Every listed workout in the contract's order (topic fallbacks).
  final List<FreeWorkoutListing> workouts;
  final Map<String, FreeWorkoutListing> _workouts;
  final Map<String, ProgramListing> _programs;

  /// The visible entries of [section], in `sort_order`; an item whose
  /// target is not listed is skipped, a workout listed twice shows once.
  List<CuratedEntry> entriesOf(ContentSection section) {
    final seen = <String>{};
    final entries = <CuratedEntry>[];
    for (final item in section.items) {
      final workout = item.workoutId == null ? null : _workouts[item.workoutId];
      final program = item.programId == null ? null : _programs[item.programId];
      if (workout != null && seen.add('w:${workout.workoutId}')) {
        entries.add(CuratedEntry.workout(workout));
      } else if (program != null && seen.add('p:${program.programId}')) {
        entries.add(CuratedEntry.program(program));
      }
    }
    return List<CuratedEntry>.unmodifiable(entries);
  }

  /// The listed workouts that carry [topic], in the contract's order.
  List<CuratedEntry> withTopic(WorkoutTopic topic) => <CuratedEntry>[
    for (final workout in workouts)
      if (workout.topics.contains(topic)) CuratedEntry.workout(workout),
  ];
}

/// A section ready to draw: its entries, or for a `tabs` parent the child
/// sections that have entries (CNT5d-F07: a tabs parent carries no items
/// itself, so it is shown while one child has a visible entry).
class CuratedSection {
  const CuratedSection({
    required this.section,
    this.entries = const <CuratedEntry>[],
    this.tabs = const <CuratedSection>[],
  });

  final ContentSection section;
  final List<CuratedEntry> entries;
  final List<CuratedSection> tabs;

  String get key => section.key;
}

/// Resolves the section [key] of [sections], or null when it is absent, of
/// an unknown layout or has nothing visible (RFC-0009 §C.3.4: "a section
/// whose items are all unlisted is hidden"). A `tabs` parent is judged by
/// its children, never by its own (empty) item list (CNT5d-F07); its area
/// items (Home's body-focus tabs) are Home's own widget, not resolved here.
CuratedSection? resolveCuratedSection(
  SectionSet sections,
  String key,
  CuratedCatalog catalog,
) {
  final section = sections.byKey(key);
  if (section == null || section.layout == SectionLayout.unknown) return null;
  if (section.layout == SectionLayout.tabs) {
    final tabs = <CuratedSection>[
      for (final child in sections.childrenOf(section))
        if (child.layout != SectionLayout.unknown &&
            child.layout != SectionLayout.tabs)
          CuratedSection(section: child, entries: catalog.entriesOf(child)),
    ].where((tab) => tab.entries.isNotEmpty).toList(growable: false);
    return tabs.isEmpty ? null : CuratedSection(section: section, tabs: tabs);
  }
  final entries = catalog.entriesOf(section);
  return entries.isEmpty
      ? null
      : CuratedSection(section: section, entries: entries);
}

/// The listed sections of [surface]. Home reuses CL1b's read; an error or
/// an empty read gives [SectionSet.empty] (the built-in fallback, §C.3.4).
final curatedSectionsProvider = FutureProvider.autoDispose
    .family<SectionSet, SectionSurface>((ref, surface) async {
      if (surface == SectionSurface.home) {
        return ref.watch(homeSectionsProvider.future);
      }
      try {
        return SectionSet(
          await ref
              .watch(backendProvider)
              .fetchContentSections(
                surface: surface,
                locale: ref.watch(activeContentLocaleProvider),
              ),
        );
      } on AzmFailure {
        return SectionSet.empty;
      }
    });

/// The listed workouts and programmes the sections point at. The free
/// listing hides Premium rows while Premium surfaces show (RP2-D05, the
/// search rule); with free access (D-044) every row shows. A failed read
/// is the caller's error state (a "More" page) or hides the sections (Home).
final curatedCatalogProvider = FutureProvider.autoDispose<CuratedCatalog>((
  ref,
) async {
  final locale = ref.watch(activeContentLocaleProvider);
  final premiumVisible = ref.watch(premiumSurfacesVisibleProvider);
  final workouts = await ref.watch(freeWorkoutListingsProvider(locale).future);
  final programs = await ref.watch(programListingsProvider.future);
  return CuratedCatalog(
    workouts: <FreeWorkoutListing>[
      for (final workout in workouts)
        if (!(premiumVisible && workout.isPremium)) workout,
    ],
    programs: programs,
  );
});

/// Home's sections resolved for drawing; empty while either read is
/// loading or failed, so Home keeps its built-in order (§C.3.4).
final homeCuratedSectionsProvider = Provider.autoDispose<HomeCuration>((ref) {
  final sections =
      ref.watch(curatedSectionsProvider(SectionSurface.home)).valueOrNull ??
      SectionSet.empty;
  final catalog =
      ref.watch(curatedCatalogProvider).valueOrNull ?? CuratedCatalog.empty;
  CuratedSection? resolve(String key) =>
      resolveCuratedSection(sections, key, catalog);
  return HomeCuration(
    recommended: resolve(HomeSectionKeys.recommended),
    justForYou: resolve(HomeSectionKeys.justForYou),
    stretchWarmUp: resolve(HomeSectionKeys.stretchWarmUp),
    popularGoals: resolve(HomeSectionKeys.popularGoals),
  );
});

/// Home's four curated sections; each is null when hidden.
class HomeCuration {
  const HomeCuration({
    this.recommended,
    this.justForYou,
    this.stretchWarmUp,
    this.popularGoals,
  });

  final CuratedSection? recommended;
  final CuratedSection? justForYou;
  final CuratedSection? stretchWarmUp;
  final CuratedSection? popularGoals;
}

// ---------------------------------------------------------------------------
// "More" lists, topic pages and chip pages (p076, p081–p083)
// ---------------------------------------------------------------------------

/// What a list page shows: the section [key] of [surface]; when that
/// section is absent or empty and [topic] is set, the listed workouts with
/// that topic (RFC-0009 §B.4 "Topic": the topic listings).
typedef CuratedListQuery = ({
  SectionSurface surface,
  String key,
  WorkoutTopic? topic,
});

/// The entries of a list page. A failed catalog read is the page's error
/// state with a retry; an absent section without a topic is its empty
/// state.
final curatedListProvider = FutureProvider.autoDispose
    .family<List<CuratedEntry>, CuratedListQuery>((ref, query) async {
      final sections = await ref.watch(
        curatedSectionsProvider(query.surface).future,
      );
      final catalog = await ref.watch(curatedCatalogProvider.future);
      final section = sections.byKey(query.key);
      final entries = section == null
          ? const <CuratedEntry>[]
          : catalog.entriesOf(section);
      if (entries.isNotEmpty || query.topic == null) return entries;
      return catalog.withTopic(query.topic!);
    });

// ---------------------------------------------------------------------------
// The quick chips (p003, p004, p065; RFC-0009 §B.4; CNT5d-D06: not stored)
// ---------------------------------------------------------------------------

/// One quick chip under body focus. Built in: CNT5d-D06 stores no chips.
enum HomeChip {
  recent,
  intermediate,
  fatBurn,
  beginner,
  withEquipment,
  keepFit,
  advanced;

  /// The two rows of `p004`, in the reference's order.
  static const List<List<HomeChip>> rows = <List<HomeChip>>[
    <HomeChip>[recent, intermediate, fatBurn, beginner],
    <HomeChip>[withEquipment, keepFit, advanced],
  ];

  /// The level a level chip filters by, else null.
  ExerciseDifficulty? get level => switch (this) {
    beginner => ExerciseDifficulty.beginner,
    intermediate => ExerciseDifficulty.intermediate,
    advanced => ExerciseDifficulty.advanced,
    _ => null,
  };

  /// The topic page a topic chip opens, else null.
  WorkoutTopic? get topic => switch (this) {
    fatBurn => WorkoutTopic.fatBurn,
    keepFit => WorkoutTopic.keepFit,
    _ => null,
  };

  /// The list a topic or equipment chip opens: the topic section (surface
  /// `topic`) with the topic listings as fallback, or Discover's "With
  /// equipment" collection (§C.3.2 derives the tag from item equipment the
  /// listing read does not carry, so the curated list is the source).
  CuratedListQuery? get listQuery => switch (this) {
    withEquipment => (
      surface: SectionSurface.discover,
      key: HomeSectionKeys.discoverWithEquipment,
      topic: null,
    ),
    _ when topic != null => (
      surface: SectionSurface.topic,
      key: HomeSectionKeys.topic(topic!),
      topic: topic,
    ),
    _ => null,
  };
}

// ---------------------------------------------------------------------------
// "Customised for you" on Home (ONB2-F05)
// ---------------------------------------------------------------------------

/// Home's first carousel card through onboarding's own path (ONB2-F05):
/// `recommendPersonalPlan` over the same `fetchProgramListingRows` read
/// that onboarding's suggestion uses, so both surfaces name the same plan.
/// A matched template is read through the 1.10.0 lookup by its pair; the
/// Q-8 challenge comes from the catalog. A failed read falls back to
/// CL1b's pick, so the card never blocks the carousel.
final homeForYouPickProvider = FutureProvider.autoDispose<ForYouPick?>((
  ref,
) async {
  final backend = ref.watch(backendProvider);
  final locale = ref.watch(activeContentLocaleProvider);
  final profile = ref.watch(
    sessionControllerProvider.select((session) => session.profile),
  );
  final answers = ref.watch(deviceProfileControllerProvider);
  final year = ref.watch(todayProvider).year;
  try {
    final rows = await backend.fetchProgramListingRows();
    final match = recommendPersonalPlan(
      profile: profile,
      answers: answers,
      listings: <PersonalPlanListing>[
        for (final row in rows)
          if (row.publishedReleaseId != null)
            PersonalPlanListing.fromJson(row.toJson()),
      ],
      currentYear: year,
    );
    if (match == null) return await ref.watch(forYouPickProvider.future);
    final listing = match.listing;
    if (match.isPersonalised) {
      final hit = await backend.fetchPersonalPlanListing(
        locale: locale,
        level: listing.personalLevel!.name,
        focus: listing.personalFocus!.wireValue,
      );
      if (hit != null) return ForYouPick(listing: hit, personalised: true);
    } else {
      final catalog = await ref.watch(programListingsProvider.future);
      for (final entry in catalog) {
        if (entry.programId == listing.programId) {
          return ForYouPick(listing: entry, personalised: false);
        }
      }
    }
  } on AzmFailure {
    // CL1b's lookup below still gives the card.
  }
  return ref.watch(forYouPickProvider.future);
});

// ---------------------------------------------------------------------------
// The launch promo (1.8.0 `p001`)
// ---------------------------------------------------------------------------

/// The workout the launch promo offers: the first visible workout of
/// Discover's featured section (`discover-featured`). Null when the section
/// is absent or empty, or a read failed: no promo then.
final launchPromoEntryProvider = FutureProvider.autoDispose<CuratedEntry?>((
  ref,
) async {
  final sections = await ref.watch(
    curatedSectionsProvider(SectionSurface.discover).future,
  );
  final section = sections.byKey(HomeSectionKeys.discoverFeatured);
  if (section == null) return null;
  try {
    final catalog = await ref.watch(curatedCatalogProvider.future);
    return catalog
        .entriesOf(section)
        .where((entry) => entry.workout != null)
        .firstOrNull;
  } on AzmFailure {
    return null;
  }
});
