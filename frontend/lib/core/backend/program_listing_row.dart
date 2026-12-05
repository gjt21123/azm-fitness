/// One listed `program_listings` row with the release a client opens
/// (data-access 1.8.0 M5, 1.10.0 markers): the programme, its family and
/// level, the personal-plan markers (both null on a challenge-list row), and
/// the id of the programme's published release, null when none is
/// published. Enum values stay wire strings, so a value added after this
/// build reaches the caller unchanged and its own decoder decides.
class ProgramListingRow {
  const ProgramListingRow({
    required this.programId,
    required this.familyKey,
    required this.level,
    this.personalLevel,
    this.personalFocus,
    this.publishedReleaseId,
  });

  factory ProgramListingRow.fromJson(Map<String, dynamic> json) {
    final program = json['program'];
    final releases = program is Map<String, dynamic>
        ? program['releases']
        : null;
    String? releaseId;
    if (releases is List) {
      for (final release in releases) {
        if (release is Map<String, dynamic> &&
            release['status'] == 'published' &&
            release['id'] is String) {
          releaseId = release['id'] as String;
          break;
        }
      }
    }
    return ProgramListingRow(
      programId: json['program_id']! as String,
      familyKey: json['family_key']! as String,
      level: json['level'] as String? ?? '',
      personalLevel: json['personal_level'] as String?,
      personalFocus: json['personal_focus'] as String?,
      publishedReleaseId: releaseId,
    );
  }

  final String programId;
  final String familyKey;
  final String level;
  final String? personalLevel;
  final String? personalFocus;
  final String? publishedReleaseId;

  /// The row's own columns, in the shape of the PostgREST answer.
  Map<String, Object?> toJson() => <String, Object?>{
    'program_id': programId,
    'family_key': familyKey,
    'level': level,
    'personal_level': personalLevel,
    'personal_focus': personalFocus,
  };
}
