// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppL10nAr extends AppL10n {
  AppL10nAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'عزم';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';

  @override
  String get actionRetry => 'أعد المحاولة';

  @override
  String get actionContinue => 'متابعة';

  @override
  String get actionSignIn => 'تسجيل الدخول';

  @override
  String get actionSignOut => 'تسجيل الخروج';

  @override
  String get actionResumeWorkout => 'استئناف التمرين';

  @override
  String get actionDiscardWorkout => 'إنهاء التمرين';

  @override
  String get actionSwitchLanguage => 'تغيير اللغة';

  @override
  String get actionSwitchTheme => 'تغيير المظهر';

  @override
  String get actionClearFilters => 'مسح الفلاتر';

  @override
  String get actionClearSearch => 'مسح البحث';

  @override
  String get authTitleSignUp => 'إنشاء حساب';

  @override
  String get authTitleForgotPassword => 'استعادة كلمة المرور';

  @override
  String get authTitleResetPassword => 'تعيين كلمة مرور جديدة';

  @override
  String get authTitleConfirmationPending => 'تأكيد البريد الإلكتروني';

  @override
  String get authFieldEmail => 'البريد الإلكتروني';

  @override
  String get authFieldPassword => 'كلمة المرور';

  @override
  String get authFieldConfirmPassword => 'تأكيد كلمة المرور';

  @override
  String get authActionCreateAccount => 'إنشاء حساب';

  @override
  String get authActionSendResetLink => 'إرسال رابط إعادة التعيين';

  @override
  String get authActionResendConfirmation => 'إعادة إرسال بريد التأكيد';

  @override
  String get authActionSetNewPassword => 'تعيين كلمة المرور';

  @override
  String get authLinkForgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get authLinkCreateAccount => 'ليس لديك حساب؟ أنشئ حساباً';

  @override
  String get authLinkHaveAccount => 'لديك حساب بالفعل؟ سجّل الدخول';

  @override
  String get authLinkBackToSignIn => 'الرجوع لتسجيل الدخول';

  @override
  String authConfirmationPendingBody(String email) {
    return 'أرسلنا رابط تأكيد إلى $email. افتح الرابط لتفعيل حسابك.';
  }

  @override
  String get authConfirmationResentNotice => 'أعدنا إرسال بريد التأكيد.';

  @override
  String get authForgotPasswordBody =>
      'أدخل بريدك الإلكتروني وسنرسل لك رابطاً لإعادة تعيين كلمة المرور.';

  @override
  String get authResetRequestedNotice =>
      'إن وُجد حساب بهذا البريد، أرسلنا رابط إعادة التعيين.';

  @override
  String get authConfirmVerifying => 'يجري تأكيد بريدك الإلكتروني…';

  @override
  String get authConfirmSuccessTitle => 'تم تأكيد بريدك الإلكتروني';

  @override
  String get authConfirmSuccessBody =>
      'حسابك جاهز. تابع لإكمال إعداد ملفك الشخصي.';

  @override
  String get authLinkProblemTitle => 'هناك مشكلة في هذا الرابط';

  @override
  String get authLinkMissingToken => 'هذا الرابط غير مكتمل.';

  @override
  String get authResetWaiting => 'يجري فتح رابط إعادة التعيين…';

  @override
  String get authResetSuccessTitle => 'تم تحديث كلمة المرور';

  @override
  String get authResetSuccessBody =>
      'يمكنك الآن تسجيل الدخول بكلمة المرور الجديدة.';

  @override
  String get validationEmailRequired => 'أدخل بريداً إلكترونياً.';

  @override
  String get validationEmailInvalid => 'أدخل بريداً إلكترونياً صحيحاً.';

  @override
  String get validationPasswordRequired => 'أدخل كلمة مرور.';

  @override
  String get validationPasswordTooShort => 'كلمة المرور 8 أحرف على الأقل.';

  @override
  String get validationPasswordMismatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get authErrorInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get authErrorEmailAlreadyRegistered =>
      'هذا البريد مسجّل بالفعل. سجّل الدخول بدلاً من ذلك.';

  @override
  String get authErrorEmailNotConfirmed =>
      'أكّد بريدك الإلكتروني أولاً. تحقق من صندوق الوارد.';

  @override
  String get authErrorWeakPassword =>
      'كلمة المرور ضعيفة جداً. استخدم 8 أحرف على الأقل.';

  @override
  String get authErrorInvalidEmail => 'هذا البريد الإلكتروني غير صحيح.';

  @override
  String get authErrorLinkExpired =>
      'انتهت صلاحية هذا الرابط. اطلب رابطاً جديداً.';

  @override
  String get authErrorLinkInvalid => 'هذا الرابط غير صالح.';

  @override
  String get authErrorTooManyRequests => 'محاولات كثيرة جداً. حاول لاحقاً.';

  @override
  String get onboardingSectionGoal => 'ما هدفك الأساسي؟';

  @override
  String get onboardingSectionLevel => 'ما مستواك؟';

  @override
  String get onboardingSectionEquipment => 'ما المعدات المتوفرة لديك؟';

  @override
  String get onboardingEquipmentHint =>
      'اختر كل ما ينطبق. لا بأس إن لم تخترْ شيئاً.';

  @override
  String get onboardingSectionAvailability => 'متى يمكنك التدريب؟';

  @override
  String get onboardingDaysPerWeekLabel => 'أيام التدريب في الأسبوع';

  @override
  String get onboardingSessionDurationLabel => 'مدة الحصة المفضلة';

  @override
  String get onboardingSectionPreferences => 'اللغة والوحدات';

  @override
  String get onboardingLocaleLabel => 'لغة المحتوى';

  @override
  String get onboardingUnitsLabel => 'نظام الوحدات';

  @override
  String get unitSystemMetric => 'متري (كجم)';

  @override
  String get unitSystemImperial => 'إمبراطوري (رطل)';

  @override
  String get fitnessLevelBeginner => 'مبتدئ';

  @override
  String get fitnessLevelIntermediate => 'متوسط';

  @override
  String get fitnessLevelAdvanced => 'متقدم';

  @override
  String get onboardingSectionConsents => 'الموافقات المطلوبة';

  @override
  String get onboardingAgeYes => 'نعم';

  @override
  String get onboardingAgeNo => 'لا';

  @override
  String get onboardingAgeRefusedTitle => 'لا يمكنك استخدام عزم بعد';

  @override
  String get onboardingAgeRefusedBody =>
      'يتطلب عزم أن يكون عمر المستخدم 18 عاماً أو أكثر.';

  @override
  String get onboardingValidationSelectGoal => 'اختر هدفاً.';

  @override
  String get onboardingValidationSelectLevel => 'اختر مستوى لياقتك.';

  @override
  String get onboardingValidationSelectDays => 'اختر عدد أيام التدريب.';

  @override
  String get onboardingValidationSelectDuration => 'اختر مدة الحصة.';

  @override
  String sessionDurationMinutes(int minutes) {
    return '$minutes دقيقة';
  }

  @override
  String daysPerWeekValue(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days يوم',
      many: '$days يومًا',
      few: '$days أيام',
      two: 'يومان',
      one: 'يوم واحد',
    );
    return '$_temp0';
  }

  @override
  String get stateLoading => 'جارٍ التحميل…';

  @override
  String get stateEmpty => 'لا يوجد شيء بعد';

  @override
  String get stateOffline => 'غير متصل. تُعرض البيانات المحفوظة.';

  @override
  String get stateSyncPending => 'بانتظار المزامنة';

  @override
  String get stateSyncFailed => 'فشلت المزامنة';

  @override
  String get catalogSearchHint => 'ابحث عن تمرين';

  @override
  String get catalogFilters => 'الفلاتر';

  @override
  String get catalogDifficulty => 'المستوى';

  @override
  String get catalogMuscles => 'العضلات';

  @override
  String get catalogEquipment => 'المعدات';

  @override
  String get catalogAll => 'الكل';

  @override
  String get catalogLoadMore => 'تحميل المزيد';

  @override
  String get catalogNoMatches => 'لا تطابق نتائج البحث أو الفلاتر أي تمرين.';

  @override
  String get catalogNoEquipment => 'لا تحتاج إلى معدات';

  @override
  String get catalogNoMuscles => 'معلومات العضلات غير متوفرة';

  @override
  String get catalogNoSummary => 'لا يتوفر ملخص.';

  @override
  String get catalogInstructions => 'التعليمات';

  @override
  String get catalogInstructionsUnavailable =>
      'التعليمات غير متوفرة في هذا الإصدار.';

  @override
  String get catalogMediaUnavailable => 'الوسائط غير متوفرة';

  @override
  String catalogBundledPlaceholder(String key) {
    return 'عنصر نائب مضمّن: $key';
  }

  @override
  String get catalogMediaLoading => 'جارٍ تحميل الوسائط…';

  @override
  String get catalogCoachingCues => 'إرشادات الأداء';

  @override
  String get catalogAlternatives => 'بدائل';

  @override
  String catalogAlternativesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرينًا بديلًا',
      few: '$count تمارين بديلة',
      two: 'تمرينان بديلان',
      one: 'تمرين بديل واحد',
    );
    return '$_temp0';
  }

  @override
  String catalogResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
      zero: 'لا تمارين',
    );
    return '$_temp0';
  }

  @override
  String get difficultyBeginner => 'مبتدئ';

  @override
  String get difficultyIntermediate => 'متوسط';

  @override
  String get difficultyAdvanced => 'متقدم';

  @override
  String get catalogOther => 'أخرى';

  @override
  String get actionStartWorkout => 'ابدأ التمرين';

  @override
  String get actionViewSchedule => 'عرض الجدول';

  @override
  String get actionBrowsePrograms => 'تصفّح البرامج';

  @override
  String get actionRetrySync => 'أعد المزامنة';

  @override
  String get actionEnroll => 'ابدأ البرنامج';

  @override
  String get actionContinueProgram => 'تابع البرنامج';

  @override
  String get actionLeaveProgram => 'مغادرة البرنامج';

  @override
  String get actionCancel => 'إلغاء';

  @override
  String get actionConfirm => 'تأكيد';

  @override
  String get actionLogSet => 'سجّل المجموعة';

  @override
  String get actionSkipSet => 'تخطَّ المجموعة';

  @override
  String get actionSkipRest => 'تخطَّ الراحة';

  @override
  String get actionExtendRest => '+20 ث';

  @override
  String get actionExtendRestSemantics => 'أضف 20 ثانية إلى هذه الراحة';

  @override
  String get actionPreviousSet => 'السابق';

  @override
  String get actionPreviousSetSemantics => 'عُد إلى المجموعة السابقة';

  @override
  String get actionSkipExercise => 'تخطَّ التمرين';

  @override
  String get actionSkipExerciseSemantics =>
      'تخطَّ ما تبقّى من هذا التمرين وانتقل إلى التالي';

  @override
  String get playerSkipExerciseConfirmTitle => 'تخطّي هذا التمرين؟';

  @override
  String playerSkipExerciseConfirmBody(int done, int total) {
    return 'المجموعات المسجّلة: $done من $total. ستبقى كما هي، وتُسجَّل بقية المجموعات متخطّاة.';
  }

  @override
  String get actionPause => 'إيقاف مؤقت';

  @override
  String get actionResume => 'استئناف';

  @override
  String get actionEndWorkout => 'إنهاء التمرين';

  @override
  String get actionKeepGoing => 'متابعة التمرين';

  @override
  String get actionLeaveForNow => 'الخروج الآن';

  @override
  String get actionEndOtherWorkout => 'أنهِ التمرين الآخر وتابع';

  @override
  String get actionDone => 'تم';

  @override
  String get actionKeepForLater => 'احتفظ به لاحقاً';

  @override
  String get actionDiscardUnsynced => 'تجاهل هذا التمرين';

  @override
  String get actionGoHome => 'الذهاب إلى اليوم';

  @override
  String get homeNoEnrollmentTitle => 'لا يوجد برنامج بعد';

  @override
  String get homeNoEnrollmentBody => 'اختر برنامجًا ليظهر تمرين اليوم هنا.';

  @override
  String get homeRestDayTitle => 'يوم راحة';

  @override
  String get homeRestDayBody => 'لا يوجد تمرين مجدول اليوم.';

  @override
  String homeNextWorkout(String label) {
    return 'التمرين التالي: $label';
  }

  @override
  String homeCatchUp(String label) {
    return 'لديك تمرين فائت يمكنك تعويضه: $label';
  }

  @override
  String get homeProgramCompletedTitle => 'اكتمل البرنامج';

  @override
  String get homeProgramCompletedBody =>
      'أنجزت كل أيام هذا البرنامج. تصفّح البرامج لاختيار برنامجك التالي.';

  @override
  String get homeTodayWorkoutTitle => 'تمرين اليوم';

  @override
  String get homeTodayWorkoutDone => 'أنجزت تمرين اليوم. أحسنت!';

  @override
  String get homeActiveWorkoutTitle => 'هناك تمرين جارٍ';

  @override
  String get homeActiveWorkoutBody => 'تابع من حيث توقفت.';

  @override
  String get homePendingSyncTitle => 'تمرين منتهٍ بانتظار المزامنة';

  @override
  String get homePendingSyncBody =>
      'محفوظ على هذا الجهاز وسيصل إلى الخادم عند عودة الاتصال.';

  @override
  String homeProgress(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$total تمرين',
      many: '$total تمرينًا',
      few: '$total تمارين',
      two: 'تمرينين',
      one: 'تمرين واحد',
      zero: '0 تمارين',
    );
    return 'أُنجز $done من $_temp0';
  }

  @override
  String get homeHeaderTitle => 'التمارين المنزلية';

  @override
  String get homeWeeklyGoalTitle => 'الهدف الأسبوعي';

  @override
  String homeWeeklyGoalCounter(int done, int total) {
    return '$done/$total';
  }

  @override
  String homeWeeklyGoalHelper(int remaining) {
    String _temp0 = intl.Intl.pluralLogic(
      remaining,
      locale: localeName,
      other: 'تبقّت $remaining جلسة لتحقيق هدفك هذا الأسبوع',
      few: 'تبقّت $remaining جلسات لتحقيق هدفك هذا الأسبوع',
      two: 'تبقّت جلستان لتحقيق هدفك هذا الأسبوع',
      one: 'تبقّت جلسة واحدة لتحقيق هدفك هذا الأسبوع',
      zero: 'حقّقت هدف هذا الأسبوع',
    );
    return '$_temp0';
  }

  @override
  String get homeProgramsTitle => 'تحدياتك';

  @override
  String get homeViewAll => 'عرض الكل';

  @override
  String get homeChallengeCta => 'ابدأ اليوم';

  @override
  String scheduleWeekDay(int week, int day) {
    return 'الأسبوع $week · اليوم $day';
  }

  @override
  String scheduleWeek(int week) {
    return 'الأسبوع $week';
  }

  @override
  String get scheduleDayCompleted => 'مكتمل';

  @override
  String get scheduleDayToday => 'اليوم';

  @override
  String get scheduleDayUpcoming => 'قادم';

  @override
  String get scheduleDayMissed => 'لم يُنجز بعد';

  @override
  String get scheduleDayActiveOnServer => 'جارٍ';

  @override
  String get scheduleNotYourProgram => 'هذا ليس برنامجك النشط.';

  @override
  String scheduleStartedOn(String date) {
    return 'بدأ في $date';
  }

  @override
  String get scheduleEmpty => 'لا توجد أيام مجدولة في هذا البرنامج.';

  @override
  String get programsEmpty => 'لا توجد برامج منشورة بعد.';

  @override
  String get programUnavailable => 'هذا البرنامج غير متاح.';

  @override
  String programDurationWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أسبوعًا',
      few: '$count أسابيع',
      two: 'أسبوعان',
      one: 'أسبوع واحد',
    );
    return '$_temp0';
  }

  @override
  String programSessionsPerWeek(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حصة في الأسبوع',
      few: '$count حصص في الأسبوع',
      two: 'حصتان في الأسبوع',
      one: 'حصة واحدة في الأسبوع',
    );
    return '$_temp0';
  }

  @override
  String get programEnrolledBadge => 'مشترك';

  @override
  String get programLeaveConfirmTitle => 'مغادرة هذا البرنامج؟';

  @override
  String get programLeaveConfirmBody =>
      'تبقى تمارينك المكتملة في سجلك. يمكنك البدء فيه مجدداً لاحقاً.';

  @override
  String get programNoDescription => 'لا يتوفر وصف.';

  @override
  String workoutEstimatedMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'حوالي $minutes دقيقة',
      many: 'حوالي $minutes دقيقة',
      few: 'حوالي $minutes دقائق',
      two: 'حوالي دقيقتين',
      one: 'حوالي دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String workoutExerciseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حركة',
      many: '$count حركة',
      few: '$count حركات',
      two: 'حركتان',
      one: 'حركة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get workoutUnavailable => 'هذا التمرين غير متاح.';

  @override
  String get workoutDayNotInProgram => 'هذا اليوم التدريبي ليس ضمن برنامجك.';

  @override
  String get workoutNoEnrollment => 'اختر برنامجًا قبل بدء تمرين.';

  @override
  String get workoutAlreadyRunning => 'هناك تمرين جارٍ بالفعل. استأنفه أولاً.';

  @override
  String get blockKindWarmup => 'إحماء';

  @override
  String get blockKindStraight => 'المجموعات الأساسية';

  @override
  String get blockKindCircuit => 'دائرة';

  @override
  String get blockKindCooldown => 'تهدئة';

  @override
  String get blockKindOther => 'مقطع';

  @override
  String workoutRounds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count جولة',
      few: '$count جولات',
      two: 'جولتان',
      one: 'جولة واحدة',
    );
    return '$_temp0';
  }

  @override
  String workoutSets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مجموعة',
      few: '$count مجموعات',
      two: 'مجموعتان',
      one: 'مجموعة واحدة',
    );
    return '$_temp0';
  }

  @override
  String workoutTargetRepsRange(String min, String max) {
    return '$min–$max تكرارًا';
  }

  @override
  String workoutTargetReps(String count) {
    return '$count تكرارًا';
  }

  @override
  String workoutTargetSeconds(String count) {
    return '$count ث';
  }

  @override
  String workoutTargetMetres(String count) {
    return '$count م';
  }

  @override
  String workoutLoadKg(String value) {
    return '$value كجم';
  }

  @override
  String workoutLoadLb(String value) {
    return '$value رطل';
  }

  @override
  String get workoutTargetUnknown => 'الهدف';

  @override
  String workoutRestSeconds(int seconds) {
    return 'راحة $seconds ث';
  }

  @override
  String workoutRestBetweenRounds(int seconds) {
    return '$seconds ث بين الجولات';
  }

  @override
  String get workoutExerciseFallback => 'تمرين';

  @override
  String get workoutSubstituted => 'مُستبدَل';

  @override
  String get workoutPreviewBlocksTitle => 'ما ستتمرن عليه';

  @override
  String playerSetOf(int set, int total) {
    return 'المجموعة $set من $total';
  }

  @override
  String playerRoundOf(int round, int total) {
    return 'الجولة $round من $total';
  }

  @override
  String playerProgress(int done, int total) {
    return '$done من $total مجموعات';
  }

  @override
  String get playerRestTitle => 'راحة';

  @override
  String playerNextUp(String name) {
    return 'التالي: $name';
  }

  @override
  String get playerNextTitle => 'التالي';

  @override
  String playerRestExtended(int seconds) {
    return 'مُدّدت الراحة $seconds ث';
  }

  @override
  String get playerEditingLoggedSet =>
      'سُجّلت هذه المجموعة. سجّلها مجددًا لتصحيحها.';

  @override
  String get playerPausedTitle => 'متوقف مؤقتاً';

  @override
  String get playerGetReadyTitle => 'استعد';

  @override
  String playerGetReadySemantics(int seconds) {
    return 'استعد. تبدأ المجموعة بعد $seconds ث';
  }

  @override
  String get actionStartNow => 'ابدأ الآن';

  @override
  String get playerActiveTime => 'الوقت النشط';

  @override
  String get playerRepsLabel => 'التكرارات';

  @override
  String get playerLoadLabel => 'الحمل (كجم)';

  @override
  String get playerLoadLabelImperial => 'الحمل (رطل)';

  @override
  String get playerDistanceLabel => 'المسافة (م)';

  @override
  String get playerDurationLabel => 'المدة (ث)';

  @override
  String playerStepperIncrease(String label) {
    return 'زيادة $label';
  }

  @override
  String playerStepperDecrease(String label) {
    return 'إنقاص $label';
  }

  @override
  String get playerOfflineNotice =>
      'غير متصل. مجموعاتك محفوظة على هذا الجهاز وستُزامَن عند عودة الاتصال.';

  @override
  String playerSyncFailedNotice(String message) {
    return 'فشلت المزامنة: $message';
  }

  @override
  String get playerConflictOtherSession =>
      'هناك تمرين آخر ما زال مفتوحاً على الخادم. أنهِه لمتابعة مزامنة هذا التمرين.';

  @override
  String get playerLeaveConfirmTitle => 'الخروج من التمرين؟';

  @override
  String get playerLeaveConfirmBody =>
      'تقدمك محفوظ. يمكنك الاستئناف من شاشة اليوم.';

  @override
  String get playerAbandonConfirmTitle => 'إنهاء هذا التمرين؟';

  @override
  String get playerAbandonConfirmBody =>
      'تبقى المجموعات التي سجّلتها. يُسجَّل التمرين على أنه غير مكتمل.';

  @override
  String get playerNoActiveWorkout => 'لا يوجد تمرين جارٍ.';

  @override
  String get playerResumedNotice =>
      'استُؤنف من حيث توقفت. توقف المؤقت أثناء إغلاق التطبيق.';

  @override
  String get playerMediaVideoUnavailable =>
      'تشغيل الفيديو غير متاح في هذه النسخة.';

  @override
  String get playerInstructionsLabel => 'التعليمات';

  @override
  String get playerInstructionsStepsTitle => 'طريقة الأداء';

  @override
  String get playerInstructionsCuesTitle => 'إرشادات الأداء';

  @override
  String get playerInstructionsClose => 'العودة للتمرين';

  @override
  String get playerLoggedSets => 'المجموعات المسجّلة';

  @override
  String playerLoggedSetLine(int set, String value) {
    return 'المجموعة $set: $value';
  }

  @override
  String get playerSkippedSet => 'متخطّاة';

  @override
  String get setOutcomeCreated => 'محفوظة';

  @override
  String get setOutcomeUpdated => 'محدَّثة';

  @override
  String get setOutcomeUnchanged => 'محفوظة مسبقاً';

  @override
  String get setSyncPending => 'بانتظار المزامنة';

  @override
  String setSyncFailed(String message) {
    return 'لم تُحفظ: $message';
  }

  @override
  String get summaryCompletedTitle => 'اكتمل التمرين';

  @override
  String get summaryAbandonedTitle => 'انتهى التمرين مبكراً';

  @override
  String get summaryFinishingTitle => 'جارٍ الإنهاء…';

  @override
  String summaryActiveDuration(String duration) {
    return 'الوقت النشط $duration';
  }

  @override
  String summaryCompletedSets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اكتملت $count مجموعة',
      few: 'اكتملت $count مجموعات',
      two: 'اكتملت مجموعتان',
      one: 'اكتملت مجموعة واحدة',
    );
    return '$_temp0';
  }

  @override
  String summarySkippedSets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تُخطّيت $count مجموعة',
      few: 'تُخطّيت $count مجموعات',
      two: 'تُخطّيت مجموعتان',
      one: 'تُخطّيت مجموعة واحدة',
      zero: 'لم تُتخطَّ أي مجموعة',
    );
    return '$_temp0';
  }

  @override
  String summaryTotalReps(int count) {
    return '$count تكرارًا في المجموع';
  }

  @override
  String summaryTotalVolume(String kg) {
    return 'الحجم الكلي $kg كجم';
  }

  @override
  String summaryTotalVolumeImperial(String lb) {
    return 'الحجم الكلي $lb رطل';
  }

  @override
  String summaryTotalDuration(int seconds) {
    return '$seconds ث من العمل الموقّت';
  }

  @override
  String get summarySyncPendingBody =>
      'محفوظ على هذا الجهاز. بانتظار تأكيد الخادم.';

  @override
  String get summarySyncedBody => 'حُفظ في سجلك.';

  @override
  String summarySyncFailedBody(String message) {
    return 'تعذّر الوصول إلى الخادم: $message';
  }

  @override
  String get summaryLocalTotalsNote =>
      'المجاميع من هذا الجهاز حتى يؤكدها الخادم.';

  @override
  String get summaryProgramCompleted =>
      'كان هذا آخر تمرين في برنامجك. اكتمل البرنامج!';

  @override
  String get summaryPlanProgressTitle => 'تقدم الخطة';

  @override
  String get summaryDiscardConfirmTitle => 'تجاهل هذا التمرين؟';

  @override
  String get summaryDiscardConfirmBody => 'لم يصل إلى الخادم ولن يظهر في سجلك.';

  @override
  String get navHome => 'اليوم';

  @override
  String get navExercises => 'التمارين';

  @override
  String get navPrograms => 'البرامج';

  @override
  String get navProgress => 'التقدم';

  @override
  String get navProfile => 'الملف الشخصي';

  @override
  String get shellTabTrain => 'تدريبي';

  @override
  String get shellTabDiscover => 'اكتشف';

  @override
  String get shellTabReports => 'تقرير';

  @override
  String get shellTabSettings => 'الإعدادات';

  @override
  String get screenLaunch => 'جارٍ تشغيل عزم';

  @override
  String get launchTagline => 'ابدأ اليوم. استمر بعزم.';

  @override
  String get screenAuth => 'تسجيل الدخول';

  @override
  String get screenOnboarding => 'إعداد تدريبك';

  @override
  String get screenExerciseDetail => 'التمرين';

  @override
  String get screenProgramDetail => 'البرنامج';

  @override
  String get screenSchedule => 'الجدول';

  @override
  String get screenWorkoutPreview => 'معاينة التمرين';

  @override
  String get screenWorkoutPlayer => 'التمرين';

  @override
  String get screenWorkoutSummary => 'ملخص التمرين';

  @override
  String get screenHistory => 'السجل';

  @override
  String get historyEmptyBody => 'سيظهر سجل تمارينك هنا بعد إكمال أول جلسة.';

  @override
  String get historyNoEnrollmentBody => 'ابدأ برنامجًا لتبني سجل تمارينك.';

  @override
  String get historySessionsTitle => 'الجلسات الأخيرة';

  @override
  String get historySessionStatusCompleted => 'مكتملة';

  @override
  String get historySessionStatusAbandoned => 'أُنهيت مبكرًا';

  @override
  String get historySessionStatusActive => 'قيد التنفيذ';

  @override
  String get progressStreakTitle => 'التتابع الحالي';

  @override
  String progressStreakDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم تدريب متتابع',
      many: '$count يومًا تدريب متتابعًا',
      few: '$count أيام تدريب متتابعة',
      two: 'يومان تدريب متتابعان',
      one: 'يوم تدريب متتابع واحد',
      zero: 'لا يوجد تتابع بعد',
    );
    return '$_temp0';
  }

  @override
  String get progressStreakCompletedToday => 'أُنجز تمرين اليوم';

  @override
  String get progressWeeklyGoalNoTarget =>
      'حدّد هدف أيام التدريب الأسبوعي في الإعداد الأولي لمتابعة هذا.';

  @override
  String get progressSessionsTitle => 'الجلسات';

  @override
  String get progressSessionsCompleted => 'مكتملة';

  @override
  String get progressSessionsAbandoned => 'أُنهيت مبكرًا';

  @override
  String get progressActiveDuration => 'وقت النشاط';

  @override
  String get progressSetsTitle => 'المجموعات';

  @override
  String get progressSetsCompleted => 'مجموعات مكتملة';

  @override
  String get progressSetsSkipped => 'مجموعات مُتخطّاة';

  @override
  String get progressTotalReps => 'إجمالي التكرارات';

  @override
  String get progressTotalVolume => 'إجمالي الحمل (كجم)';

  @override
  String get progressTotalVolumeImperial => 'إجمالي الحمل (رطل)';

  @override
  String get progressProgramsTitle => 'البرامج';

  @override
  String get progressNoProgramsBody => 'ابدأ برنامجًا لترى تقدّمك هنا.';

  @override
  String get progressUnnamedProgram => 'برنامج';

  @override
  String progressProgramDaysCounter(int done, int total) {
    return '$done/$total يوم';
  }

  @override
  String get progressProgramStatusActive => 'نشط';

  @override
  String get progressProgramStatusCompleted => 'مكتمل';

  @override
  String get progressProgramStatusAbandoned => 'مُغادَر';

  @override
  String get screenNotFound => 'الصفحة غير موجودة';

  @override
  String get foundationPlaceholder =>
      'هذه الشاشة جزء من أساس الجلسة S05، ويأتي محتواها في جلسة لاحقة.';

  @override
  String get foundationBackendMock => 'خادم وهمي (بيانات العقود)';

  @override
  String foundationRoute(String path) {
    return 'المسار: $path';
  }

  @override
  String get error_kind_network =>
      'لا يوجد اتصال. تحقق من الشبكة ثم أعد المحاولة.';

  @override
  String get error_kind_auth_expired =>
      'انتهت جلستك. سجّل الدخول من جديد للمتابعة.';

  @override
  String get error_kind_forbidden => 'لا تملك صلاحية الوصول إلى هذا.';

  @override
  String get error_kind_not_found => 'لم يعد هذا متاحاً.';

  @override
  String get error_kind_conflict =>
      'تغيّر هذا في مكان آخر. حدّث البيانات ثم أعد المحاولة.';

  @override
  String get error_kind_validation => 'بعض البيانات غير صحيحة.';

  @override
  String get error_kind_precondition => 'أكمل الخطوة السابقة أولاً.';

  @override
  String get error_kind_server => 'حدث خطأ لدينا. أعد المحاولة بعد قليل.';

  @override
  String get error_kind_unknown => 'حدث خطأ. أعد المحاولة.';

  @override
  String get error_auth_required => 'سجّل الدخول للمتابعة.';

  @override
  String get error_entitlement_required => 'هذا المحتوى غير مشمول في صلاحيتك.';

  @override
  String get error_release_not_available => 'لم يعد هذا المحتوى منشوراً.';

  @override
  String get error_enrollment_not_found =>
      'هذا التسجيل في البرنامج لم يعد موجوداً.';

  @override
  String get error_program_day_not_found =>
      'هذا اليوم التدريبي ليس ضمن برنامجك.';

  @override
  String get error_session_not_found => 'لم يتم العثور على هذا التمرين.';

  @override
  String get error_enrollment_active_exists =>
      'أنت مشترك في برنامج بالفعل. غادره قبل بدء برنامج آخر.';

  @override
  String get error_enrollment_not_active =>
      'هذا التسجيل في البرنامج لم يعد نشطاً.';

  @override
  String get error_session_active_exists =>
      'هناك تمرين جارٍ بالفعل. استأنفه أو أنهه أولاً.';

  @override
  String get error_session_not_active => 'هذا التمرين لم يعد جارياً.';

  @override
  String get error_set_slot_conflict => 'تم تسجيل هذه المجموعة مسبقاً.';

  @override
  String get error_idempotency_payload_mismatch =>
      'هذا الطلب لا يطابق الطلب المُرسل سابقاً.';

  @override
  String get error_onboarding_incomplete => 'أكمل إعداد ملفك الشخصي أولاً.';

  @override
  String get error_consents_missing => 'وافق على المستندات المطلوبة للمتابعة.';

  @override
  String get error_payload_too_large =>
      'تم إرسال بيانات أكثر من اللازم دفعة واحدة.';

  @override
  String get error_invalid_argument => 'قيمة مطلوبة غير موجودة.';

  @override
  String get error_timestamp_out_of_range => 'هذا الوقت خارج النطاق المسموح.';

  @override
  String get error_session_duration_invalid => 'مدة التمرين غير صحيحة.';

  @override
  String get error_substitution_invalid =>
      'لا يمكن استبدال التمرين المقرر بهذا التمرين.';

  @override
  String get error_set_log_invalid => 'إحدى المجموعات المسجّلة غير صحيحة.';

  @override
  String get error_consent_version_not_current =>
      'تم تحديث هذه المستندات. أعد التحميل ووافق على النسخة الحالية.';

  @override
  String get error_profile_timezone_invalid => 'المنطقة الزمنية غير معروفة.';

  @override
  String get error_profile_invalid => 'بعض بيانات الملف الشخصي غير صحيحة.';

  @override
  String get programUpdatedTitle => 'تم تحديث البرنامج';

  @override
  String get programUpdatedBody =>
      'نُشرت نسخة أحدث من هذا البرنامج. خطتك الحالية تستمر كما هي ويبقى تقدمك محفوظاً.';

  @override
  String playerStartRefusedNotice(String message) {
    return 'تعذّر تسجيل هذا التمرين: $message';
  }

  @override
  String get summaryClosedElsewhere =>
      'أُغلق هذا التمرين من جهاز أو جلسة أخرى، والمعروض هو سجل الخادم.';

  @override
  String get authResetRequestedTitle => 'تحقق من بريدك';

  @override
  String get settingsRowLanguage => 'اللغة';

  @override
  String get settingsRowTheme => 'الوضع الداكن';

  @override
  String get settingsRowSounds => 'الأصوات';

  @override
  String get settingsRowPrivacyTerms => 'الخصوصية والشروط';

  @override
  String get settingsRowAbout => 'حول التطبيق';

  @override
  String get settingsRowWeeklyGoal => 'الهدف الأسبوعي';

  @override
  String get settingsRowAccount => 'الحساب';

  @override
  String get settingsAccountCardTitle => 'حسابك';

  @override
  String get settingsNoDisplayName => 'لم يُحدَّد اسم بعد';

  @override
  String get settingsAboutVersionRow => 'الإصدار';

  @override
  String get settingsAboutVersionValue => '0.1';

  @override
  String get settingsAboutSupportRow => 'التواصل والدعم';

  @override
  String get settingsAboutSupportValue => 'support@azm.app';

  @override
  String get settingsAboutLicensesRow => 'التراخيص';

  @override
  String get settingsAboutWebsiteRow => 'الموقع';

  @override
  String get settingsAboutWebsiteComingSoon => 'سيُضاف قبل الإطلاق';

  @override
  String get settingsAccountSignedInBadge => 'أنت مسجّل الدخول';

  @override
  String get settingsAccountDeleteRowTitle => 'إدارة البيانات وحذف الحساب';

  @override
  String get settingsAccountDeleteRowSubtitle => 'حذف حسابك وكل بياناته';

  @override
  String get settingsWeeklyGoalHint =>
      'اختر عدد أيام التدريب في الأسبوع. يمكنك تغييره لاحقاً.';

  @override
  String get actionSaveGoal => 'حفظ الهدف';

  @override
  String get homeSuggestedProgramTitle => 'برنامج مقترح';

  @override
  String get programSuitsYou => 'مناسب لك';

  @override
  String get actionViewProgram => 'عرض البرنامج';

  @override
  String get actionChooseNextProgram => 'اختر برنامجك التالي';

  @override
  String get homeChallengeDetails => 'التفاصيل';

  @override
  String get welcomeTitle => 'قبل أن تبدأ';

  @override
  String get welcomeHeadline => 'تمرينك الأول بلا حساب';

  @override
  String get welcomeIntro =>
      'أكّد النقاط الأربع أدناه لتتدرّب كضيف. يمكنك حفظ تقدّمك لاحقًا بحساب Google أو بريدك الإلكتروني.';

  @override
  String get welcomeConsentsTitle => 'يُرجى تأكيد كل نقطة';

  @override
  String get welcomeGuestNote =>
      'بصفتك ضيفًا، تُحفظ بيانات تدريبك على خوادم عزم بمعرّف مجهول، وتُحذف بعد 30 يومًا دون استخدام. حفظ تقدّمك بحساب Google أو ببريد إلكتروني يُبقيها. استخدام Google اختياري. التفاصيل في سياسة الخصوصية.';

  @override
  String get welcomeStart => 'ابدأ التدريب';

  @override
  String get welcomeStartHint => 'أكّد النقاط الأربع للمتابعة.';

  @override
  String get welcomeHaveAccount => 'لدي حساب بالفعل';

  @override
  String get welcomeOfflineMessage =>
      'أنت غير متصل. اتصل بالإنترنت لتبدأ؛ لم يُحفظ أي شيء بعد.';

  @override
  String get authActionContinueWithGoogle => 'المتابعة باستخدام Google';

  @override
  String get authLinkStartAsGuest => 'جديد في عزم؟ ابدأ بلا حساب';

  @override
  String get authErrorIdentityAlreadyExists =>
      'حساب Google هذا مرتبط بحساب آخر في عزم.';

  @override
  String get authErrorGoogleUnavailable =>
      'تسجيل الدخول باستخدام Google غير متاح حاليًا.';

  @override
  String get authErrorGoogleCancelled => 'أُلغي تسجيل الدخول باستخدام Google.';

  @override
  String get onboardingGuestIntro =>
      'ثلاثة أسئلة سريعة لنقترح عليك برنامجًا. اخترنا لك بداية هادئة، ويمكنك تغيير أي إجابة.';

  @override
  String get saveProgressTitle => 'احفظ تقدّمك';

  @override
  String get saveProgressBody =>
      'أنت تتدرّب كضيف. اربط حساب Google أو بريدًا إلكترونيًا ليبقى سجلّك لك على أي هاتف.';

  @override
  String get saveProgressGuestRetention =>
      'تُحذف بيانات الضيف بعد 30 يومًا دون استخدام.';

  @override
  String get saveProgressOrEmail => 'أو استخدم بريدك الإلكتروني';

  @override
  String get saveProgressWithEmail => 'احفظ بالبريد الإلكتروني';

  @override
  String get saveProgressNotNow => 'ليس الآن';

  @override
  String get saveProgressEmailSentTitle => 'تحقّق من بريدك';

  @override
  String saveProgressEmailSentBody(String email) {
    return 'أرسلنا رابطًا إلى $email. افتحه على هذا الهاتف لإكمال حفظ تقدّمك، ثم عيّن كلمة مرور من الإعدادات ← الحساب.';
  }

  @override
  String get saveProgressSavedTitle => 'حُفظ تقدّمك';

  @override
  String get saveProgressSavedBody =>
      'أصبح سجلّك مرتبطًا بحسابك، ولم يُفقد شيء.';

  @override
  String get saveProgressConflictTitle => 'هذا الحساب موجود بالفعل';

  @override
  String get saveProgressConflictBody =>
      'هذا البريد أو حساب Google مرتبط بحساب في عزم. لا يمكن دمج الحسابات: إذا سجّلت الدخول إليه فلن ينتقل معك التقدّم الذي أحرزته على هذا الهاتف كضيف.';

  @override
  String get saveProgressConflictWorkoutRunning =>
      'أنهِ تمرينك الحالي أو أوقفه أولًا.';

  @override
  String get saveProgressConflictSignIn => 'سجّل الدخول إلى ذلك الحساب';

  @override
  String get saveProgressConflictKeepGuest => 'تابع التدريب كضيف';

  @override
  String get settingsAccountGuestBadge => 'أنت تتدرّب كضيف';

  @override
  String get settingsAccountSetPassword => 'عيّن كلمة مرور';

  @override
  String get settingsAccountSavePassword => 'احفظ كلمة المرور';

  @override
  String get settingsAccountPasswordSaved => 'حُفظت كلمة المرور.';

  @override
  String onboardingStepProgress(int current, int total) {
    return 'السؤال $current من $total';
  }

  @override
  String get actionNext => 'التالي';

  @override
  String get actionBack => 'رجوع';

  @override
  String get actionEdit => 'تعديل';

  @override
  String get onboardingPlanReadyTitle => 'خطتك جاهزة';

  @override
  String get onboardingPlanReadySubtitle =>
      'هذا ما سنبدأ به. يمكنك تغيير أي شيء من الإعدادات لاحقًا.';

  @override
  String onboardingPlanReadyGoalRow(String value) {
    return 'الهدف: $value';
  }

  @override
  String onboardingPlanReadyLevelRow(String value) {
    return 'المستوى: $value';
  }

  @override
  String onboardingPlanReadyEquipmentRow(String value) {
    return 'المعدات: $value';
  }

  @override
  String onboardingPlanReadyDaysRow(String value) {
    return 'أيام التدريب: $value';
  }

  @override
  String onboardingPlanReadyDurationRow(String value) {
    return 'مدة الحصة: $value';
  }

  @override
  String get onboardingPlanReadyNoEquipment => 'وزن الجسم فقط';

  @override
  String get onboardingGoalsEmptyTitle => 'لا توجد أهداف لاختيارها';

  @override
  String get onboardingGoalsEmptyMessage =>
      'تعذّر تحميل الأهداف. يمكن التحقق من الاتصال وإعادة المحاولة.';

  @override
  String get onboardingEquipmentEmptyMessage =>
      'لا توجد معدات لعرضها. معظم التمارين تعتمد على وزن الجسم فقط، فيمكنك الاستمرار.';

  @override
  String get paywallTitle => 'تمرّن بلا حدود مع بريميوم';

  @override
  String get paywallSubtitle => 'كل البرامج، الحالية والجديدة عند صدورها.';

  @override
  String get paywallBenefitPrograms =>
      'كل برامج بريميوم، ومنها القوة بالدمبل واللياقة المتقدمة';

  @override
  String get paywallBenefitNew => 'البرامج الجديدة فور صدورها';

  @override
  String get paywallBenefitFreeStays =>
      'مكتبة التمارين والبرامج المجانية وسجلّك تبقى مجانية';

  @override
  String get paywallClose => 'إغلاق';

  @override
  String get paywallPlanAnnual => 'سنوي';

  @override
  String get paywallPlanMonthly => 'شهري';

  @override
  String paywallAnnualTrialTerms(int days, String price) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days يوم',
      many: '$days يومًا',
      few: '$days أيام',
      two: 'يومين',
      one: 'يوم واحد',
    );
    return 'تجربة مجانية لمدة $_temp0، ثم $price سنويًا. يتجدد كل سنة حتى تلغيه.';
  }

  @override
  String paywallAnnualTerms(String price) {
    return '$price سنويًا. يتجدد كل سنة حتى تلغيه.';
  }

  @override
  String paywallMonthlyTerms(String price) {
    return '$price شهريًا. يتجدد كل شهر حتى تلغيه.';
  }

  @override
  String get paywallRenewalTerms =>
      'يُخصم المبلغ من حسابك في Google Play. يتجدد الاشتراك تلقائيًا ما لم تلغه قبل نهاية الفترة بـ 24 ساعة على الأقل. يمكنك الإلغاء في أي وقت من Google Play.';

  @override
  String get paywallPlansError =>
      'تعذّر تحميل الخطط من المتجر. يمكن التحقق من الاتصال وإعادة المحاولة.';

  @override
  String get paywallPlansEmpty => 'لا توجد خطط متاحة الآن.';

  @override
  String get paywallPurchase => 'اشترك';

  @override
  String get paywallComingSoon => 'قريبًا';

  @override
  String get paywallComingSoonBody =>
      'الاشتراكات تُفتح قريبًا. لا يُخصم أي مبلغ اليوم.';

  @override
  String get paywallRestore => 'استعادة المشتريات';

  @override
  String get paywallRestoreDone => 'تمت استعادة مشترياتك.';

  @override
  String get paywallRestoreNone => 'لا توجد مشتريات لاستعادتها لهذا الحساب.';

  @override
  String get paywallRestoreUnavailable =>
      'استعادة المشتريات غير متاحة الآن. يمكن المحاولة لاحقًا.';

  @override
  String get paywallGuestTitle => 'احفظ تقدّمك أولًا';

  @override
  String get paywallGuestBody =>
      'الاشتراك مرتبط بحساب. حفظ تقدّمك يُبقي بريميوم لك على أي جهاز.';

  @override
  String get paywallGuestAction => 'حفظ التقدّم';

  @override
  String get paywallFoundersTitle => 'عضوية المؤسسين';

  @override
  String paywallFoundersBody(String date) {
    return 'لديك بريميوم حتى $date.';
  }

  @override
  String paywallFoundersEndingBody(int days, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'تنتهي عضوية المؤسسين بعد $days يومًا، في $date.',
      few: 'تنتهي عضوية المؤسسين بعد $days أيام، في $date.',
      two: 'تنتهي عضوية المؤسسين بعد يومين، في $date.',
      one: 'تنتهي عضوية المؤسسين بعد يوم واحد، في $date.',
      zero: 'تنتهي عضوية المؤسسين اليوم ($date).',
    );
    return '$_temp0 بعدها تبقى البرامج المجانية لك.';
  }

  @override
  String get paywallPremiumBadge => 'بريميوم';

  @override
  String get paywallLockedBody =>
      'هذا البرنامج ضمن بريميوم. يمكنك تصفحه، والتسجيل فيه يحتاج بريميوم.';

  @override
  String get paywallUnlockAction => 'افتح مع بريميوم';

  @override
  String get freeWorkoutDiscoverTitle => 'التمارين الجاهزة';

  @override
  String get freeWorkoutDiscoverSubtitle =>
      'تمارين حسب منطقة الجسم والمستوى، دون برنامج';

  @override
  String get freeWorkoutListTitle => 'التمارين الجاهزة';

  @override
  String get freeWorkoutFocusLabel => 'منطقة الجسم';

  @override
  String get freeWorkoutLevelLabel => 'المستوى';

  @override
  String get freeWorkoutFocusFullBody => 'الجسم كاملاً';

  @override
  String get freeWorkoutFocusUpperBody => 'الجزء العلوي';

  @override
  String get freeWorkoutFocusLowerBody => 'الجزء السفلي';

  @override
  String get freeWorkoutFocusCore => 'الجذع';

  @override
  String get freeWorkoutFocusConditioning => 'لياقة وتحمّل';

  @override
  String freeWorkoutRowMeta(int minutes, String level) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      many: '$minutes دقيقة',
      few: '$minutes دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
    );
    return '$_temp0 · $level';
  }

  @override
  String get freeWorkoutPremium => 'بريميوم';

  @override
  String freeWorkoutLockedLabel(String title) {
    return '$title، بريميوم، مقفل';
  }

  @override
  String get freeWorkoutEmptyCellTitle => 'لا يوجد تمرين بهذا المستوى بعد';

  @override
  String get freeWorkoutEmptyCellMessage =>
      'يمكن تجربة مستوى آخر لمنطقة الجسم هذه.';

  @override
  String freeWorkoutEmptyCellAction(String level) {
    return 'عرض $level';
  }

  @override
  String get freeWorkoutOfflineTitle => 'لا يوجد اتصال بالإنترنت';

  @override
  String get freeWorkoutOfflineMessage =>
      'يلزم اتصال بالإنترنت لعرض التمارين الجاهزة.';

  @override
  String get freeWorkoutErrorTitle => 'تعذّر تحميل التمارين';

  @override
  String get freeWorkoutHistoryChip => 'تمرين حر';

  @override
  String get freeWorkoutNotFound => 'هذا التمرين لم يعد متاحًا.';

  @override
  String get reminderNotificationTitle => 'موعد تمرينك';

  @override
  String get reminderNotificationBody => 'حان وقت جلسة اليوم، وبضع دقائق تكفي.';

  @override
  String get reminderSnoozeAction => 'ذكّرني بعد 30 دقيقة';

  @override
  String get reminderChannelName => 'تذكيرات التمرين';

  @override
  String get reminderChannelDescription =>
      'تذكيرات في مواعيد التمرين المختارة.';

  @override
  String get reminderSettingsRow => 'تذكير التمرين';

  @override
  String get reminderSettingsValueOn => 'مفعّلة';

  @override
  String get reminderSettingsValueOff => 'متوقفة';

  @override
  String get reminderSettingsValueSilenced => 'الإشعارات غير مفعّلة';

  @override
  String get reminderEmptyTitle => 'لا توجد تذكيرات بعد';

  @override
  String get reminderEmptyBody =>
      'تذكير في الوقت والأيام التي تناسب تدريبك. يصلك قرابة ذلك الوقت، ويمكن إيقافه بلمسة واحدة.';

  @override
  String get reminderAddAction => 'إضافة تذكير';

  @override
  String get reminderLimitReached => 'يمكن الاحتفاظ بخمسة تذكيرات كحد أقصى.';

  @override
  String reminderNextLabel(String when) {
    return 'التالي: $when';
  }

  @override
  String get reminderNotScheduled => 'غير مجدول';

  @override
  String get reminderEveryDay => 'كل يوم';

  @override
  String get reminderListSeparator => '، ';

  @override
  String get reminderDeleteAction => 'حذف التذكير';

  @override
  String reminderSwitchSemantics(String time) {
    return 'تذكير الساعة $time';
  }

  @override
  String get reminderLoadErrorTitle => 'تعذّر تحميل التذكيرات';

  @override
  String get reminderLoadErrorBody => 'لم يتغيّر شيء. يمكن إعادة المحاولة.';

  @override
  String get reminderUnreadableNotice =>
      'تعذّرت قراءة التذكيرات المحفوظة، لذلك لا يوجد تذكير مجدول. إضافة تذكير جديد تستبدلها.';

  @override
  String get reminderAroundNote =>
      'يصل التذكير قرابة الوقت المختار وليس بالدقيقة.';

  @override
  String get reminderOemHelp =>
      'بعض الهواتف توقف التطبيقات في الخلفية، فقد يتأخر التذكير أو لا يصل. يتحكم في ذلك إعداد البطارية في الهاتف.';

  @override
  String get reminderDeniedTitle => 'الإشعارات غير مفعّلة';

  @override
  String get reminderDeniedBody =>
      'تذكيراتك محفوظة لكنها صامتة. يمكن تفعيل الإشعارات من إعدادات الجهاز.';

  @override
  String get reminderOpenSettingsAction => 'فتح إعدادات الإشعارات';

  @override
  String get reminderExplainTitle => 'تذكير من عزم في الوقت المناسب';

  @override
  String get reminderExplainBody =>
      'تذكير واحد في الوقت المختار، لا أكثر، ومن دون أي عروض.';

  @override
  String get reminderExplainPointTitle => 'فقط في الأوقات المختارة';

  @override
  String get reminderExplainPointBody => 'لا إشعارات عشوائية ولا عروض.';

  @override
  String get reminderExplainPreviewLabel => 'معاينة التذكير';

  @override
  String get reminderExplainEnable => 'تفعيل التذكيرات';

  @override
  String get reminderExplainNotNow => 'ليس الآن';

  @override
  String get reminderPermissionErrorTitle => 'تعذّر طلب الإذن';

  @override
  String get reminderPermissionErrorBody =>
      'لم يُحفظ شيء. يمكن إعادة المحاولة.';

  @override
  String get reminderEditorNewTitle => 'تذكير جديد';

  @override
  String get reminderEditorEditTitle => 'تعديل التذكير';

  @override
  String get reminderEditorDays => 'أيام التدريب';

  @override
  String get reminderEditorTime => 'وقت التذكير';

  @override
  String get reminderEditorTimeHint => 'يُفضَّل وقت يناسب مواعيد الصلاة.';

  @override
  String reminderEditorChangeTime(String time) {
    return 'تغيير وقت التذكير، الآن $time';
  }

  @override
  String get reminderEditorSave => 'حفظ التذكير';

  @override
  String get reminderEditorNoDays => 'يلزم اختيار يوم واحد على الأقل.';

  @override
  String reminderEditorDayFull(String day) {
    return 'في يوم $day ثلاثة تذكيرات بالفعل.';
  }

  @override
  String get reminderSaveError => 'تعذّر الحفظ. يمكن إعادة المحاولة.';

  @override
  String reminderWeekdaySelected(String day) {
    return '$day، محدد';
  }

  @override
  String reminderWeekdayNotSelected(String day) {
    return '$day، غير محدد';
  }

  @override
  String get paywallOfferWorkoutTitle => 'أنهيت ثلاثة تمارين';

  @override
  String get paywallOfferWorkoutBody =>
      'هذه عادة حقيقية تتكوّن. ومتى أردت المزيد، يضيف بريميوم برامج أكثر.';

  @override
  String get paywallOfferWelcomeTitle => 'أهلًا بعودتك';

  @override
  String get paywallOfferWelcomeBody =>
      'برامجك المجانية جاهزة. ومتى أردت المزيد، يضيف بريميوم برامج أكثر.';

  @override
  String get paywallOfferSeePlans => 'عرض خطط بريميوم';

  @override
  String get paywallOfferNotNow => 'ليس الآن';

  @override
  String get paywallOfferPlayerLocked =>
      'هذا التمرين ضمن بريميوم، فلا يمكن حفظه بدونه. يمكن الاطلاع على الخطط أو تجاهل التمرين.';

  @override
  String get freeWorkoutPlayerMoreWorkouts => 'تمارين أخرى';

  @override
  String freeWorkoutPlayerHomeResumeBody(String title) {
    return 'متابعة «$title» من حيث توقفت.';
  }

  @override
  String get reminderOfferTitle => 'تذكير بتمرينك القادم';

  @override
  String get reminderOfferBody =>
      'بتحديد الأيام والوقت يذكّرك عزم بالتمرين، ويمكن تغيير ذلك في أي وقت من الإعدادات.';

  @override
  String get reminderOfferPickTime => 'تحديد الوقت';

  @override
  String get reminderOfferNotNow => 'ليس الآن';

  @override
  String coreFixExerciseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حركة',
      many: '$count حركة',
      few: '$count حركات',
      two: 'حركتان',
      one: 'حركة واحدة',
      zero: 'بلا حركات',
    );
    return '$_temp0';
  }

  @override
  String get coreFixWorkoutsWithExercise => 'التمارين التي تحوي هذه الحركة';

  @override
  String get coreFixWorkoutsWithExerciseEmpty =>
      'لا يوجد تمرين يحوي هذه الحركة بعد.';

  @override
  String get coreFixWorkoutsWithExerciseError => 'تعذّر تحميل التمارين.';

  @override
  String get coreFixWorkoutInYourProgram => 'ضمن برنامجك';

  @override
  String get coreFixWorkoutInProgram => 'ضمن برنامج';

  @override
  String get coreFixWorkoutFree => 'تمرين جاهز';

  @override
  String coreFixWorkoutMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      many: '$minutes دقيقة',
      few: '$minutes دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get feedbackFeelTitle => 'كيف كان التمرين؟';

  @override
  String get feedbackFeelTooEasy => 'سهل جداً';

  @override
  String get feedbackFeelJustRight => 'مناسب';

  @override
  String get feedbackFeelTooHard => 'صعب جداً';

  @override
  String get feedbackSkip => 'تخطّي';

  @override
  String get feedbackFeelThanks => 'شكراً، سنستخدم إجابتك لاقتراح ما يناسبك.';

  @override
  String get feedbackQuitTitle => 'لماذا توقفت؟';

  @override
  String get feedbackQuitSubtitle => 'اختياري، ويساعدنا على تحسين خطتك';

  @override
  String get feedbackQuitJustLooking => 'كنت أتصفح فقط';

  @override
  String get feedbackQuitTooHard => 'التمرين صعب جداً';

  @override
  String get feedbackQuitDontKnowHow => 'لا أعرف كيف أؤدي التمارين';

  @override
  String get feedbackQuitNoTime => 'ليس لدي وقت الآن';

  @override
  String get feedbackQuitPain => 'شعرت بألم أو انزعاج';

  @override
  String get feedbackQuitOther => 'سبب آخر';

  @override
  String get feedbackPainSafety =>
      'توقف عن التمرين الآن. إذا كان الألم شديداً أو استمر، استشر طبيباً أو أخصائي علاج طبيعي.';

  @override
  String get feedbackDontKnowHowHint =>
      'في المرة القادمة، تعرض أيقونة الكتاب بجانب اسم التمرين طريقة أدائه.';

  @override
  String get feedbackSuggestHarder =>
      'آخر تمرينين كانا سهلين عليك. هل نجعل الخطة أصعب قليلاً؟';

  @override
  String get feedbackSuggestEasier =>
      'آخر تمرينين كانا صعبين عليك. هل نجعل الخطة أسهل قليلاً؟';

  @override
  String get feedbackSuggestPreview => 'عرض التغيير';

  @override
  String get feedbackSuggestNotNow => 'ليس الآن';

  @override
  String get feedbackLevelAppliesNext => 'يُطبَّق من التمرين القادم';

  @override
  String substitutionInsteadOf(String exercise) {
    return 'بدلًا من $exercise';
  }

  @override
  String get error_feedback_invalid => 'تعذّر حفظ إجابتك لهذا التمرين.';

  @override
  String get error_adjustment_invalid =>
      'لا يمكن إجراء هذا التعديل على الخطة الآن.';

  @override
  String get error_adjustment_unavailable => 'تعديل صعوبة الخطة غير متاح بعد.';

  @override
  String get adjustPlanTitle => 'تعديل صعوبة الخطة';

  @override
  String adjustPlanCurrent(String level) {
    return 'الصعوبة الحالية: $level';
  }

  @override
  String get adjustLevelMuchEasier => 'أسهل بكثير';

  @override
  String get adjustLevelLittleEasier => 'أسهل قليلاً';

  @override
  String get adjustLevelAsDesigned => 'كما صُممت';

  @override
  String get adjustLevelLittleHarder => 'أصعب قليلاً';

  @override
  String get adjustLevelMuchHarder => 'أصعب بكثير';

  @override
  String get adjustBackToOriginal => 'العودة إلى الخطة الأصلية';

  @override
  String get adjustLimitReached => 'هذا أقصى تعديل متاح';

  @override
  String adjustPreviewTitle(String level) {
    return 'معاينة: $level';
  }

  @override
  String get adjustColumnExercise => 'التمرين';

  @override
  String get adjustColumnNow => 'الآن';

  @override
  String get adjustColumnAfter => 'بعد التعديل';

  @override
  String adjustTargetSets(String target, String sets) {
    return '$target × $sets';
  }

  @override
  String adjustRowSemantics(String exercise, String now, String after) {
    return '$exercise، الآن $now، بعد التعديل $after';
  }

  @override
  String adjustWorkoutDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
    );
    return '$_temp0';
  }

  @override
  String get adjustNoteWarmup => 'الإحماء والتهدئة لا تتغير.';

  @override
  String get adjustNoteCompleted => 'التمارين المكتملة لا تتغير.';

  @override
  String adjustAppliesToDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ينطبق على $count يوم تدريب متبقٍ',
      many: 'ينطبق على $count يومًا تدريبيًا متبقيًا',
      few: 'ينطبق على $count أيام تدريب متبقية',
      two: 'ينطبق على يومَي تدريب متبقيين',
      one: 'ينطبق على يوم تدريب واحد متبقٍ',
    );
    return '$_temp0';
  }

  @override
  String get adjustNothingRemaining => 'لا توجد تمارين متبقية لتعديلها.';

  @override
  String get adjustApply => 'تطبيق';

  @override
  String get adjustCancel => 'إلغاء';

  @override
  String get adjustOffline => 'يلزم اتصال بالإنترنت لتعديل الخطة';

  @override
  String get adjustUpdated => 'تم تعديل خطتك';

  @override
  String get adjustUndo => 'تراجع';

  @override
  String get adjustUndoLast => 'التراجع عن آخر تعديل';

  @override
  String adjustedLabel(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'muchEasier': 'معدّلة: أسهل بكثير',
      'littleEasier': 'معدّلة: أسهل قليلاً',
      'littleHarder': 'معدّلة: أصعب قليلاً',
      'muchHarder': 'معدّلة: أصعب بكثير',
      'other': 'معدّلة',
    });
    return '$_temp0';
  }

  @override
  String get accountDeletionTitle => 'حذف الحساب';

  @override
  String get accountDeletionWarningTitle => 'حذف نهائي';

  @override
  String get accountDeletionWarningBody =>
      'سيُحذف حسابك وكل بياناته من خوادمنا ومن هذا الجهاز. لا يمكن التراجع عن ذلك.';

  @override
  String get accountDeletionScopeTitle => 'ما الذي يُحذف';

  @override
  String get accountDeletionScopeBody =>
      'ملفك وأهدافك وموافقاتك؛ برامجك وتعديلات خطتك؛ كل تمرين ومجموعة وإجابة سجّلتها؛ أي عضوية؛ والتذكيرات والإعدادات المحفوظة على هذا الجهاز.';

  @override
  String get accountDeletionConfirm => 'أفهم أن حسابي وبياناته ستُحذف نهائيًا.';

  @override
  String get accountDeletionAction => 'حذف حسابي';

  @override
  String get accountDeletionChecking => 'جارٍ التحقق من الاتصال…';

  @override
  String get accountDeletionOfflineTitle => 'يلزم اتصال بالإنترنت للحذف';

  @override
  String get accountDeletionOfflineBody =>
      'يحتاج حذف الحساب إلى اتصال بالإنترنت. بعد الاتصال يمكن إعادة المحاولة. لم يُحذف شيء.';

  @override
  String get accountDeletionDeleting => 'جارٍ حذف حسابك…';

  @override
  String get accountDeletionFailedTitle => 'لم يُحذف حسابك';

  @override
  String get accountDeletionDoneTitle => 'حُذف حسابك';

  @override
  String get accountDeletionDoneBody =>
      'لم يعد لدينا ولا على هذا الجهاز أي شيء من بياناتك.';

  @override
  String accountDeletionHelp(String supportEmail) {
    return 'تحتاج مساعدة؟ راسلنا على $supportEmail.';
  }

  @override
  String get ux1PaywallWorkoutSubtitle =>
      'هذا التمرين ضمن بريميوم، مع كل التمارين الجاهزة والبرامج المميّزة الأخرى.';

  @override
  String get ux1PaywallWorkoutBenefitPremium =>
      'كل التمارين الجاهزة والبرامج في بريميوم، ومنها تمارين الدمبل والكيتلبل';

  @override
  String get ux1PaywallWorkoutBenefitNew =>
      'التمارين الجاهزة والبرامج الجديدة فور صدورها';

  @override
  String get ux1PaywallWorkoutBenefitFreeStays =>
      'مكتبة التمارين والتمارين الجاهزة والبرامج المجانية وسجلّك تبقى مجانية';

  @override
  String get ux1HomeTryFreeWorkout => 'أو جرّب تمرينًا جاهزًا';

  @override
  String get fb2cEasierPlanOffer => 'هل تريد جعل الخطة أسهل؟';

  @override
  String get fb2cEasierPlanBody =>
      'سترى التغيير قبل تطبيقه، ويبدأ من التمرين القادم.';

  @override
  String get fb2cPainEndAndPreview => 'إنهاء وعرض خطة أسهل';

  @override
  String get sec1AgeRefusedBack => 'العودة إلى سؤال العمر';

  @override
  String get ux2OfflineTitle => 'أنت غير متصل بالإنترنت';

  @override
  String ux2AdjustStackedNow(String value) {
    return 'الآن: $value';
  }

  @override
  String ux2AdjustStackedAfter(String value) {
    return 'بعد التعديل: $value';
  }

  @override
  String get ux2PainPreviewEasier => 'عرض خطة أسهل';

  @override
  String get ux2Busy => 'يُرجى الانتظار';

  @override
  String ux2FreeWorkoutRowSemantics(String title, String meta) {
    return '$title، $meta';
  }

  @override
  String get ux2FreeWorkoutsEmpty => 'لا توجد تمارين جاهزة متاحة حاليًا.';

  @override
  String ux2AccountDeletionFailed(String message) {
    return 'لم يُحذف حسابك. $message';
  }

  @override
  String ux2ReminderNextWhen(String date, String time) {
    return '$date $time';
  }

  @override
  String ux2ReminderSwitchFor(String time, String days) {
    return 'تذكير الساعة $time، $days';
  }

  @override
  String ux2ReminderDeleteFor(String time, String days) {
    return 'حذف تذكير الساعة $time، $days';
  }

  @override
  String ux2PlayerActiveTimeValue(String clock) {
    return 'الوقت النشط $clock';
  }

  @override
  String get error_consent_state_invalid =>
      'لا يمكن تغيير هذه الموافقة بهذه الطريقة الآن. حدّث الصفحة وحاول مجددًا.';

  @override
  String get error_rate_limited =>
      'كررت هذا الإجراء كثيرًا اليوم. حاول لاحقًا.';

  @override
  String get privacyTitle => 'الخصوصية وبياناتك';

  @override
  String get privacySectionDocuments => 'المستندات';

  @override
  String get privacySectionData => 'بياناتك';

  @override
  String get privacySectionConsents => 'موافقاتك';

  @override
  String privacyStatusAccepted(String date) {
    return 'تمت الموافقة في $date';
  }

  @override
  String privacyStatusWithdrawn(String date) {
    return 'سُحبت الموافقة في $date';
  }

  @override
  String get privacyStatusNotAccepted => 'لم تتم الموافقة';

  @override
  String get privacyStatusLoading => 'جارٍ التحميل';

  @override
  String get privacyStatusLoadFailed => 'تعذّر التحميل';

  @override
  String get privacyLoadFailedNote => 'تعذّر تحميل حالة موافقاتك.';

  @override
  String get privacyOfflineNote =>
      'أنت غير متصل. قد لا تكون الحالات محدّثة، وتحتاج التغييرات إلى اتصال.';

  @override
  String get privacyExportRow => 'تنزيل بياناتي';

  @override
  String get privacyExportHint => 'نسخة من كل ما يحفظه خادم عزم عنك';

  @override
  String get privacyExportOffline => 'اتصل بالإنترنت لتنزيل بياناتك';

  @override
  String get privacyResetRow => 'حذف سجل تمارينك';

  @override
  String get privacyResetHint => 'التمارين والبرامج وقياسات الجسم';

  @override
  String get privacyResetOffline => 'اتصل بالإنترنت لحذف سجل تمارينك';

  @override
  String get privacyStopRecordingRow => 'إيقاف تسجيل تمارينك';

  @override
  String get privacyResumeRecordingRow => 'استئناف التسجيل';

  @override
  String get privacyRecordingOnHint => 'يتم تسجيل تمارينك وتقييماتك.';

  @override
  String get privacyRecordingOffHint =>
      'التسجيل متوقف. لا يمكن بدء التمارين حتى تستأنفه.';

  @override
  String get privacyConsentOffline => 'اتصل بالإنترنت لتغيير هذا';

  @override
  String get privacyWithdrawOthersRow =>
      'سحب الموافقة على الشروط أو الخصوصية أو تأكيد العمر';

  @override
  String get privacyWithdrawOthersHint => 'يعني ذلك حذف حسابك';

  @override
  String get privacyWithdrawOthersTitle =>
      'سحب الموافقة على الشروط أو الخصوصية أو تأكيد العمر';

  @override
  String get privacyWithdrawOthersBody =>
      'لا يمكن لعزم الإبقاء على حساب دونها. سحب أي منها يعني حذف حسابك وكل بياناته. إذا كان عمرك أقل من 18 عامًا، فاحذف حسابك.';

  @override
  String get privacyWithdrawMeansDeletion =>
      'سحب هذه الموافقة يعني حذف حسابك وكل بياناته.';

  @override
  String get privacyGoToDeleteAccount => 'الانتقال إلى حذف الحساب';

  @override
  String get privacyWithdrawTitle => 'إيقاف تسجيل تمارينك؟';

  @override
  String get privacyWithdrawStops =>
      'يتوقف عزم عن تسجيل التمارين والتقييمات وقياسات الجسم. لن تتمكن من بدء تمرين أو برنامج حتى تستأنف التسجيل.';

  @override
  String get privacyWithdrawDestroys =>
      'يُحذف سجل تمارينك وبرامجك وقياسات جسمك من خادم عزم ومن هذا الجهاز. لا يمكن التراجع عن ذلك.';

  @override
  String get privacyWithdrawKeeps =>
      'يبقى حسابك وملفك الشخصي وتفضيلاتك وتذكيراتك واشتراكك المميز.';

  @override
  String get privacyExportFirst => 'تنزيل بياناتي أولًا';

  @override
  String get privacyWithdrawConfirm => 'أفهم أن سجل تمارينك سيُحذف';

  @override
  String get privacyWithdrawAction => 'إيقاف التسجيل والحذف';

  @override
  String get privacyWithdrawDoneTitle => 'توقف التسجيل';

  @override
  String get privacyWithdrawDoneBody => 'توقف التسجيل. حُذف سجل تمارينك.';

  @override
  String get privacyRenewTitle => 'استئناف تسجيل تمارينك';

  @override
  String get privacyRenewBody =>
      'قبول التنبيه الصحي مجددًا يتيح لعزم تسجيل تمارينك وتقييماتك وقياسات جسمك.';

  @override
  String get privacyRenewConfirm =>
      'قرأت التنبيه الصحي وأوافق على أن يسجّل عزم تمارينك';

  @override
  String get privacyRenewAction => 'الموافقة والمتابعة';

  @override
  String get privacyRenewDoneTitle => 'استُؤنف التسجيل';

  @override
  String get privacyRenewDoneBody => 'يمكنك بدء التمارين والبرامج مجددًا.';

  @override
  String get privacyResetTitle => 'حذف سجل تمارينك؟';

  @override
  String get privacyResetBody =>
      'يُحذف كل تمرين وبرنامج وقياس جسم من خادم عزم ومن هذا الجهاز. لا يمكن التراجع عن ذلك.';

  @override
  String get privacyResetKeeps =>
      'يبقى حسابك وملفك الشخصي وموافقاتك وتذكيراتك واشتراكك المميز.';

  @override
  String get privacyResetConfirm => 'أفهم أنه لا يمكن التراجع عن ذلك';

  @override
  String get privacyResetAction => 'حذف سجل التمارين';

  @override
  String get privacyResetDoneTitle => 'حُذف السجل';

  @override
  String get privacyResetDoneBody => 'حُذف سجل تمارينك.';

  @override
  String get privacyConnectToContinue =>
      'اتصل بالإنترنت للمتابعة. لم يتغير شيء.';

  @override
  String get privacyConnectAction => 'اتصل للمتابعة';

  @override
  String get privacyWorking => 'جارٍ التنفيذ';

  @override
  String privacyRateLimited(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'غيّرت هذا كثيرًا اليوم. حاول مجددًا بعد $hours ساعة.',
      few: 'غيّرت هذا كثيرًا اليوم. حاول مجددًا بعد $hours ساعات.',
      two: 'غيّرت هذا كثيرًا اليوم. حاول مجددًا بعد ساعتين.',
      one: 'غيّرت هذا كثيرًا اليوم. حاول مجددًا بعد ساعة.',
    );
    return '$_temp0';
  }

  @override
  String privacyChangeRateLimited(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'غيّرت موافقتك كثيرًا اليوم. حاول مجددًا بعد $hours ساعة.',
      few: 'غيّرت موافقتك كثيرًا اليوم. حاول مجددًا بعد $hours ساعات.',
      two: 'غيّرت موافقتك كثيرًا اليوم. حاول مجددًا بعد ساعتين.',
      one: 'غيّرت موافقتك كثيرًا اليوم. حاول مجددًا بعد ساعة.',
    );
    return '$_temp0';
  }

  @override
  String get privacyStateChanged =>
      'تغيّر هذا على جهاز آخر. أصبحت الحالة محدّثة الآن.';

  @override
  String privacyActionFailed(String message) {
    return 'لم يكتمل الإجراء. $message';
  }

  @override
  String get privacyRecordingPausedError =>
      'تسجيل تمارينك متوقف لأن الموافقة على التنبيه الصحي سُحبت. استأنفه من الملف الشخصي ← الخصوصية وبياناتك.';

  @override
  String get privacyExportTitle => 'تنزيل بياناتك';

  @override
  String get privacyExportIncluded =>
      'يشمل: حسابك وملفك الشخصي وتفضيلاتك وموافقاتك وبرامجك وتمارينك مع جولاتها وتقييماتها، وقياسات جسمك واشتراكك المميز.';

  @override
  String get privacyExportExcluded =>
      'لا يشمل: كلمات المرور ورموز تسجيل الدخول، ومحتوى التمارين الخاص بعزم.';

  @override
  String get privacyExportFiles =>
      'ستحصل على ملفين: نسخة كاملة (JSON) وملخص مقروء (HTML). لا يُرسل شيء بالبريد ولا يُرفع؛ أنت تختار مكان حفظهما.';

  @override
  String get privacyExportWarning =>
      'يستطيع أي شخص تشارك معه هذين الملفين قراءتهما.';

  @override
  String get privacyExportAction => 'تجهيز ملفي';

  @override
  String get privacyExportPreparing => 'جارٍ تجهيز ملفك…';

  @override
  String get privacyExportSharing => 'جارٍ فتح قائمة المشاركة…';

  @override
  String get privacyExportReadyTitle => 'ملفك جاهز';

  @override
  String get privacyExportReadyBody =>
      'شاركه لحفظه حيث تشاء. سيُزال من هذا الجهاز عند الضغط على تم.';

  @override
  String get privacyExportShareAgain => 'مشاركة';

  @override
  String get privacyExportSharedTitle => 'تمت مشاركة البيانات';

  @override
  String get privacyExportSharedBody =>
      'تمت مشاركة بياناتك. أُزيل الملفان من هذا الجهاز.';

  @override
  String privacyExportRateLimited(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'يمكنك تنزيل بياناتك مجددًا بعد $hours ساعة.',
      few: 'يمكنك تنزيل بياناتك مجددًا بعد $hours ساعات.',
      two: 'يمكنك تنزيل بياناتك مجددًا بعد ساعتين.',
      one: 'يمكنك تنزيل بياناتك مجددًا بعد ساعة.',
    );
    return '$_temp0';
  }

  @override
  String privacyExportTooLarge(String email) {
    return 'بياناتك أكبر من أن تُنزّل داخل التطبيق. راسلنا على $email وسنرسل لك نسخة خلال 30 يومًا.';
  }

  @override
  String get privacyExportTimedOut =>
      'استغرق تجهيز ملفك وقتًا طويلًا. لم يُفقد شيء؛ حاول مجددًا.';

  @override
  String privacyExportFailed(String message) {
    return 'تعذّر تجهيز ملفك. $message';
  }

  @override
  String privacyExportSupport(String email) {
    return 'إذا تكرر ذلك، راسلنا على $email.';
  }

  @override
  String get privacySummaryTitle => 'بياناتك في عزم';

  @override
  String get privacySummaryIntro =>
      'ملخص مقروء للبيانات التي يحفظها خادم عزم عنك. ملف JSON المرفق معه هو النسخة الكاملة.';

  @override
  String privacySummaryGeneratedAt(String date) {
    return 'أُنشئ في $date';
  }

  @override
  String get privacySummaryNone => 'لا شيء';

  @override
  String get privacySummaryCounts => 'محتوى الملف';

  @override
  String get privacySummaryCountWorkouts => 'التمارين';

  @override
  String get privacySummaryCountPrograms => 'البرامج';

  @override
  String get privacySummaryCountConsents => 'الموافقات';

  @override
  String get privacySummaryCountMeasurements => 'قياسات الجسم';

  @override
  String get privacySummaryCountEntitlements => 'سجلات الاشتراك المميز';

  @override
  String get privacySummaryAccount => 'الحساب';

  @override
  String get privacySummaryEmail => 'البريد الإلكتروني';

  @override
  String get privacySummaryGuestAccount => 'حساب ضيف (دون بريد)';

  @override
  String get privacySummaryAccountCreated => 'تاريخ الإنشاء';

  @override
  String get privacySummaryProfile => 'الملف الشخصي';

  @override
  String get privacySummaryDisplayName => 'الاسم';

  @override
  String get privacySummaryLanguage => 'اللغة';

  @override
  String get privacySummaryTimezone => 'المنطقة الزمنية';

  @override
  String get privacySummaryTrainingDays => 'أيام التمرين في الأسبوع';

  @override
  String get privacySummaryConsents => 'الموافقات';

  @override
  String get privacySummaryDocument => 'المستند';

  @override
  String get privacySummaryState => 'الحالة';

  @override
  String get privacySummaryWorkouts => 'سجل التمارين';

  @override
  String get privacySummaryDate => 'التاريخ';

  @override
  String get privacySummaryWorkout => 'التمرين';

  @override
  String get privacySummaryActiveMinutes => 'الدقائق النشطة';

  @override
  String get privacySummaryStatusCompleted => 'مكتمل';

  @override
  String get privacySummaryStatusAbandoned => 'انتهى مبكرًا';

  @override
  String get privacySummaryStatusActive => 'قيد التنفيذ';

  @override
  String get privacySummaryDevice => 'على هذا الجهاز فقط';

  @override
  String get privacySummaryDeviceNote =>
      'محفوظ على هاتفك، لا على خادم عزم، وليس في ملف JSON.';

  @override
  String privacySummaryDeviceReminders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تذكير تمرين',
      few: '$count تذكيرات تمرين',
      two: 'تذكيران للتمرين',
      one: 'تذكير تمرين واحد',
      zero: 'لا توجد تذكيرات تمرين',
    );
    return '$_temp0';
  }

  @override
  String get privacySummaryFooter =>
      'يستطيع أي شخص تشارك معه هذا الملف قراءته.';

  @override
  String exportPagePreparingSessions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ تجهيز ملفك… $count تمرين حتى الآن',
      many: 'جارٍ تجهيز ملفك… $count تمرينًا حتى الآن',
      few: 'جارٍ تجهيز ملفك… $count تمارين حتى الآن',
      two: 'جارٍ تجهيز ملفك… تمرينان حتى الآن',
      one: 'جارٍ تجهيز ملفك… تمرين واحد حتى الآن',
    );
    return '$_temp0';
  }

  @override
  String get exportPageRetrying =>
      'يستغرق جزء من ملفك وقتًا أطول من المعتاد. نعيد المحاولة لهذا الجزء…';

  @override
  String get rp2PlanGo => 'انطلق';

  @override
  String get rp2PlanMenu => 'خيارات أخرى';

  @override
  String rp2PlanDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بقي $count يوم',
      many: 'بقي $count يومًا',
      few: 'بقيت $count أيام',
      two: 'بقي يومان',
      one: 'بقي يوم واحد',
      zero: 'لم يبقَ أي يوم',
    );
    return '$_temp0';
  }

  @override
  String rp2PlanPercent(int percent) {
    return '$percent%';
  }

  @override
  String rp2PlanProgressSemantics(int percent) {
    return 'أُنجز $percent% من الخطة';
  }

  @override
  String planCurrentWeekSlot(int day, int total) {
    return 'اليوم الحالي $day من $total في هذا الأسبوع';
  }

  @override
  String rp2PlanTrophyEarned(int week) {
    return 'كأس الأسبوع $week، حصلت عليها';
  }

  @override
  String rp2PlanTrophyLocked(int week) {
    return 'كأس الأسبوع $week، لم تحصل عليها بعد';
  }

  @override
  String rp2PlanRestDay(int day) {
    return 'اليوم $day، يوم راحة';
  }

  @override
  String get rp2PlanDayLockedState => 'مقفل';

  @override
  String get rp2PlanDayLockedHint => 'أنهِ الأيام التي قبله أولًا';

  @override
  String get rp2AdjustTellCoach => 'أخبر مدرّبك…';

  @override
  String get rp2AdjustQuestion => 'كيف تريد تعديل خطتك؟';

  @override
  String get rp2AdjustDone => 'تم';

  @override
  String get rp2AdjustWorkingTitle => 'مدرّبك يعمل على خطتك…';

  @override
  String get rp2AdjustWorkingBody => 'نعيد جدولة تمارينك المتبقية…';

  @override
  String get rp2AdjustWait => 'لحظة من فضلك…';

  @override
  String get rp2AdjustPreviewLabel => 'معاينة · ';

  @override
  String rp2AdjustPreviewOf(String title) {
    return 'معاينة · $title';
  }

  @override
  String get rp2AdjustBefore => 'قبل';

  @override
  String get rp2AdjustAfter => 'بعد';

  @override
  String get rp2AdjustKeepPrevious => 'لا، أبقِ خطتي الحالية';

  @override
  String get rp2HomeEditGoal => 'تعديل الهدف الأسبوعي';

  @override
  String get rp2HomeDayPast => 'مضى';

  @override
  String get rp2HomeCoachDoneToday => 'أحسنت! لا تنسَ أن تعود غدًا.';

  @override
  String get rp2HomeCoachGoalMet => 'بلغت هدف هذا الأسبوع. واصل!';

  @override
  String get rp2HomeLevelEmpty => 'لا توجد تمارين في هذا المستوى بعد.';

  @override
  String rp2HomeWorkoutMeta(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes دقيقة',
      many: '$minutes دقيقة',
      few: '$minutes دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String rp3PreviewProgressDone(int percent) {
    return 'اكتمل $percent%';
  }

  @override
  String rp3PreviewDragHandle(String name) {
    return 'إعادة ترتيب $name';
  }

  @override
  String get rp3InfoRepeat => 'التكرار';

  @override
  String get rp3InfoDuration => 'المدة';

  @override
  String get rp3InfoInstructions => 'التعليمات';

  @override
  String get rp3InfoTips => 'نصائح';

  @override
  String get rp3InfoFocusArea => 'منطقة التركيز';

  @override
  String get rp3InfoNoDetails => 'لا توجد تعليمات لهذا التمرين بعد.';

  @override
  String rp3InfoPosition(int index, int total) {
    return '$index/$total';
  }

  @override
  String get rp3InfoPrevious => 'التمرين السابق';

  @override
  String get rp3InfoNext => 'التمرين التالي';

  @override
  String get rp3InfoClose => 'إغلاق';

  @override
  String get rp3ReadyTitle => 'جاهز للانطلاق';

  @override
  String rp3ReadySemantics(String name, int seconds) {
    return 'جاهز للانطلاق. يبدأ $name بعد $seconds ثانية';
  }

  @override
  String get rp3ActionDone => 'تم';

  @override
  String get rp3ActionPause => 'إيقاف مؤقت';

  @override
  String get rp3ActionResume => 'استئناف';

  @override
  String get rp3ActionSkip => 'تخطَّ';

  @override
  String rp3EachSide(String count) {
    return 'كل جهة × $count';
  }

  @override
  String rp3SetOf(int set, int total) {
    return 'المجموعة $set/$total';
  }

  @override
  String get rp3Like => 'أعجبني هذا التمرين';

  @override
  String get rp3Dislike => 'لم يعجبني هذا التمرين';

  @override
  String get rp3SoundOptions => 'خيارات الصوت';

  @override
  String get rp3VoiceGuide => 'صوت الدليل';

  @override
  String get rp3SoundEffects => 'التأثيرات الصوتية';

  @override
  String get rp3Ok => 'موافق';

  @override
  String rp3RestNext(int index, int total) {
    return 'التالي $index/$total';
  }

  @override
  String get rp3RestTitle => 'راحة';

  @override
  String get rp3RestSkip => 'تخطَّ';

  @override
  String rp3RestSemantics(int seconds) {
    return 'راحة، تبقّى $seconds ثانية';
  }

  @override
  String get rp3QuitTitle => 'خروج';

  @override
  String get rp3QuitAction => 'خروج';

  @override
  String get rp3QuitContinue => 'متابعة التمرين';

  @override
  String get rp3ResultTitle => 'أحسنت، أكملت التمرين!';

  @override
  String get rp3ResultExercises => 'التمارين';

  @override
  String get rp3ResultCalories => 'السعرات';

  @override
  String get rp3ResultTime => 'الوقت';

  @override
  String rp3ResultCaloriesValue(int kcal) {
    return '≈ $kcal';
  }

  @override
  String rp3ResultCaloriesSemantics(int kcal) {
    return 'حوالي $kcal سعرة، تقديرية';
  }

  @override
  String get rp3ResultCaloriesNote =>
      'السعرات تقدير (≈) من وقتك النشط ووزنك، وليست قياسًا.';

  @override
  String get rp3ResultCaloriesNeedWeight =>
      'أضف وزنك أدناه لترى تقديرًا للسعرات.';

  @override
  String get rp3ResultCaloriesNone => 'غير مقدّرة';

  @override
  String get rp3WeightTitle => 'الوزن';

  @override
  String get rp3WeightEmpty => 'أضف وزنك';

  @override
  String rp3WeightValueKg(String value) {
    return '$value كجم';
  }

  @override
  String rp3WeightValueLb(String value) {
    return '$value رطل';
  }

  @override
  String get rp3UnitKg => 'كجم';

  @override
  String get rp3UnitLb => 'رطل';

  @override
  String get rp3WeightEdit => 'تعديل الوزن';

  @override
  String get rp3WeightPrivacy => 'يُحفظ على هذا الهاتف فقط.';

  @override
  String get rp3BmiTitle => 'مؤشر كتلة الجسم (كجم/م²)';

  @override
  String get rp3BmiNeedWeight => 'أضف وزنك لترى مؤشر كتلة جسمك.';

  @override
  String get rp3BmiEditHeight => 'تعديل الطول';

  @override
  String get rp3BmiShowScale => 'إظهار مقياس مؤشر كتلة الجسم';

  @override
  String get rp3BmiHideScale => 'إخفاء مقياس مؤشر كتلة الجسم';

  @override
  String rp3BmiValueSemantics(String value, String band) {
    return 'مؤشر كتلة الجسم $value، $band';
  }

  @override
  String get rp3BmiSeverelyUnderweight => 'نقص وزن شديد';

  @override
  String get rp3BmiUnderweight => 'نقص في الوزن';

  @override
  String get rp3BmiHealthy => 'وزن صحي';

  @override
  String get rp3BmiOverweight => 'زيادة في الوزن';

  @override
  String get rp3BmiObese => 'سمنة';

  @override
  String get rp3BmiSeverelyObese => 'سمنة شديدة';

  @override
  String get rp3ActionNext => 'التالي';

  @override
  String get rp3SettingsRow => 'إعدادات التمرين';

  @override
  String get rp3SettingsTitle => 'إعدادات التمرين';

  @override
  String get rp3SettingsRestHint =>
      'بين تمرينين مختلفين. الراحة بين المجموعات تتبع برنامجك.';

  @override
  String get rp3SettingsKeepScreenOn => 'إبقاء الشاشة مضاءة';

  @override
  String rp3SecondsValue(int count) {
    return '$count ث';
  }

  @override
  String rp3VoiceReady(String name) {
    return 'استعد! نبدأ بتمرين $name.';
  }

  @override
  String get rp3VoiceGo => 'ابدأ!';

  @override
  String rp3VoiceExercise(String name, String target) {
    return '$name. $target.';
  }

  @override
  String rp3VoiceReps(String count) {
    return '$count مرة';
  }

  @override
  String rp3VoiceSeconds(String count) {
    return '$count ثانية';
  }

  @override
  String rp3VoiceMetres(String count) {
    return '$count متر';
  }

  @override
  String rp3VoiceRest(int seconds, String name, String target) {
    return 'استرح $seconds ثانية. التالي: $name، $target.';
  }

  @override
  String get rp3VoiceSwitchSides => 'بدّل الجهة.';

  @override
  String get rp3VoiceComplete => 'أحسنت! اكتمل التمرين.';

  @override
  String get rp3InfoMoreDetails => 'تفاصيل التمرين';

  @override
  String get rp3DontKnowHowHint =>
      'في المرة القادمة، اضغط على علامة ؟ بجانب اسم التمرين لترى طريقة أدائه.';

  @override
  String get rp4ReportTitle => 'التقرير';

  @override
  String rp4TotalsWorkouts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تمرينًا',
      few: 'تمارين',
      two: 'تمرينان',
      one: 'تمرين',
    );
    return '$_temp0';
  }

  @override
  String get rp4TotalsKcal => 'سعرة (تقديرية)';

  @override
  String get rp4TotalsKcalNone => 'تُقدَّر السعرات بعد تسجيل وزنك';

  @override
  String rp4TotalsMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دقيقة',
      few: 'دقائق',
      two: 'دقيقتان',
      one: 'دقيقة',
    );
    return '$_temp0';
  }

  @override
  String get rp4AllRecords => 'كل السجلات';

  @override
  String rp4DayStreak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يومًا متتاليًا',
      few: 'أيام متتالية',
      two: 'يومان متتاليان',
      one: 'يوم متتالٍ',
    );
    return '$_temp0';
  }

  @override
  String get rp4PersonalBest => 'أفضل سلسلة';

  @override
  String rp4BestDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
      zero: '0 يوم',
    );
    return '$_temp0';
  }

  @override
  String rp4StreakSemantics(int current, int best) {
    return 'السلسلة الحالية $current يوم، أفضل سلسلة $best يوم';
  }

  @override
  String rp4DayDone(String date) {
    return '$date، تمرين مكتمل';
  }

  @override
  String rp4DayToday(String date) {
    return '$date، اليوم';
  }

  @override
  String get rp4WeightTitle => 'الوزن';

  @override
  String get rp4WeightLog => 'سجّل';

  @override
  String get rp4WeightCurrent => 'الحالي';

  @override
  String get rp4WeightHeaviest => 'الأعلى';

  @override
  String get rp4WeightLightest => 'الأدنى';

  @override
  String rp4WeightChartSemantics(int count, String value) {
    return 'مخطط الوزن، $count قياس، آخرها $value';
  }

  @override
  String get rp4UnitKg => 'كجم';

  @override
  String get rp4UnitLb => 'رطل';

  @override
  String get rp4UnitCm => 'سم';

  @override
  String rp4UnitFtIn(int feet, int inches) {
    return '$feet قدم $inches بوصة';
  }

  @override
  String get rp4BmiTitle => 'مؤشر كتلة الجسم';

  @override
  String get rp4BmiEdit => 'تعديل';

  @override
  String rp4BmiSemantics(String value, String category) {
    return 'مؤشر كتلة الجسم $value، $category';
  }

  @override
  String get rp4BmiSeverelyUnderweight => 'نقص وزن شديد';

  @override
  String get rp4BmiUnderweight => 'نقص الوزن';

  @override
  String get rp4BmiHealthy => 'وزن صحي';

  @override
  String get rp4BmiOverweight => 'زيادة الوزن';

  @override
  String get rp4BmiObese => 'سمنة';

  @override
  String get rp4BmiSeverelyObese => 'سمنة شديدة';

  @override
  String get rp4Height => 'الطول';

  @override
  String rp4HeightEdit(String value) {
    return 'تعديل الطول، $value';
  }

  @override
  String get rp4Save => 'حفظ';

  @override
  String get rp4SaveFailed => 'لم يُحفظ. تحقّق من اتصالك وحاول مجددًا.';

  @override
  String rp4PickDate(String date) {
    return 'تغيير التاريخ، $date';
  }

  @override
  String rp4RulerSemantics(String label) {
    return '$label، اسحب لأعلى أو لأسفل للتعديل';
  }

  @override
  String get rp4PreviousMonth => 'الشهر السابق';

  @override
  String get rp4NextMonth => 'الشهر التالي';

  @override
  String get rp4WeeklySummary => 'الملخص الأسبوعي';

  @override
  String rp4WeekRange(String start, String end) {
    return '$start - $end';
  }

  @override
  String rp4WeekWorkouts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
      zero: 'لا تمارين',
    );
    return '$_temp0';
  }

  @override
  String rp4SessionRowSemantics(
    String title,
    String date,
    String duration,
    String status,
  ) {
    return '$title، $date، $duration، $status. يفتح التفاصيل';
  }

  @override
  String get rp4DetailStarted => 'البدء';

  @override
  String get rp4DetailFinished => 'الانتهاء';

  @override
  String get rp4DetailDuration => 'المدة';

  @override
  String get rp4DetailStatus => 'الحالة';

  @override
  String get rp4DetailProgramme => 'البرنامج';

  @override
  String get rp4DetailDay => 'اليوم';

  @override
  String get rp4DetailType => 'النوع';

  @override
  String get rp4DetailNoFinish => 'لم ينتهِ';

  @override
  String get rp4DiscoverTitle => 'اكتشف';

  @override
  String get rp4Recent => 'التمارين الأخيرة';

  @override
  String get rp4RecentEmpty => 'تظهر هنا التمارين المجانية التي تؤديها.';

  @override
  String get rp4PicksTitle => 'مختارات لك';

  @override
  String get rp4CollectionTitle => 'كل التمارين المجانية';

  @override
  String rp4CollectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
    );
    return '$_temp0';
  }

  @override
  String get rp4BeginnersTitle => 'للمبتدئين';

  @override
  String get rp4FastTitle => 'تمارين سريعة';

  @override
  String get rp4BodyFocusTitle => 'تركيز الجسم';

  @override
  String get rp4AreaAbs => 'البطن';

  @override
  String get rp4AreaChest => 'الصدر';

  @override
  String get rp4AreaArm => 'الذراع';

  @override
  String get rp4AreaLeg => 'الساق';

  @override
  String get rp4AreaShoulderBack => 'الكتف والظهر';

  @override
  String rp4FeaturedSemantics(String title, String meta) {
    return '$title، $meta. يفتح التمرين';
  }

  @override
  String rp4GroupSemantics(String title, String count) {
    return '$title، $count. يفتح القائمة';
  }

  @override
  String get rp4LibraryTitle => 'مكتبة التمارين';

  @override
  String get rp4LibrarySubtitle => 'كل التمارين حسب العضلة والأداة';

  @override
  String get rp5OnboardingSkip => 'تخطٍّ';

  @override
  String get rp5OnboardingNext => 'التالي';

  @override
  String get rp5GenderTitle => 'ما جنسك؟';

  @override
  String get rp5GenderSubtitle => 'دعنا نتعرّف عليك أكثر';

  @override
  String get rp5GenderMale => 'ذكر';

  @override
  String get rp5GenderFemale => 'أنثى';

  @override
  String get rp5FocusTitle => 'اختر منطقة التركيز';

  @override
  String get rp5FocusFullBody => 'كامل الجسم';

  @override
  String get rp5FocusArm => 'الذراع';

  @override
  String get rp5FocusChest => 'الصدر';

  @override
  String get rp5FocusAbs => 'البطن';

  @override
  String get rp5FocusLeg => 'الساق';

  @override
  String get rp5GoalTitle => 'ما أهدافك الأساسية؟';

  @override
  String get rp5LevelTitle => 'كم تمرين ضغط تستطيع أداءه دفعة واحدة؟';

  @override
  String get rp5LevelBeginnerDetail => 'من 3 إلى 5 تمارين ضغط';

  @override
  String get rp5LevelIntermediateDetail => 'من 5 إلى 10 تمارين ضغط';

  @override
  String get rp5LevelAdvancedDetail => '10 على الأقل';

  @override
  String get rp5ActivityTitle => 'ما مستوى نشاطك؟';

  @override
  String get rp5ActivitySedentary => 'قليل الحركة';

  @override
  String get rp5ActivityLightly => 'نشيط قليلًا';

  @override
  String get rp5ActivityModerately => 'نشيط باعتدال';

  @override
  String get rp5ActivityVery => 'نشيط جدًا';

  @override
  String get rp5WeeklyGoalTitle => 'حدّد هدفك الأسبوعي';

  @override
  String get rp5WeeklyGoalSubtitle =>
      'ننصح بالتمرين 3 أيام في الأسبوع على الأقل لنتيجة أفضل.';

  @override
  String get rp5WeeklyTrainingDays => 'أيام التمرين في الأسبوع';

  @override
  String get rp5FirstDayOfWeek => 'أول يوم في الأسبوع';

  @override
  String get rp5Cancel => 'إلغاء';

  @override
  String get rp5Save => 'حفظ';

  @override
  String get rp5BodyTitle => 'دعنا نتعرّف عليك أكثر';

  @override
  String get rp5BodySubtitle => 'ساعدنا على معرفتك لنرفع نتائج تمارينك';

  @override
  String get rp5BodyDeviceNote => 'يُحفظ على هذا الهاتف فقط.';

  @override
  String get rp5Weight => 'الوزن';

  @override
  String get rp5Height => 'الطول';

  @override
  String get rp5UnitKg => 'كغ';

  @override
  String get rp5UnitLb => 'رطل';

  @override
  String get rp5UnitCm => 'سم';

  @override
  String get rp5UnitFt => 'قدم';

  @override
  String get rp5UnitIn => 'بوصة';

  @override
  String get rp5GetMyPlan => 'احصل على خطتي';

  @override
  String get rp5GeneratingTitle => 'نُعِدّ خطتك';

  @override
  String get rp5GeneratingSubtitle => 'نجهّز خطتك بناءً على هدفك…';

  @override
  String rp5GeneratingFocus(String areas) {
    return 'اختيار تمارين مستهدفة: $areas';
  }

  @override
  String get rp5GeneratingReady => 'خطتك المخصّصة جاهزة!';

  @override
  String get rp5PlanReadyTitle => 'خطتك جاهزة!';

  @override
  String get rp5PlanReadySubtitle => 'اخترنا لك الخطة الأنسب لك';

  @override
  String get rp5PlanFallbackTitle => 'خطتك للبداية';

  @override
  String get planMixedFocusReason =>
      'تشمل خطتك الجسم كله لأنك اخترت مناطق من مجموعات عضلية مختلفة.';

  @override
  String get rp5PlanFallbackBody =>
      'تمارين قصيرة بوزن الجسم تزداد أسبوعًا بعد أسبوع.';

  @override
  String get rp5StartNow => 'ابدأ الآن';

  @override
  String get rp5GoToHomepage => 'الذهاب إلى الصفحة الرئيسية';

  @override
  String get rp5SettingsTitle => 'الإعدادات';

  @override
  String get rp5SettingsGeneral => 'الإعدادات العامة';

  @override
  String get rp5SettingsGender => 'الجنس';

  @override
  String get rp5SettingsBirthYear => 'سنة الميلاد';

  @override
  String get rp5SettingsNotSet => 'غير محدد';

  @override
  String get rp5DialogCancel => 'إلغاء';

  @override
  String get rp5DialogSet => 'تعيين';

  @override
  String get rp5BirthYearEarlier => 'سنة أسبق';

  @override
  String get rp5BirthYearLater => 'سنة لاحقة';

  @override
  String get rp5SettingsUnits => 'الوحدات المترية والإمبراطورية';

  @override
  String get rp5SettingsUnitsMetric => 'كغ، سم';

  @override
  String get rp5SettingsUnitsImperial => 'رطل، قدم';

  @override
  String rp5SettingsVersion(String version) {
    return 'الإصدار $version';
  }

  @override
  String rp2bStreakTooltip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
      zero: '0 يوم',
    );
    return 'السلسلة: $_temp0';
  }

  @override
  String get rp2bStreakTitle => 'من الأيام المتتالية';

  @override
  String rp2bStreakBest(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
      zero: '0 أيام',
    );
    return 'الأفضل: $_temp0';
  }

  @override
  String get rp2bStreakIdle =>
      'جاهز للعودة إلى المسار الصحيح؟ اليوم فرصتك الجديدة لتتفوق على نفسك!';

  @override
  String get rp2bStreakGoing => 'واصل! تمرّن اليوم لتطيل سلسلتك.';

  @override
  String get rp2bStreakDoneToday => 'تمرّنت اليوم. عد غدًا لتحافظ على سلسلتك!';

  @override
  String get rp2bStreakStart => 'ابدأ التمرين';

  @override
  String get rp2bSearchHint => 'ابحث في التمارين والخطط…';

  @override
  String get rp2bSearchClear => 'مسح البحث';

  @override
  String get rp2bBodyFocus => 'التركيز على الجسم';

  @override
  String get rp2bSearchType => 'نوع التمرين';

  @override
  String get rp2bSearchLevel => 'المستوى';

  @override
  String get rp2bSearchDuration => 'المدة';

  @override
  String get rp2bSearchDurationShort => 'حتى 10 دقائق';

  @override
  String get rp2bSearchDurationMedium => '11–20 دقيقة';

  @override
  String get rp2bSearchDurationLong => '21–30 دقيقة';

  @override
  String get rp2bSearchPlans => 'الخطط';

  @override
  String get rp2bSearchWorkouts => 'التمارين';

  @override
  String get rp2bSearchNoResultsTitle => 'عذرًا، لم نعثر على نتائج.';

  @override
  String get rp2bSearchNoResultsBody =>
      'جرّب كلمات أخرى لتجد التمرين الذي تفضّله.';

  @override
  String get rp2bSearchFilterEmpty => 'لا تمارين تطابق هذا الاختيار بعد.';

  @override
  String get rp2bWeekGoalTitle => 'حدد هدفك الأسبوعي';

  @override
  String get rp2bWeekGoalHint =>
      'ننصحك بالتدريب 3 أيام على الأقل أسبوعيًا لتحصل على نتيجة أفضل.';

  @override
  String get rp2bWeekGoalDays => 'أيام التدريب الأسبوعية';

  @override
  String get rp2bWeekGoalFirstDay => 'أول يوم من الأسبوع';

  @override
  String get rp2bWeekGoalSave => 'حفظ';

  @override
  String get rp2bWeekGoalSaveFailed =>
      'تعذّر حفظ هدفك. تحقّق من اتصالك وحاول مجددًا.';

  @override
  String rp2bBodyFocusLastTime(String date) {
    return 'آخر مرة: $date';
  }

  @override
  String get rp2bChallengeMore => 'المزيد';

  @override
  String rp2bChallengeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count يوم',
      many: '$count يومًا',
      few: '$count أيام',
      two: 'يومان',
      one: 'يوم واحد',
      zero: '0 يوم',
    );
    return '$_temp0';
  }

  @override
  String rp2bChallengeStartDay(int day) {
    return 'ابدأ اليوم $day';
  }

  @override
  String rp2bChallengeOpenPlan(String title) {
    return 'افتح خطة $title';
  }

  @override
  String get rp2bProgramsTitle => 'التحديات';

  @override
  String get rp2bProgramsAll => 'الكل';

  @override
  String get rp2bLevelPickerTitle => 'اختر مستوى التحدي';

  @override
  String rp2bLevelPickerEdit(String level) {
    return 'تغيير المستوى، الحالي: $level';
  }

  @override
  String get rp3bPreviewExercisesTitle => 'التمارين';

  @override
  String get rp3bPreviewEdit => 'تعديل';

  @override
  String get rp3bPreviewIntro => 'مقدمة';

  @override
  String rp3bPreviewStatExercises(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين',
      many: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
    );
    return '$_temp0';
  }

  @override
  String rp3bPreviewStatMinutes(int minutes) {
    return '$minutes دقيقة';
  }

  @override
  String get rp3bSectionWarmup => 'الإحماء';

  @override
  String get rp3bSectionTraining => 'التمرين';

  @override
  String get rp3bSectionCooldown => 'التهدئة والإطالة';

  @override
  String get rp3bPreviewEdited => 'معدّل';

  @override
  String get rp3bPreviewRestart => 'إعادة البدء';

  @override
  String get rp3bPreviewContinue => 'متابعة';

  @override
  String get rp3bEditReset => 'إعادة الضبط';

  @override
  String get rp3bEditNote =>
      'تبقى التعديلات على هذا الهاتف وتُطبَّق عند بدء هذا التمرين في المرة القادمة. الخطة نفسها لا تتغير.';

  @override
  String rp3bEditTargetLabel(String name) {
    return 'هدف $name';
  }

  @override
  String get rp3bSettingsSheetTitle => 'إعدادات التمرين';

  @override
  String get rp3bSettingsDone => 'تم';

  @override
  String get rp3bSettingsClose => 'إغلاق';

  @override
  String get rp3bRestTimer => 'مؤقت الراحة';

  @override
  String get rp3bGetReadyTimer => 'مؤقت التحضير';

  @override
  String get rp3bRestDefault => 'افتراضي';

  @override
  String get rp3bRestCustom => 'تخصيص';

  @override
  String get rp3bRestEnable => 'تفعيل الراحة';

  @override
  String get rp3bRestOff => 'متوقفة';

  @override
  String get rp3bRestScope =>
      'تنطبق على الراحة بين تمرينين مختلفين؛ أما الراحة بين المجموعات والجولات فتبقى بطول الخطة.';

  @override
  String rp3bRestDefaultBody(int seconds) {
    return '$seconds ثانية بين التمارين';
  }

  @override
  String rp3bSecondsShort(int seconds) {
    return '$seconds ث';
  }

  @override
  String get rp3bWheelLabel => 'الثواني';

  @override
  String get rp3bModeReps => 'التكرارات';

  @override
  String get rp3bModeTime => 'الوقت';

  @override
  String get rp3bModeChipHint => 'حدد الوضع';

  @override
  String get rp3bModeSheetTitle => 'حدد الوضع';

  @override
  String get rp3bModeSheetBody =>
      'يمكن أداء بعض التمارين بعدد التكرارات أو بالوقت';

  @override
  String get rp3bModeRepsTitle => 'وضع التكرارات';

  @override
  String get rp3bModeRepsBody => 'أدِّ عددًا محددًا من التكرارات';

  @override
  String get rp3bModeTimeTitle => 'وضع الوقت';

  @override
  String get rp3bModeTimeBody => 'أدِّ التمرين لمدة زمنية محددة';

  @override
  String get rp3bModeNote =>
      'ينطبق هذا الإعداد على كل التمارين التي تدعم الوضعين';

  @override
  String get rp3bModeConfirm => 'تأكيد';

  @override
  String rp3bPillProgress(int percent) {
    return 'اكتمل $percent% من هذه المجموعة';
  }

  @override
  String get rp3bRestEdit => 'تعديل وقت الراحة';

  @override
  String rp3bQuitDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أنجزت $count تمرين!',
      many: 'أنجزت $count تمرينًا!',
      few: 'أنجزت $count تمارين!',
      two: 'أنجزت تمرينين!',
      one: 'أنجزت تمرينًا واحدًا!',
      zero: 'لم تُنجز أي تمرين بعد',
    );
    return '$_temp0';
  }

  @override
  String get rp3bQuitMotivate => 'أداؤك رائع! واصل التقدم!';

  @override
  String get rp3bQuitContinue => 'متابعة التمرين';

  @override
  String get rp3bQuitLater => 'سأكمله لاحقًا';

  @override
  String get rp3bResultReminder => 'تذكير';

  @override
  String get rp3bBmiEnterHeight => 'اضغط هنا لإدخال طولك';

  @override
  String get rp3bNextTitle => 'حدد موعد تمرينك القادم';

  @override
  String get rp3bNextDone => 'تم';

  @override
  String get rp3bNextNoReminder => 'لا تذكّرني';

  @override
  String get rp3bNextHour => 'الساعة';

  @override
  String get rp3bNextMinute => 'الدقيقة';

  @override
  String get rp3bNextPeriod => 'صباحًا أو مساءً';

  @override
  String get rp3bAm => 'ص';

  @override
  String get rp3bPm => 'م';

  @override
  String get rp3bNextNote =>
      'تذكير يومي على هذا الهاتف، يمكنك تغييره في أي وقت من الإعدادات > التذكيرات.';

  @override
  String rp3bNextSaved(String time) {
    return 'ضُبط التذكير على $time كل يوم';
  }

  @override
  String get rp4bSearch => 'ابحث في التمارين';

  @override
  String get rp4bSearchHint => 'ابحث في التمارين';

  @override
  String get rp4bSearchNoResultsTitle => 'عذرًا، لم نجد نتائج.';

  @override
  String get rp4bSearchNoResultsTip => 'تحقّق من الكتابة أو جرّب كلمة أقصر.';

  @override
  String get rp4bChallengeTitle => 'تحدٍّ';

  @override
  String rp4bChallengeWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أسبوع',
      many: '$count أسبوعًا',
      few: '$count أسابيع',
      two: 'أسبوعان',
      one: 'أسبوع واحد',
    );
    return '$_temp0';
  }

  @override
  String rp4bChallengeSemantics(String title, String length) {
    return '$title، $length. يفتح البرنامج';
  }

  @override
  String get rp4bAreaAbsIntro =>
      'قوِّ عضلات الجذع بتمارين بطن مركّزة لكل المستويات.';

  @override
  String get rp4bAreaChestIntro =>
      'تمارين صدر بالضغط، من أول التكرارات إلى المجموعات الأصعب.';

  @override
  String get rp4bAreaArmIntro =>
      'ذراعان أقوى بحركات بوزن الجسم، لكل المستويات.';

  @override
  String get rp4bAreaLegIntro =>
      'قرفصاء وطعنات وثبات لساقين أقوى، لكل المستويات.';

  @override
  String get rp4bAreaShoulderBackIntro =>
      'تمارين للكتفين والظهر لقوام أفضل، لكل المستويات.';

  @override
  String rp4bSessionRowSemantics(
    String title,
    String date,
    String duration,
    String status,
  ) {
    return '$title، $date، $duration، $status. يفتح التمرين';
  }

  @override
  String rp4bSessionRowStatic(
    String title,
    String date,
    String duration,
    String status,
  ) {
    return '$title، $date، $duration، $status';
  }

  @override
  String get rp5bSettingsVoice => 'خيارات الصوت (TTS)';

  @override
  String get rp5bKeepScreenOnAlways => 'إبقاء الشاشة مضاءة طوال الوقت';

  @override
  String get rp5bManageAccount => 'إدارة الحساب';

  @override
  String get rp5bWeightUnit => 'وحدة الوزن';

  @override
  String get rp5bHeightUnit => 'وحدة الطول';

  @override
  String get rp5bUnitKg => 'كغ';

  @override
  String get rp5bUnitLb => 'رطل';

  @override
  String get rp5bUnitCm => 'سم';

  @override
  String get rp5bUnitFtIn => 'قدم، بوصة';

  @override
  String get rp5bUnitsTogether => 'يتغيّر الوزن والطول معًا.';

  @override
  String get rp5bReminderRepeat => 'التكرار';

  @override
  String get rp5bPrimerTitle => 'تشغيل الإشعارات';

  @override
  String get rp5bPrimerBody =>
      'حتى نساعدك على الالتزام بالتدريب والبقاء متحفّزًا كل يوم.';

  @override
  String get rp5bPrimerAllow => 'السماح';

  @override
  String get rp5bPrimerLater => 'ربما لاحقًا';

  @override
  String get rp5bPrimerClose => 'إغلاق';

  @override
  String get rp5bPrimerIllustrationLabel => 'صورة: مفتاح إشعارات التطبيق مفعّل';

  @override
  String get rp5bPrimerAppNotifications => 'إشعارات التطبيق';

  @override
  String get rp5bPrimerShowNotifications => 'عرض الإشعارات';

  @override
  String get rp5bVoiceDeviceEngine => 'محرّك TTS في الجهاز';

  @override
  String get rp5bVoiceTest => 'اختبار الصوت';

  @override
  String get rp5bVoiceTestLine => 'استعد. التمرين التالي، ثلاثون ثانية.';

  @override
  String get rp5bVoiceLanguage => 'لغة الصوت';

  @override
  String rp5bVoiceLanguageValue(String language) {
    return '$language، مثل التطبيق';
  }

  @override
  String get rp5bVoiceDeviceNote =>
      'يتحدث عزم بمحرّك الصوت في هذا الهاتف. لا يُنزَّل شيء ولا يغادر الهاتف شيء.';

  @override
  String get bep1cWeightPrivacyAccount =>
      'محفوظ في حسابك على عزم بموجب الإشعار الصحي. يمكنك حذفه من الخصوصية وبياناتك.';

  @override
  String get bep1cWeightNotRecording =>
      'تسجيل التمارين متوقف، لذلك لم يُحفظ هذا. فعّله من الخصوصية وبياناتك.';

  @override
  String get bep1cWeightOpenPrivacy => 'فتح';

  @override
  String get bep1cWeightSaveFailed =>
      'تعذّر الحفظ. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String bep1cHistoryKcal(int kcal) {
    return '$kcal سعرة';
  }

  @override
  String get bep1cDeviceNotSet => 'غير محدد';

  @override
  String get bep1cDeviceWorkoutSettings =>
      'إعدادات التمرين (الراحة والعد التنازلي والأصوات والصوت)';

  @override
  String bep1cDeviceLikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين أعجبك',
      many: '$count تمرينًا أعجبك',
      few: '$count تمارين أعجبتك',
      two: 'تمرينان أعجباك',
      one: 'تمرين واحد أعجبك',
      zero: 'لا تمارين أعجبتك',
    );
    return '$_temp0';
  }

  @override
  String bep1cDeviceDislikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين لم يعجبك',
      many: '$count تمرينًا لم يعجبك',
      few: '$count تمارين لم تعجبك',
      two: 'تمرينان لم يعجباك',
      one: 'تمرين واحد لم يعجبك',
      zero: 'لا تمارين لم تعجبك',
    );
    return '$_temp0';
  }

  @override
  String bep1cDeviceEdits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين بترتيب أو أهداف خاصة بك',
      many: '$count تمرينًا بترتيب أو أهداف خاصة بك',
      few: '$count تمارين بترتيب أو أهداف خاصة بك',
      two: 'تمرينان بترتيب أو أهداف خاصة بك',
      one: 'تمرين واحد بترتيب أو أهداف خاصة بك',
      zero: 'لا تمارين بترتيب أو أهداف خاصة بك',
    );
    return '$_temp0';
  }

  @override
  String bep1cDeviceGender(String value) {
    return 'الجنس: $value';
  }

  @override
  String bep1cDeviceBirthYear(String value) {
    return 'سنة الميلاد: $value';
  }

  @override
  String bep1cDeviceFocusAreas(String value) {
    return 'مناطق التركيز: $value';
  }

  @override
  String bep1cDeviceActivity(String value) {
    return 'مستوى النشاط: $value';
  }

  @override
  String bep1cDeviceWeight(String value) {
    return 'الوزن: $value كجم';
  }

  @override
  String bep1cDeviceHeight(String value) {
    return 'الطول: $value سم';
  }

  @override
  String get bep1cSummaryWeekStart => 'أول يوم في الأسبوع';

  @override
  String get bep1cSummaryBody => 'الوزن والطول';

  @override
  String get bep1cSummaryWeightKg => 'الوزن (كجم)';

  @override
  String get bep1cSummaryHeightCm => 'الطول (سم)';

  @override
  String get healthConnectRowLabel => 'مزامنة مع Health Connect';

  @override
  String get healthConnectStateOff => 'حفظ التمارين المكتملة في Health Connect';

  @override
  String get healthConnectStateOn => 'مفعّلة';

  @override
  String healthConnectStateOnSaved(String time) {
    return 'مفعّلة · آخر حفظ $time';
  }

  @override
  String get healthConnectStateNoCalories => 'مفعّلة · دون مشاركة السعرات';

  @override
  String healthConnectStatePending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين بانتظار الحفظ',
      many: '$count تمرينًا بانتظار الحفظ',
      few: '$count تمارين بانتظار الحفظ',
      two: 'تمرينان بانتظار الحفظ',
      one: 'تمرين واحد بانتظار الحفظ',
    );
    return '$_temp0';
  }

  @override
  String get healthConnectStateRevoked => 'أُوقف وصول عزم إلى Health Connect';

  @override
  String get healthConnectStateInstall => 'تثبيت Health Connect أو تحديثه';

  @override
  String get healthConnectStateFailed =>
      'تعذّر حفظ أحد التمارين في Health Connect';

  @override
  String get healthConnectInsufficient =>
      'لا يمكن لعزم حفظ التمارين قبل السماح بالوصول من Health Connect.';

  @override
  String get healthConnectOpen => 'فتح Health Connect';

  @override
  String get healthConnectManage => 'الإدارة من Health Connect';

  @override
  String get healthConnectDismiss => 'إخفاء';

  @override
  String get healthConnectExplainTitle => 'حفظ تمارين عزم في Health Connect';

  @override
  String get healthConnectExplainBody =>
      'عند إكمال أي تمرين، يضيفه عزم إلى Health Connect على هذا الهاتف: اسم التمرين، ووقت بدئه وانتهائه، وتقدير للسعرات المحروقة إن كان وزنك مسجّلًا في عزم. ويمكن للتطبيقات المسموح لها في Health Connect رؤية هذه التمارين. لا يقرأ عزم أي بيانات من Health Connect، ويمكن إيقاف المزامنة في أي وقت من الإعدادات.';

  @override
  String get healthConnectExplainCalories =>
      'السعرات تقدير عام مبني على مدة التمرين ووزنك، وليست قياسًا دقيقًا.';

  @override
  String get healthConnectExplainContinue => 'متابعة';

  @override
  String get healthConnectExplainNotNow => 'ليس الآن';

  @override
  String get healthConnectDisconnectTitle =>
      'إيقاف المزامنة مع Health Connect؟';

  @override
  String get healthConnectDisconnectBody =>
      'يتوقف عزم عن حفظ التمارين ويتخلّى عن وصوله إلى Health Connect. تبقى التمارين المحفوظة هناك ما لم تتم إزالتها أدناه.';

  @override
  String get healthConnectDisconnectAction => 'إيقاف المزامنة';

  @override
  String get healthConnectKeepNote =>
      'تبقى التمارين المحفوظة في Health Connect حتى بعد حذف حسابك، ويمكن حذفها من Health Connect ← أذونات التطبيقات ← عزم ← حذف بيانات التطبيق.';

  @override
  String get healthConnectRemoveCheckbox =>
      'إزالة تمارين عزم من Health Connect على هذا الهاتف أيضًا';

  @override
  String get healthConnectRemoveFailed =>
      'تعذّرت إزالة تمارين عزم من Health Connect، لذا قد تبقى هناك.';

  @override
  String get healthConnectRemoved =>
      'أُزيلت تمارين عزم من Health Connect على هذا الهاتف.';

  @override
  String get healthConnectFallbackTitle => 'تمرين عزم';

  @override
  String get rx1ReplaceAction => 'استبدال التمرين';

  @override
  String rx1ReplaceCurrent(String name) {
    return 'الحالي: $name';
  }

  @override
  String get rx1ReplaceTitle => 'الاستبدال بـ…';

  @override
  String get rx1FilterButton => 'مصفاة';

  @override
  String rx1FilterButtonCount(int count) {
    return 'مصفّى ($count)';
  }

  @override
  String get rx1FilterClear => 'محو';

  @override
  String rx1FilterRemove(String name) {
    return 'إزالة المرشح $name';
  }

  @override
  String get rx1SearchHint => 'البحث عن التمرينات';

  @override
  String get rx1Recommended => 'مستحسن';

  @override
  String get rx1All => 'الكل';

  @override
  String get rx1LabelSimilar => 'مماثل';

  @override
  String get rx1LabelHarder => 'أصعب';

  @override
  String get rx1LabelPlanned => 'المخطط';

  @override
  String get rx1NoResults =>
      'لا يوجد تمرين مطابق. جرّب كلمة أخرى أو امسح المرشح.';

  @override
  String get rx1LoadError =>
      'تعذّر تحميل قائمة التمارين. تحقّق من الاتصال وحاول مرة أخرى.';

  @override
  String get rx1FilterTitle => 'مصفاة';

  @override
  String rx1FilterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين',
      many: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
      zero: 'لا تمارين',
    );
    return '$_temp0';
  }

  @override
  String get rx1FilterArea => 'منطقة التركيز';

  @override
  String get rx1FilterDifficulty => 'الصعوبة';

  @override
  String get rx1FilterEquipment => 'المعدات';

  @override
  String get rx1EquipmentNone => 'بلا معدات';

  @override
  String get rx1DifficultyEasy => 'سهل';

  @override
  String get rx1DifficultyMedium => 'متوسط';

  @override
  String get rx1DifficultyHard => 'صعب';

  @override
  String get rx1FilterCancel => 'إلغاء';

  @override
  String get rx1FilterSave => 'حفظ';

  @override
  String get rx1FilterClearAll => 'مسح المرشح';

  @override
  String get rx1AreaAbs => 'عضلات البطن';

  @override
  String get rx1AreaChest => 'الصدر';

  @override
  String get rx1AreaBack => 'الظهر';

  @override
  String get rx1AreaArm => 'الذراع';

  @override
  String get rx1AreaLegs => 'الساقين';

  @override
  String get rx1AreaGlutes => 'العضلات الألوية';

  @override
  String get rx1AreaShoulders => 'الكتف';

  @override
  String get rx1AreaFullBody => 'الجسم كله';

  @override
  String rx1ReplacedInsteadOf(String name) {
    return 'مستبدَل · بدلًا من $name';
  }

  @override
  String get rx1ReplaceNote =>
      'يُحفظ الاستبدال على هذا الهاتف لهذا التمرين. لا تتغيّر خطتك نفسها.';

  @override
  String get mus1Music => 'الموسيقى';

  @override
  String get mus1TrackSource => 'من هاتفك';

  @override
  String get mus1Play => 'تشغيل الموسيقى';

  @override
  String get mus1Pause => 'إيقاف الموسيقى مؤقتًا';

  @override
  String get mus1Next => 'المقطوعة التالية';

  @override
  String get mus1Previous => 'المقطوعة السابقة';

  @override
  String get mus1Playlist => 'قائمة التشغيل';

  @override
  String get mus1Volume => 'مستوى صوت الموسيقى';

  @override
  String get mus1UpNext => 'قائمة التشغيل القادمة';

  @override
  String get mus1Import => 'استيراد';

  @override
  String get mus1Importing => 'جارٍ الاستيراد…';

  @override
  String get mus1EmptyTitle => 'لا موسيقى بعد';

  @override
  String get mus1EmptyHint =>
      'استورد ملفات صوتية من هاتفك لتُشغَّل أثناء التمرين.';

  @override
  String get mus1EmptyBody =>
      'لا يحتوي عزم على موسيقى خاصة به. استورد ملفات صوتية من هاتفك لتُشغَّل أثناء التمرين. تبقى على هذا الهاتف ولا تُرفع أبدًا.';

  @override
  String get mus1ImportFailed => 'تعذّر استيراد الملف. جرّب ملفًا صوتيًا آخر.';

  @override
  String get mus1PlaybackFailed =>
      'تعذّر تشغيل هذه المقطوعة. احذفها أو استوردها من جديد.';

  @override
  String get mus1NowPlaying => 'قيد التشغيل';

  @override
  String get mus1Loading => 'جارٍ تحميل قائمة التشغيل';

  @override
  String mus1Remove(String name) {
    return 'حذف $name';
  }

  @override
  String get cw1bHomeTitle => 'أنشئ خطتك الخاصة';

  @override
  String get cw1bHomeBody =>
      'اختر تمارينك من المكتبة وحدّد العدّات والأوقات بنفسك.';

  @override
  String get cw1bListTitle => 'تدريب مخصص';

  @override
  String get cw1bEmptyBody => 'يمكنك تصميم خططك الشخصية لتتماشى مع أهدافك.';

  @override
  String get cw1bCreate => 'إنشاء';

  @override
  String get cw1bLimitNote => 'يمكنك الاحتفاظ بـ 50 تمرينًا مخصصًا كحد أقصى.';

  @override
  String get cw1bOfflineBanner => 'اتصل بالإنترنت لتعديل تمارينك.';

  @override
  String get cw1bOfflineEmpty => 'اتصل بالإنترنت لعرض تمارينك المخصصة.';

  @override
  String get cw1bLoadError => 'تعذّر تحميل تمارينك المخصصة.';

  @override
  String cw1bExerciseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين',
      many: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
      zero: 'لا تمارين',
    );
    return '$_temp0';
  }

  @override
  String cw1bSummary(String exercises, int minutes) {
    return '$exercises · ~$minutes د';
  }

  @override
  String cw1bMoreFor(String name) {
    return 'خيارات أخرى لـ $name';
  }

  @override
  String get cw1bEdit => 'تعديل';

  @override
  String get cw1bDelete => 'حذف';

  @override
  String get cw1bCancel => 'إلغاء';

  @override
  String get cw1bDeleteTitle => 'حذف هذا التمرين؟';

  @override
  String get cw1bDeleteBody => 'لن يُحذف سجلك.';

  @override
  String get cw1bDeleted => 'حُذف التمرين';

  @override
  String get cw1bNameLabel => 'اسم التمرين';

  @override
  String get cw1bRename => 'إعادة التسمية';

  @override
  String get cw1bNameInvalid => 'اكتب اسمًا لا يزيد على 50 حرفًا.';

  @override
  String get cw1bBuilderEmpty => 'أضف تمارين لتبني تمرينك.';

  @override
  String get cw1bAddExercises => 'أضف تمرينات';

  @override
  String cw1bRemoveExercise(String name) {
    return 'إزالة $name';
  }

  @override
  String cw1bRemoved(String name) {
    return 'أُزيل $name';
  }

  @override
  String get cw1bUndo => 'تراجع';

  @override
  String get cw1bMoveUp => 'نقل للأعلى';

  @override
  String get cw1bMoveDown => 'نقل للأسفل';

  @override
  String get cw1bReorder => 'اسحب لإعادة الترتيب';

  @override
  String cw1bEditTarget(String name) {
    return 'غيّر هدف $name';
  }

  @override
  String get cw1bUnavailable => 'لم يعد متاحًا';

  @override
  String get cw1bUnavailableMessage =>
      'احذف التمارين المعلَّمة بـ«لم يعد متاحًا» لتتمكن من الحفظ.';

  @override
  String get cw1bRest => 'الراحة بين التمارين';

  @override
  String cw1bSeconds(int seconds) {
    return '$seconds ث';
  }

  @override
  String get cw1bHintWarmup => 'ابدأ بتمرين إحماء.';

  @override
  String get cw1bHintLong =>
      'هذا تمرين طويل. تأكد أنك معتاد على هذا القدر من التدريب.';

  @override
  String get cw1bSave => 'حفظ';

  @override
  String get cw1bSaving => 'جارٍ الحفظ';

  @override
  String get cw1bSaveFailed => 'تعذّر الحفظ. تحقق من اتصالك وأعد المحاولة.';

  @override
  String get cw1bDiscardTitle => 'تجاهل التغييرات؟';

  @override
  String get cw1bDiscard => 'تجاهل';

  @override
  String get cw1bKeepEditing => 'تابع التعديل';

  @override
  String get cw1bSafetyTitle => 'تمرين من تصميمك';

  @override
  String get cw1bSafetyBody =>
      'أنت من صمّم هذا التمرين، ولم يراجعه مدربو عزم. ابدأ بالإحماء وبأعداد أقل مما تظن، وتوقّف فورًا إذا شعرت بألم حاد أو دوخة أو ضيق في الصدر.';

  @override
  String get cw1bSafetyAck => 'فهمت';

  @override
  String get cw1bConflictTitle => 'تغيّر هذا التمرين على جهاز آخر';

  @override
  String get cw1bLoadLatest => 'حمّل الأحدث';

  @override
  String get cw1bKeepMine => 'احتفظ بنسختي';

  @override
  String get cw1bNotFoundTitle => 'حُذف هذا التمرين على جهاز آخر';

  @override
  String get cw1bSaveAsNew => 'احفظه كتمرين جديد';

  @override
  String get cw1bNotFound => 'لم يعد هذا التمرين موجودًا.';

  @override
  String get cw1bTargetReps => 'عدّات';

  @override
  String get cw1bTargetSeconds => 'ثوانٍ';

  @override
  String get cw1bDecrease => 'إنقاص';

  @override
  String get cw1bIncrease => 'زيادة';

  @override
  String get cw1bDone => 'تم';

  @override
  String cw1bAllAreas(int count) {
    return 'كل المناطق ($count)';
  }

  @override
  String cw1bFilteredCount(int count) {
    return 'مصفّى ($count)';
  }

  @override
  String get cw1bSearchHint => 'البحث عن التمرينات';

  @override
  String get cw1bRecommended => 'مستحسن';

  @override
  String get cw1bAll => 'الكل';

  @override
  String get cw1bClose => 'إغلاق';

  @override
  String cw1bAddCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أضف $count تمرين',
      many: 'أضف $count تمرينًا',
      few: 'أضف $count تمارين',
      two: 'أضف تمرينين',
      one: 'أضف تمرينًا واحدًا',
    );
    return '$_temp0';
  }

  @override
  String cw1bExerciseInfo(String name) {
    return 'عن $name';
  }

  @override
  String get cw1bNoResults => 'لا تمارين مطابقة.';

  @override
  String get cw1bClearFilters => 'امسح عوامل التصفية';

  @override
  String get cw1bLibraryError => 'تعذّر تحميل التمارين.';

  @override
  String get cw1bFilterTitle => 'جميع التمرينات';

  @override
  String get cw1bFilterArea => 'منطقة التركيز';

  @override
  String get cw1bFilterDifficulty => 'الصعوبة';

  @override
  String get cw1bFilterType => 'النوع';

  @override
  String get cw1bFilterEquipment => 'معدّات';

  @override
  String get cw1bTypeWarmup => 'إحماء';

  @override
  String get cw1bTypeStretch => 'إطالة';

  @override
  String get cw1bTypeTraining => 'تدريب';

  @override
  String get error_custom_workout_not_found => 'حُذف هذا التمرين على جهاز آخر.';

  @override
  String get error_custom_workout_conflict => 'تغيّر هذا التمرين على جهاز آخر.';

  @override
  String get error_custom_workout_limit_reached =>
      'يمكنك الاحتفاظ بـ 50 تمرينًا مخصصًا كحد أقصى.';

  @override
  String get error_custom_exercise_unavailable =>
      'أحد تمارين هذا التمرين لم يعد متاحًا.';

  @override
  String get pf6SettingsSuggest => 'اقترح ميزة جديدة';

  @override
  String get pf6SettingsShare => 'شارك عزم مع أصدقائك';

  @override
  String get pf6SettingsRate => 'قيّم عزم';

  @override
  String get pf6SettingsFeedback => 'أرسل ملاحظاتك';

  @override
  String pf6SuggestSubject(String version) {
    return 'اقتراح ميزة لعزم (الإصدار $version)';
  }

  @override
  String pf6FeedbackSubject(String version) {
    return 'ملاحظات على عزم (الإصدار $version)';
  }

  @override
  String pf6ShareText(String link) {
    return 'أتمرّن في البيت مع عزم. جرّبه: $link';
  }

  @override
  String get pf6MailFallbackTitle => 'راسلنا';

  @override
  String pf6MailFallbackBody(String address) {
    return 'لم يُفتح تطبيق بريد على هذا الهاتف. يمكنك مراسلتنا على $address.';
  }

  @override
  String get pf6CopyAddress => 'نسخ العنوان';

  @override
  String get pf6AddressCopied => 'نُسخ العنوان';

  @override
  String get pf6ActionClose => 'إغلاق';

  @override
  String get pf6RateUnavailable => 'التقييم غير متاح على هذا الهاتف.';

  @override
  String get pf6ShareFailed => 'المشاركة غير متاحة الآن.';

  @override
  String get pf6VoiceEngine => 'اختيار المحرّك';

  @override
  String get pf6VoiceEngineDefault => 'الافتراضي في الهاتف';

  @override
  String get pf6VoiceEngineDownload => 'تنزيل محرّك صوت';

  @override
  String get pf6VoiceData => 'تنزيل بيانات صوت إضافية';

  @override
  String get pf6VoicePhoneSettings => 'إعدادات الصوت في الهاتف';

  @override
  String get pf6VoiceEnginesEmpty =>
      'لا يوجد محرّك صوت مثبّت. نزّل محرّكًا ثم عُد إلى هنا.';

  @override
  String get pf6VoiceListError => 'تعذّرت قراءة قائمة الأصوات في الهاتف.';

  @override
  String pf6VoiceLanguagesEmpty(String language) {
    return 'لا يوجد في هذا المحرّك صوت آخر بـ$language. نزّل بيانات صوت إضافية لإضافة صوت.';
  }

  @override
  String get pf6VoiceLanguageHint =>
      'يتحدث عزم بلغة التطبيق. اختر الصوت الذي يستخدمه.';

  @override
  String pf6VoiceLanguageOption(String language, String region) {
    return '$language - $region';
  }

  @override
  String get pf6VoiceOpenFailed => 'لا توجد في هذا الهاتف شاشة لذلك.';

  @override
  String get pf6VoiceDeviceNote =>
      'يتحدث عزم بمحرّك الصوت في هذا الهاتف. صفوف التنزيل تفتح شاشات المحرّك أو المتجر نفسها؛ لا يُنزّل عزم شيئًا بنفسه ولا يغادر الهاتف شيء.';

  @override
  String cw1b2DefaultName(int number) {
    return 'تمرين مخصص $number';
  }

  @override
  String cw1b2NameTaken(String name) {
    return 'لديك تمرين باسم «$name» بالفعل. اختر اسمًا آخر.';
  }

  @override
  String get cw1b2PreviewBuiltBy => 'من تصميمك · لم يراجعه مدرب';

  @override
  String get cw1b2PreviewUnavailableNote =>
      'احذف التمارين المعلَّمة بـ«لم يعد متاحًا» لتتمكن من البدء.';

  @override
  String get cw1b2WorkoutDeleted => 'حُذف هذا التمرين.';

  @override
  String get cw1b2HistoryChip => 'مخصص';

  @override
  String get cw1b2StartUnavailable =>
      'لم يعد أحد تمارين هذا التمرين المخصص متاحًا، فلا يمكن حفظ هذه الجلسة. تجاهلها ثم عدّل التمرين.';

  @override
  String get pf4ChallengeTitle => 'تحدي';

  @override
  String get pf4FactDailyTime => 'الوقت اليومي';

  @override
  String get pf4FactLevel => 'المستوى';

  @override
  String get pf4FactLength => 'المدة';

  @override
  String get pf4FactPerWeek => 'في الأسبوع';

  @override
  String pf4FactMinutesRange(int min, int max) {
    return '$min–$max دقيقة';
  }

  @override
  String get pf4ExploreMoreTitle => 'اكتشف المزيد من التمارين';

  @override
  String get pf4ExploreMoreGo => 'اذهب';

  @override
  String get pf4TellUsPrompt => 'لم تجد ما تبحث عنه؟';

  @override
  String get pf4TellUsButton => 'أخبرنا بما تريده';

  @override
  String get pf4TellUsSubject => 'عزم: تمرين أودّه';

  @override
  String pf4TellUsUnavailable(String email) {
    return 'لم يُفتح تطبيق بريد. راسلنا على $email.';
  }

  @override
  String get pf4AreaAbs => 'عضلات البطن';

  @override
  String get pf4AreaLeg => 'الساقين';

  @override
  String get pf4AreaShoulderBack => 'الظهر والكتفين';

  @override
  String get pf4PicksTitle => 'اخترنا لك';

  @override
  String get pf4FastTitle => 'تمرين سريع';

  @override
  String get pf4BodyFocusTitle => 'التركيز على الجسم';

  @override
  String pf4WeekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'mon': 'اثن',
      'tue': 'ثلا',
      'wed': 'أرب',
      'thu': 'خمي',
      'fri': 'جمع',
      'sat': 'سبت',
      'other': 'أحد',
    });
    return '$_temp0';
  }

  @override
  String get pf5BodyNotRecordingNote =>
      'يُحفظ الوزن ومؤشر كتلة الجسم فقط ما دام تسجيل التمارين مفعّلًا في الخصوصية وبياناتك.';

  @override
  String get pf5ReminderListTitle => 'ضبط التذكير';

  @override
  String get pf5ReminderLaterAction => 'لاحقًا';

  @override
  String pf5NextOpenSettings(String time) {
    return 'ضُبط التذكير على $time. شغّل الإشعارات ليصلك.';
  }

  @override
  String get pf5LanguageSystemDefault => 'لغة النظام';

  @override
  String pf1DayTitle(int day) {
    return 'اليوم $day';
  }

  @override
  String get pf1Start => 'ابدأ';

  @override
  String get pf1MoreOptions => 'خيارات أخرى';

  @override
  String get pf1EditPlan => 'تعديل الخطة';

  @override
  String get pf1ShowAll => 'عرض الكل';

  @override
  String get pf1ShowLess => 'عرض أقل';

  @override
  String get pf1YouMayLike => 'قد يعجبك أيضًا';

  @override
  String get pf1InfoReplace => 'استبدال';

  @override
  String get pf1ReplaceLabelEasier => 'أسهل';

  @override
  String get pf1ReplacePast => 'اختياراتك السابقة';

  @override
  String pf1ReplacePastCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اخترته $count مرة',
      few: 'اخترته $count مرات',
      two: 'اخترته مرتين',
      one: 'اخترته مرة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get error_program_day_locked =>
      'أنهِ الأيام التي قبله أولًا. حُدّثت خطتك.';

  @override
  String get prg2ScheduleDayCurrent => 'التالي';

  @override
  String prg2HomeNextDay(int day, String label) {
    return 'اليوم $day: $label';
  }

  @override
  String get prg2RestartRow => 'إعادة ضبط التقدّم';

  @override
  String get prg2RestartHint => 'تبدأ التمارين والخطط والسلسلة من جديد';

  @override
  String get prg2RestartTitle => 'إعادة ضبط تقدّمك؟';

  @override
  String get prg2RestartClears =>
      'تُحذف تمارينك وخططك وسلسلتك وسجل هدفك الأسبوعي من خادم عزم ومن هذا الهاتف. لا يمكن التراجع عن ذلك.';

  @override
  String get prg2RestartKeeps =>
      'يبقى وزنك وطولك وأهداف جسمك وتمارينك المخصصة وإعداداتك وتذكيراتك.';

  @override
  String get prg2RestartActiveWorkout => 'ويُلغى التمرين الجاري أيضًا.';

  @override
  String get prg2RestartAction => 'إعادة ضبط التقدّم';

  @override
  String get prg2RestartOffline => 'اتصل بالإنترنت لإعادة ضبط تقدّمك.';

  @override
  String prg2RestartFailed(String reason) {
    return 'تعذّرت إعادة ضبط تقدّمك. $reason';
  }

  @override
  String get prg2RestartDoneTitle => 'أُعيد ضبط التقدّم';

  @override
  String get prg2RestartDoneBody => 'يبدأ كل شيء من جديد. اختر خطة متى شئت.';

  @override
  String get bod1aNoValue => 'لا توجد قيمة بعد';

  @override
  String get bod1aBmiNone => 'مؤشر كتلة الجسم: لا توجد قيمة بعد';

  @override
  String get bod1aWeightChartEmpty => 'لم يُسجَّل وزن بعد';

  @override
  String get bod1aBodyDeviceNote =>
      'محفوظة على هذا الهاتف فقط. احفظ تقدّمك لتُحفظ في حساب.';

  @override
  String get bod1aStoppedTitle => 'تسجيل بيانات التمرين والجسم متوقف';

  @override
  String get bod1aStoppedBody =>
      'ما دام التسجيل متوقفًا، لا يحفظ عزم أي وزن أو طول، لا على هذا الهاتف ولا في حسابك. استأنف التسجيل لتسجيلهما من جديد.';

  @override
  String get bod1aClose => 'إغلاق';

  @override
  String get hc2ExplainBody =>
      'عند إكمال تمرين أو إنهائه بعد أداء جزء منه، يضيفه عزم إلى Health Connect على هذا الهاتف: اسم التمرين، ووقت بدئه وانتهائه، وتقدير للسعرات إن كان وزنك مسجّلًا. ويحفظ عزم فيه الوزن والطول اللذين تسجّلهما في عزم، ويقرأ منه الوزن والطول اللذين تسجّلهما تطبيقات أخرى ليضيفهما إلى سجل وزنك في عزم. لا يقرأ عزم أي بيانات أخرى من Health Connect، ويمكن إيقاف المزامنة في أي وقت من الإعدادات.';

  @override
  String get hc2ExplainServerNote =>
      'لأصحاب الحسابات: يُحفظ سجل الوزن في عزم على خوادم عزم ضمن بيانات التمرين والجسم، ويُحذف بحذف سجل التمارين أو بسحب الموافقة.';

  @override
  String get hc2StateWorkoutsOnly => 'يعمل · التمارين فقط';

  @override
  String get hc2StateWorkoutsWeight => 'يعمل · التمارين والوزن';

  @override
  String get hc2StateWorkoutsHeight => 'يعمل · التمارين والطول';

  @override
  String get hc2StateWorkoutsWeightHeight => 'يعمل · التمارين والوزن والطول';

  @override
  String get hc2AllowBodyCardTitle => 'مزامنة الوزن والطول؟';

  @override
  String get hc2AllowBodyCardBody =>
      'يمكن لعزم حفظ وزنك وطولك في Health Connect وقراءة ما تسجّله تطبيقات أخرى.';

  @override
  String get hc2AllowBodyCardAllow => 'السماح بالوزن والطول';

  @override
  String get hc2AllowBodyCardNotNow => 'ليس الآن';

  @override
  String get hc2FromHealthConnect => 'من Health Connect';

  @override
  String get hc2RemoveCheckboxAll =>
      'إزالة التمارين والوزن والطول التي حفظها عزم في Health Connect على هذا الهاتف أيضًا';

  @override
  String get prg1ErrorSessionNotResumable =>
      'لم يعد بالإمكان متابعة هذا التمرين. أعد بدءه بدلًا من ذلك.';

  @override
  String get prg1ErrorSessionEmpty =>
      'لم تُكمَل أي مجموعة، لذلك لم يُحفظ هذا التمرين.';

  @override
  String get prg1HistoryStatusPartial => 'مكتمل جزئيًا';

  @override
  String prg1QuitSavedPartial(int percent) {
    return 'حُفظ التمرين: اكتمل $percent%. يُحتسب في سلسلتك وهدفك الأسبوعي.';
  }

  @override
  String get prg1QuitSavingPartial =>
      'أكملت مجموعة واحدة على الأقل، لذلك سيُحفظ التمرين كمكتمل جزئيًا عند المزامنة.';

  @override
  String get prg1QuitNotSaved => 'لم يُحفظ: لم تُكمَل أي مجموعة.';

  @override
  String get prg1ContinueOffline =>
      'المتابعة تحتاج إلى اتصال. إعادة البدء تعمل دون اتصال.';

  @override
  String get cl1aPerSide => 'لكل جانب';

  @override
  String get onb2PlanCustomisedBadge => 'مخصّصة لك';

  @override
  String get onb2PlanLoadError =>
      'تعذّر تحميل خطتك. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String pf2TargetPerSide(String target) {
    return '$target لكل جانب';
  }

  @override
  String get pf2EachSideTimed => 'لكل جانب';

  @override
  String pf2TargetRpe(int rpe) {
    return 'الجهد: حتى $rpe من 10';
  }

  @override
  String get pf2FeelSubtitle => 'تساعدنا إجابتك على اقتراح تمارين تناسبك.';

  @override
  String get pf2BmiHelpLabel => 'ما مؤشر كتلة الجسم؟';

  @override
  String get pf2BmiHelp =>
      'مؤشر كتلة الجسم (BMI) يربط وزنك بطولك. هو دليل تقريبي إلى أن الوزن في النطاق الصحي أم لا، وليس تشخيصًا: فهو لا يفرّق بين العضل والدهون.';

  @override
  String get cl1bProgramTabMuscle => 'بناء العضلات';

  @override
  String get cl1bProgramTabWeightLoss => 'خسارة الوزن';

  @override
  String get cl1bProgramTabFullBody => 'الجسم كاملاً';

  @override
  String get cl1bProgramTabEmpty => 'لا يوجد تحدٍّ في هذا التبويب بعد.';

  @override
  String get cl1bForYouPersonalised => 'مخصصة لك';

  @override
  String get cl1bForYou => 'لك';

  @override
  String cl1bLevelSwitchTitle(String level) {
    return 'البدء بمستوى $level؟';
  }

  @override
  String get cl1bLevelSwitchBody =>
      'يبدأ المستوى الجديد من اليوم الأول، ويبقى سجل تمارينك محفوظاً.';

  @override
  String get cl1bLevelSwitchAction => 'تغيير المستوى';

  @override
  String cl1bLevelSwitchDone(String level) {
    return 'انتقلت إلى مستوى $level.';
  }

  @override
  String get cl1bLevelSwitchOffline => 'أنت غير متصل. لم يتغيّر مستواك.';

  @override
  String get cl1bLevelSwitchFailedTitle => 'لم يبدأ المستوى الجديد';

  @override
  String cl1bLevelSwitchFailedBody(String level) {
    return 'غادرت مستواك السابق، لكن مستوى $level لم يبدأ بعد. أعد المحاولة لبدئه.';
  }

  @override
  String get cl1bClose => 'إغلاق';

  @override
  String cl1bAdjustDifficulty(String level) {
    return 'تعديل الصعوبة ($level)';
  }

  @override
  String get cl1bAreaForearm => 'الساعد';

  @override
  String get cl1bAreaGlute => 'الأرداف';

  @override
  String get cl1bAreaForearmIntro => 'تمارين للقبضة والساعد لكل المستويات.';

  @override
  String get cl1bAreaGluteIntro => 'تمارين للورك والأرداف لكل المستويات.';

  @override
  String pf3VoiceRest(int seconds) {
    return 'استرح $seconds ثانية.';
  }

  @override
  String pf3VoiceNext(String name, String target) {
    return 'التالي: $name، $target.';
  }

  @override
  String pf3VoiceNextName(String name) {
    return 'التالي: $name.';
  }

  @override
  String get pf3VoiceHalfway1 => 'وصلت إلى المنتصف. واصل!';

  @override
  String get pf3VoiceHalfway2 => 'انتهى النصف. أداؤك رائع.';

  @override
  String get pf3VoiceHalfway3 => 'في المنتصف. حافظ على ثبات وضعيتك.';

  @override
  String get pf3SoundMute => 'كتم كل الأصوات';

  @override
  String get pf3SoundVoiceVolume => 'مستوى صوت الدليل';

  @override
  String get pf3SoundEffectsVolume => 'مستوى صوت المؤثرات';

  @override
  String get pf3SoundCoachTips => 'نصائح المدرب';

  @override
  String get pf3SoundCoachTipsHint =>
      'نصيحة للأداء في الثانية السابعة من التمرين';

  @override
  String get pf3SoundTicks => 'نقرات العدّ مع صوت الدليل';

  @override
  String get pf3SoundTicksHint =>
      'عند إيقافه، تُسمع نقرات آخر 3 ثوانٍ فقط حين يكون صوت الدليل متوقفًا';

  @override
  String get pf3GetReadySubtitle => 'اختر مدة التحضير قبل التمارين';

  @override
  String get pf3SettingOn => 'مفعّل';

  @override
  String get pf3SettingOff => 'متوقف';

  @override
  String get pf3MusicRepeatAll => 'تكرار القائمة';

  @override
  String get pf3MusicRepeatOne => 'تكرار هذا المقطع';

  @override
  String get pf3MusicShuffle => 'تشغيل عشوائي';

  @override
  String get pf3MusicOtherApps => 'تشغيل الصوت من تطبيقات أخرى';

  @override
  String get pf3MusicOtherAppsHint =>
      'تستمر موسيقى التطبيقات الأخرى أثناء تمرينك';

  @override
  String get pi2ChipRecent => 'الأخيرة';

  @override
  String get pi2ChipFatBurn => 'حرق الدهون';

  @override
  String get pi2ChipWithEquipment => 'مع المعدات';

  @override
  String get pi2ChipKeepFit => 'الحفاظ على اللياقة';

  @override
  String get pi2RecommendedHeader => 'مقترح لك';

  @override
  String get pi2PopularGoalsHeader => 'أهداف شائعة';

  @override
  String pi2WorkoutCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تمرين',
      many: '$count تمرينًا',
      few: '$count تمارين',
      two: 'تمرينان',
      one: 'تمرين واحد',
      zero: 'لا تمارين',
    );
    return '$_temp0';
  }

  @override
  String get pi2ListEmpty => 'لا توجد تمارين هنا بعد. عُد لاحقًا.';

  @override
  String get pi2PromoTitle => 'جاهز لتمرين اليوم؟';

  @override
  String get pi2PromoBody =>
      'هذه جلسة قصيرة اخترناها لك. ابدأها الآن أو أغلق هذه النافذة وتصفّح التطبيق.';

  @override
  String get pi2PromoGo => 'لنبدأ!';

  @override
  String get pi2PromoClose => 'إغلاق';

  @override
  String get pi2bQuitRestartExercise => 'إعادة هذه الحركة من البداية';

  @override
  String get pi2bGroupArmShoulder => 'الذراع والكتف';

  @override
  String get pi2bGroupGluteLeg => 'الأرداف والساقان';

  @override
  String get pi2bGroupArmShoulderIntro =>
      'تمارين للذراعين والساعدين والكتفين لكل المستويات.';

  @override
  String get pi2bGroupGluteLegIntro =>
      'تمارين للأرداف والساقين، من أول قرفصاء إلى المجموعات الأصعب.';

  @override
  String get pi2bBannerGo => 'عرض الكل';

  @override
  String pi2bTileSemantics(String title) {
    return '$title. يفتح القائمة';
  }

  @override
  String get pi2bTypeMuscleBuilding => 'بناء العضلات';

  @override
  String get pi2bTypeHiit => 'تدريب عالي الشدة';

  @override
  String get pi2bTypeWarmUp => 'الإحماء';

  @override
  String get pi2bTypeStretch => 'الإطالة';

  @override
  String get pi2bTypeMobility => 'المرونة';

  @override
  String get dr10PlanErrorTitle => 'لم تُحمَّل خطتك';

  @override
  String get dr10PlanErrorSubtitle =>
      'حاول مرة أخرى، أو انتقل إلى الصفحة الرئيسية واختر خطة لاحقًا.';

  @override
  String get dr6DayListDay => 'يوم';

  @override
  String dr6DayListOrdinal(int day) {
    return 'اليوم $day';
  }

  @override
  String get dr6DayListRest => 'يوم راحة';

  @override
  String get dr6DayListStart => 'ابدأ';

  @override
  String get dr5PreviewAbout => 'عن هذا اليوم';

  @override
  String get dr5EditAbout => 'عن تعديلاتك';

  @override
  String get dr5InfoClose => 'إغلاق';

  @override
  String get dr8QuitStartHeadline => 'تمرينك بانتظارك متى ما كنت جاهزًا.';

  @override
  String get dr8QuitMore => 'المزيد';

  @override
  String get dr8QuitInfo => 'عن هذه الأسباب';

  @override
  String get dr8ResultInfo => 'عن هذه النتيجة';

  @override
  String dr8WeekdayShort(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      'mon': 'اثنين',
      'tue': 'ثلاثاء',
      'wed': 'أربعاء',
      'thu': 'خميس',
      'fri': 'جمعة',
      'sat': 'سبت',
      'other': 'أحد',
    });
    return '$_temp0';
  }

  @override
  String get dr4CustomHeader => 'تمارين مخصصة';

  @override
  String get media1ModelRow => 'نموذج التمارين';

  @override
  String get media1ModelHint =>
      'من يؤدي التمارين أمامك. يُحفظ على هذا الجهاز فقط.';

  @override
  String get dr7cRestartPlan => 'إعادة الخطة';

  @override
  String get dr7cRestartBody =>
      'يبدأ تقدّمك في هذه الخطة من اليوم الأول من جديد. يبقى سجل تمارينك وسلسلة أيامك كما هما.';

  @override
  String get dr7cRestartNewRelease =>
      'تم تحديث هذه الخطة. عند إعادتها تنتقل إلى أحدث نسخة منها.';

  @override
  String get dr7cRestartOffline =>
      'أنت غير متصل. لم يتغيّر شيء. اتصل بالإنترنت وحاول مرة أخرى.';

  @override
  String dr7cRestartFailed(String reason) {
    return 'تعذّرت إعادة الخطة. $reason';
  }

  @override
  String get dr7cRestartBlocked =>
      'ما زال في هذه الخطة تمرين مفتوح. أنهِه أو ألغِه أولاً، ثم أعِد الخطة.';

  @override
  String get dr7cRestartOpenWorkout => 'افتح التمرين لإنهائه';

  @override
  String get dr7cRestartDiscard => 'إلغاء التمرين وإعادة الخطة';

  @override
  String get dr7cRestartDiscardNote => 'تبقى المجموعات التي سجّلتها في سجلّك.';

  @override
  String get dr7cRestartDone => 'أُعيدت الخطة من اليوم الأول.';

  @override
  String get dr7cRestartDoneNewRelease =>
      'أُعيدت الخطة من اليوم الأول على أحدث نسخة منها.';

  @override
  String get dr20TabVideo => 'الفيديو';

  @override
  String get dr20TabMuscles => 'العضلات';

  @override
  String get dr20TabTutorial => 'البرنامج التعليمي';

  @override
  String get dr20MuscleArtworkUnavailable => 'رسم العضلات غير متاح';

  @override
  String get dr20TutorialUnavailable => 'الفيديو التعليمي غير متاح';

  @override
  String get dr20PrimaryMuscles => 'العضلات الأساسية';

  @override
  String get dr20SecondaryMuscles => 'العضلات المساعدة';

  @override
  String get ct24PersonalPlanReadError =>
      'تعذّر تحميل خطتك المخصصة. التحديات الأخرى ما زالت متاحة.';

  @override
  String get b62PlanControls => 'إدارة الخطة';
}
