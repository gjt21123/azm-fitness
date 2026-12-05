import '../../../core/models/legal_document.dart';

/// Bundled title/summary for each [LegalDocumentKind], by locale.
///
/// `legal_document_versions` (data access contract v1) exposes only metadata
/// columns, not a rendered body, so the onboarding consent list pairs the
/// fetched [LegalDocumentVersion] (id, kind, version, currency) with this
/// static copy for display. Placeholder text pending the external legal
/// review tracked in `docs/STATUS.md` ("Current blockers"); never treat it as
/// the production legal text.
class LegalDocumentCopy {
  const LegalDocumentCopy({required this.title, required this.summary});

  final String title;
  final String summary;

  static LegalDocumentCopy of(LegalDocumentKind kind, String locale) {
    final byLocale = _copy[kind]!;
    return byLocale[locale] ?? byLocale['en']!;
  }

  static final Map<LegalDocumentKind, Map<String, LegalDocumentCopy>> _copy =
      <LegalDocumentKind, Map<String, LegalDocumentCopy>>{
        LegalDocumentKind.terms: <String, LegalDocumentCopy>{
          'ar': const LegalDocumentCopy(
            title: 'شروط الاستخدام',
            summary: 'بموافقتك، توافق على شروط استخدام تطبيق عزم.',
          ),
          'en': const LegalDocumentCopy(
            title: 'Terms of use',
            summary: 'By accepting, you agree to the AZM app terms of use.',
          ),
        },
        LegalDocumentKind.privacy: <String, LegalDocumentCopy>{
          'ar': const LegalDocumentCopy(
            title: 'سياسة الخصوصية',
            summary: 'توضح كيف نجمع بياناتك ونستخدمها ونحميها.',
          ),
          'en': const LegalDocumentCopy(
            title: 'Privacy policy',
            summary: 'How we collect, use and protect your data.',
          ),
        },
        LegalDocumentKind.healthNotice: <String, LegalDocumentCopy>{
          'ar': const LegalDocumentCopy(
            title: 'تنويه صحي',
            summary: 'استشر طبيباً قبل بدء أي برنامج تدريبي جديد.',
          ),
          'en': const LegalDocumentCopy(
            title: 'Health notice',
            summary:
                'Consult a doctor before starting any new training program.',
          ),
        },
        LegalDocumentKind.ageEligibility: <String, LegalDocumentCopy>{
          'ar': const LegalDocumentCopy(
            title: 'أهلية العمر',
            summary: 'أؤكد أن عمري 18 عاماً أو أكثر.',
          ),
          'en': const LegalDocumentCopy(
            title: 'Age eligibility',
            summary: 'I confirm that I am 18 years of age or older.',
          ),
        },
      };
}
