import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/failure_messages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// `contracts/backend/error-codes.v1.md`, "Localization": the client owns the
/// strings, every code has one key in both locales, and every client kind has
/// a generic fallback.
void main() {
  late AppL10n arabic;
  late AppL10n english;

  setUpAll(() async {
    arabic = await AppL10n.delegate.load(const Locale('ar'));
    english = await AppL10n.delegate.load(const Locale('en'));
  });

  test('every AZM code has a non-empty string in both locales', () {
    for (final code in AzmErrorCode.values) {
      final failure = AzmFailure.code(code);
      final ar = failure.localizedMessage(arabic);
      final en = failure.localizedMessage(english);

      expect(
        ar,
        isNotEmpty,
        reason: 'missing Arabic string for ${code.wireName}',
      );
      expect(
        en,
        isNotEmpty,
        reason: 'missing English string for ${code.wireName}',
      );
      expect(ar, isNot(en), reason: '${code.wireName} was not translated');
    }
  });

  test('every client kind has a generic fallback in both locales', () {
    for (final kind in AzmErrorKind.values) {
      final failure = AzmFailure(kind: kind);
      expect(failure.code, isNull);
      expect(failure.l10nKey, startsWith('error_kind_'));
      expect(
        failure.localizedMessage(arabic),
        isNotEmpty,
        reason: 'Arabic for $kind',
      );
      expect(
        failure.localizedMessage(english),
        isNotEmpty,
        reason: 'English for $kind',
      );
      expect(
        failure.localizedMessage(arabic),
        isNot(failure.localizedMessage(english)),
        reason: '$kind fallback was not translated',
      );
    }
  });

  test('no two codes share a message inside a locale', () {
    // A shared string would hide a distinct server condition from the user.
    for (final l10n in <AppL10n>[arabic, english]) {
      final seen = <String, String>{};
      for (final code in AzmErrorCode.values) {
        final message = AzmFailure.code(code).localizedMessage(l10n);
        expect(
          seen.containsKey(message),
          isFalse,
          reason: '${code.wireName} reuses the string of ${seen[message]}',
        );
        seen[message] = code.wireName;
      }
    }
  });

  test('messages never echo details values', () {
    // `details` carries ids and indexes for retry actions only.
    final failure = AzmFailure.code(
      AzmErrorCode.sessionActiveExists,
      details: const <String, Object?>{
        'session_id': 'e4d3c2b1-0000-4000-8000-000000000011',
        'client_session_id': '7d6c5b4a-0000-4000-8000-000000000012',
      },
    );

    for (final l10n in <AppL10n>[arabic, english]) {
      final message = failure.localizedMessage(l10n);
      expect(message, isNot(contains('e4d3c2b1')));
      expect(message, isNot(contains('7d6c5b4a')));
    }
  });

  test('an unknown AZM code falls back to its kind string', () {
    const failure = AzmFailure(
      kind: AzmErrorKind.conflict,
      rawMessage: 'SOMETHING_NEW',
    );
    expect(failure.localizedMessage(english), english.error_kind_conflict);
    expect(failure.localizedMessage(arabic), arabic.error_kind_conflict);
  });
}
