/// CW1b (RFC-0008): the mock's custom-workout library, the 29 entries of
/// `backend/content/custom-library.v1.json` 1.0.0 over exercise content
/// 1.1.0 (`kettlebell-swing` excluded), with the development project's
/// exercise and release ids (`60000000-…`/`61000000-…`) and its muscle
/// `sort_order`s. Rows are built in the data-access 1.6.0 wire shape and
/// decoded by `CustomLibraryEntry.fromJson`, so the mock exercises the real
/// decoder. Names come from the catalog; instructions are left out.
///
/// CL1a: the rows also carry data-access 1.8.0's stored `library_area`, both
/// defaults, `media_key`, the release's `per_side` and the translation's
/// `search_text`, with the values content 2.0.0 gives these 29 exercises.
library;

import '../models/catalog.dart' show normalizeCatalogSearch;

class CustomWorkoutFixtures {
  const CustomWorkoutFixtures._();

  /// `muscle_groups.sort_order` of the S06 reference data.
  static const Map<String, int> _muscleSortOrder = <String, int>{
    'chest': 1,
    'back': 2,
    'shoulders': 3,
    'biceps': 4,
    'triceps': 5,
    'core': 6,
    'glutes': 7,
    'quadriceps': 8,
    'hamstrings': 9,
    'calves': 10,
    'full_body': 11,
  };

  /// The stable exercise id of the catalog's [ordinal]th exercise.
  static String exerciseId(int ordinal) =>
      '60000000-0000-4000-8000-${ordinal.toString().padLeft(12, '0')}';

  /// Its published release id.
  static String releaseId(int ordinal) =>
      '61000000-0000-4000-8000-${ordinal.toString().padLeft(12, '0')}';

  static const String squatSlug = 'bodyweight-squat';
  static const String plankSlug = 'plank';

  /// The exercise id of [slug], or null when it is not in the library.
  static String? exerciseIdOf(String slug) {
    for (final row in _rows) {
      if (row.slug == slug) return exerciseId(row.ordinal);
    }
    return null;
  }

  /// The release id of [slug], or null when it is not in the library.
  static String? releaseIdOf(String slug) {
    for (final row in _rows) {
      if (row.slug == slug) return releaseId(row.ordinal);
    }
    return null;
  }

  /// The library read's rows for [locale], in the contract's order: ranked
  /// entries by rank, then the rest by `exercise_id`. [unlisted] exercise
  /// ids are left out, as RLS hides them.
  static List<Map<String, dynamic>> rows(
    String locale, {
    Set<String> unlisted = const <String>{},
  }) {
    final ordered =
        <_Row>[
          for (final row in _rows)
            if (!unlisted.contains(exerciseId(row.ordinal))) row,
        ]..sort((a, b) {
          final ra = a.rank;
          final rb = b.rank;
          if (ra != null && rb != null) return ra.compareTo(rb);
          if (ra != null) return -1;
          if (rb != null) return 1;
          return a.ordinal.compareTo(b.ordinal);
        });
    return <Map<String, dynamic>>[
      for (final row in ordered) row.toJson(locale),
    ];
  }

  /// Every listed entry's exercise id.
  static Set<String> get exerciseIds => <String>{
    for (final row in _rows) exerciseId(row.ordinal),
  };

  /// CL1a: each entry's v2 fields from `backend/content/exercises/core-1-1.v2.json`
  /// (content 2.0.0, imported to development by CNT6): the stored area, the
  /// `per_side` and `hold` flags, both defaults and the search aliases.
  static const Map<String, _V2> _v2 = <String, _V2>{
    'bodyweight-squat': _V2(
      area: 'leg',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['سكوات', 'قرفصاء'],
      aliasesEn: <String>['air squat', 'squats'],
    ),
    'push-up': _V2(
      area: 'chest',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['بوش أب', 'ضغط'],
      aliasesEn: <String>['press-up', 'pushups'],
    ),
    'glute-bridge': _V2(
      area: 'glute',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['جسر', 'بريدج'],
      aliasesEn: <String>['hip bridge'],
    ),
    'plank': _V2(
      area: 'abs',
      perSide: false,
      hold: true,
      reps: 10,
      seconds: 20,
      aliasesAr: <String>['بلانك', 'لوح'],
      aliasesEn: <String>['front plank', 'plank hold'],
    ),
    'forward-lunge': _V2(
      area: 'leg',
      perSide: true,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['لانجز', 'طعنة أمامية'],
      aliasesEn: <String>['lunges', 'front lunge'],
    ),
    'reverse-lunge': _V2(
      area: 'leg',
      perSide: true,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['لانجز خلفي', 'طعنة خلفية'],
      aliasesEn: <String>['back lunge'],
    ),
    'wall-sit': _V2(
      area: 'leg',
      perSide: false,
      hold: true,
      reps: 10,
      seconds: 20,
      aliasesAr: <String>['جلوس الحائط', 'وول سيت'],
      aliasesEn: <String>['wall squat hold'],
    ),
    'incline-push-up': _V2(
      area: 'chest',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['ضغط مائل', 'ضغط على الكنبة'],
      aliasesEn: <String>['incline press-up'],
    ),
    'knee-push-up': _V2(
      area: 'chest',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['ضغط على الركب', 'ضغط بنات'],
      aliasesEn: <String>['kneeling push-up'],
    ),
    'mountain-climber': _V2(
      area: 'abs',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 20,
      aliasesAr: <String>['متسلق الجبل', 'ماونتن كلايمبر'],
      aliasesEn: <String>['climbers'],
    ),
    'jumping-jack': _V2(
      area: 'full_body',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['جمبنج جاك', 'قفز فتح وضم'],
      aliasesEn: <String>['star jumps'],
    ),
    'high-knees': _V2(
      area: 'full_body',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['رفع الركبتين', 'هاي نيز'],
      aliasesEn: <String>['running in place'],
    ),
    'bird-dog': _V2(
      area: 'abs',
      perSide: true,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['بيرد دوق', 'الطائر والكلب'],
      aliasesEn: <String>['bird dogs'],
    ),
    'dead-bug': _V2(
      area: 'abs',
      perSide: true,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['ديد بق', 'الحشرة الميتة'],
      aliasesEn: <String>['deadbug'],
    ),
    'side-plank': _V2(
      area: 'abs',
      perSide: true,
      hold: true,
      reps: 10,
      seconds: 20,
      aliasesAr: <String>['بلانك جانبي', 'سايد بلانك'],
      aliasesEn: <String>['side bridge'],
    ),
    'superman-hold': _V2(
      area: 'back',
      perSide: false,
      hold: true,
      reps: 10,
      seconds: 20,
      aliasesAr: <String>['سوبرمان', 'الرجل الخارق'],
      aliasesEn: <String>['superman'],
    ),
    'calf-raise': _V2(
      area: 'leg',
      perSide: false,
      hold: false,
      reps: 15,
      seconds: 30,
      aliasesAr: <String>['رفع السمانة', 'كاف ريز'],
      aliasesEn: <String>['calf raises', 'heel raise'],
    ),
    'step-up': _V2(
      area: 'leg',
      perSide: true,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['الصعود على الدرج', 'ستيب أب'],
      aliasesEn: <String>['step ups'],
    ),
    'hip-thrust': _V2(
      area: 'glute',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['هب ثرست', 'دفع الورك'],
      aliasesEn: <String>['hip thrusts'],
    ),
    'dumbbell-romanian-deadlift': _V2(
      area: 'leg',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['رومانيان ديدلفت', 'ديدلفت روماني'],
      aliasesEn: <String>['RDL', 'stiff leg deadlift'],
    ),
    'dumbbell-goblet-squat': _V2(
      area: 'leg',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['جوبلت سكوات', 'سكوات بالدمبل'],
      aliasesEn: <String>['goblet squats'],
    ),
    'dumbbell-shoulder-press': _V2(
      area: 'shoulder',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['ضغط أكتاف', 'شولدر برس'],
      aliasesEn: <String>['overhead press'],
    ),
    'dumbbell-bent-over-row': _V2(
      area: 'back',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['تجديف بالدمبل', 'دمبل رو'],
      aliasesEn: <String>['bent over row'],
    ),
    'dumbbell-biceps-curl': _V2(
      area: 'arm',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['بايسبس كيرل', 'تمرين الباي'],
      aliasesEn: <String>['bicep curl'],
    ),
    'dumbbell-triceps-kickback': _V2(
      area: 'arm',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['ترايسبس كيك باك', 'تمرين الترايسبس'],
      aliasesEn: <String>['kickbacks'],
    ),
    'resistance-band-row': _V2(
      area: 'back',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['تجديف بالمطاط', 'باند رو'],
      aliasesEn: <String>['band row'],
    ),
    'resistance-band-lateral-raise': _V2(
      area: 'shoulder',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['رفرفة جانبية بالمطاط', 'لاتيرال ريز'],
      aliasesEn: <String>['side raise'],
    ),
    'pull-up': _V2(
      area: 'back',
      perSide: false,
      hold: false,
      reps: 5,
      seconds: 30,
      aliasesAr: <String>['عقلة', 'سحب على العقلة'],
      aliasesEn: <String>['chin up bar pull'],
    ),
    'jump-rope-basic-bounce': _V2(
      area: 'full_body',
      perSide: false,
      hold: false,
      reps: 10,
      seconds: 30,
      aliasesAr: <String>['نط الحبل', 'حبل القفز'],
      aliasesEn: <String>['skipping', 'skip rope'],
    ),
  };

  static const List<_Row> _rows = <_Row>[
    _Row(
      slug: 'bodyweight-squat',
      ordinal: 1,
      difficulty: 'beginner',
      primary: <String>['quadriceps'],
      secondary: <String>['glutes'],
      equipment: <String, String>{},
      nameEn: 'Bodyweight squat',
      nameAr: 'سكوات بوزن الجسم',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: 1,
    ),
    _Row(
      slug: 'push-up',
      ordinal: 2,
      difficulty: 'intermediate',
      primary: <String>['chest'],
      secondary: <String>['triceps'],
      equipment: <String, String>{},
      nameEn: 'Push-up',
      nameAr: 'تمرين الضغط',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'glute-bridge',
      ordinal: 3,
      difficulty: 'beginner',
      primary: <String>['glutes'],
      secondary: <String>['hamstrings'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Glute bridge',
      nameAr: 'جسر الأرداف',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: 2,
    ),
    _Row(
      slug: 'plank',
      ordinal: 4,
      difficulty: 'beginner',
      primary: <String>['core'],
      secondary: <String>['shoulders'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Plank',
      nameAr: 'بلانك',
      kind: 'training',
      targetKind: 'duration',
      target: 20,
      rank: 3,
    ),
    _Row(
      slug: 'forward-lunge',
      ordinal: 5,
      difficulty: 'beginner',
      primary: <String>['quadriceps'],
      secondary: <String>['glutes'],
      equipment: <String, String>{},
      nameEn: 'Forward lunge',
      nameAr: 'طعنة أمامية',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'reverse-lunge',
      ordinal: 6,
      difficulty: 'beginner',
      primary: <String>['glutes'],
      secondary: <String>['quadriceps'],
      equipment: <String, String>{},
      nameEn: 'Reverse lunge',
      nameAr: 'طعنة خلفية',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'wall-sit',
      ordinal: 7,
      difficulty: 'beginner',
      primary: <String>['quadriceps'],
      secondary: <String>['glutes'],
      equipment: <String, String>{},
      nameEn: 'Wall sit',
      nameAr: 'جلسة الحائط',
      kind: 'training',
      targetKind: 'duration',
      target: 20,
      rank: 6,
    ),
    _Row(
      slug: 'incline-push-up',
      ordinal: 8,
      difficulty: 'beginner',
      primary: <String>['chest'],
      secondary: <String>['shoulders'],
      equipment: <String, String>{},
      nameEn: 'Incline push-up',
      nameAr: 'ضغط مائل على الحائط أو الكاونتر',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: 4,
    ),
    _Row(
      slug: 'knee-push-up',
      ordinal: 9,
      difficulty: 'beginner',
      primary: <String>['chest'],
      secondary: <String>['triceps'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Knee push-up',
      nameAr: 'ضغط على الركبتين',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'mountain-climber',
      ordinal: 10,
      difficulty: 'intermediate',
      primary: <String>['core'],
      secondary: <String>['shoulders'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Mountain climber',
      nameAr: 'متسلق الجبل',
      kind: 'training',
      targetKind: 'duration',
      target: 20,
      rank: null,
    ),
    _Row(
      slug: 'jumping-jack',
      ordinal: 11,
      difficulty: 'beginner',
      primary: <String>['full_body'],
      secondary: <String>['calves'],
      equipment: <String, String>{},
      nameEn: 'Jumping jack',
      nameAr: 'قفز مع فتح الذراعين',
      kind: 'warmup',
      targetKind: 'duration',
      target: 30,
      rank: null,
    ),
    _Row(
      slug: 'high-knees',
      ordinal: 12,
      difficulty: 'beginner',
      primary: <String>['quadriceps'],
      secondary: <String>['calves'],
      equipment: <String, String>{},
      nameEn: 'High knees',
      nameAr: 'رفع الركبتين في المكان',
      kind: 'warmup',
      targetKind: 'duration',
      target: 30,
      rank: null,
    ),
    _Row(
      slug: 'bird-dog',
      ordinal: 13,
      difficulty: 'beginner',
      primary: <String>['core'],
      secondary: <String>['back'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Bird dog',
      nameAr: 'تمرين الطائر والكلب',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dead-bug',
      ordinal: 14,
      difficulty: 'beginner',
      primary: <String>['core'],
      secondary: <String>[],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Dead bug',
      nameAr: 'تمرين الحشرة الميتة',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: 5,
    ),
    _Row(
      slug: 'side-plank',
      ordinal: 15,
      difficulty: 'intermediate',
      primary: <String>['core'],
      secondary: <String>['shoulders'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Side plank',
      nameAr: 'بلانك جانبي',
      kind: 'training',
      targetKind: 'duration',
      target: 20,
      rank: null,
    ),
    _Row(
      slug: 'superman-hold',
      ordinal: 16,
      difficulty: 'beginner',
      primary: <String>['back'],
      secondary: <String>['glutes'],
      equipment: <String, String>{'mat': 'optional'},
      nameEn: 'Superman hold',
      nameAr: 'تثبيت سوبرمان',
      kind: 'training',
      targetKind: 'duration',
      target: 20,
      rank: null,
    ),
    _Row(
      slug: 'calf-raise',
      ordinal: 17,
      difficulty: 'beginner',
      primary: <String>['calves'],
      secondary: <String>[],
      equipment: <String, String>{},
      nameEn: 'Calf raise',
      nameAr: 'رفع السمانة',
      kind: 'training',
      targetKind: 'reps',
      target: 15,
      rank: null,
    ),
    _Row(
      slug: 'step-up',
      ordinal: 18,
      difficulty: 'beginner',
      primary: <String>['quadriceps'],
      secondary: <String>['glutes'],
      equipment: <String, String>{},
      nameEn: 'Step-up',
      nameAr: 'الصعود على درجة',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'hip-thrust',
      ordinal: 19,
      difficulty: 'intermediate',
      primary: <String>['glutes'],
      secondary: <String>['hamstrings'],
      equipment: <String, String>{},
      nameEn: 'Hip thrust',
      nameAr: 'دفع الحوض على حافة الكنبة',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dumbbell-romanian-deadlift',
      ordinal: 20,
      difficulty: 'intermediate',
      primary: <String>['hamstrings'],
      secondary: <String>['glutes'],
      equipment: <String, String>{'dumbbells': 'required'},
      nameEn: 'Dumbbell Romanian deadlift',
      nameAr: 'الرفعة الرومانية بالدمبل',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dumbbell-goblet-squat',
      ordinal: 21,
      difficulty: 'intermediate',
      primary: <String>['quadriceps'],
      secondary: <String>['glutes'],
      equipment: <String, String>{'dumbbells': 'required'},
      nameEn: 'Dumbbell goblet squat',
      nameAr: 'سكوات الكأس بالدمبل',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dumbbell-shoulder-press',
      ordinal: 22,
      difficulty: 'intermediate',
      primary: <String>['shoulders'],
      secondary: <String>['triceps'],
      equipment: <String, String>{'dumbbells': 'required'},
      nameEn: 'Dumbbell shoulder press',
      nameAr: 'ضغط الكتف بالدمبل',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dumbbell-bent-over-row',
      ordinal: 23,
      difficulty: 'intermediate',
      primary: <String>['back'],
      secondary: <String>['biceps'],
      equipment: <String, String>{'dumbbells': 'required'},
      nameEn: 'Dumbbell bent-over row',
      nameAr: 'التجديف المنحني بالدمبل',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dumbbell-biceps-curl',
      ordinal: 24,
      difficulty: 'beginner',
      primary: <String>['biceps'],
      secondary: <String>[],
      equipment: <String, String>{'dumbbells': 'required'},
      nameEn: 'Dumbbell biceps curl',
      nameAr: 'ثني الذراع بالدمبل',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'dumbbell-triceps-kickback',
      ordinal: 25,
      difficulty: 'intermediate',
      primary: <String>['triceps'],
      secondary: <String>['shoulders'],
      equipment: <String, String>{'dumbbells': 'required'},
      nameEn: 'Dumbbell triceps kickback',
      nameAr: 'مدّ الذراع الخلفي بالدمبل',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'resistance-band-row',
      ordinal: 26,
      difficulty: 'beginner',
      primary: <String>['back'],
      secondary: <String>['biceps'],
      equipment: <String, String>{'resistance_band': 'required'},
      nameEn: 'Resistance band row',
      nameAr: 'التجديف بمطاط المقاومة',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'resistance-band-lateral-raise',
      ordinal: 27,
      difficulty: 'beginner',
      primary: <String>['shoulders'],
      secondary: <String>[],
      equipment: <String, String>{'resistance_band': 'required'},
      nameEn: 'Resistance band lateral raise',
      nameAr: 'الرفع الجانبي بمطاط المقاومة',
      kind: 'training',
      targetKind: 'reps',
      target: 10,
      rank: null,
    ),
    _Row(
      slug: 'pull-up',
      ordinal: 29,
      difficulty: 'advanced',
      primary: <String>['back'],
      secondary: <String>['biceps'],
      equipment: <String, String>{'pull_up_bar': 'required'},
      nameEn: 'Pull-up',
      nameAr: 'العقلة',
      kind: 'training',
      targetKind: 'reps',
      target: 5,
      rank: null,
    ),
    _Row(
      slug: 'jump-rope-basic-bounce',
      ordinal: 30,
      difficulty: 'intermediate',
      primary: <String>['calves'],
      secondary: <String>['full_body'],
      equipment: <String, String>{'jump_rope': 'required'},
      nameEn: 'Jump rope basic bounce',
      nameAr: 'نط الحبل الأساسي',
      kind: 'training',
      targetKind: 'duration',
      target: 30,
      rank: null,
    ),
  ];
}

class _V2 {
  const _V2({
    required this.area,
    required this.perSide,
    required this.hold,
    required this.reps,
    required this.seconds,
    required this.aliasesAr,
    required this.aliasesEn,
  });

  final String area;
  final bool perSide;
  final bool hold;
  final int reps;
  final int seconds;
  final List<String> aliasesAr;
  final List<String> aliasesEn;
}

class _Row {
  const _Row({
    required this.slug,
    required this.ordinal,
    required this.difficulty,
    required this.primary,
    required this.secondary,
    required this.equipment,
    required this.nameEn,
    required this.nameAr,
    required this.kind,
    required this.targetKind,
    required this.target,
    required this.rank,
  });

  final String slug;
  final int ordinal;
  final String difficulty;
  final List<String> primary;
  final List<String> secondary;
  final Map<String, String> equipment;
  final String nameEn;
  final String nameAr;
  final String kind;
  final String targetKind;
  final int target;
  final int? rank;

  Map<String, dynamic> toJson(String locale) {
    final name = locale == 'ar' ? nameAr : nameEn;
    final v2 = CustomWorkoutFixtures._v2[slug]!;
    final aliases = locale == 'ar' ? v2.aliasesAr : v2.aliasesEn;
    Map<String, dynamic> muscle(String code, String role) => <String, dynamic>{
      'role': role,
      'muscle_group': <String, dynamic>{
        'code': code,
        'sort_order': CustomWorkoutFixtures._muscleSortOrder[code],
      },
    };
    return <String, dynamic>{
      'exercise_id': CustomWorkoutFixtures.exerciseId(ordinal),
      'library_kind': kind,
      'library_area': v2.area,
      'default_target_kind': targetKind,
      'default_target': target,
      'default_reps': v2.reps,
      'default_duration_seconds': v2.seconds,
      'recommended_rank': rank,
      'exercise': <String, dynamic>{
        'slug': slug,
        'media_key': 'ex-${ordinal.toString().padLeft(4, '0')}',
        'releases': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': CustomWorkoutFixtures.releaseId(ordinal),
            'exercise_id': CustomWorkoutFixtures.exerciseId(ordinal),
            'release_number': 1,
            'difficulty': difficulty,
            'per_side': v2.perSide,
            'hold': v2.hold,
            'translations': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': name,
                'summary': null,
                'search_text': normalizeCatalogSearch(
                  <String>[name, ...aliases].join(' '),
                ),
              },
            ],
            'muscles': <Map<String, dynamic>>[
              for (final code in primary) muscle(code, 'primary'),
              for (final code in secondary) muscle(code, 'secondary'),
            ],
            'equipment': <Map<String, dynamic>>[
              for (final entry in equipment.entries)
                <String, dynamic>{
                  'requirement': entry.value,
                  'equipment': <String, dynamic>{'code': entry.key},
                },
            ],
            'media': <Map<String, dynamic>>[
              <String, dynamic>{
                'media_role': 'primary_image',
                'asset': <String, dynamic>{
                  'storage_provider': 'bundled_placeholder',
                  'object_path': null,
                  'placeholder_key': 'placeholder_${slug.replaceAll('-', '_')}',
                  'media_kind': 'image',
                  'mime_type': 'image/png',
                },
              },
            ],
          },
        ],
      },
    };
  }
}
