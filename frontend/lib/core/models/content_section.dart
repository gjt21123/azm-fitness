/// Editorial sections for Home, Discover, search and topic pages (RFC-0009
/// §B.4, §C.3.4 M6; data-access 1.8.0 "Sections").
///
/// Hand-written decoders, like `free_workout.dart`. Sections are curation:
/// their membership changes without a release, and the client keeps a
/// built-in fallback for an empty or failed read (§C.3.4).
library;

import 'free_workout.dart';

/// `public.section_surface` (append-only).
enum SectionSurface {
  home('home'),
  discover('discover'),
  search('search'),
  topic('topic');

  const SectionSurface(this.wireValue);

  final String wireValue;
}

/// `public.section_layout` (append-only). A value added after this build
/// shipped decodes as [unknown]; such a section is not drawn.
enum SectionLayout {
  banner('banner'),
  carousel('carousel'),
  rows('rows'),
  grid('grid'),
  tiles('tiles'),
  tabs('tabs'),
  card('card'),
  unknown(null);

  const SectionLayout(this.wireValue);

  final String? wireValue;

  static SectionLayout fromWire(Object? value) => SectionLayout.values
      .firstWhere((layout) => layout.wireValue == value, orElse: () => unknown);
}

/// One `content_section_items` row: exactly one target is set (the
/// server's check). An area this build does not know decodes as
/// [WorkoutArea.unknown].
class ContentSectionItem {
  const ContentSectionItem({
    required this.sortOrder,
    this.workoutId,
    this.programId,
    this.workoutArea,
  });

  factory ContentSectionItem.fromJson(Map<String, dynamic> json) =>
      ContentSectionItem(
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
        workoutId: json['workout_id'] as String?,
        programId: json['program_id'] as String?,
        workoutArea: WorkoutArea.fromWire(json['workout_area']),
      );

  final int sortOrder;
  final String? workoutId;
  final String? programId;
  final WorkoutArea? workoutArea;
}

/// One listed `content_sections` row with the title for the reader's locale
/// and its items in `sort_order`.
class ContentSection {
  const ContentSection({
    required this.id,
    required this.key,
    required this.layout,
    required this.sortOrder,
    this.parentSectionId,
    this.title,
    this.subtitle,
    this.items = const <ContentSectionItem>[],
  });

  /// Picks the [locale] translation, else the first one (a section always
  /// carries both locales on the server); sorts the items on the client as
  /// well, on their unique `sort_order`.
  factory ContentSection.fromJson(Map<String, dynamic> json, String locale) {
    final translations = <Map<String, dynamic>>[
      for (final row in (json['translations'] as List<dynamic>?) ?? const [])
        (row as Map).cast<String, dynamic>(),
    ];
    final translation =
        translations.where((row) => row['locale'] == locale).firstOrNull ??
        translations.firstOrNull;
    final items = <ContentSectionItem>[
      for (final row in (json['items'] as List<dynamic>?) ?? const [])
        ContentSectionItem.fromJson((row as Map).cast<String, dynamic>()),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return ContentSection(
      id: json['id']! as String,
      key: json['key']! as String,
      layout: SectionLayout.fromWire(json['layout']),
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      parentSectionId: json['parent_section_id'] as String?,
      title: translation?['title'] as String?,
      subtitle: translation?['subtitle'] as String?,
      items: List<ContentSectionItem>.unmodifiable(items),
    );
  }

  final String id;
  final String key;
  final SectionLayout layout;
  final int sortOrder;
  final String? parentSectionId;
  final String? title;
  final String? subtitle;
  final List<ContentSectionItem> items;
}

/// The sections of one surface as read, in `sort_order`, with lookups by
/// key and by parent. Empty when the read was empty.
class SectionSet {
  SectionSet(Iterable<ContentSection> sections)
    : sections = List<ContentSection>.unmodifiable(
        sections.toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );

  static final SectionSet empty = SectionSet(const <ContentSection>[]);

  final List<ContentSection> sections;

  bool get isEmpty => sections.isEmpty;

  ContentSection? byKey(String key) =>
      sections.where((section) => section.key == key).firstOrNull;

  /// The child sections under a `tabs` parent, in `sort_order`.
  List<ContentSection> childrenOf(ContentSection parent) => <ContentSection>[
    for (final section in sections)
      if (section.parentSectionId == parent.id) section,
  ];
}
