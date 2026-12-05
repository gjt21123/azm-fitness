import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/features/privacy/data/data_export_assembly.dart';
import 'package:flutter_test/flutter_test.dart';

/// SB3d: data-export 1.1.0 "Assembly": the first call's envelope and
/// sections, each later page's `workout_sessions` appended, `page` dropped.
void main() {
  Map<String, Object?> session(String id) => <String, Object?>{'id': id};

  DataExportPage page(List<String> ids, String? next, {bool first = false}) =>
      DataExportPage.fromJson(<String, Object?>{
        'format': 'azm-data-export',
        'format_version': 1,
        'generated_at': first ? '2026-10-22T20:15:03+00:00' : 'later',
        'user_id': 'u-1',
        'locale': 'ar',
        if (first) 'account': <String, Object?>{'id': 'u-1'},
        'workout_sessions': <Object?>[for (final id in ids) session(id)],
        if (first) 'export_requests': <Object?>[],
        'page': <String, Object?>{
          'sections': first ? dataExportSections : <String>['workout_sessions'],
          'session_page_size': 100,
          'after_session_id': null,
          'next_after_session_id': next,
        },
      });

  test('a page drops `page` and reads the cursor', () {
    final first = page(<String>['s-1'], 's-1', first: true);
    expect(first.body.containsKey('page'), isFalse);
    expect(first.nextAfterSessionId, 's-1');
    expect(first.sessions, hasLength(1));
    expect(
      DataExportPage.fromJson(const <String, Object?>{'format': 'x'}).sessions,
      isEmpty,
    );
  });

  test('pages join in order under the first envelope', () {
    final assembly = DataExportAssembly(
      page(<String>['s-1', 's-2'], 's-2', first: true),
    );
    expect(assembly.complete, isFalse);
    expect(assembly.build, throwsStateError);
    assembly.add(page(<String>['s-3', 's-4'], 's-4'));
    expect(assembly.sessionCount, 4);
    assembly.add(page(<String>['s-5'], null));
    expect(assembly.complete, isTrue);
    expect(() => assembly.add(page(<String>[], null)), throwsStateError);

    final file = assembly.build();
    expect(file['generated_at'], '2026-10-22T20:15:03+00:00');
    expect(file.keys.toList(), <String>[
      'format',
      'format_version',
      'generated_at',
      'user_id',
      'locale',
      'account',
      'workout_sessions',
      'export_requests',
    ]);
    expect(
      (file['workout_sessions']! as List<Object?>).map(
        (row) => (row! as Map<String, Object?>)['id'],
      ),
      <String>['s-1', 's-2', 's-3', 's-4', 's-5'],
    );
  });
}
