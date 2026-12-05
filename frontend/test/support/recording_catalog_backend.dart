import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';

/// A [MockBackend] whose catalog serves a synthetic list larger than one page
/// and records every [CatalogQuery] it was asked for.
///
/// The two contract fixtures fit in one page, so they cannot show whether the
/// second page is requested with the right offset, whether the filters travel
/// with it, or whether the appended rows duplicate the first page. That is
/// exactly the behaviour gap S10-01 left open, so it gets a backend that can
/// prove it without a live project.
class RecordingCatalogBackend extends MockBackend {
  RecordingCatalogBackend({required int rows, super.latency})
    : _rows = List<ExerciseReleaseSummary>.generate(
        rows,
        (index) => _release(index),
        growable: false,
      );

  final List<ExerciseReleaseSummary> _rows;
  final List<CatalogQuery> queries = <CatalogQuery>[];

  static ExerciseReleaseSummary _release(int index) {
    final number = (index + 1).toString().padLeft(2, '0');
    return ExerciseReleaseSummary(
      id: 'e0000000-0000-4000-8000-0000000000$number',
      exerciseId: 'a0000000-0000-4000-8000-0000000000$number',
      releaseNumber: 1,
      difficulty: index.isEven
          ? ExerciseDifficulty.beginner
          : ExerciseDifficulty.advanced,
      exercise: SlugRef(slug: 'exercise-$number'),
      translations: <ExerciseTranslation>[
        ExerciseTranslation(name: 'Exercise $number'),
      ],
      muscles: <ExerciseMuscle>[
        ExerciseMuscle(
          role: MuscleRole.primary,
          muscleGroup: CodeRef(code: index.isEven ? 'chest' : 'glutes'),
        ),
      ],
    );
  }

  @override
  Future<CatalogPage> fetchExerciseReleases(CatalogQuery query) async {
    queries.add(query);
    // Reuses the real mock for latency, the failure gate and the page-size
    // check, then answers from the synthetic list.
    await super.fetchExerciseReleases(
      CatalogQuery(locale: query.locale, limit: query.limit),
    );

    final matches = _rows
        .where(
          (release) =>
              (query.difficulty == null ||
                  release.difficulty == query.difficulty) &&
              (query.muscleCode == null ||
                  release.muscles.any(
                    (m) => m.muscleGroup.code == query.muscleCode,
                  )) &&
              (query.normalizedSearch == null ||
                  release.displayName.toLowerCase().contains(
                    query.normalizedSearch!.toLowerCase(),
                  )),
        )
        .toList(growable: false);

    if (query.offset >= matches.length) {
      return CatalogPage(
        releases: const <ExerciseReleaseSummary>[],
        total: matches.length,
        hasMore: false,
      );
    }
    final end = (query.offset + query.limit) > matches.length
        ? matches.length
        : query.offset + query.limit;
    final page = matches.sublist(query.offset, end);
    return CatalogPage(
      releases: page,
      total: matches.length,
      hasMore: query.offset + page.length < matches.length,
    );
  }
}
