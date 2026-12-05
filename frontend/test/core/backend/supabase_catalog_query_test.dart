import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// `SupabaseBackend` needs a live project for its queries, but the one piece
/// of it that is pure logic — turning a user-typed term into an `ilike` value
/// — is where a mistake is both easy and expensive: an unescaped `%` selects
/// the whole catalog and a stray comma changes the shape of the `or=(…)`
/// group. It is tested here; the query shapes themselves are proven against
/// the development project and recorded in the S12 handoff.
void main() {
  group('search pattern', () {
    test('wraps the term in wildcards and quotes it', () {
      expect(SupabaseBackend.searchPattern('squat'), '"*squat*"');
    });

    test('quoting survives the characters that would end the or() group', () {
      expect(SupabaseBackend.searchPattern('a,b'), '"*a,b*"');
      expect(SupabaseBackend.searchPattern('a)b'), '"*a)b*"');
      expect(SupabaseBackend.searchPattern('a"b'), r'"*a\"b*"');
    });

    test('leaves Arabic text alone', () {
      expect(SupabaseBackend.searchPattern('سكوات'), '"*سكوات*"');
    });
  });

  group('search term normalization', () {
    // The metacharacters are removed here rather than escaped, because
    // PostgREST honours no escape for them: S12 sent `name.ilike."*\%*"` to
    // the development project and it still matched all 30 published releases,
    // exactly as an unescaped `%` did.
    CatalogQuery q(String term) => CatalogQuery(locale: 'en', search: term);

    test('a bare wildcard cannot select the whole catalog', () {
      expect(q('%').normalizedSearch, isNull);
      expect(q('_').normalizedSearch, isNull);
      expect(q('*').normalizedSearch, isNull);
      expect(q('\\').normalizedSearch, isNull);
      expect(q('%').hasSearch, isFalse);
    });

    test('a wildcard inside a real term is dropped, not honoured', () {
      expect(q('push_up').normalizedSearch, 'pushup');
      expect(q('100%').normalizedSearch, '100');
      expect(q('a*b').normalizedSearch, 'ab');
    });

    test('ordinary punctuation is preserved', () {
      expect(q('push-up').normalizedSearch, 'push-up');
      expect(q('a,b').normalizedSearch, 'a,b');
    });
  });

  group('catalog query', () {
    test('a blank term is no search at all', () {
      const query = CatalogQuery(locale: 'ar', search: '   ');
      expect(query.hasSearch, isFalse);
      expect(query.normalizedSearch, isNull);
    });

    test('a term is trimmed before it travels', () {
      const query = CatalogQuery(locale: 'ar', search: '  squat ');
      expect(query.normalizedSearch, 'squat');
      expect(query.hasSearch, isTrue);
    });

    test('only the three real difficulties have a wire value', () {
      expect(ExerciseDifficulty.beginner.wireValue, 'beginner');
      expect(ExerciseDifficulty.unknown.wireValue, isNull);
      expect(ExerciseDifficulty.filterable, hasLength(3));
      expect(
        ExerciseDifficulty.filterable.contains(ExerciseDifficulty.unknown),
        isFalse,
        reason: 'a filter must never send a value the server has no name for',
      );
    });
  });
}
