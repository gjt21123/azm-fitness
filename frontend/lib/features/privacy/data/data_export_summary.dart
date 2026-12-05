import 'package:intl/intl.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../core/models/legal_document.dart';
import '../../onboarding/domain/legal_document_copy.dart';

/// The readable summary of an export (RFC-0005 §D.3): a static HTML file
/// rendered on the device from the same JSON, in the UI language, with
/// `dir`/`lang` set, inline CSS, a strict Content-Security-Policy and **no
/// script**. Every value from the export is HTML-escaped.
///
/// It reads only keys of `data-export.v1.md` 1.2.0 and ignores the rest, so
/// an additive server change never breaks it. [deviceLines] is the labelled
/// "on this device" section, which is in the summary only, never the JSON.
String renderDataExportSummary({
  required Map<String, Object?> export,
  required AppL10n l10n,
  required String languageCode,
  List<String> deviceLines = const <String>[],
}) {
  final rtl = languageCode == 'ar';
  final dates = DateFormat.yMMMd(languageCode)..useNativeDigits = false;
  String date(Object? iso) {
    if (iso is! String) return '—';
    final parsed = DateTime.tryParse(iso);
    return parsed == null ? '—' : dates.format(parsed.toLocal());
  }

  List<Map<String, Object?>> list(String key) => <Map<String, Object?>>[
    for (final row in (export[key] as List<Object?>? ?? const <Object?>[]))
      if (row is Map) row.cast<String, Object?>(),
  ];

  final account = (export['account'] as Map?)?.cast<String, Object?>();
  final profile = (export['profile'] as Map?)?.cast<String, Object?>();
  final consents = list('consents');
  final sessions = list('workout_sessions');
  final enrollments = list('enrollments');
  final measurements = list('body_measurements');
  final entitlements = list('entitlements');

  final out = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html lang="${rtl ? 'ar' : 'en'}" dir="${rtl ? 'rtl' : 'ltr'}">')
    ..writeln('<head>')
    ..writeln('<meta charset="utf-8">')
    ..writeln(
      '<meta http-equiv="Content-Security-Policy" '
      'content="default-src \'none\'; style-src \'unsafe-inline\'">',
    )
    ..writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1">',
    )
    ..writeln('<title>${_escape(l10n.privacySummaryTitle)}</title>')
    ..writeln('<style>$_css</style>')
    ..writeln('</head>')
    ..writeln('<body>')
    ..writeln('<h1>${_escape(l10n.privacySummaryTitle)}</h1>')
    ..writeln('<p>${_escape(l10n.privacySummaryIntro)}</p>')
    ..writeln(
      '<p class="muted">'
      '${_escape(l10n.privacySummaryGeneratedAt(date(export['generated_at'])))}'
      '</p>',
    );

  void table(String title, List<String> head, List<List<String>> rows) {
    out
      ..writeln('<h2>${_escape(title)}</h2>')
      ..writeln('<table>');
    if (head.isNotEmpty) {
      out.writeln(
        '<tr>${head.map((h) => '<th>${_escape(h)}</th>').join()}</tr>',
      );
    }
    if (rows.isEmpty) {
      out.writeln(
        '<tr><td colspan="${head.isEmpty ? 2 : head.length}">'
        '${_escape(l10n.privacySummaryNone)}</td></tr>',
      );
    }
    for (final row in rows) {
      out.writeln(
        '<tr>${row.map((cell) => '<td>${_escape(cell)}</td>').join()}</tr>',
      );
    }
    out.writeln('</table>');
  }

  table(l10n.privacySummaryCounts, const <String>[], <List<String>>[
    <String>[l10n.privacySummaryCountWorkouts, '${sessions.length}'],
    <String>[l10n.privacySummaryCountPrograms, '${enrollments.length}'],
    <String>[l10n.privacySummaryCountConsents, '${consents.length}'],
    <String>[l10n.privacySummaryCountMeasurements, '${measurements.length}'],
    <String>[l10n.privacySummaryCountEntitlements, '${entitlements.length}'],
  ]);

  table(l10n.privacySummaryAccount, const <String>[], <List<String>>[
    <String>[
      l10n.privacySummaryEmail,
      _text(account?['email']) ?? l10n.privacySummaryGuestAccount,
    ],
    <String>[l10n.privacySummaryAccountCreated, date(account?['created_at'])],
  ]);

  table(l10n.privacySummaryProfile, const <String>[], <List<String>>[
    if (profile != null) ...<List<String>>[
      if (_text(profile['display_name']) != null)
        <String>[
          l10n.privacySummaryDisplayName,
          _text(profile['display_name'])!,
        ],
      <String>[
        l10n.privacySummaryLanguage,
        _text(profile['locale']) == 'en'
            ? l10n.languageEnglish
            : l10n.languageArabic,
      ],
      <String>[l10n.privacySummaryTimezone, _text(profile['timezone']) ?? '—'],
      <String>[
        l10n.privacySummaryTrainingDays,
        _text(profile['training_days_per_week']) ?? '—',
      ],
      // data-export 1.2.0 (BEP1c): ISO 1 = Monday … 7 = Sunday.
      if (profile['week_starts_on'] case final int weekday
          when weekday >= 1 && weekday <= 7)
        <String>[
          l10n.bep1cSummaryWeekStart,
          // 2024-01-01 was a Monday.
          DateFormat.EEEE(languageCode).format(DateTime(2024, 1, weekday)),
        ],
    ],
  ]);

  table(
    l10n.privacySummaryConsents,
    <String>[l10n.privacySummaryDocument, l10n.privacySummaryState],
    <List<String>>[
      for (final consent in consents)
        if (consent['is_current_version'] != false)
          <String>[
            _documentTitle(consent['document_kind'], languageCode),
            consent['in_force'] == false
                ? l10n.privacyStatusWithdrawn(
                    date(_latestChangeAt(consent) ?? consent['accepted_at']),
                  )
                : l10n.privacyStatusAccepted(
                    date(_latestChangeAt(consent) ?? consent['accepted_at']),
                  ),
          ],
    ],
  );

  table(
    l10n.privacySummaryWorkouts,
    <String>[
      l10n.privacySummaryDate,
      l10n.privacySummaryWorkout,
      l10n.privacySummaryState,
      l10n.privacySummaryActiveMinutes,
    ],
    <List<String>>[
      for (final session in sessions.reversed)
        <String>[
          date(session['started_at']),
          _text(session['workout_title']) ?? '—',
          switch (session['status']) {
            'completed' => l10n.privacySummaryStatusCompleted,
            'abandoned' => l10n.privacySummaryStatusAbandoned,
            _ => l10n.privacySummaryStatusActive,
          },
          '${((session['active_duration_seconds'] as num?) ?? 0) ~/ 60}',
        ],
    ],
  );

  // RFC-0007 §E (BEP1c): the weight series and heights, one row per local
  // day (data-export 1.2.0 `local_date`), oldest first.
  final days = measurements.toList()
    ..sort(
      (a, b) => '${a['local_date'] ?? a['measured_at']}'.compareTo(
        '${b['local_date'] ?? b['measured_at']}',
      ),
    );
  table(
    l10n.bep1cSummaryBody,
    <String>[
      l10n.privacySummaryDate,
      l10n.bep1cSummaryWeightKg,
      l10n.bep1cSummaryHeightCm,
    ],
    <List<String>>[
      for (final row in days)
        <String>[
          _text(row['local_date']) ?? date(row['measured_at']),
          _text(row['weight_kg']) ?? '—',
          row['height_m'] is num
              ? (((row['height_m'] as num) * 1000).round() / 10).toString()
              : '—',
        ],
    ],
  );

  out
    ..writeln('<h2>${_escape(l10n.privacySummaryDevice)}</h2>')
    ..writeln('<p class="muted">${_escape(l10n.privacySummaryDeviceNote)}</p>')
    ..writeln('<ul>');
  for (final line in deviceLines) {
    out.writeln('<li>${_escape(line)}</li>');
  }
  out
    ..writeln('</ul>')
    ..writeln('<p class="muted">${_escape(l10n.privacySummaryFooter)}</p>')
    ..writeln('</body>')
    ..writeln('</html>');
  return out.toString();
}

const String _css =
    'body{font-family:system-ui,sans-serif;margin:16px;line-height:1.5;'
    'color:#16181d;background:#fff}'
    'h1{font-size:1.5em}h2{font-size:1.15em;margin-top:1.5em}'
    'table{border-collapse:collapse;width:100%}'
    'th,td{border:1px solid #d5d8de;padding:6px 8px;text-align:start;'
    'vertical-align:top}'
    'th{background:#f2f3f5}.muted{color:#5b6170}';

String? _text(Object? value) {
  if (value == null) return null;
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

String? _latestChangeAt(Map<String, Object?> consent) {
  final changes = consent['changes'];
  if (changes is! List || changes.isEmpty) return null;
  Map<String, Object?>? latest;
  for (final change in changes) {
    if (change is! Map) continue;
    final row = change.cast<String, Object?>();
    final seq = (row['sequence_number'] as num?) ?? 0;
    if (latest == null || seq > ((latest['sequence_number'] as num?) ?? 0)) {
      latest = row;
    }
  }
  return latest?['changed_at'] as String?;
}

String _documentTitle(Object? wireKind, String languageCode) {
  try {
    return LegalDocumentCopy.of(
      LegalDocumentKind.fromWire('$wireKind'),
      languageCode,
    ).title;
  } on ArgumentError {
    return '$wireKind';
  }
}

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
