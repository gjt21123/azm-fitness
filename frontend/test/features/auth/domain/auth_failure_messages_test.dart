import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/features/auth/domain/auth_failure.dart';
import 'package:azm_app/features/auth/domain/auth_failure_messages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirrors `test/core/errors/failure_messages_test.dart` for the auth-only
/// failure classification (`features/auth/domain/auth_failure.dart`), which
/// has no accepted error contract the way the Data API/RPCs do.
void main() {
  late AppL10n arabic;
  late AppL10n english;

  setUpAll(() async {
    arabic = await AppL10n.delegate.load(const Locale('ar'));
    english = await AppL10n.delegate.load(const Locale('en'));
  });

  test('every auth failure reason has a non-empty, translated string', () {
    for (final reason in AuthFailureReason.values) {
      final failure = AuthFailure(reason);
      final ar = failure.localizedMessage(arabic);
      final en = failure.localizedMessage(english);

      expect(ar, isNotEmpty, reason: 'missing Arabic string for $reason');
      expect(en, isNotEmpty, reason: 'missing English string for $reason');
      expect(ar, isNot(en), reason: '$reason was not translated');
    }
  });

  test('no two reasons share a message inside a locale', () {
    for (final l10n in <AppL10n>[arabic, english]) {
      final seen = <String, AuthFailureReason>{};
      for (final reason in AuthFailureReason.values) {
        final message = AuthFailure(reason).localizedMessage(l10n);
        expect(
          seen.containsKey(message),
          isFalse,
          reason: '$reason reuses the string of ${seen[message]}',
        );
        seen[message] = reason;
      }
    }
  });
}
