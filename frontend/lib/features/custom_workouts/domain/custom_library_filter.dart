import '../../../core/models/catalog.dart';
import '../../../core/models/custom_workout.dart';

/// The equipment chip that means "no required equipment".
const String customNoEquipment = '';

/// RFC-0008 §D.5 (`p078`): area, difficulty, type and equipment. Several
/// choices within a section match any of them; sections combine with "and"
/// [INFERRED].
class CustomLibraryFilter {
  const CustomLibraryFilter({
    this.areas = const <CustomArea>{},
    this.difficulties = const <ExerciseDifficulty>{},
    this.kinds = const <CustomLibraryKind>{},
    this.equipment = const <String>{},
  });

  final Set<CustomArea> areas;
  final Set<ExerciseDifficulty> difficulties;
  final Set<CustomLibraryKind> kinds;

  /// Equipment codes, or [customNoEquipment].
  final Set<String> equipment;

  bool get isActive =>
      areas.isNotEmpty ||
      difficulties.isNotEmpty ||
      kinds.isNotEmpty ||
      equipment.isNotEmpty;

  CustomLibraryFilter copyWith({
    Set<CustomArea>? areas,
    Set<ExerciseDifficulty>? difficulties,
    Set<CustomLibraryKind>? kinds,
    Set<String>? equipment,
  }) => CustomLibraryFilter(
    areas: areas ?? this.areas,
    difficulties: difficulties ?? this.difficulties,
    kinds: kinds ?? this.kinds,
    equipment: equipment ?? this.equipment,
  );

  bool matches(CustomLibraryEntry entry) {
    if (areas.isNotEmpty && !areas.contains(entry.area)) return false;
    if (difficulties.isNotEmpty &&
        !difficulties.contains(entry.release.difficulty)) {
      return false;
    }
    if (kinds.isNotEmpty && !kinds.contains(entry.kind)) return false;
    if (equipment.isNotEmpty) {
      final codes = <String>{
        for (final item in entry.release.equipment) item.equipment.code,
      };
      final hit = equipment.any(
        (code) => code == customNoEquipment
            ? entry.isEquipmentFree
            : codes.contains(code),
      );
      if (!hit) return false;
    }
    return true;
  }
}

/// Toggles [value] in [set].
Set<T> toggled<T>(Set<T> set, T value) =>
    set.contains(value) ? (<T>{...set}..remove(value)) : <T>{...set, value};

/// The areas with at least one entry, in the tiles' order (§B.4: only areas
/// with entries show a tile).
List<CustomArea> customAreasIn(List<CustomLibraryEntry> library) =>
    <CustomArea>[
      for (final area in CustomArea.values)
        if (library.any((entry) => entry.area == area)) area,
    ];

/// The type chips with at least one entry (§B.4).
List<CustomLibraryKind> customKindsIn(List<CustomLibraryEntry> library) =>
    <CustomLibraryKind>[
      for (final kind in CustomLibraryKind.selectable)
        if (library.any((entry) => entry.kind == kind)) kind,
    ];

/// The equipment codes the library uses, in first-seen order.
List<String> customEquipmentIn(List<CustomLibraryEntry> library) {
  final codes = <String>[];
  for (final entry in library) {
    for (final item in entry.release.equipment) {
      if (!codes.contains(item.equipment.code)) codes.add(item.equipment.code);
    }
  }
  return codes;
}

/// The entries passing [filter] whose `search_text` (the name, summary and
/// search aliases in the active locale) or slug contains [query], both
/// normalised by data-access 1.8.0's rule (RFC-0009 §C.3.6), so a query
/// with diacritics, a hamza form or an alias still matches.
List<CustomLibraryEntry> filterCustomLibrary(
  List<CustomLibraryEntry> library, {
  CustomLibraryFilter filter = const CustomLibraryFilter(),
  String query = '',
}) {
  final needle = normalizeCatalogSearch(query);
  return <CustomLibraryEntry>[
    for (final entry in library)
      if (filter.matches(entry) &&
          (needle.isEmpty ||
              entry.searchText.contains(needle) ||
              normalizeCatalogSearch(entry.slug).contains(needle)))
        entry,
  ];
}

/// «مستحسن»: the ranked entries of [entries], in rank order.
List<CustomLibraryEntry> recommendedCustomEntries(
  List<CustomLibraryEntry> entries,
) => <CustomLibraryEntry>[
  for (final entry in entries)
    if (entry.recommendedRank != null) entry,
]..sort((a, b) => a.recommendedRank!.compareTo(b.recommendedRank!));

/// «الكل»: every entry of [entries], by name in the active locale.
List<CustomLibraryEntry> allCustomEntriesByName(
  List<CustomLibraryEntry> entries,
) => <CustomLibraryEntry>[...entries]
  ..sort((a, b) {
    final byName = normalizeCatalogSearch(a.release.displayName)
        .compareTo(normalizeCatalogSearch(b.release.displayName));
    return byName != 0 ? byName : a.exerciseId.compareTo(b.exerciseId);
  });
