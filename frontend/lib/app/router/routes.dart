/// Route paths and names, mirroring the navigation map in
/// `docs/design/UI_CONTRACT.md`.
///
/// Paths are declared once here so no widget hard-codes a string.
class AzmRoutes {
  const AzmRoutes._();

  static const String launchPath = '/';
  static const String launchName = 'launch';

  /// "Before you start" (D-029, ADR-0008 §5): where a device with no session
  /// lands. The four consents, then a guest session.
  static const String welcomePath = '/welcome';
  static const String welcomeName = 'welcome';

  /// Sign-in for a returning user, reached from [welcomePath].
  static const String authPath = '/auth';
  static const String authName = 'auth';

  /// Deep-link entry point for the emailed confirmation link
  /// (`com.azm.fit://auth/confirm`). Carries no token: GoTrue verifies the
  /// link on its own endpoint and the app receives the resulting session. An
  /// `error_code` query parameter appears when the link was used, expired or
  /// carried nothing. Reachable regardless of session status.
  static const String authConfirmPath = '/auth/confirm';
  static const String authConfirmName = 'authConfirm';

  /// Deep-link entry point for the emailed password-reset link
  /// (`com.azm.fit://auth/reset`). Same shape as [authConfirmPath]: no token,
  /// an optional `error_code`. Reachable regardless of session status.
  static const String authResetPath = '/auth/reset';
  static const String authResetName = 'authReset';

  static const String onboardingPath = '/onboarding';
  static const String onboardingName = 'onboarding';

  static const String homePath = '/home';
  static const String homeName = 'home';

  static const String exercisesPath = '/exercises';
  static const String exercisesName = 'exercises';

  /// Child of [exercisesPath], declared before [exerciseDetailPath]: the
  /// free-workout list (RFC-0003 §3.4, UI-18), reached from Discover.
  static const String freeWorkoutsPath = 'workouts';
  static const String freeWorkoutsName = 'freeWorkouts';

  /// Child of [exercisesPath]; takes an `exerciseReleaseId`.
  static const String exerciseDetailPath = ':exerciseReleaseId';
  static const String exerciseDetailName = 'exerciseDetail';

  /// Pushed from Home; the legacy /programs entry remains directly usable.
  static const String homeChallengesPath = 'challenges';
  static const String homeChallengesLocation = '$homePath/$homeChallengesPath';

  static const String programsPath = '/programs';
  static const String programsName = 'programs';

  /// Child of [programsPath]; takes a `programReleaseId`.
  static const String programDetailPath = ':programReleaseId';
  static const String programDetailName = 'programDetail';

  /// Child of [programDetailPath].
  static const String programSchedulePath = 'schedule';
  static const String programScheduleName = 'programSchedule';

  static const String workoutPath = '/workout';
  static const String workoutName = 'workoutPreview';

  /// Query parameter of [workoutPath] naming the `program_days` row to
  /// preview and start (`/workout?day=<programDayId>`).
  static const String workoutDayParameter = 'day';

  /// Query parameter of [workoutPath] naming the `workout_releases` row of a
  /// free workout to preview and start, with no enrolment
  /// (`/workout?release=<workoutReleaseId>`, RFC-0003 §4.5).
  static const String workoutReleaseParameter = 'release';

  /// The free-workout preview location for [workoutReleaseId].
  static String freeWorkoutPreviewLocation(String workoutReleaseId) => Uri(
    path: workoutPath,
    queryParameters: <String, String>{
      workoutReleaseParameter: workoutReleaseId,
    },
  ).toString();

  /// Child of [workoutPath].
  static const String workoutPlayerPath = 'player';
  static const String workoutPlayerName = 'workoutPlayer';

  /// Child of [workoutPath].
  static const String workoutSummaryPath = 'summary';
  static const String workoutSummaryName = 'workoutSummary';

  /// CW1b (RFC-0008 §D): the custom workouts list (1.8.0 `p080`), reached
  /// from the Home card. Full screen, outside the bottom-navigation shell.
  static const String customWorkoutsPath = '/custom-workouts';
  static const String customWorkoutsName = 'customWorkouts';

  /// Child of [customWorkoutsPath]: the builder. Without
  /// [customWorkoutIdParameter] it creates a new definition.
  static const String customWorkoutEditPath = 'edit';
  static const String customWorkoutEditName = 'customWorkoutEdit';
  static const String customWorkoutIdParameter = 'id';

  /// The builder's location: editing [customWorkoutId], or creating.
  static String customWorkoutEditLocation([String? customWorkoutId]) => Uri(
    path: '$customWorkoutsPath/$customWorkoutEditPath',
    queryParameters: customWorkoutId == null
        ? null
        : <String, String>{customWorkoutIdParameter: customWorkoutId},
  ).toString();

  /// CW1b-2 (RFC-0008 §D.10): child of [customWorkoutsPath], the custom
  /// preview of the definition [customWorkoutIdParameter] names.
  static const String customWorkoutPreviewPath = 'preview';
  static const String customWorkoutPreviewName = 'customWorkoutPreview';

  /// The custom preview's location.
  static String customWorkoutPreviewLocation(String customWorkoutId) => Uri(
    path: '$customWorkoutsPath/$customWorkoutPreviewPath',
    queryParameters: <String, String>{
      customWorkoutIdParameter: customWorkoutId,
    },
  ).toString();

  static const String progressPath = '/progress';
  static const String progressName = 'progress';

  /// Child of [progressPath].
  static const String historyPath = 'history';
  static const String historyName = 'history';

  /// DR3 (p112): query parameter of [historyPath] set when the workout
  /// result's "Next" opens History; only then does it show its Done pill.
  /// Reached from a chip, Discover or the Report (p072) it has the back
  /// arrow only.
  static const String historyAfterWorkoutParameter = 'after';

  /// History's location after a workout (p112), with the Done pill.
  static String historyAfterWorkoutLocation() => Uri(
    path: '$progressPath/$historyPath',
    queryParameters: <String, String>{historyAfterWorkoutParameter: '1'},
  ).toString();

  static const String profilePath = '/profile';
  static const String profileName = 'profile';

  /// Child of [profilePath]: SET-07 language picker.
  static const String profileLanguagePath = 'language';
  static const String profileLanguageName = 'profileLanguage';

  /// Child of [profilePath]: SET-11 privacy/terms/health-notice list.
  static const String profilePrivacyPath = 'privacy';
  static const String profilePrivacyName = 'profilePrivacy';

  /// Child of [profilePath]: SET-13 about AZM.
  static const String profileAboutPath = 'about';
  static const String profileAboutName = 'profileAbout';

  /// Child of [profilePath]: SET-08 account. A guest saves its progress here
  /// too (D-029, ADR-0008 §1).
  static const String profileAccountPath = 'account';
  static const String profileAccountName = 'profileAccount';

  /// Child of [profileAccountPath]: SET-12 deletion request, "no new data"
  /// per `docs/design/UI_CONTRACT.md`'s screen disposition table.
  static const String profileAccountDeletePath = 'delete';
  static const String profileAccountDeleteName = 'profileAccountDelete';

  /// Child of [profilePath]: TRN-02 weekly-goal edit, count only.
  static const String profileWeeklyGoalPath = 'weekly-goal';
  static const String profileWeeklyGoalName = 'profileWeeklyGoal';

  /// Child of [profilePath]: SET-04 workout reminders list (SR6, RFC-0002).
  static const String profileRemindersPath = 'reminders';
  static const String profileRemindersName = 'profileReminders';

  /// Child of [profileRemindersPath]: ONB-13 pre-permission explanation.
  static const String reminderExplainPath = 'explain';
  static const String reminderExplainName = 'reminderExplain';

  /// Child of [profileRemindersPath]: the SET-04 editor. Without
  /// [reminderIdParameter] it adds a reminder.
  static const String reminderEditPath = 'edit';
  static const String reminderEditName = 'reminderEdit';
  static const String reminderIdParameter = 'id';

  /// Full path of [profileRemindersPath].
  static const String remindersFullPath = '$profilePath/$profileRemindersPath';

  /// Full paths of the four bottom-navigation destinations (SD1-D01,
  /// `docs/design/UI_CONTRACT.md` navigation map, Navigation/Bottom `6:31`,
  /// `65:177`): تدريبي Train, اكتشف Discover, تقارير Reports, الإعدادات
  /// Settings.
  ///
  /// [programsPath] keeps direct entry and legacy links without a bar.
  /// Home More pushes [homeChallengesLocation] above the shell.
  static const List<String> shellBranches = <String>[
    homePath,
    exercisesPath,
    progressPath,
    profilePath,
  ];
}
