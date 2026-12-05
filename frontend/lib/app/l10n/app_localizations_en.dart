// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppL10nEn extends AppL10n {
  AppL10nEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'AZM';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';

  @override
  String get actionRetry => 'Try again';

  @override
  String get actionContinue => 'Continue';

  @override
  String get actionSignIn => 'Sign in';

  @override
  String get actionSignOut => 'Sign out';

  @override
  String get actionResumeWorkout => 'Resume workout';

  @override
  String get actionDiscardWorkout => 'Discard workout';

  @override
  String get actionSwitchLanguage => 'Switch language';

  @override
  String get actionSwitchTheme => 'Switch theme';

  @override
  String get actionClearFilters => 'Clear filters';

  @override
  String get actionClearSearch => 'Clear search';

  @override
  String get authTitleSignUp => 'Create account';

  @override
  String get authTitleForgotPassword => 'Forgot password';

  @override
  String get authTitleResetPassword => 'Set a new password';

  @override
  String get authTitleConfirmationPending => 'Confirm your email';

  @override
  String get authFieldEmail => 'Email';

  @override
  String get authFieldPassword => 'Password';

  @override
  String get authFieldConfirmPassword => 'Confirm password';

  @override
  String get authActionCreateAccount => 'Create account';

  @override
  String get authActionSendResetLink => 'Send reset link';

  @override
  String get authActionResendConfirmation => 'Resend confirmation email';

  @override
  String get authActionSetNewPassword => 'Set password';

  @override
  String get authLinkForgotPassword => 'Forgot password?';

  @override
  String get authLinkCreateAccount => 'Don\'t have an account? Create one';

  @override
  String get authLinkHaveAccount => 'Already have an account? Sign in';

  @override
  String get authLinkBackToSignIn => 'Back to sign in';

  @override
  String authConfirmationPendingBody(String email) {
    return 'We sent a confirmation link to $email. Open it to activate your account.';
  }

  @override
  String get authConfirmationResentNotice =>
      'We re-sent the confirmation email.';

  @override
  String get authForgotPasswordBody =>
      'Enter your email and we will send you a password reset link.';

  @override
  String get authResetRequestedNotice =>
      'If an account exists for that email, we sent a reset link.';

  @override
  String get authConfirmVerifying => 'Confirming your email…';

  @override
  String get authConfirmSuccessTitle => 'Your email is confirmed';

  @override
  String get authConfirmSuccessBody =>
      'Your account is ready. Continue to finish setting up your profile.';

  @override
  String get authLinkProblemTitle => 'There\'s a problem with this link';

  @override
  String get authLinkMissingToken => 'This link is incomplete.';

  @override
  String get authResetWaiting => 'Opening your reset link…';

  @override
  String get authResetSuccessTitle => 'Your password was updated';

  @override
  String get authResetSuccessBody =>
      'You can now sign in with your new password.';

  @override
  String get validationEmailRequired => 'Enter an email address.';

  @override
  String get validationEmailInvalid => 'Enter a valid email address.';

  @override
  String get validationPasswordRequired => 'Enter a password.';

  @override
  String get validationPasswordTooShort =>
      'Password must be at least 8 characters.';

  @override
  String get validationPasswordMismatch => 'Passwords do not match.';

  @override
  String get authErrorInvalidCredentials =>
      'That email or password is not correct.';

  @override
  String get authErrorEmailAlreadyRegistered =>
      'That email is already registered. Sign in instead.';

  @override
  String get authErrorEmailNotConfirmed =>
      'Confirm your email first. Check your inbox.';

  @override
  String get authErrorWeakPassword =>
      'That password is too weak. Use at least 8 characters.';

  @override
  String get authErrorInvalidEmail => 'That email address is not valid.';

  @override
  String get authErrorLinkExpired =>
      'This link has expired. Request a new one.';

  @override
  String get authErrorLinkInvalid => 'This link is not valid.';

  @override
  String get authErrorTooManyRequests => 'Too many attempts. Try again later.';

  @override
  String get onboardingSectionGoal => 'What\'s your main goal?';

  @override
  String get onboardingSectionLevel => 'What\'s your fitness level?';

  @override
  String get onboardingSectionEquipment => 'What equipment do you have?';

  @override
  String get onboardingEquipmentHint =>
      'Select all that apply. It\'s fine to select none.';

  @override
  String get onboardingSectionAvailability => 'When can you train?';

  @override
  String get onboardingDaysPerWeekLabel => 'Training days per week';

  @override
  String get onboardingSessionDurationLabel => 'Preferred session length';

  @override
  String get onboardingSectionPreferences => 'Language and units';

  @override
  String get onboardingLocaleLabel => 'Content language';

  @override
  String get onboardingUnitsLabel => 'Unit system';

  @override
  String get unitSystemMetric => 'Metric (kg)';

  @override
  String get unitSystemImperial => 'Imperial (lb)';

  @override
  String get fitnessLevelBeginner => 'Beginner';

  @override
  String get fitnessLevelIntermediate => 'Intermediate';

  @override
  String get fitnessLevelAdvanced => 'Advanced';

  @override
  String get onboardingSectionConsents => 'Required consents';

  @override
  String get onboardingAgeYes => 'Yes';

  @override
  String get onboardingAgeNo => 'No';

  @override
  String get onboardingAgeRefusedTitle => 'You can\'t use AZM yet';

  @override
  String get onboardingAgeRefusedBody =>
      'AZM requires users to be 18 years old or older.';

  @override
  String get onboardingValidationSelectGoal => 'Choose a goal.';

  @override
  String get onboardingValidationSelectLevel => 'Choose your fitness level.';

  @override
  String get onboardingValidationSelectDays => 'Choose your training days.';

  @override
  String get onboardingValidationSelectDuration => 'Choose a session length.';

  @override
  String sessionDurationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String daysPerWeekValue(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get stateLoading => 'Loading…';

  @override
  String get stateEmpty => 'Nothing here yet';

  @override
  String get stateOffline => 'Offline. Showing saved data.';

  @override
  String get stateSyncPending => 'Sync pending';

  @override
  String get stateSyncFailed => 'Sync failed';

  @override
  String get catalogSearchHint => 'Search exercises';

  @override
  String get catalogFilters => 'Filters';

  @override
  String get catalogDifficulty => 'Difficulty';

  @override
  String get catalogMuscles => 'Muscles';

  @override
  String get catalogEquipment => 'Equipment';

  @override
  String get catalogAll => 'All';

  @override
  String get catalogLoadMore => 'Load more';

  @override
  String get catalogNoMatches => 'No exercises match your search or filters.';

  @override
  String get catalogNoEquipment => 'No equipment required';

  @override
  String get catalogNoMuscles => 'Muscle information unavailable';

  @override
  String get catalogNoSummary => 'No summary available.';

  @override
  String get catalogInstructions => 'Instructions';

  @override
  String get catalogInstructionsUnavailable =>
      'Instructions are not available in this release.';

  @override
  String get catalogMediaUnavailable => 'Media is unavailable';

  @override
  String catalogBundledPlaceholder(String key) {
    return 'Bundled placeholder: $key';
  }

  @override
  String get catalogMediaLoading => 'Loading media…';

  @override
  String get catalogCoachingCues => 'Coaching cues';

  @override
  String get catalogAlternatives => 'Alternatives';

  @override
  String catalogAlternativesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alternative exercises',
      one: '1 alternative exercise',
    );
    return '$_temp0';
  }

  @override
  String catalogResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises',
      one: '1 exercise',
      zero: 'No exercises',
    );
    return '$_temp0';
  }

  @override
  String get difficultyBeginner => 'Beginner';

  @override
  String get difficultyIntermediate => 'Intermediate';

  @override
  String get difficultyAdvanced => 'Advanced';

  @override
  String get catalogOther => 'Other';

  @override
  String get actionStartWorkout => 'Start workout';

  @override
  String get actionViewSchedule => 'View schedule';

  @override
  String get actionBrowsePrograms => 'Browse programs';

  @override
  String get actionRetrySync => 'Retry sync';

  @override
  String get actionEnroll => 'Start program';

  @override
  String get actionContinueProgram => 'Continue program';

  @override
  String get actionLeaveProgram => 'Leave program';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionLogSet => 'Log set';

  @override
  String get actionSkipSet => 'Skip set';

  @override
  String get actionSkipRest => 'Skip rest';

  @override
  String get actionExtendRest => '+20 s';

  @override
  String get actionExtendRestSemantics => 'Add 20 seconds to this rest';

  @override
  String get actionPreviousSet => 'Previous';

  @override
  String get actionPreviousSetSemantics => 'Back to the previous set';

  @override
  String get actionSkipExercise => 'Skip exercise';

  @override
  String get actionSkipExerciseSemantics =>
      'Skip the rest of this exercise and go to the next one';

  @override
  String get playerSkipExerciseConfirmTitle => 'Skip this exercise?';

  @override
  String playerSkipExerciseConfirmBody(int done, int total) {
    return 'Sets logged: $done of $total. They are kept, and the other sets are recorded as skipped.';
  }

  @override
  String get actionPause => 'Pause';

  @override
  String get actionResume => 'Resume';

  @override
  String get actionEndWorkout => 'End workout';

  @override
  String get actionKeepGoing => 'Keep going';

  @override
  String get actionLeaveForNow => 'Leave for now';

  @override
  String get actionEndOtherWorkout => 'End the other workout and continue';

  @override
  String get actionDone => 'Done';

  @override
  String get actionKeepForLater => 'Keep for later';

  @override
  String get actionDiscardUnsynced => 'Discard this workout';

  @override
  String get actionGoHome => 'Go to Today';

  @override
  String get homeNoEnrollmentTitle => 'No program yet';

  @override
  String get homeNoEnrollmentBody =>
      'Pick a program to see today\'s workout here.';

  @override
  String get homeRestDayTitle => 'Rest day';

  @override
  String get homeRestDayBody => 'Nothing is scheduled today.';

  @override
  String homeNextWorkout(String label) {
    return 'Next workout: $label';
  }

  @override
  String homeCatchUp(String label) {
    return 'You have a workout to catch up on: $label';
  }

  @override
  String get homeProgramCompletedTitle => 'Program complete';

  @override
  String get homeProgramCompletedBody =>
      'Every day of this program is done. Browse programs to pick the next one.';

  @override
  String get homeTodayWorkoutTitle => 'Today\'s workout';

  @override
  String get homeTodayWorkoutDone => 'Today\'s workout is done. Well done!';

  @override
  String get homeActiveWorkoutTitle => 'A workout is in progress';

  @override
  String get homeActiveWorkoutBody => 'Pick up where you stopped.';

  @override
  String get homePendingSyncTitle => 'A finished workout is waiting to sync';

  @override
  String get homePendingSyncBody =>
      'It is saved on this device and will reach the server when you reconnect.';

  @override
  String homeProgress(int done, int total) {
    return '$done of $total workouts done';
  }

  @override
  String get homeHeaderTitle => 'Home Workouts';

  @override
  String get homeWeeklyGoalTitle => 'Weekly goal';

  @override
  String homeWeeklyGoalCounter(int done, int total) {
    return '$done/$total';
  }

  @override
  String homeWeeklyGoalHelper(int remaining) {
    String _temp0 = intl.Intl.pluralLogic(
      remaining,
      locale: localeName,
      other: '$remaining sessions left to reach your goal this week',
      one: '1 session left to reach your goal this week',
      zero: 'You reached this week\'s goal',
    );
    return '$_temp0';
  }

  @override
  String get homeProgramsTitle => 'Your challenges';

  @override
  String get homeViewAll => 'View all';

  @override
  String get homeChallengeCta => 'Start today';

  @override
  String scheduleWeekDay(int week, int day) {
    return 'Week $week · Day $day';
  }

  @override
  String scheduleWeek(int week) {
    return 'Week $week';
  }

  @override
  String get scheduleDayCompleted => 'Completed';

  @override
  String get scheduleDayToday => 'Today';

  @override
  String get scheduleDayUpcoming => 'Upcoming';

  @override
  String get scheduleDayMissed => 'Not done yet';

  @override
  String get scheduleDayActiveOnServer => 'In progress';

  @override
  String get scheduleNotYourProgram => 'This is not your active program.';

  @override
  String scheduleStartedOn(String date) {
    return 'Started $date';
  }

  @override
  String get scheduleEmpty => 'This program has no scheduled days.';

  @override
  String get programsEmpty => 'No programs are published yet.';

  @override
  String get programUnavailable => 'This program is not available.';

  @override
  String programDurationWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: '1 week',
    );
    return '$_temp0';
  }

  @override
  String programSessionsPerWeek(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sessions per week',
      one: '1 session per week',
    );
    return '$_temp0';
  }

  @override
  String get programEnrolledBadge => 'Enrolled';

  @override
  String get programLeaveConfirmTitle => 'Leave this program?';

  @override
  String get programLeaveConfirmBody =>
      'Your completed workouts stay in your history. You can enroll again later.';

  @override
  String get programNoDescription => 'No description available.';

  @override
  String workoutEstimatedMinutes(int minutes) {
    return 'About $minutes min';
  }

  @override
  String workoutExerciseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises',
      one: '1 exercise',
    );
    return '$_temp0';
  }

  @override
  String get workoutUnavailable => 'This workout is not available.';

  @override
  String get workoutDayNotInProgram =>
      'That training day is not part of your program.';

  @override
  String get workoutNoEnrollment =>
      'Enroll in a program before starting a workout.';

  @override
  String get workoutAlreadyRunning =>
      'A workout is already running. Resume it first.';

  @override
  String get blockKindWarmup => 'Warm-up';

  @override
  String get blockKindStraight => 'Main sets';

  @override
  String get blockKindCircuit => 'Circuit';

  @override
  String get blockKindCooldown => 'Cool-down';

  @override
  String get blockKindOther => 'Block';

  @override
  String workoutRounds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rounds',
      one: '1 round',
    );
    return '$_temp0';
  }

  @override
  String workoutSets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sets',
      one: '1 set',
    );
    return '$_temp0';
  }

  @override
  String workoutTargetRepsRange(String min, String max) {
    return '$min–$max reps';
  }

  @override
  String workoutTargetReps(String count) {
    return '$count reps';
  }

  @override
  String workoutTargetSeconds(String count) {
    return '$count s';
  }

  @override
  String workoutTargetMetres(String count) {
    return '$count m';
  }

  @override
  String workoutLoadKg(String value) {
    return '$value kg';
  }

  @override
  String workoutLoadLb(String value) {
    return '$value lb';
  }

  @override
  String get workoutTargetUnknown => 'Target';

  @override
  String workoutRestSeconds(int seconds) {
    return 'Rest $seconds s';
  }

  @override
  String workoutRestBetweenRounds(int seconds) {
    return '$seconds s between rounds';
  }

  @override
  String get workoutExerciseFallback => 'Exercise';

  @override
  String get workoutSubstituted => 'Substituted';

  @override
  String get workoutPreviewBlocksTitle => 'What you\'ll train';

  @override
  String playerSetOf(int set, int total) {
    return 'Set $set of $total';
  }

  @override
  String playerRoundOf(int round, int total) {
    return 'Round $round of $total';
  }

  @override
  String playerProgress(int done, int total) {
    return '$done of $total sets';
  }

  @override
  String get playerRestTitle => 'Rest';

  @override
  String playerNextUp(String name) {
    return 'Next: $name';
  }

  @override
  String get playerNextTitle => 'Next up';

  @override
  String playerRestExtended(int seconds) {
    return 'Rest extended by $seconds s';
  }

  @override
  String get playerEditingLoggedSet =>
      'Already logged. Log it again to correct it.';

  @override
  String get playerPausedTitle => 'Paused';

  @override
  String get playerGetReadyTitle => 'Get ready';

  @override
  String playerGetReadySemantics(int seconds) {
    return 'Get ready. The set starts in $seconds s';
  }

  @override
  String get actionStartNow => 'Start now';

  @override
  String get playerActiveTime => 'Active time';

  @override
  String get playerRepsLabel => 'Reps';

  @override
  String get playerLoadLabel => 'Load (kg)';

  @override
  String get playerLoadLabelImperial => 'Load (lb)';

  @override
  String get playerDistanceLabel => 'Distance (m)';

  @override
  String get playerDurationLabel => 'Duration (s)';

  @override
  String playerStepperIncrease(String label) {
    return 'Increase $label';
  }

  @override
  String playerStepperDecrease(String label) {
    return 'Decrease $label';
  }

  @override
  String get playerOfflineNotice =>
      'Offline. Your sets are saved on this device and will sync when you reconnect.';

  @override
  String playerSyncFailedNotice(String message) {
    return 'Sync failed: $message';
  }

  @override
  String get playerConflictOtherSession =>
      'Another workout is still open on the server. End it to continue syncing this one.';

  @override
  String get playerLeaveConfirmTitle => 'Leave the workout?';

  @override
  String get playerLeaveConfirmBody =>
      'Your progress is saved. You can resume from Today.';

  @override
  String get playerAbandonConfirmTitle => 'End this workout?';

  @override
  String get playerAbandonConfirmBody =>
      'The sets you logged are kept. The workout is recorded as not completed.';

  @override
  String get playerNoActiveWorkout => 'No workout is running.';

  @override
  String get playerResumedNotice =>
      'Resumed where you stopped. The timer was paused while the app was closed.';

  @override
  String get playerMediaVideoUnavailable =>
      'Video playback is not available in this build.';

  @override
  String get playerInstructionsLabel => 'Instructions';

  @override
  String get playerInstructionsStepsTitle => 'How to perform';

  @override
  String get playerInstructionsCuesTitle => 'Coaching cues';

  @override
  String get playerInstructionsClose => 'Back to exercise';

  @override
  String get playerLoggedSets => 'Logged sets';

  @override
  String playerLoggedSetLine(int set, String value) {
    return 'Set $set: $value';
  }

  @override
  String get playerSkippedSet => 'Skipped';

  @override
  String get setOutcomeCreated => 'Saved';

  @override
  String get setOutcomeUpdated => 'Updated';

  @override
  String get setOutcomeUnchanged => 'Already saved';

  @override
  String get setSyncPending => 'Waiting to sync';

  @override
  String setSyncFailed(String message) {
    return 'Not saved: $message';
  }

  @override
  String get summaryCompletedTitle => 'Workout complete';

  @override
  String get summaryAbandonedTitle => 'Workout ended early';

  @override
  String get summaryFinishingTitle => 'Finishing up…';

  @override
  String summaryActiveDuration(String duration) {
    return 'Active time $duration';
  }

  @override
  String summaryCompletedSets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sets completed',
      one: '1 set completed',
    );
    return '$_temp0';
  }

  @override
  String summarySkippedSets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sets skipped',
      one: '1 set skipped',
      zero: 'No sets skipped',
    );
    return '$_temp0';
  }

  @override
  String summaryTotalReps(int count) {
    return '$count reps in total';
  }

  @override
  String summaryTotalVolume(String kg) {
    return '$kg kg total volume';
  }

  @override
  String summaryTotalVolumeImperial(String lb) {
    return '$lb lb total volume';
  }

  @override
  String summaryTotalDuration(int seconds) {
    return '$seconds s of timed work';
  }

  @override
  String get summarySyncPendingBody =>
      'Saved on this device. Waiting for the server to confirm.';

  @override
  String get summarySyncedBody => 'Saved to your history.';

  @override
  String summarySyncFailedBody(String message) {
    return 'Could not reach the server: $message';
  }

  @override
  String get summaryLocalTotalsNote =>
      'Totals are from this device until the server confirms.';

  @override
  String get summaryProgramCompleted =>
      'That was the last workout of your program. Program complete!';

  @override
  String get summaryPlanProgressTitle => 'Plan progress';

  @override
  String get summaryDiscardConfirmTitle => 'Discard this workout?';

  @override
  String get summaryDiscardConfirmBody =>
      'It has not reached the server and will not appear in your history.';

  @override
  String get navHome => 'Today';

  @override
  String get navExercises => 'Exercises';

  @override
  String get navPrograms => 'Programs';

  @override
  String get navProgress => 'Progress';

  @override
  String get navProfile => 'Profile';

  @override
  String get shellTabTrain => 'Train';

  @override
  String get shellTabDiscover => 'Discover';

  @override
  String get shellTabReports => 'Report';

  @override
  String get shellTabSettings => 'Settings';

  @override
  String get screenLaunch => 'Starting AZM';

  @override
  String get launchTagline => 'Start today. Keep going with resolve.';

  @override
  String get screenAuth => 'Sign in';

  @override
  String get screenOnboarding => 'Set up your training';

  @override
  String get screenExerciseDetail => 'Exercise';

  @override
  String get screenProgramDetail => 'Program';

  @override
  String get screenSchedule => 'Schedule';

  @override
  String get screenWorkoutPreview => 'Workout preview';

  @override
  String get screenWorkoutPlayer => 'Workout';

  @override
  String get screenWorkoutSummary => 'Workout summary';

  @override
  String get screenHistory => 'History';

  @override
  String get historyEmptyBody =>
      'Your workout history will show up here once you finish your first session.';

  @override
  String get historyNoEnrollmentBody =>
      'Enroll in a program to start building your workout history.';

  @override
  String get historySessionsTitle => 'Recent sessions';

  @override
  String get historySessionStatusCompleted => 'Completed';

  @override
  String get historySessionStatusAbandoned => 'Ended early';

  @override
  String get historySessionStatusActive => 'In progress';

  @override
  String get progressStreakTitle => 'Current streak';

  @override
  String progressStreakDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days trained in a row',
      one: '1 day trained in a row',
      zero: 'No streak yet',
    );
    return '$_temp0';
  }

  @override
  String get progressStreakCompletedToday => 'Workout done today';

  @override
  String get progressWeeklyGoalNoTarget =>
      'Set a weekly training-day goal in onboarding to track this.';

  @override
  String get progressSessionsTitle => 'Sessions';

  @override
  String get progressSessionsCompleted => 'Completed';

  @override
  String get progressSessionsAbandoned => 'Ended early';

  @override
  String get progressActiveDuration => 'Active time';

  @override
  String get progressSetsTitle => 'Sets';

  @override
  String get progressSetsCompleted => 'Sets completed';

  @override
  String get progressSetsSkipped => 'Sets skipped';

  @override
  String get progressTotalReps => 'Total reps';

  @override
  String get progressTotalVolume => 'Total load (kg)';

  @override
  String get progressTotalVolumeImperial => 'Total load (lb)';

  @override
  String get progressProgramsTitle => 'Programs';

  @override
  String get progressNoProgramsBody =>
      'Start a program to see your progress here.';

  @override
  String get progressUnnamedProgram => 'Program';

  @override
  String progressProgramDaysCounter(int done, int total) {
    return '$done/$total days';
  }

  @override
  String get progressProgramStatusActive => 'Active';

  @override
  String get progressProgramStatusCompleted => 'Completed';

  @override
  String get progressProgramStatusAbandoned => 'Left';

  @override
  String get screenNotFound => 'Page not found';

  @override
  String get foundationPlaceholder =>
      'This screen is part of the S05 foundation. Its content arrives in a later session.';

  @override
  String get foundationBackendMock => 'Mock backend (contract fixtures)';

  @override
  String foundationRoute(String path) {
    return 'Route: $path';
  }

  @override
  String get error_kind_network =>
      'No connection. Check your network and try again.';

  @override
  String get error_kind_auth_expired =>
      'Your session expired. Sign in again to continue.';

  @override
  String get error_kind_forbidden => 'You do not have access to this.';

  @override
  String get error_kind_not_found => 'This is no longer available.';

  @override
  String get error_kind_conflict =>
      'This changed elsewhere. Refresh and try again.';

  @override
  String get error_kind_validation => 'Some of the details are not valid.';

  @override
  String get error_kind_precondition => 'Finish the earlier step first.';

  @override
  String get error_kind_server =>
      'Something went wrong on our side. Try again shortly.';

  @override
  String get error_kind_unknown => 'Something went wrong. Try again.';

  @override
  String get error_auth_required => 'Sign in to continue.';

  @override
  String get error_entitlement_required =>
      'This content is not included in your access.';

  @override
  String get error_release_not_available =>
      'This content is no longer published.';

  @override
  String get error_enrollment_not_found => 'That enrollment no longer exists.';

  @override
  String get error_program_day_not_found =>
      'That training day is not part of your program.';

  @override
  String get error_session_not_found => 'That workout was not found.';

  @override
  String get error_enrollment_active_exists =>
      'You are already enrolled in a program. Leave it before starting another.';

  @override
  String get error_enrollment_not_active =>
      'That enrollment is no longer active.';

  @override
  String get error_session_active_exists =>
      'A workout is already running. Resume it or end it first.';

  @override
  String get error_session_not_active => 'That workout is no longer running.';

  @override
  String get error_set_slot_conflict => 'That set was already recorded.';

  @override
  String get error_idempotency_payload_mismatch =>
      'This request does not match the one already sent.';

  @override
  String get error_onboarding_incomplete =>
      'Finish setting up your profile first.';

  @override
  String get error_consents_missing =>
      'Accept the required documents to continue.';

  @override
  String get error_payload_too_large => 'Too much data was sent at once.';

  @override
  String get error_invalid_argument => 'A required value was missing.';

  @override
  String get error_timestamp_out_of_range =>
      'That time is outside the allowed range.';

  @override
  String get error_session_duration_invalid =>
      'The workout duration is not valid.';

  @override
  String get error_substitution_invalid =>
      'That exercise cannot replace the prescribed one.';

  @override
  String get error_set_log_invalid => 'One of the recorded sets is not valid.';

  @override
  String get error_consent_version_not_current =>
      'These documents were updated. Reload and accept the current version.';

  @override
  String get error_profile_timezone_invalid =>
      'That time zone is not recognised.';

  @override
  String get error_profile_invalid => 'Some profile details are not valid.';

  @override
  String get programUpdatedTitle => 'Program updated';

  @override
  String get programUpdatedBody =>
      'A newer version of this program was published. Your current plan continues unchanged and your progress is kept.';

  @override
  String playerStartRefusedNotice(String message) {
    return 'This workout cannot be recorded: $message';
  }

  @override
  String get summaryClosedElsewhere =>
      'This workout was closed from another device or session. The server\'s record is shown.';

  @override
  String get authResetRequestedTitle => 'Check your email';

  @override
  String get settingsRowLanguage => 'Language';

  @override
  String get settingsRowTheme => 'Dark mode';

  @override
  String get settingsRowSounds => 'Sounds';

  @override
  String get settingsRowPrivacyTerms => 'Privacy & terms';

  @override
  String get settingsRowAbout => 'About AZM';

  @override
  String get settingsRowWeeklyGoal => 'Weekly goal';

  @override
  String get settingsRowAccount => 'Account';

  @override
  String get settingsAccountCardTitle => 'Your account';

  @override
  String get settingsNoDisplayName => 'No display name yet';

  @override
  String get settingsAboutVersionRow => 'Version';

  @override
  String get settingsAboutVersionValue => '0.1';

  @override
  String get settingsAboutSupportRow => 'Contact and support';

  @override
  String get settingsAboutSupportValue => 'support@azm.app';

  @override
  String get settingsAboutLicensesRow => 'Licenses';

  @override
  String get settingsAboutWebsiteRow => 'Website';

  @override
  String get settingsAboutWebsiteComingSoon => 'Added before launch';

  @override
  String get settingsAccountSignedInBadge => 'You\'re signed in';

  @override
  String get settingsAccountDeleteRowTitle => 'Manage data and delete account';

  @override
  String get settingsAccountDeleteRowSubtitle =>
      'Delete your account and all of its data';

  @override
  String get settingsWeeklyGoalHint =>
      'Choose how many days you want to train each week. You can change this later.';

  @override
  String get actionSaveGoal => 'Save goal';

  @override
  String get homeSuggestedProgramTitle => 'Suggested program';

  @override
  String get programSuitsYou => 'Suits you';

  @override
  String get actionViewProgram => 'View program';

  @override
  String get actionChooseNextProgram => 'Choose your next program';

  @override
  String get homeChallengeDetails => 'Details';

  @override
  String get welcomeTitle => 'Before you start';

  @override
  String get welcomeHeadline => 'Your first workout, no account needed';

  @override
  String get welcomeIntro =>
      'Confirm the four points below to train as a guest. You can save your progress with Google or email afterwards.';

  @override
  String get welcomeConsentsTitle => 'Please confirm each one';

  @override
  String get welcomeGuestNote =>
      'As a guest, your training data is kept on AZM\'s servers under an anonymous ID and deleted after 30 days without use. Saving your progress with Google or an email keeps it. Google is optional. Details are in the privacy policy.';

  @override
  String get welcomeStart => 'Start training';

  @override
  String get welcomeStartHint => 'Tick all four to continue.';

  @override
  String get welcomeHaveAccount => 'I already have an account';

  @override
  String get welcomeOfflineMessage =>
      'You\'re offline. Connect to the internet to start; nothing has been saved yet.';

  @override
  String get authActionContinueWithGoogle => 'Continue with Google';

  @override
  String get authLinkStartAsGuest => 'New to AZM? Start without an account';

  @override
  String get authErrorIdentityAlreadyExists =>
      'This Google account already belongs to another AZM account.';

  @override
  String get authErrorGoogleUnavailable =>
      'Google sign-in isn\'t available right now.';

  @override
  String get authErrorGoogleCancelled => 'Google sign-in was cancelled.';

  @override
  String get onboardingGuestIntro =>
      'Three quick questions so we can suggest a programme. We picked a gentle start; change anything you like.';

  @override
  String get saveProgressTitle => 'Save your progress';

  @override
  String get saveProgressBody =>
      'You\'re training as a guest. Link Google or an email so your history stays yours on any phone.';

  @override
  String get saveProgressGuestRetention =>
      'Guest data is deleted after 30 days without use.';

  @override
  String get saveProgressOrEmail => 'or use your email';

  @override
  String get saveProgressWithEmail => 'Save with email';

  @override
  String get saveProgressNotNow => 'Not now';

  @override
  String get saveProgressEmailSentTitle => 'Check your inbox';

  @override
  String saveProgressEmailSentBody(String email) {
    return 'We sent a link to $email. Open it on this phone to finish saving your progress, then set a password in Settings → Account.';
  }

  @override
  String get saveProgressSavedTitle => 'Progress saved';

  @override
  String get saveProgressSavedBody =>
      'Your history is now linked to your account. Nothing was lost.';

  @override
  String get saveProgressConflictTitle => 'This account already exists';

  @override
  String get saveProgressConflictBody =>
      'That email or Google account already belongs to an AZM account. Accounts can\'t be merged: if you sign in to it, the progress you made on this phone as a guest will not move with you.';

  @override
  String get saveProgressConflictWorkoutRunning =>
      'Finish or end your current workout first.';

  @override
  String get saveProgressConflictSignIn => 'Sign in to that account';

  @override
  String get saveProgressConflictKeepGuest => 'Keep training as a guest';

  @override
  String get settingsAccountGuestBadge => 'You\'re training as a guest';

  @override
  String get settingsAccountSetPassword => 'Set a password';

  @override
  String get settingsAccountSavePassword => 'Save password';

  @override
  String get settingsAccountPasswordSaved => 'Password saved.';

  @override
  String onboardingStepProgress(int current, int total) {
    return 'Question $current of $total';
  }

  @override
  String get actionNext => 'Next';

  @override
  String get actionBack => 'Back';

  @override
  String get actionEdit => 'Edit';

  @override
  String get onboardingPlanReadyTitle => 'Your plan is ready';

  @override
  String get onboardingPlanReadySubtitle =>
      'Here\'s what we\'ll start you on. You can change anything in Settings later.';

  @override
  String onboardingPlanReadyGoalRow(String value) {
    return 'Goal: $value';
  }

  @override
  String onboardingPlanReadyLevelRow(String value) {
    return 'Level: $value';
  }

  @override
  String onboardingPlanReadyEquipmentRow(String value) {
    return 'Equipment: $value';
  }

  @override
  String onboardingPlanReadyDaysRow(String value) {
    return 'Training days: $value';
  }

  @override
  String onboardingPlanReadyDurationRow(String value) {
    return 'Session length: $value';
  }

  @override
  String get onboardingPlanReadyNoEquipment => 'Bodyweight only';

  @override
  String get onboardingGoalsEmptyTitle => 'No goals to choose from';

  @override
  String get onboardingGoalsEmptyMessage =>
      'We couldn\'t load any goals. Check your connection and try again.';

  @override
  String get onboardingEquipmentEmptyMessage =>
      'No equipment options to show. Most exercises use just your bodyweight, so you can continue.';

  @override
  String get paywallTitle => 'Train without limits with Premium';

  @override
  String get paywallSubtitle => 'Every programme, now and as new ones arrive.';

  @override
  String get paywallBenefitPrograms =>
      'All Premium programmes, including dumbbell strength and advanced conditioning';

  @override
  String get paywallBenefitNew => 'New programmes as they are released';

  @override
  String get paywallBenefitFreeStays =>
      'The exercise library, the free programmes and your history stay free';

  @override
  String get paywallClose => 'Close';

  @override
  String get paywallPlanAnnual => 'Annual';

  @override
  String get paywallPlanMonthly => 'Monthly';

  @override
  String paywallAnnualTrialTerms(int days, String price) {
    return '$days-day free trial, then $price a year. Renews every year until you cancel.';
  }

  @override
  String paywallAnnualTerms(String price) {
    return '$price a year. Renews every year until you cancel.';
  }

  @override
  String paywallMonthlyTerms(String price) {
    return '$price a month. Renews every month until you cancel.';
  }

  @override
  String get paywallRenewalTerms =>
      'Payment is charged to your Google Play account. The subscription renews automatically unless you cancel at least 24 hours before the period ends. Cancel any time in Google Play.';

  @override
  String get paywallPlansError =>
      'We couldn\'t load the plans from the store. Check your connection and try again.';

  @override
  String get paywallPlansEmpty => 'No plans are available right now.';

  @override
  String get paywallPurchase => 'Subscribe';

  @override
  String get paywallComingSoon => 'Coming soon';

  @override
  String get paywallComingSoonBody =>
      'Subscriptions open soon. Nothing is charged today.';

  @override
  String get paywallRestore => 'Restore purchases';

  @override
  String get paywallRestoreDone => 'Your purchases were restored.';

  @override
  String get paywallRestoreNone => 'No purchases to restore for this account.';

  @override
  String get paywallRestoreUnavailable =>
      'Restoring purchases isn\'t available right now. Try again later.';

  @override
  String get paywallGuestTitle => 'Save your progress first';

  @override
  String get paywallGuestBody =>
      'A subscription belongs to an account. Save your progress so Premium stays yours on any device.';

  @override
  String get paywallGuestAction => 'Save progress';

  @override
  String get paywallFoundersTitle => 'Founders\' membership';

  @override
  String paywallFoundersBody(String date) {
    return 'You have Premium until $date.';
  }

  @override
  String paywallFoundersEndingBody(int days, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Your founders\' membership ends in $days days, on $date.',
      one: 'Your founders\' membership ends in 1 day, on $date.',
      zero: 'Your founders\' membership ends today ($date).',
    );
    return '$_temp0 After that, the free programmes stay yours.';
  }

  @override
  String get paywallPremiumBadge => 'Premium';

  @override
  String get paywallLockedBody =>
      'This programme is part of Premium. You can browse it; enrolling needs Premium.';

  @override
  String get paywallUnlockAction => 'Unlock with Premium';

  @override
  String get freeWorkoutDiscoverTitle => 'Ready workouts';

  @override
  String get freeWorkoutDiscoverSubtitle =>
      'Pick a body area and level and train without a programme';

  @override
  String get freeWorkoutListTitle => 'Ready workouts';

  @override
  String get freeWorkoutFocusLabel => 'Body area';

  @override
  String get freeWorkoutLevelLabel => 'Level';

  @override
  String get freeWorkoutFocusFullBody => 'Full body';

  @override
  String get freeWorkoutFocusUpperBody => 'Upper body';

  @override
  String get freeWorkoutFocusLowerBody => 'Lower body';

  @override
  String get freeWorkoutFocusCore => 'Core';

  @override
  String get freeWorkoutFocusConditioning => 'Conditioning';

  @override
  String freeWorkoutRowMeta(int minutes, String level) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min',
      one: '1 min',
    );
    return '$_temp0 · $level';
  }

  @override
  String get freeWorkoutPremium => 'Premium';

  @override
  String freeWorkoutLockedLabel(String title) {
    return '$title, Premium, locked';
  }

  @override
  String get freeWorkoutEmptyCellTitle => 'No workout at this level yet';

  @override
  String get freeWorkoutEmptyCellMessage =>
      'Try another level for this body area.';

  @override
  String freeWorkoutEmptyCellAction(String level) {
    return 'Show $level';
  }

  @override
  String get freeWorkoutOfflineTitle => 'You\'re offline';

  @override
  String get freeWorkoutOfflineMessage =>
      'Connect to the internet to see the ready workouts.';

  @override
  String get freeWorkoutErrorTitle => 'Couldn\'t load the workouts';

  @override
  String get freeWorkoutHistoryChip => 'Free workout';

  @override
  String get freeWorkoutNotFound => 'This workout is no longer available.';

  @override
  String get reminderNotificationTitle => 'Your workout time';

  @override
  String get reminderNotificationBody =>
      'Today\'s session is ready — a few minutes is enough.';

  @override
  String get reminderSnoozeAction => 'Remind me in 30 min';

  @override
  String get reminderChannelName => 'Workout reminders';

  @override
  String get reminderChannelDescription =>
      'Reminders at the workout times you chose.';

  @override
  String get reminderSettingsRow => 'Workout reminders';

  @override
  String get reminderSettingsValueOn => 'On';

  @override
  String get reminderSettingsValueOff => 'Off';

  @override
  String get reminderSettingsValueSilenced => 'Notifications off';

  @override
  String get reminderEmptyTitle => 'No reminders yet';

  @override
  String get reminderEmptyBody =>
      'A reminder at the time and on the days that suit your training. It arrives around that time and turns off with one tap.';

  @override
  String get reminderAddAction => 'Add a reminder';

  @override
  String get reminderLimitReached => 'Up to five reminders can be kept.';

  @override
  String reminderNextLabel(String when) {
    return 'Next: $when';
  }

  @override
  String get reminderNotScheduled => 'Not scheduled';

  @override
  String get reminderEveryDay => 'Every day';

  @override
  String get reminderListSeparator => ', ';

  @override
  String get reminderDeleteAction => 'Delete reminder';

  @override
  String reminderSwitchSemantics(String time) {
    return 'Reminder at $time';
  }

  @override
  String get reminderLoadErrorTitle => 'Reminders couldn\'t be loaded';

  @override
  String get reminderLoadErrorBody => 'Nothing was changed. Try again.';

  @override
  String get reminderUnreadableNotice =>
      'Saved reminders couldn\'t be read, so none are scheduled. Adding a reminder replaces them.';

  @override
  String get reminderAroundNote =>
      'Reminders arrive around the chosen time, not to the minute.';

  @override
  String get reminderOemHelp =>
      'Some phones stop apps in the background, which can delay or block reminders. The phone\'s battery settings control this.';

  @override
  String get reminderDeniedTitle => 'Notifications are off';

  @override
  String get reminderDeniedBody =>
      'Your reminders are saved but silent. Notifications can be turned on in the phone\'s settings.';

  @override
  String get reminderOpenSettingsAction => 'Open notification settings';

  @override
  String get reminderExplainTitle => 'A reminder from AZM at the right time';

  @override
  String get reminderExplainBody =>
      'One reminder at the time you pick, nothing more, and never a promotion.';

  @override
  String get reminderExplainPointTitle => 'Only at the times you choose';

  @override
  String get reminderExplainPointBody =>
      'No random notifications and no offers.';

  @override
  String get reminderExplainPreviewLabel => 'Preview of a reminder';

  @override
  String get reminderExplainEnable => 'Turn on reminders';

  @override
  String get reminderExplainNotNow => 'Not now';

  @override
  String get reminderPermissionErrorTitle => 'Couldn\'t ask for permission';

  @override
  String get reminderPermissionErrorBody => 'Nothing was saved. Try again.';

  @override
  String get reminderEditorNewTitle => 'New reminder';

  @override
  String get reminderEditorEditTitle => 'Edit reminder';

  @override
  String get reminderEditorDays => 'Training days';

  @override
  String get reminderEditorTime => 'Reminder time';

  @override
  String get reminderEditorTimeHint =>
      'A time that fits around prayer times works best.';

  @override
  String reminderEditorChangeTime(String time) {
    return 'Change reminder time, now $time';
  }

  @override
  String get reminderEditorSave => 'Save reminder';

  @override
  String get reminderEditorNoDays => 'Choose at least one day.';

  @override
  String reminderEditorDayFull(String day) {
    return '$day already has three reminders.';
  }

  @override
  String get reminderSaveError => 'Couldn\'t save. Try again.';

  @override
  String reminderWeekdaySelected(String day) {
    return '$day, selected';
  }

  @override
  String reminderWeekdayNotSelected(String day) {
    return '$day, not selected';
  }

  @override
  String get paywallOfferWorkoutTitle => 'Three workouts done';

  @override
  String get paywallOfferWorkoutBody =>
      'You\'re building a real habit. When you want more, Premium adds more programmes.';

  @override
  String get paywallOfferWelcomeTitle => 'Welcome back';

  @override
  String get paywallOfferWelcomeBody =>
      'Your free programmes are ready. When you want more, Premium adds more programmes.';

  @override
  String get paywallOfferSeePlans => 'See Premium plans';

  @override
  String get paywallOfferNotNow => 'Not now';

  @override
  String get paywallOfferPlayerLocked =>
      'This workout is part of Premium, so it can\'t be saved without it. See the plans, or discard it.';

  @override
  String get freeWorkoutPlayerMoreWorkouts => 'More workouts';

  @override
  String freeWorkoutPlayerHomeResumeBody(String title) {
    return 'Pick up $title where you stopped.';
  }

  @override
  String get reminderOfferTitle => 'A reminder for your next workout';

  @override
  String get reminderOfferBody =>
      'Choose the days and a time, and AZM will remind you. You can change it any time in Settings.';

  @override
  String get reminderOfferPickTime => 'Pick a time';

  @override
  String get reminderOfferNotNow => 'Not now';

  @override
  String coreFixExerciseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises',
      one: '1 exercise',
    );
    return '$_temp0';
  }

  @override
  String get coreFixWorkoutsWithExercise => 'Workouts with this exercise';

  @override
  String get coreFixWorkoutsWithExerciseEmpty =>
      'No workout includes this exercise yet.';

  @override
  String get coreFixWorkoutsWithExerciseError =>
      'The workouts could not be loaded.';

  @override
  String get coreFixWorkoutInYourProgram => 'In your program';

  @override
  String get coreFixWorkoutInProgram => 'In a program';

  @override
  String get coreFixWorkoutFree => 'Ready-made workout';

  @override
  String coreFixWorkoutMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min',
      one: '1 min',
    );
    return '$_temp0';
  }

  @override
  String get feedbackFeelTitle => 'How did that feel?';

  @override
  String get feedbackFeelTooEasy => 'Too easy';

  @override
  String get feedbackFeelJustRight => 'Just right';

  @override
  String get feedbackFeelTooHard => 'Too hard';

  @override
  String get feedbackSkip => 'Skip';

  @override
  String get feedbackFeelThanks =>
      'Thanks — we\'ll use this to suggest what fits you.';

  @override
  String get feedbackQuitTitle => 'Why are you stopping?';

  @override
  String get feedbackQuitSubtitle => 'Optional — it helps us improve your plan';

  @override
  String get feedbackQuitJustLooking => 'Just looking around';

  @override
  String get feedbackQuitTooHard => 'It\'s too hard';

  @override
  String get feedbackQuitDontKnowHow => 'I don\'t know how to do the exercises';

  @override
  String get feedbackQuitNoTime => 'No time right now';

  @override
  String get feedbackQuitPain => 'I felt pain or discomfort';

  @override
  String get feedbackQuitOther => 'Something else';

  @override
  String get feedbackPainSafety =>
      'Stop exercising now. If the pain is severe or doesn\'t go away, see a doctor or physiotherapist.';

  @override
  String get feedbackDontKnowHowHint =>
      'Next time, tap the book icon next to the exercise name to see how it\'s done.';

  @override
  String get feedbackSuggestHarder =>
      'Your last two workouts felt too easy. Make the plan a little harder?';

  @override
  String get feedbackSuggestEasier =>
      'Your last two workouts felt too hard. Make the plan a little easier?';

  @override
  String get feedbackSuggestPreview => 'Preview change';

  @override
  String get feedbackSuggestNotNow => 'Not now';

  @override
  String get feedbackLevelAppliesNext => 'Applies from your next workout';

  @override
  String substitutionInsteadOf(String exercise) {
    return 'Instead of $exercise';
  }

  @override
  String get error_feedback_invalid =>
      'Your answer could not be saved for this workout.';

  @override
  String get error_adjustment_invalid =>
      'That plan change is not possible right now.';

  @override
  String get error_adjustment_unavailable =>
      'Adjusting the plan is not available yet.';

  @override
  String get adjustPlanTitle => 'Adjust plan difficulty';

  @override
  String adjustPlanCurrent(String level) {
    return 'Current: $level';
  }

  @override
  String get adjustLevelMuchEasier => 'Much easier';

  @override
  String get adjustLevelLittleEasier => 'A little easier';

  @override
  String get adjustLevelAsDesigned => 'As designed';

  @override
  String get adjustLevelLittleHarder => 'A little harder';

  @override
  String get adjustLevelMuchHarder => 'Much harder';

  @override
  String get adjustBackToOriginal => 'Back to the original plan';

  @override
  String get adjustLimitReached => 'This is the largest change available';

  @override
  String adjustPreviewTitle(String level) {
    return 'Preview: $level';
  }

  @override
  String get adjustColumnExercise => 'Exercise';

  @override
  String get adjustColumnNow => 'Now';

  @override
  String get adjustColumnAfter => 'After';

  @override
  String adjustTargetSets(String target, String sets) {
    return '$target × $sets';
  }

  @override
  String adjustRowSemantics(String exercise, String now, String after) {
    return '$exercise, now $now, after $after';
  }

  @override
  String adjustWorkoutDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get adjustNoteWarmup => 'Warm-up and cool-down stay the same.';

  @override
  String get adjustNoteCompleted => 'Workouts you\'ve completed don\'t change.';

  @override
  String adjustAppliesToDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Applies to your $count remaining training days',
      one: 'Applies to your 1 remaining training day',
    );
    return '$_temp0';
  }

  @override
  String get adjustNothingRemaining => 'No remaining workouts to change.';

  @override
  String get adjustApply => 'Apply';

  @override
  String get adjustCancel => 'Cancel';

  @override
  String get adjustOffline => 'Connect to the internet to change your plan';

  @override
  String get adjustUpdated => 'Your plan was updated';

  @override
  String get adjustUndo => 'Undo';

  @override
  String get adjustUndoLast => 'Undo last change';

  @override
  String adjustedLabel(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'muchEasier': 'Adjusted: much easier',
      'littleEasier': 'Adjusted: a little easier',
      'littleHarder': 'Adjusted: a little harder',
      'muchHarder': 'Adjusted: much harder',
      'other': 'Adjusted',
    });
    return '$_temp0';
  }

  @override
  String get accountDeletionTitle => 'Delete account';

  @override
  String get accountDeletionWarningTitle => 'Permanent deletion';

  @override
  String get accountDeletionWarningBody =>
      'Your account and all of its data will be deleted from our servers and from this device. This cannot be undone.';

  @override
  String get accountDeletionScopeTitle => 'What is deleted';

  @override
  String get accountDeletionScopeBody =>
      'Your profile, goals and consents; your programmes and plan changes; every workout, set and answer you logged; any membership; and the reminders and settings saved on this device.';

  @override
  String get accountDeletionConfirm =>
      'I understand that my account and its data will be deleted permanently.';

  @override
  String get accountDeletionAction => 'Delete my account';

  @override
  String get accountDeletionChecking => 'Checking your connection…';

  @override
  String get accountDeletionOfflineTitle => 'Connect to delete';

  @override
  String get accountDeletionOfflineBody =>
      'Deleting your account needs an internet connection. Connect, then try again. Nothing has been deleted.';

  @override
  String get accountDeletionDeleting => 'Deleting your account…';

  @override
  String get accountDeletionFailedTitle => 'Your account was not deleted';

  @override
  String get accountDeletionDoneTitle => 'Your account was deleted';

  @override
  String get accountDeletionDoneBody =>
      'Everything we held about you is gone from our servers and from this device.';

  @override
  String accountDeletionHelp(String supportEmail) {
    return 'Need help? Email $supportEmail.';
  }

  @override
  String get ux1PaywallWorkoutSubtitle =>
      'This workout is part of Premium, along with every other Premium workout and programme.';

  @override
  String get ux1PaywallWorkoutBenefitPremium =>
      'All Premium workouts and programmes, including dumbbell and kettlebell training';

  @override
  String get ux1PaywallWorkoutBenefitNew =>
      'New workouts and programmes as they are released';

  @override
  String get ux1PaywallWorkoutBenefitFreeStays =>
      'The exercise library, the free workouts and programmes and your history stay free';

  @override
  String get ux1HomeTryFreeWorkout => 'Or try a free workout';

  @override
  String get fb2cEasierPlanOffer => 'Make the plan easier?';

  @override
  String get fb2cEasierPlanBody =>
      'You\'ll see the change before it applies, from your next workout.';

  @override
  String get fb2cPainEndAndPreview => 'End and preview an easier plan';

  @override
  String get sec1AgeRefusedBack => 'Back to the age question';

  @override
  String get ux2OfflineTitle => 'You\'re offline';

  @override
  String ux2AdjustStackedNow(String value) {
    return 'Now: $value';
  }

  @override
  String ux2AdjustStackedAfter(String value) {
    return 'After: $value';
  }

  @override
  String get ux2PainPreviewEasier => 'Preview an easier plan';

  @override
  String get ux2Busy => 'Please wait';

  @override
  String ux2FreeWorkoutRowSemantics(String title, String meta) {
    return '$title, $meta';
  }

  @override
  String get ux2FreeWorkoutsEmpty =>
      'No free workouts are available right now.';

  @override
  String ux2AccountDeletionFailed(String message) {
    return 'Your account was not deleted. $message';
  }

  @override
  String ux2ReminderNextWhen(String date, String time) {
    return '$date $time';
  }

  @override
  String ux2ReminderSwitchFor(String time, String days) {
    return 'Reminder at $time, $days';
  }

  @override
  String ux2ReminderDeleteFor(String time, String days) {
    return 'Delete the reminder at $time, $days';
  }

  @override
  String ux2PlayerActiveTimeValue(String clock) {
    return 'Active time $clock';
  }

  @override
  String get error_consent_state_invalid =>
      'This consent can\'t be changed that way right now. Refresh and try again.';

  @override
  String get error_rate_limited =>
      'You\'ve done this too many times today. Try again later.';

  @override
  String get privacyTitle => 'Privacy & your data';

  @override
  String get privacySectionDocuments => 'Documents';

  @override
  String get privacySectionData => 'Your data';

  @override
  String get privacySectionConsents => 'Your consents';

  @override
  String privacyStatusAccepted(String date) {
    return 'Accepted $date';
  }

  @override
  String privacyStatusWithdrawn(String date) {
    return 'Withdrawn $date';
  }

  @override
  String get privacyStatusNotAccepted => 'Not accepted';

  @override
  String get privacyStatusLoading => 'Loading';

  @override
  String get privacyStatusLoadFailed => 'Couldn\'t load';

  @override
  String get privacyLoadFailedNote =>
      'Your consent statuses couldn\'t be loaded.';

  @override
  String get privacyOfflineNote =>
      'You\'re offline. Statuses may be out of date, and changes need a connection.';

  @override
  String get privacyExportRow => 'Download my data';

  @override
  String get privacyExportHint =>
      'A copy of everything AZM\'s server holds about you';

  @override
  String get privacyExportOffline =>
      'Connect to the internet to download your data';

  @override
  String get privacyResetRow => 'Delete my training history';

  @override
  String get privacyResetHint => 'Workouts, programs and body measurements';

  @override
  String get privacyResetOffline =>
      'Connect to the internet to delete your training history';

  @override
  String get privacyStopRecordingRow => 'Stop recording my training';

  @override
  String get privacyResumeRecordingRow => 'Resume recording';

  @override
  String get privacyRecordingOnHint =>
      'Your workouts and feedback are being recorded.';

  @override
  String get privacyRecordingOffHint =>
      'Recording is stopped. Workouts can\'t be started until you resume.';

  @override
  String get privacyConsentOffline => 'Connect to the internet to change this';

  @override
  String get privacyWithdrawOthersRow =>
      'Withdraw the terms, privacy notice or age confirmation';

  @override
  String get privacyWithdrawOthersHint => 'This means deleting your account';

  @override
  String get privacyWithdrawOthersTitle =>
      'Withdraw the terms, privacy notice or age confirmation';

  @override
  String get privacyWithdrawOthersBody =>
      'AZM can\'t keep an account without these. Withdrawing any of them means deleting your account and all its data. If you are under 18, please delete your account.';

  @override
  String get privacyWithdrawMeansDeletion =>
      'Withdrawing this means deleting your account and all its data.';

  @override
  String get privacyGoToDeleteAccount => 'Go to delete account';

  @override
  String get privacyWithdrawTitle => 'Stop recording your training?';

  @override
  String get privacyWithdrawStops =>
      'AZM stops recording workouts, feedback and body measurements. You can\'t start a workout or a program until you resume recording.';

  @override
  String get privacyWithdrawDestroys =>
      'Your training history, programs and body measurements are deleted from AZM\'s server and this device. This can\'t be undone.';

  @override
  String get privacyWithdrawKeeps =>
      'Your account, profile, preferences, reminders and Premium access stay.';

  @override
  String get privacyExportFirst => 'Download my data first';

  @override
  String get privacyWithdrawConfirm =>
      'I understand my training history will be deleted';

  @override
  String get privacyWithdrawAction => 'Stop recording and delete';

  @override
  String get privacyWithdrawDoneTitle => 'Recording stopped';

  @override
  String get privacyWithdrawDoneBody =>
      'Recording stopped. Your training history was deleted.';

  @override
  String get privacyRenewTitle => 'Resume recording your training';

  @override
  String get privacyRenewBody =>
      'Accepting the health notice again lets AZM record your workouts, feedback and body measurements.';

  @override
  String get privacyRenewConfirm =>
      'I have read the health notice and agree to AZM recording my training';

  @override
  String get privacyRenewAction => 'Accept and continue';

  @override
  String get privacyRenewDoneTitle => 'Recording resumed';

  @override
  String get privacyRenewDoneBody =>
      'You can start workouts and programs again.';

  @override
  String get privacyResetTitle => 'Delete your training history?';

  @override
  String get privacyResetBody =>
      'Every workout, program and body measurement is deleted from AZM\'s server and this device. This can\'t be undone.';

  @override
  String get privacyResetKeeps =>
      'Your account, profile, consents, reminders and Premium access stay.';

  @override
  String get privacyResetConfirm => 'I understand this can\'t be undone';

  @override
  String get privacyResetAction => 'Delete training history';

  @override
  String get privacyResetDoneTitle => 'History deleted';

  @override
  String get privacyResetDoneBody => 'Your training history was deleted.';

  @override
  String get privacyConnectToContinue =>
      'Connect to the internet to continue. Nothing has changed.';

  @override
  String get privacyConnectAction => 'Connect to continue';

  @override
  String get privacyWorking => 'Working';

  @override
  String privacyRateLimited(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'You\'ve changed this too often today. Try again in $hours hours.',
      one: 'You\'ve changed this too often today. Try again in 1 hour.',
    );
    return '$_temp0';
  }

  @override
  String privacyChangeRateLimited(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other:
          'You\'ve changed your consent too often today. Try again in $hours hours.',
      one: 'You\'ve changed your consent too often today. Try again in 1 hour.',
    );
    return '$_temp0';
  }

  @override
  String get privacyStateChanged =>
      'This changed on another device. The status is now up to date.';

  @override
  String privacyActionFailed(String message) {
    return 'That didn\'t work. $message';
  }

  @override
  String get privacyRecordingPausedError =>
      'Recording your training is stopped because the health notice was withdrawn. Resume it in Profile → Privacy & your data.';

  @override
  String get privacyExportTitle => 'Download your data';

  @override
  String get privacyExportIncluded =>
      'Included: your account, profile, preferences, consents, programs, workouts with their sets and feedback, body measurements and Premium access.';

  @override
  String get privacyExportExcluded =>
      'Not included: passwords and sign-in tokens, and AZM\'s own exercise content.';

  @override
  String get privacyExportFiles =>
      'You get two files: a complete copy (JSON) and a readable summary (HTML). Nothing is emailed or uploaded; you choose where to save them.';

  @override
  String get privacyExportWarning =>
      'Anyone you share these files with can read them.';

  @override
  String get privacyExportAction => 'Prepare my file';

  @override
  String get privacyExportPreparing => 'Preparing your file…';

  @override
  String get privacyExportSharing => 'Opening the share sheet…';

  @override
  String get privacyExportReadyTitle => 'Your file is ready';

  @override
  String get privacyExportReadyBody =>
      'Share it to save it where you choose. It is removed from this device when you tap Done.';

  @override
  String get privacyExportShareAgain => 'Share';

  @override
  String get privacyExportSharedTitle => 'Data shared';

  @override
  String get privacyExportSharedBody =>
      'Your data was shared. The files were removed from this device.';

  @override
  String privacyExportRateLimited(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'You can download your data again in $hours hours.',
      one: 'You can download your data again in 1 hour.',
    );
    return '$_temp0';
  }

  @override
  String privacyExportTooLarge(String email) {
    return 'Your data is too large to download in the app. Email $email and we\'ll send you a copy within 30 days.';
  }

  @override
  String get privacyExportTimedOut =>
      'Preparing your file took too long. Nothing was lost; try again.';

  @override
  String privacyExportFailed(String message) {
    return 'Your file couldn\'t be prepared. $message';
  }

  @override
  String privacyExportSupport(String email) {
    return 'If this keeps happening, email $email.';
  }

  @override
  String get privacySummaryTitle => 'Your AZM data';

  @override
  String get privacySummaryIntro =>
      'A readable summary of the data AZM\'s server holds about you. The JSON file shared with it is the complete copy.';

  @override
  String privacySummaryGeneratedAt(String date) {
    return 'Created $date';
  }

  @override
  String get privacySummaryNone => 'None';

  @override
  String get privacySummaryCounts => 'What the file contains';

  @override
  String get privacySummaryCountWorkouts => 'Workouts';

  @override
  String get privacySummaryCountPrograms => 'Programs';

  @override
  String get privacySummaryCountConsents => 'Consents';

  @override
  String get privacySummaryCountMeasurements => 'Body measurements';

  @override
  String get privacySummaryCountEntitlements => 'Premium access records';

  @override
  String get privacySummaryAccount => 'Account';

  @override
  String get privacySummaryEmail => 'Email';

  @override
  String get privacySummaryGuestAccount => 'Guest account (no email)';

  @override
  String get privacySummaryAccountCreated => 'Created';

  @override
  String get privacySummaryProfile => 'Profile';

  @override
  String get privacySummaryDisplayName => 'Name';

  @override
  String get privacySummaryLanguage => 'Language';

  @override
  String get privacySummaryTimezone => 'Time zone';

  @override
  String get privacySummaryTrainingDays => 'Training days per week';

  @override
  String get privacySummaryConsents => 'Consents';

  @override
  String get privacySummaryDocument => 'Document';

  @override
  String get privacySummaryState => 'Status';

  @override
  String get privacySummaryWorkouts => 'Workout history';

  @override
  String get privacySummaryDate => 'Date';

  @override
  String get privacySummaryWorkout => 'Workout';

  @override
  String get privacySummaryActiveMinutes => 'Active minutes';

  @override
  String get privacySummaryStatusCompleted => 'Completed';

  @override
  String get privacySummaryStatusAbandoned => 'Ended early';

  @override
  String get privacySummaryStatusActive => 'In progress';

  @override
  String get privacySummaryDevice => 'On this device only';

  @override
  String get privacySummaryDeviceNote =>
      'Kept on your phone, not on AZM\'s server, and not in the JSON file.';

  @override
  String privacySummaryDeviceReminders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workout reminders',
      one: '1 workout reminder',
      zero: 'No workout reminders',
    );
    return '$_temp0';
  }

  @override
  String get privacySummaryFooter =>
      'Anyone you share this file with can read it.';

  @override
  String exportPagePreparingSessions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Preparing your file… $count workouts so far',
      one: 'Preparing your file… 1 workout so far',
    );
    return '$_temp0';
  }

  @override
  String get exportPageRetrying =>
      'Part of your file is taking longer than usual. Trying that part again…';

  @override
  String get rp2PlanGo => 'Go';

  @override
  String get rp2PlanMenu => 'More options';

  @override
  String rp2PlanDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '1 day left',
      zero: 'No days left',
    );
    return '$_temp0';
  }

  @override
  String rp2PlanPercent(int percent) {
    return '$percent%';
  }

  @override
  String rp2PlanProgressSemantics(int percent) {
    return 'Plan $percent% done';
  }

  @override
  String planCurrentWeekSlot(int day, int total) {
    return 'Current day $day of $total in this week';
  }

  @override
  String rp2PlanTrophyEarned(int week) {
    return 'Week $week trophy, earned';
  }

  @override
  String rp2PlanTrophyLocked(int week) {
    return 'Week $week trophy, not earned yet';
  }

  @override
  String rp2PlanRestDay(int day) {
    return 'Day $day, rest day';
  }

  @override
  String get rp2PlanDayLockedState => 'Locked';

  @override
  String get rp2PlanDayLockedHint => 'Finish the days before this one first';

  @override
  String get rp2AdjustTellCoach => 'Tell your coach…';

  @override
  String get rp2AdjustQuestion => 'How do you want to adjust your plan?';

  @override
  String get rp2AdjustDone => 'Done';

  @override
  String get rp2AdjustWorkingTitle => 'Your coach is working on it…';

  @override
  String get rp2AdjustWorkingBody => 'Rescheduling your remaining workouts…';

  @override
  String get rp2AdjustWait => 'Wait a moment…';

  @override
  String get rp2AdjustPreviewLabel => 'Preview · ';

  @override
  String rp2AdjustPreviewOf(String title) {
    return 'Preview · $title';
  }

  @override
  String get rp2AdjustBefore => 'Before';

  @override
  String get rp2AdjustAfter => 'After';

  @override
  String get rp2AdjustKeepPrevious => 'No, keep my current plan';

  @override
  String get rp2HomeEditGoal => 'Edit weekly goal';

  @override
  String get rp2HomeDayPast => 'Past';

  @override
  String get rp2HomeCoachDoneToday =>
      'You\'re doing great! Don\'t forget to come back tomorrow.';

  @override
  String get rp2HomeCoachGoalMet =>
      'You reached this week\'s goal. Keep it up!';

  @override
  String get rp2HomeLevelEmpty => 'No workouts at this level yet.';

  @override
  String rp2HomeWorkoutMeta(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes min',
      one: '1 min',
    );
    return '$_temp0';
  }

  @override
  String rp3PreviewProgressDone(int percent) {
    return '$percent% done';
  }

  @override
  String rp3PreviewDragHandle(String name) {
    return 'Reorder $name';
  }

  @override
  String get rp3InfoRepeat => 'Repeat';

  @override
  String get rp3InfoDuration => 'Duration';

  @override
  String get rp3InfoInstructions => 'Instructions';

  @override
  String get rp3InfoTips => 'Tips';

  @override
  String get rp3InfoFocusArea => 'Focus area';

  @override
  String get rp3InfoNoDetails => 'No instructions for this exercise yet.';

  @override
  String rp3InfoPosition(int index, int total) {
    return '$index/$total';
  }

  @override
  String get rp3InfoPrevious => 'Previous exercise';

  @override
  String get rp3InfoNext => 'Next exercise';

  @override
  String get rp3InfoClose => 'CLOSE';

  @override
  String get rp3ReadyTitle => 'READY TO GO!';

  @override
  String rp3ReadySemantics(String name, int seconds) {
    return 'Ready to go. $name starts in $seconds seconds';
  }

  @override
  String get rp3ActionDone => 'DONE';

  @override
  String get rp3ActionPause => 'PAUSE';

  @override
  String get rp3ActionResume => 'RESUME';

  @override
  String get rp3ActionSkip => 'Skip';

  @override
  String rp3EachSide(String count) {
    return 'Each side × $count';
  }

  @override
  String rp3SetOf(int set, int total) {
    return 'Set $set/$total';
  }

  @override
  String get rp3Like => 'Like this exercise';

  @override
  String get rp3Dislike => 'Dislike this exercise';

  @override
  String get rp3SoundOptions => 'Sound options';

  @override
  String get rp3VoiceGuide => 'Voice guide';

  @override
  String get rp3SoundEffects => 'Sound effects';

  @override
  String get rp3Ok => 'OK';

  @override
  String rp3RestNext(int index, int total) {
    return 'NEXT $index/$total';
  }

  @override
  String get rp3RestTitle => 'REST';

  @override
  String get rp3RestSkip => 'SKIP';

  @override
  String rp3RestSemantics(int seconds) {
    return 'Rest, $seconds seconds left';
  }

  @override
  String get rp3QuitTitle => 'Quit';

  @override
  String get rp3QuitAction => 'Quit';

  @override
  String get rp3QuitContinue => 'Continue workout';

  @override
  String get rp3ResultTitle => 'Nice, you\'ve completed the workout!';

  @override
  String get rp3ResultExercises => 'Exercises';

  @override
  String get rp3ResultCalories => 'Calories';

  @override
  String get rp3ResultTime => 'Time';

  @override
  String rp3ResultCaloriesValue(int kcal) {
    return '≈ $kcal';
  }

  @override
  String rp3ResultCaloriesSemantics(int kcal) {
    return 'About $kcal calories, an estimate';
  }

  @override
  String get rp3ResultCaloriesNote =>
      'Calories are an estimate (≈) from your active time and your weight, not a measurement.';

  @override
  String get rp3ResultCaloriesNeedWeight =>
      'Add your weight below to see a calorie estimate.';

  @override
  String get rp3ResultCaloriesNone => 'Not estimated';

  @override
  String get rp3WeightTitle => 'Weight';

  @override
  String get rp3WeightEmpty => 'Add your weight';

  @override
  String rp3WeightValueKg(String value) {
    return '$value kg';
  }

  @override
  String rp3WeightValueLb(String value) {
    return '$value lb';
  }

  @override
  String get rp3UnitKg => 'KG';

  @override
  String get rp3UnitLb => 'LB';

  @override
  String get rp3WeightEdit => 'Edit weight';

  @override
  String get rp3WeightPrivacy => 'Kept on this phone only.';

  @override
  String get rp3BmiTitle => 'BMI (kg/m²)';

  @override
  String get rp3BmiNeedWeight => 'Add your weight to see your BMI.';

  @override
  String get rp3BmiEditHeight => 'Edit height';

  @override
  String get rp3BmiShowScale => 'Show the BMI scale';

  @override
  String get rp3BmiHideScale => 'Hide the BMI scale';

  @override
  String rp3BmiValueSemantics(String value, String band) {
    return 'BMI $value, $band';
  }

  @override
  String get rp3BmiSeverelyUnderweight => 'Severely underweight';

  @override
  String get rp3BmiUnderweight => 'Underweight';

  @override
  String get rp3BmiHealthy => 'Healthy weight';

  @override
  String get rp3BmiOverweight => 'Overweight';

  @override
  String get rp3BmiObese => 'Obese';

  @override
  String get rp3BmiSeverelyObese => 'Severely obese';

  @override
  String get rp3ActionNext => 'Next';

  @override
  String get rp3SettingsRow => 'Workout settings';

  @override
  String get rp3SettingsTitle => 'Workout settings';

  @override
  String get rp3SettingsRestHint =>
      'Between two different exercises. Rests between sets follow your programme.';

  @override
  String get rp3SettingsKeepScreenOn => 'Keep screen on';

  @override
  String rp3SecondsValue(int count) {
    return '$count secs';
  }

  @override
  String rp3VoiceReady(String name) {
    return 'Ready to go! Start with $name.';
  }

  @override
  String get rp3VoiceGo => 'Go!';

  @override
  String rp3VoiceExercise(String name, String target) {
    return '$name. $target.';
  }

  @override
  String rp3VoiceReps(String count) {
    return '$count times';
  }

  @override
  String rp3VoiceSeconds(String count) {
    return '$count seconds';
  }

  @override
  String rp3VoiceMetres(String count) {
    return '$count metres';
  }

  @override
  String rp3VoiceRest(int seconds, String name, String target) {
    return 'Rest for $seconds seconds. Next: $name, $target.';
  }

  @override
  String get rp3VoiceSwitchSides => 'Switch sides.';

  @override
  String get rp3VoiceComplete => 'Well done! Workout complete.';

  @override
  String get rp3InfoMoreDetails => 'Exercise details';

  @override
  String get rp3DontKnowHowHint =>
      'Next time, tap the ? next to the exercise name to see how it\'s done.';

  @override
  String get rp4ReportTitle => 'REPORT';

  @override
  String rp4TotalsWorkouts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Workouts',
      one: 'Workout',
    );
    return '$_temp0';
  }

  @override
  String get rp4TotalsKcal => 'Kcal (est.)';

  @override
  String get rp4TotalsKcalNone =>
      'Calories are estimated once you log your weight';

  @override
  String rp4TotalsMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Minutes',
      one: 'Minute',
    );
    return '$_temp0';
  }

  @override
  String get rp4AllRecords => 'All records';

  @override
  String rp4DayStreak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Day streak',
      one: 'Day streak',
    );
    return '$_temp0';
  }

  @override
  String get rp4PersonalBest => 'Personal best';

  @override
  String rp4BestDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
      zero: '0 days',
    );
    return '$_temp0';
  }

  @override
  String rp4StreakSemantics(int current, int best) {
    return 'Current streak $current days, personal best $best days';
  }

  @override
  String rp4DayDone(String date) {
    return '$date, workout done';
  }

  @override
  String rp4DayToday(String date) {
    return '$date, today';
  }

  @override
  String get rp4WeightTitle => 'Weight';

  @override
  String get rp4WeightLog => 'Log';

  @override
  String get rp4WeightCurrent => 'Current';

  @override
  String get rp4WeightHeaviest => 'Heaviest';

  @override
  String get rp4WeightLightest => 'Lightest';

  @override
  String rp4WeightChartSemantics(int count, String value) {
    return 'Weight chart, $count entries, latest $value';
  }

  @override
  String get rp4UnitKg => 'kg';

  @override
  String get rp4UnitLb => 'lb';

  @override
  String get rp4UnitCm => 'cm';

  @override
  String rp4UnitFtIn(int feet, int inches) {
    return '$feet ft $inches in';
  }

  @override
  String get rp4BmiTitle => 'BMI';

  @override
  String get rp4BmiEdit => 'Edit';

  @override
  String rp4BmiSemantics(String value, String category) {
    return 'BMI $value, $category';
  }

  @override
  String get rp4BmiSeverelyUnderweight => 'Severely underweight';

  @override
  String get rp4BmiUnderweight => 'Underweight';

  @override
  String get rp4BmiHealthy => 'Healthy weight';

  @override
  String get rp4BmiOverweight => 'Overweight';

  @override
  String get rp4BmiObese => 'Obese';

  @override
  String get rp4BmiSeverelyObese => 'Severely obese';

  @override
  String get rp4Height => 'Height';

  @override
  String rp4HeightEdit(String value) {
    return 'Edit height, $value';
  }

  @override
  String get rp4Save => 'Save';

  @override
  String get rp4SaveFailed => 'Not saved. Check your connection and try again.';

  @override
  String rp4PickDate(String date) {
    return 'Change date, $date';
  }

  @override
  String rp4RulerSemantics(String label) {
    return '$label, use swipe up or down to adjust';
  }

  @override
  String get rp4PreviousMonth => 'Previous month';

  @override
  String get rp4NextMonth => 'Next month';

  @override
  String get rp4WeeklySummary => 'Weekly summary';

  @override
  String rp4WeekRange(String start, String end) {
    return '$start - $end';
  }

  @override
  String rp4WeekWorkouts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workouts',
      one: '1 workout',
      zero: 'No workouts',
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
    return '$title, $date, $duration, $status. Opens the details';
  }

  @override
  String get rp4DetailStarted => 'Started';

  @override
  String get rp4DetailFinished => 'Finished';

  @override
  String get rp4DetailDuration => 'Duration';

  @override
  String get rp4DetailStatus => 'Status';

  @override
  String get rp4DetailProgramme => 'Programme';

  @override
  String get rp4DetailDay => 'Day';

  @override
  String get rp4DetailType => 'Type';

  @override
  String get rp4DetailNoFinish => 'Not finished';

  @override
  String get rp4DiscoverTitle => 'DISCOVER';

  @override
  String get rp4Recent => 'Recent workouts';

  @override
  String get rp4RecentEmpty => 'Free workouts you do appear here.';

  @override
  String get rp4PicksTitle => 'Picks for you';

  @override
  String get rp4CollectionTitle => 'All free workouts';

  @override
  String rp4CollectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workouts',
      one: '1 workout',
    );
    return '$_temp0';
  }

  @override
  String get rp4BeginnersTitle => 'For beginners';

  @override
  String get rp4FastTitle => 'Fast workout';

  @override
  String get rp4BodyFocusTitle => 'Body focus';

  @override
  String get rp4AreaAbs => 'Abs';

  @override
  String get rp4AreaChest => 'Chest';

  @override
  String get rp4AreaArm => 'Arm';

  @override
  String get rp4AreaLeg => 'Leg';

  @override
  String get rp4AreaShoulderBack => 'Shoulder & back';

  @override
  String rp4FeaturedSemantics(String title, String meta) {
    return '$title, $meta. Opens the workout';
  }

  @override
  String rp4GroupSemantics(String title, String count) {
    return '$title, $count. Opens the list';
  }

  @override
  String get rp4LibraryTitle => 'Exercise library';

  @override
  String get rp4LibrarySubtitle => 'Every exercise, by muscle and equipment';

  @override
  String get rp5OnboardingSkip => 'Skip';

  @override
  String get rp5OnboardingNext => 'NEXT';

  @override
  String get rp5GenderTitle => 'What\'s your gender?';

  @override
  String get rp5GenderSubtitle => 'Let us know you better';

  @override
  String get rp5GenderMale => 'Male';

  @override
  String get rp5GenderFemale => 'Female';

  @override
  String get rp5FocusTitle => 'Please choose your focus area';

  @override
  String get rp5FocusFullBody => 'Full body';

  @override
  String get rp5FocusArm => 'Arm';

  @override
  String get rp5FocusChest => 'Chest';

  @override
  String get rp5FocusAbs => 'Abs';

  @override
  String get rp5FocusLeg => 'Leg';

  @override
  String get rp5GoalTitle => 'What are your main goals?';

  @override
  String get rp5LevelTitle => 'How many push-ups can you do at one time?';

  @override
  String get rp5LevelBeginnerDetail => '3-5 push-ups';

  @override
  String get rp5LevelIntermediateDetail => '5-10 push-ups';

  @override
  String get rp5LevelAdvancedDetail => 'At least 10';

  @override
  String get rp5ActivityTitle => 'What\'s your activity level?';

  @override
  String get rp5ActivitySedentary => 'Sedentary';

  @override
  String get rp5ActivityLightly => 'Lightly active';

  @override
  String get rp5ActivityModerately => 'Moderately active';

  @override
  String get rp5ActivityVery => 'Very active';

  @override
  String get rp5WeeklyGoalTitle => 'Set your weekly goal';

  @override
  String get rp5WeeklyGoalSubtitle =>
      'We recommend training at least 3 days weekly for a better result.';

  @override
  String get rp5WeeklyTrainingDays => 'Weekly training days';

  @override
  String get rp5FirstDayOfWeek => 'First day of week';

  @override
  String get rp5Cancel => 'Cancel';

  @override
  String get rp5Save => 'Save';

  @override
  String get rp5BodyTitle => 'Let us know you better';

  @override
  String get rp5BodySubtitle =>
      'Let us know you better to help boost your workout results';

  @override
  String get rp5BodyDeviceNote => 'Saved on this phone only.';

  @override
  String get rp5Weight => 'Weight';

  @override
  String get rp5Height => 'Height';

  @override
  String get rp5UnitKg => 'kg';

  @override
  String get rp5UnitLb => 'lb';

  @override
  String get rp5UnitCm => 'cm';

  @override
  String get rp5UnitFt => 'ft';

  @override
  String get rp5UnitIn => 'in';

  @override
  String get rp5GetMyPlan => 'GET MY PLAN';

  @override
  String get rp5GeneratingTitle => 'GENERATING THE PLAN FOR YOU';

  @override
  String get rp5GeneratingSubtitle =>
      'Preparing your plan based on your goal..';

  @override
  String rp5GeneratingFocus(String areas) {
    return 'Select targeted workout: $areas';
  }

  @override
  String get rp5GeneratingReady => 'Your personalized plan is ready!';

  @override
  String get rp5PlanReadyTitle => 'Your plan is ready!';

  @override
  String get rp5PlanReadySubtitle =>
      'We have selected this plan that suits you best';

  @override
  String get rp5PlanFallbackTitle => 'YOUR STARTER PLAN';

  @override
  String get planMixedFocusReason =>
      'Your plan covers the whole body because you chose areas from different muscle groups.';

  @override
  String get rp5PlanFallbackBody =>
      'Short bodyweight workouts that build up week by week.';

  @override
  String get rp5StartNow => 'START NOW';

  @override
  String get rp5GoToHomepage => 'Go to homepage';

  @override
  String get rp5SettingsTitle => 'SETTINGS';

  @override
  String get rp5SettingsGeneral => 'General settings';

  @override
  String get rp5SettingsGender => 'Gender';

  @override
  String get rp5SettingsBirthYear => 'Birth year';

  @override
  String get rp5SettingsNotSet => 'Not set';

  @override
  String get rp5DialogCancel => 'CANCEL';

  @override
  String get rp5DialogSet => 'SET';

  @override
  String get rp5BirthYearEarlier => 'Earlier year';

  @override
  String get rp5BirthYearLater => 'Later year';

  @override
  String get rp5SettingsUnits => 'Metric & Imperial Units';

  @override
  String get rp5SettingsUnitsMetric => 'kg, cm';

  @override
  String get rp5SettingsUnitsImperial => 'lb, ft';

  @override
  String rp5SettingsVersion(String version) {
    return 'Version $version';
  }

  @override
  String rp2bStreakTooltip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return 'Streak: $_temp0';
  }

  @override
  String get rp2bStreakTitle => 'Day streak';

  @override
  String rp2bStreakBest(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return 'Best: $_temp0';
  }

  @override
  String get rp2bStreakIdle =>
      'Ready to get back on track? Today is your new chance to beat yourself!';

  @override
  String get rp2bStreakGoing =>
      'Keep it going! Train today to grow your streak.';

  @override
  String get rp2bStreakDoneToday =>
      'You trained today. Come back tomorrow to keep your streak!';

  @override
  String get rp2bStreakStart => 'Start workout';

  @override
  String get rp2bSearchHint => 'Search workouts, plans…';

  @override
  String get rp2bSearchClear => 'Clear search';

  @override
  String get rp2bBodyFocus => 'Body focus';

  @override
  String get rp2bSearchType => 'Workout type';

  @override
  String get rp2bSearchLevel => 'Level';

  @override
  String get rp2bSearchDuration => 'Duration';

  @override
  String get rp2bSearchDurationShort => 'Up to 10 min';

  @override
  String get rp2bSearchDurationMedium => '11–20 min';

  @override
  String get rp2bSearchDurationLong => '21–30 min';

  @override
  String get rp2bSearchPlans => 'Plans';

  @override
  String get rp2bSearchWorkouts => 'Workouts';

  @override
  String get rp2bSearchNoResultsTitle => 'Sorry, no results found.';

  @override
  String get rp2bSearchNoResultsBody =>
      'Try other keywords to find the workout you like.';

  @override
  String get rp2bSearchFilterEmpty => 'No workouts match this filter yet.';

  @override
  String get rp2bWeekGoalTitle => 'Set your weekly goal';

  @override
  String get rp2bWeekGoalHint =>
      'We recommend training at least 3 days a week for better results.';

  @override
  String get rp2bWeekGoalDays => 'Weekly training days';

  @override
  String get rp2bWeekGoalFirstDay => 'First day of the week';

  @override
  String get rp2bWeekGoalSave => 'Save';

  @override
  String get rp2bWeekGoalSaveFailed =>
      'Couldn\'t save your goal. Check your connection and try again.';

  @override
  String rp2bBodyFocusLastTime(String date) {
    return 'Last time: $date';
  }

  @override
  String get rp2bChallengeMore => 'More';

  @override
  String rp2bChallengeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String rp2bChallengeStartDay(int day) {
    return 'Start day $day';
  }

  @override
  String rp2bChallengeOpenPlan(String title) {
    return 'Open the plan of $title';
  }

  @override
  String get rp2bProgramsTitle => 'Challenges';

  @override
  String get rp2bProgramsAll => 'All';

  @override
  String get rp2bLevelPickerTitle => 'Choose the challenge level';

  @override
  String rp2bLevelPickerEdit(String level) {
    return 'Change the level, now $level';
  }

  @override
  String get rp3bPreviewExercisesTitle => 'Exercises';

  @override
  String get rp3bPreviewEdit => 'Edit';

  @override
  String get rp3bPreviewIntro => 'Introduction';

  @override
  String rp3bPreviewStatExercises(int count) {
    return '$count exercises';
  }

  @override
  String rp3bPreviewStatMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get rp3bSectionWarmup => 'Warm-up';

  @override
  String get rp3bSectionTraining => 'Training';

  @override
  String get rp3bSectionCooldown => 'Cool-down';

  @override
  String get rp3bPreviewEdited => 'Edited';

  @override
  String get rp3bPreviewRestart => 'Restart';

  @override
  String get rp3bPreviewContinue => 'Continue';

  @override
  String get rp3bEditReset => 'Reset';

  @override
  String get rp3bEditNote =>
      'Changes stay on this phone and apply the next time you start this workout. The plan itself does not change.';

  @override
  String rp3bEditTargetLabel(String name) {
    return 'Target for $name';
  }

  @override
  String get rp3bSettingsSheetTitle => 'Workout settings';

  @override
  String get rp3bSettingsDone => 'Done';

  @override
  String get rp3bSettingsClose => 'Close';

  @override
  String get rp3bRestTimer => 'Rest timer';

  @override
  String get rp3bGetReadyTimer => 'Get-ready timer';

  @override
  String get rp3bRestDefault => 'Default';

  @override
  String get rp3bRestCustom => 'Custom';

  @override
  String get rp3bRestEnable => 'Enable rest';

  @override
  String get rp3bRestOff => 'Off';

  @override
  String get rp3bRestScope =>
      'Applies to the rest between two different exercises; rests between sets and rounds keep the plan\'s length.';

  @override
  String rp3bRestDefaultBody(int seconds) {
    return '$seconds seconds between exercises';
  }

  @override
  String rp3bSecondsShort(int seconds) {
    return '${seconds}s';
  }

  @override
  String get rp3bWheelLabel => 'Seconds';

  @override
  String get rp3bModeReps => 'Reps';

  @override
  String get rp3bModeTime => 'Time';

  @override
  String get rp3bModeChipHint => 'Choose mode';

  @override
  String get rp3bModeSheetTitle => 'Choose mode';

  @override
  String get rp3bModeSheetBody =>
      'Some exercises can be done by reps or by time';

  @override
  String get rp3bModeRepsTitle => 'Reps mode';

  @override
  String get rp3bModeRepsBody => 'Do a set number of reps';

  @override
  String get rp3bModeTimeTitle => 'Time mode';

  @override
  String get rp3bModeTimeBody => 'Do the exercise for a set time';

  @override
  String get rp3bModeNote =>
      'This setting applies to all exercises that support both modes';

  @override
  String get rp3bModeConfirm => 'Confirm';

  @override
  String rp3bPillProgress(int percent) {
    return '$percent% of this set done';
  }

  @override
  String get rp3bRestEdit => 'Edit rest time';

  @override
  String rp3bQuitDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises done!',
      one: '1 exercise done!',
      zero: 'No exercises done yet',
    );
    return '$_temp0';
  }

  @override
  String get rp3bQuitMotivate => 'You\'re doing great! Keep going!';

  @override
  String get rp3bQuitContinue => 'Continue workout';

  @override
  String get rp3bQuitLater => 'Do it later';

  @override
  String get rp3bResultReminder => 'Reminder';

  @override
  String get rp3bBmiEnterHeight => 'Tap here to enter your height';

  @override
  String get rp3bNextTitle => 'Set your next workout time';

  @override
  String get rp3bNextDone => 'Done';

  @override
  String get rp3bNextNoReminder => 'Don\'t remind me';

  @override
  String get rp3bNextHour => 'Hour';

  @override
  String get rp3bNextMinute => 'Minute';

  @override
  String get rp3bNextPeriod => 'AM or PM';

  @override
  String get rp3bAm => 'AM';

  @override
  String get rp3bPm => 'PM';

  @override
  String get rp3bNextNote =>
      'A daily reminder on this phone. Change it any time in Settings > Reminders.';

  @override
  String rp3bNextSaved(String time) {
    return 'Reminder set for $time every day';
  }

  @override
  String get rp4bSearch => 'Search workouts';

  @override
  String get rp4bSearchHint => 'Search workouts';

  @override
  String get rp4bSearchNoResultsTitle => 'Sorry, no results found.';

  @override
  String get rp4bSearchNoResultsTip =>
      'Check the spelling or try a shorter word.';

  @override
  String get rp4bChallengeTitle => 'Challenge';

  @override
  String rp4bChallengeWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: '1 week',
    );
    return '$_temp0';
  }

  @override
  String rp4bChallengeSemantics(String title, String length) {
    return '$title, $length. Opens the programme';
  }

  @override
  String get rp4bAreaAbsIntro =>
      'Build a stronger core with focused abs workouts for every level.';

  @override
  String get rp4bAreaChestIntro =>
      'Push-up based chest workouts, from first reps to harder sets.';

  @override
  String get rp4bAreaArmIntro =>
      'Stronger arms with bodyweight moves, for every level.';

  @override
  String get rp4bAreaLegIntro =>
      'Squats, lunges and holds for stronger legs, for every level.';

  @override
  String get rp4bAreaShoulderBackIntro =>
      'Shoulder and back workouts for better posture, for every level.';

  @override
  String rp4bSessionRowSemantics(
    String title,
    String date,
    String duration,
    String status,
  ) {
    return '$title, $date, $duration, $status. Opens the workout';
  }

  @override
  String rp4bSessionRowStatic(
    String title,
    String date,
    String duration,
    String status,
  ) {
    return '$title, $date, $duration, $status';
  }

  @override
  String get rp5bSettingsVoice => 'Voice options (TTS)';

  @override
  String get rp5bKeepScreenOnAlways => 'Keep the screen on all the time';

  @override
  String get rp5bManageAccount => 'Manage account';

  @override
  String get rp5bWeightUnit => 'Weight unit';

  @override
  String get rp5bHeightUnit => 'Height unit';

  @override
  String get rp5bUnitKg => 'kg';

  @override
  String get rp5bUnitLb => 'lb';

  @override
  String get rp5bUnitCm => 'cm';

  @override
  String get rp5bUnitFtIn => 'ft, in';

  @override
  String get rp5bUnitsTogether => 'Weight and height change together.';

  @override
  String get rp5bReminderRepeat => 'Repeat';

  @override
  String get rp5bPrimerTitle => 'Turn on notifications';

  @override
  String get rp5bPrimerBody =>
      'So we can help you keep training and stay motivated every day.';

  @override
  String get rp5bPrimerAllow => 'Allow';

  @override
  String get rp5bPrimerLater => 'Maybe later';

  @override
  String get rp5bPrimerClose => 'Close';

  @override
  String get rp5bPrimerIllustrationLabel =>
      'Picture: the app\'s notification switch turned on';

  @override
  String get rp5bPrimerAppNotifications => 'App notifications';

  @override
  String get rp5bPrimerShowNotifications => 'Show notifications';

  @override
  String get rp5bVoiceDeviceEngine => 'Device TTS engine';

  @override
  String get rp5bVoiceTest => 'Test voice';

  @override
  String get rp5bVoiceTestLine => 'Get ready. Next exercise, thirty seconds.';

  @override
  String get rp5bVoiceLanguage => 'Voice language';

  @override
  String rp5bVoiceLanguageValue(String language) {
    return '$language, as the app';
  }

  @override
  String get rp5bVoiceDeviceNote =>
      'AZM speaks with the voice engine on this phone. Nothing is downloaded and nothing leaves the phone.';

  @override
  String get bep1cWeightPrivacyAccount =>
      'Saved to your AZM account under the health notice. You can delete it in Privacy & your data.';

  @override
  String get bep1cWeightNotRecording =>
      'Training recording is off, so this wasn\'t saved. Turn it on in Privacy & your data.';

  @override
  String get bep1cWeightOpenPrivacy => 'Open';

  @override
  String get bep1cWeightSaveFailed =>
      'Couldn\'t save. Check your connection and try again.';

  @override
  String bep1cHistoryKcal(int kcal) {
    return '$kcal kcal';
  }

  @override
  String get bep1cDeviceNotSet => 'not set';

  @override
  String get bep1cDeviceWorkoutSettings =>
      'Workout settings (rest, countdown, sounds and voice)';

  @override
  String bep1cDeviceLikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count liked exercises',
      one: '1 liked exercise',
      zero: 'No liked exercises',
    );
    return '$_temp0';
  }

  @override
  String bep1cDeviceDislikes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count disliked exercises',
      one: '1 disliked exercise',
      zero: 'No disliked exercises',
    );
    return '$_temp0';
  }

  @override
  String bep1cDeviceEdits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workouts with your own order or targets',
      one: '1 workout with your own order or targets',
      zero: 'No workouts with your own order or targets',
    );
    return '$_temp0';
  }

  @override
  String bep1cDeviceGender(String value) {
    return 'Gender: $value';
  }

  @override
  String bep1cDeviceBirthYear(String value) {
    return 'Birth year: $value';
  }

  @override
  String bep1cDeviceFocusAreas(String value) {
    return 'Focus areas: $value';
  }

  @override
  String bep1cDeviceActivity(String value) {
    return 'Activity level: $value';
  }

  @override
  String bep1cDeviceWeight(String value) {
    return 'Weight: $value kg';
  }

  @override
  String bep1cDeviceHeight(String value) {
    return 'Height: $value cm';
  }

  @override
  String get bep1cSummaryWeekStart => 'First day of the week';

  @override
  String get bep1cSummaryBody => 'Weight and height';

  @override
  String get bep1cSummaryWeightKg => 'Weight (kg)';

  @override
  String get bep1cSummaryHeightCm => 'Height (cm)';

  @override
  String get healthConnectRowLabel => 'Sync to Health Connect';

  @override
  String get healthConnectStateOff =>
      'Save finished workouts to Health Connect';

  @override
  String get healthConnectStateOn => 'On';

  @override
  String healthConnectStateOnSaved(String time) {
    return 'On · last saved $time';
  }

  @override
  String get healthConnectStateNoCalories => 'On · calories not shared';

  @override
  String healthConnectStatePending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workouts waiting to be saved',
      one: '1 workout waiting to be saved',
    );
    return '$_temp0';
  }

  @override
  String get healthConnectStateRevoked =>
      'Health Connect access was turned off';

  @override
  String get healthConnectStateInstall => 'Install or update Health Connect';

  @override
  String get healthConnectStateFailed =>
      'A workout couldn\'t be saved to Health Connect';

  @override
  String get healthConnectInsufficient =>
      'AZM can\'t save workouts until access is allowed in Health Connect.';

  @override
  String get healthConnectOpen => 'Open Health Connect';

  @override
  String get healthConnectManage => 'Manage in Health Connect';

  @override
  String get healthConnectDismiss => 'Dismiss';

  @override
  String get healthConnectExplainTitle =>
      'Save your AZM workouts to Health Connect';

  @override
  String get healthConnectExplainBody =>
      'When you finish a workout, AZM adds it to Health Connect on this phone: the workout name, its start and end time and, if you have entered your weight in AZM, an estimate of the calories burned. Apps you allow in Health Connect can see these workouts. AZM reads nothing from Health Connect, and you can stop syncing at any time in Settings.';

  @override
  String get healthConnectExplainCalories =>
      'Calories are a general estimate from the workout\'s length and your weight, not a measurement.';

  @override
  String get healthConnectExplainContinue => 'Continue';

  @override
  String get healthConnectExplainNotNow => 'Not now';

  @override
  String get healthConnectDisconnectTitle =>
      'Stop syncing with Health Connect?';

  @override
  String get healthConnectDisconnectBody =>
      'AZM stops saving workouts and gives up its access to Health Connect. Workouts already saved stay there unless you remove them below.';

  @override
  String get healthConnectDisconnectAction => 'Stop syncing';

  @override
  String get healthConnectKeepNote =>
      'Workouts saved to Health Connect stay there even after you delete your account. You can delete them in Health Connect → App permissions → AZM → Delete app data.';

  @override
  String get healthConnectRemoveCheckbox =>
      'Also remove AZM workouts from Health Connect on this phone';

  @override
  String get healthConnectRemoveFailed =>
      'AZM couldn\'t remove its workouts from Health Connect, so they may still be there.';

  @override
  String get healthConnectRemoved =>
      'AZM\'s workouts were removed from Health Connect on this phone.';

  @override
  String get healthConnectFallbackTitle => 'AZM workout';

  @override
  String get rx1ReplaceAction => 'Replace exercise';

  @override
  String rx1ReplaceCurrent(String name) {
    return 'Current: $name';
  }

  @override
  String get rx1ReplaceTitle => 'Replace with…';

  @override
  String get rx1FilterButton => 'Filter';

  @override
  String rx1FilterButtonCount(int count) {
    return 'Filtered ($count)';
  }

  @override
  String get rx1FilterClear => 'Clear';

  @override
  String rx1FilterRemove(String name) {
    return 'Remove the filter $name';
  }

  @override
  String get rx1SearchHint => 'Search exercises';

  @override
  String get rx1Recommended => 'Recommended';

  @override
  String get rx1All => 'All';

  @override
  String get rx1LabelSimilar => 'Similar';

  @override
  String get rx1LabelHarder => 'Harder';

  @override
  String get rx1LabelPlanned => 'Planned';

  @override
  String get rx1NoResults =>
      'No exercise matches. Try another word or clear the filter.';

  @override
  String get rx1LoadError =>
      'The exercise list could not be loaded. Check your connection and try again.';

  @override
  String get rx1FilterTitle => 'Filter';

  @override
  String rx1FilterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises',
      one: '1 exercise',
    );
    return '$_temp0';
  }

  @override
  String get rx1FilterArea => 'Focus area';

  @override
  String get rx1FilterDifficulty => 'Difficulty';

  @override
  String get rx1FilterEquipment => 'Equipment';

  @override
  String get rx1EquipmentNone => 'No equipment';

  @override
  String get rx1DifficultyEasy => 'Easy';

  @override
  String get rx1DifficultyMedium => 'Medium';

  @override
  String get rx1DifficultyHard => 'Hard';

  @override
  String get rx1FilterCancel => 'Cancel';

  @override
  String get rx1FilterSave => 'Save';

  @override
  String get rx1FilterClearAll => 'Clear the filter';

  @override
  String get rx1AreaAbs => 'Abs';

  @override
  String get rx1AreaChest => 'Chest';

  @override
  String get rx1AreaBack => 'Back';

  @override
  String get rx1AreaArm => 'Arm';

  @override
  String get rx1AreaLegs => 'Legs';

  @override
  String get rx1AreaGlutes => 'Glutes';

  @override
  String get rx1AreaShoulders => 'Shoulders';

  @override
  String get rx1AreaFullBody => 'Full body';

  @override
  String rx1ReplacedInsteadOf(String name) {
    return 'Replaced · instead of $name';
  }

  @override
  String get rx1ReplaceNote =>
      'A replacement is kept on this phone for this workout. Your plan itself does not change.';

  @override
  String get mus1Music => 'Music';

  @override
  String get mus1TrackSource => 'From your phone';

  @override
  String get mus1Play => 'Play music';

  @override
  String get mus1Pause => 'Pause music';

  @override
  String get mus1Next => 'Next track';

  @override
  String get mus1Previous => 'Previous track';

  @override
  String get mus1Playlist => 'Playlist';

  @override
  String get mus1Volume => 'Music volume';

  @override
  String get mus1UpNext => 'Up next';

  @override
  String get mus1Import => 'Import';

  @override
  String get mus1Importing => 'Importing…';

  @override
  String get mus1EmptyTitle => 'No music yet';

  @override
  String get mus1EmptyHint =>
      'Import audio files from your phone to play them during workouts.';

  @override
  String get mus1EmptyBody =>
      'AZM has no music of its own. Import audio files from your phone to play them during workouts. They stay on this phone and are never uploaded.';

  @override
  String get mus1ImportFailed =>
      'Couldn\'t import that file. Try another audio file.';

  @override
  String get mus1PlaybackFailed =>
      'Couldn\'t play this track. Remove it or import it again.';

  @override
  String get mus1NowPlaying => 'Now playing';

  @override
  String get mus1Loading => 'Loading your playlist';

  @override
  String mus1Remove(String name) {
    return 'Remove $name';
  }

  @override
  String get cw1bHomeTitle => 'Create your own plan';

  @override
  String get cw1bHomeBody =>
      'Pick exercises from the library and set your own reps and times.';

  @override
  String get cw1bListTitle => 'Custom workouts';

  @override
  String get cw1bEmptyBody =>
      'You can design your own plans to match your goals.';

  @override
  String get cw1bCreate => 'Create';

  @override
  String get cw1bLimitNote => 'You can keep up to 50 custom workouts.';

  @override
  String get cw1bOfflineBanner =>
      'Connect to the internet to change your workouts.';

  @override
  String get cw1bOfflineEmpty =>
      'Connect to the internet to see your custom workouts.';

  @override
  String get cw1bLoadError => 'Couldn\'t load your custom workouts.';

  @override
  String cw1bExerciseCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises',
      one: '1 exercise',
    );
    return '$_temp0';
  }

  @override
  String cw1bSummary(String exercises, int minutes) {
    return '$exercises · ~$minutes min';
  }

  @override
  String cw1bMoreFor(String name) {
    return 'More options for $name';
  }

  @override
  String get cw1bEdit => 'Edit';

  @override
  String get cw1bDelete => 'Delete';

  @override
  String get cw1bCancel => 'Cancel';

  @override
  String get cw1bDeleteTitle => 'Delete this workout?';

  @override
  String get cw1bDeleteBody => 'Your history stays.';

  @override
  String get cw1bDeleted => 'Workout deleted';

  @override
  String get cw1bNameLabel => 'Workout name';

  @override
  String get cw1bRename => 'Rename';

  @override
  String get cw1bNameInvalid => 'Enter a name of up to 50 characters.';

  @override
  String get cw1bBuilderEmpty => 'Add exercises to build your workout.';

  @override
  String get cw1bAddExercises => 'Add exercises';

  @override
  String cw1bRemoveExercise(String name) {
    return 'Remove $name';
  }

  @override
  String cw1bRemoved(String name) {
    return '$name removed';
  }

  @override
  String get cw1bUndo => 'Undo';

  @override
  String get cw1bMoveUp => 'Move up';

  @override
  String get cw1bMoveDown => 'Move down';

  @override
  String get cw1bReorder => 'Drag to reorder';

  @override
  String cw1bEditTarget(String name) {
    return 'Change the target of $name';
  }

  @override
  String get cw1bUnavailable => 'No longer available';

  @override
  String get cw1bUnavailableMessage =>
      'Remove the exercises marked “No longer available” to save.';

  @override
  String get cw1bRest => 'Rest between exercises';

  @override
  String cw1bSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String get cw1bHintWarmup => 'Start with a warm-up exercise.';

  @override
  String get cw1bHintLong =>
      'This is a long workout. Make sure you are used to this amount of training.';

  @override
  String get cw1bSave => 'Save';

  @override
  String get cw1bSaving => 'Saving';

  @override
  String get cw1bSaveFailed =>
      'Couldn\'t save. Check your connection and try again.';

  @override
  String get cw1bDiscardTitle => 'Discard changes?';

  @override
  String get cw1bDiscard => 'Discard';

  @override
  String get cw1bKeepEditing => 'Keep editing';

  @override
  String get cw1bSafetyTitle => 'Your own workout';

  @override
  String get cw1bSafetyBody =>
      'You built this workout yourself. AZM\'s coaches have not reviewed it. Warm up first, start with lower numbers than you think, and stop at once if you feel sharp pain, dizziness or chest tightness.';

  @override
  String get cw1bSafetyAck => 'Got it';

  @override
  String get cw1bConflictTitle => 'This workout changed on another device';

  @override
  String get cw1bLoadLatest => 'Load latest';

  @override
  String get cw1bKeepMine => 'Keep mine';

  @override
  String get cw1bNotFoundTitle => 'This workout was deleted on another device';

  @override
  String get cw1bSaveAsNew => 'Save as new';

  @override
  String get cw1bNotFound => 'This workout no longer exists.';

  @override
  String get cw1bTargetReps => 'Reps';

  @override
  String get cw1bTargetSeconds => 'Seconds';

  @override
  String get cw1bDecrease => 'Decrease';

  @override
  String get cw1bIncrease => 'Increase';

  @override
  String get cw1bDone => 'Done';

  @override
  String cw1bAllAreas(int count) {
    return 'All areas ($count)';
  }

  @override
  String cw1bFilteredCount(int count) {
    return 'Filtered ($count)';
  }

  @override
  String get cw1bSearchHint => 'Search exercises';

  @override
  String get cw1bRecommended => 'Recommended';

  @override
  String get cw1bAll => 'All';

  @override
  String get cw1bClose => 'Close';

  @override
  String cw1bAddCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count exercises',
      one: 'Add 1 exercise',
    );
    return '$_temp0';
  }

  @override
  String cw1bExerciseInfo(String name) {
    return 'About $name';
  }

  @override
  String get cw1bNoResults => 'No exercises match.';

  @override
  String get cw1bClearFilters => 'Clear filters';

  @override
  String get cw1bLibraryError => 'Couldn\'t load the exercises.';

  @override
  String get cw1bFilterTitle => 'All exercises';

  @override
  String get cw1bFilterArea => 'Focus area';

  @override
  String get cw1bFilterDifficulty => 'Difficulty';

  @override
  String get cw1bFilterType => 'Type';

  @override
  String get cw1bFilterEquipment => 'Equipment';

  @override
  String get cw1bTypeWarmup => 'Warm-up';

  @override
  String get cw1bTypeStretch => 'Stretch';

  @override
  String get cw1bTypeTraining => 'Training';

  @override
  String get error_custom_workout_not_found =>
      'This workout was deleted on another device.';

  @override
  String get error_custom_workout_conflict =>
      'This workout changed on another device.';

  @override
  String get error_custom_workout_limit_reached =>
      'You can keep up to 50 custom workouts.';

  @override
  String get error_custom_exercise_unavailable =>
      'An exercise in this workout is no longer available.';

  @override
  String get pf6SettingsSuggest => 'Suggest a feature';

  @override
  String get pf6SettingsShare => 'Share AZM with friends';

  @override
  String get pf6SettingsRate => 'Rate AZM';

  @override
  String get pf6SettingsFeedback => 'Send feedback';

  @override
  String pf6SuggestSubject(String version) {
    return 'AZM feature suggestion (version $version)';
  }

  @override
  String pf6FeedbackSubject(String version) {
    return 'AZM feedback (version $version)';
  }

  @override
  String pf6ShareText(String link) {
    return 'I work out at home with AZM. Try it: $link';
  }

  @override
  String get pf6MailFallbackTitle => 'Write to us';

  @override
  String pf6MailFallbackBody(String address) {
    return 'No mail app opened on this phone. You can write to us at $address.';
  }

  @override
  String get pf6CopyAddress => 'Copy address';

  @override
  String get pf6AddressCopied => 'Address copied';

  @override
  String get pf6ActionClose => 'Close';

  @override
  String get pf6RateUnavailable => 'Rating isn\'t available on this phone.';

  @override
  String get pf6ShareFailed => 'Sharing isn\'t available right now.';

  @override
  String get pf6VoiceEngine => 'Choose engine';

  @override
  String get pf6VoiceEngineDefault => 'Phone default';

  @override
  String get pf6VoiceEngineDownload => 'Download a voice engine';

  @override
  String get pf6VoiceData => 'Download more voice data';

  @override
  String get pf6VoicePhoneSettings => 'Phone voice settings';

  @override
  String get pf6VoiceEnginesEmpty =>
      'No voice engine is installed. Download one, then come back.';

  @override
  String get pf6VoiceListError => 'The phone\'s voice list couldn\'t be read.';

  @override
  String pf6VoiceLanguagesEmpty(String language) {
    return 'This engine has no other $language voice. Download more voice data to add one.';
  }

  @override
  String get pf6VoiceLanguageHint =>
      'AZM speaks in the app\'s language. Choose the voice it uses.';

  @override
  String pf6VoiceLanguageOption(String language, String region) {
    return '$language - $region';
  }

  @override
  String get pf6VoiceOpenFailed => 'This phone has no screen for that.';

  @override
  String get pf6VoiceDeviceNote =>
      'AZM speaks with the voice engine on this phone. The download rows open the engine\'s or the store\'s own screens; AZM downloads nothing itself and nothing leaves the phone.';

  @override
  String cw1b2DefaultName(int number) {
    return 'Custom workout $number';
  }

  @override
  String cw1b2NameTaken(String name) {
    return 'You already have a workout named “$name”. Choose another name.';
  }

  @override
  String get cw1b2PreviewBuiltBy => 'Built by you · not reviewed by a coach';

  @override
  String get cw1b2PreviewUnavailableNote =>
      'Remove the exercises marked “No longer available” to start.';

  @override
  String get cw1b2WorkoutDeleted => 'This workout was deleted.';

  @override
  String get cw1b2HistoryChip => 'Custom';

  @override
  String get cw1b2StartUnavailable =>
      'An exercise in this custom workout is no longer available, so this session can\'t be saved. Discard it, then edit the workout.';

  @override
  String get pf4ChallengeTitle => 'Challenge';

  @override
  String get pf4FactDailyTime => 'Daily time';

  @override
  String get pf4FactLevel => 'Level';

  @override
  String get pf4FactLength => 'Length';

  @override
  String get pf4FactPerWeek => 'Each week';

  @override
  String pf4FactMinutesRange(int min, int max) {
    return '$min–$max min';
  }

  @override
  String get pf4ExploreMoreTitle => 'Explore more workouts';

  @override
  String get pf4ExploreMoreGo => 'Go';

  @override
  String get pf4TellUsPrompt => 'Can\'t find what you want?';

  @override
  String get pf4TellUsButton => 'Tell us what you want';

  @override
  String get pf4TellUsSubject => 'AZM: a workout I\'d like';

  @override
  String pf4TellUsUnavailable(String email) {
    return 'No e-mail app opened. Write to us at $email.';
  }

  @override
  String get pf4AreaAbs => 'Abs';

  @override
  String get pf4AreaLeg => 'Legs';

  @override
  String get pf4AreaShoulderBack => 'Back & shoulders';

  @override
  String get pf4PicksTitle => 'Picked for you';

  @override
  String get pf4FastTitle => 'Quick workout';

  @override
  String get pf4BodyFocusTitle => 'Body focus';

  @override
  String pf4WeekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'mon': 'Mon',
      'tue': 'Tue',
      'wed': 'Wed',
      'thu': 'Thu',
      'fri': 'Fri',
      'sat': 'Sat',
      'other': 'Sun',
    });
    return '$_temp0';
  }

  @override
  String get pf5BodyNotRecordingNote =>
      'Weight and BMI are kept only while training recording is on in Privacy & your data.';

  @override
  String get pf5ReminderListTitle => 'Set reminder';

  @override
  String get pf5ReminderLaterAction => 'Later';

  @override
  String pf5NextOpenSettings(String time) {
    return 'Reminder set for $time. Turn on notifications so it can ring.';
  }

  @override
  String get pf5LanguageSystemDefault => 'System default';

  @override
  String pf1DayTitle(int day) {
    return 'Day $day';
  }

  @override
  String get pf1Start => 'Start';

  @override
  String get pf1MoreOptions => 'More options';

  @override
  String get pf1EditPlan => 'Edit plan';

  @override
  String get pf1ShowAll => 'Show all';

  @override
  String get pf1ShowLess => 'Show less';

  @override
  String get pf1YouMayLike => 'You may like';

  @override
  String get pf1InfoReplace => 'Replace';

  @override
  String get pf1ReplaceLabelEasier => 'Easier';

  @override
  String get pf1ReplacePast => 'Your past choices';

  @override
  String pf1ReplacePastCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Chosen $count times',
      one: 'Chosen once',
    );
    return '$_temp0';
  }

  @override
  String get error_program_day_locked =>
      'Finish the days before this one first. Your plan was refreshed.';

  @override
  String get prg2ScheduleDayCurrent => 'Up next';

  @override
  String prg2HomeNextDay(int day, String label) {
    return 'Day $day: $label';
  }

  @override
  String get prg2RestartRow => 'Restart progress';

  @override
  String get prg2RestartHint => 'Workouts, plans and streak start over';

  @override
  String get prg2RestartTitle => 'Restart your progress?';

  @override
  String get prg2RestartClears =>
      'Your workouts, plans, streak and weekly-goal history are deleted from AZM\'s server and this phone. This can\'t be undone.';

  @override
  String get prg2RestartKeeps =>
      'Your weight, height, body goals, custom workouts, settings and reminders stay.';

  @override
  String get prg2RestartActiveWorkout =>
      'The workout in progress is discarded too.';

  @override
  String get prg2RestartAction => 'Restart progress';

  @override
  String get prg2RestartOffline =>
      'Connect to the internet to restart your progress.';

  @override
  String prg2RestartFailed(String reason) {
    return 'Couldn\'t restart your progress. $reason';
  }

  @override
  String get prg2RestartDoneTitle => 'Progress restarted';

  @override
  String get prg2RestartDoneBody =>
      'Everything starts over. Choose a plan when you\'re ready.';

  @override
  String get bod1aNoValue => 'No value yet';

  @override
  String get bod1aBmiNone => 'BMI: no value yet';

  @override
  String get bod1aWeightChartEmpty => 'No weight recorded yet';

  @override
  String get bod1aBodyDeviceNote =>
      'Kept on this phone only. Save your progress to keep them in an account.';

  @override
  String get bod1aStoppedTitle =>
      'Recording of training and body data is stopped';

  @override
  String get bod1aStoppedBody =>
      'While recording is stopped, AZM keeps no weight or height, on this phone or in your account. Resume recording to log them again.';

  @override
  String get bod1aClose => 'Close';

  @override
  String get hc2ExplainBody =>
      'When you finish a workout, or end one after doing part of it, AZM adds it to Health Connect on this phone: the workout name, its start and end time and, if your weight is recorded, a calorie estimate. AZM also saves the weight and height you enter in AZM there, and reads the weight and height other apps save there to add them to your AZM weight log. AZM reads nothing else from Health Connect, and you can stop syncing at any time in Settings.';

  @override
  String get hc2ExplainServerNote =>
      'With an account, your AZM weight log is stored on AZM\'s servers with your training and body data, and is deleted when you delete your training history or withdraw consent.';

  @override
  String get hc2StateWorkoutsOnly => 'On · workouts only';

  @override
  String get hc2StateWorkoutsWeight => 'On · workouts and weight';

  @override
  String get hc2StateWorkoutsHeight => 'On · workouts and height';

  @override
  String get hc2StateWorkoutsWeightHeight => 'On · workouts, weight and height';

  @override
  String get hc2AllowBodyCardTitle => 'Sync weight and height too?';

  @override
  String get hc2AllowBodyCardBody =>
      'AZM can save your weight and height to Health Connect and read what other apps record.';

  @override
  String get hc2AllowBodyCardAllow => 'Allow weight and height';

  @override
  String get hc2AllowBodyCardNotNow => 'Not now';

  @override
  String get hc2FromHealthConnect => 'From Health Connect';

  @override
  String get hc2RemoveCheckboxAll =>
      'Also remove the workouts, weight and height AZM saved to Health Connect on this phone';

  @override
  String get prg1ErrorSessionNotResumable =>
      'This workout can no longer be continued. Restart it instead.';

  @override
  String get prg1ErrorSessionEmpty =>
      'No set was completed, so this workout was not saved.';

  @override
  String get prg1HistoryStatusPartial => 'Partly done';

  @override
  String prg1QuitSavedPartial(int percent) {
    return 'Saved as $percent% done. It counts toward your streak and weekly goal.';
  }

  @override
  String get prg1QuitSavingPartial =>
      'At least one set is done, so this workout will be saved as partly done once it syncs.';

  @override
  String get prg1QuitNotSaved => 'Not saved: no set was completed.';

  @override
  String get prg1ContinueOffline =>
      'Continue needs a connection. Restart works offline.';

  @override
  String get cl1aPerSide => 'each side';

  @override
  String get onb2PlanCustomisedBadge => 'Customised for you';

  @override
  String get onb2PlanLoadError =>
      'We couldn\'t load your plan. Check your connection and try again.';

  @override
  String pf2TargetPerSide(String target) {
    return '$target each side';
  }

  @override
  String get pf2EachSideTimed => 'Each side';

  @override
  String pf2TargetRpe(int rpe) {
    return 'Effort: up to $rpe out of 10';
  }

  @override
  String get pf2FeelSubtitle =>
      'Your answer helps us suggest workouts that suit you.';

  @override
  String get pf2BmiHelpLabel => 'What is BMI?';

  @override
  String get pf2BmiHelp =>
      'Body mass index (BMI) relates your weight to your height. It is a rough guide to whether a weight is in a healthy range, not a diagnosis: it does not tell muscle from fat.';

  @override
  String get cl1bProgramTabMuscle => 'Muscle building';

  @override
  String get cl1bProgramTabWeightLoss => 'Weight loss';

  @override
  String get cl1bProgramTabFullBody => 'Full body';

  @override
  String get cl1bProgramTabEmpty => 'No challenge in this tab yet.';

  @override
  String get cl1bForYouPersonalised => 'Customised for you';

  @override
  String get cl1bForYou => 'For you';

  @override
  String cl1bLevelSwitchTitle(String level) {
    return 'Start $level?';
  }

  @override
  String get cl1bLevelSwitchBody =>
      'The new level starts at day 1. Your workout history is kept.';

  @override
  String get cl1bLevelSwitchAction => 'Switch level';

  @override
  String cl1bLevelSwitchDone(String level) {
    return 'You\'re now on $level.';
  }

  @override
  String get cl1bLevelSwitchOffline =>
      'You\'re offline. Your level was not changed.';

  @override
  String get cl1bLevelSwitchFailedTitle => 'The new level did not start';

  @override
  String cl1bLevelSwitchFailedBody(String level) {
    return 'You left your previous level, but $level has not started yet. Try again to start it.';
  }

  @override
  String get cl1bClose => 'Close';

  @override
  String cl1bAdjustDifficulty(String level) {
    return 'Adjust difficulty ($level)';
  }

  @override
  String get cl1bAreaForearm => 'Forearm';

  @override
  String get cl1bAreaGlute => 'Glutes';

  @override
  String get cl1bAreaForearmIntro =>
      'Grip and forearm workouts for every level.';

  @override
  String get cl1bAreaGluteIntro => 'Hip and glute workouts for every level.';

  @override
  String pf3VoiceRest(int seconds) {
    return 'Rest for $seconds seconds.';
  }

  @override
  String pf3VoiceNext(String name, String target) {
    return 'Next: $name, $target.';
  }

  @override
  String pf3VoiceNextName(String name) {
    return 'Next: $name.';
  }

  @override
  String get pf3VoiceHalfway1 => 'Halfway there. Keep going!';

  @override
  String get pf3VoiceHalfway2 => 'Half done. You\'re doing great.';

  @override
  String get pf3VoiceHalfway3 => 'Halfway. Keep your form steady.';

  @override
  String get pf3SoundMute => 'Mute all sounds';

  @override
  String get pf3SoundVoiceVolume => 'Voice guide volume';

  @override
  String get pf3SoundEffectsVolume => 'Sound effects volume';

  @override
  String get pf3SoundCoachTips => 'Coach tips';

  @override
  String get pf3SoundCoachTipsHint =>
      'A form tip at the 7th second of an exercise';

  @override
  String get pf3SoundTicks => 'Countdown ticks with the voice';

  @override
  String get pf3SoundTicksHint =>
      'When off, the last 3 seconds tick only while the voice guide is off';

  @override
  String get pf3GetReadySubtitle =>
      'Choose how long to get ready before the exercises';

  @override
  String get pf3SettingOn => 'On';

  @override
  String get pf3SettingOff => 'Off';

  @override
  String get pf3MusicRepeatAll => 'Repeat the playlist';

  @override
  String get pf3MusicRepeatOne => 'Repeat this track';

  @override
  String get pf3MusicShuffle => 'Shuffle';

  @override
  String get pf3MusicOtherApps => 'Play sound from other apps';

  @override
  String get pf3MusicOtherAppsHint =>
      'Other apps\' music keeps playing during your workout';

  @override
  String get pi2ChipRecent => 'Recent';

  @override
  String get pi2ChipFatBurn => 'Fat burn';

  @override
  String get pi2ChipWithEquipment => 'With equipment';

  @override
  String get pi2ChipKeepFit => 'Keep fit';

  @override
  String get pi2RecommendedHeader => 'Recommended';

  @override
  String get pi2PopularGoalsHeader => 'Popular goals';

  @override
  String pi2WorkoutCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count workouts',
      one: '1 workout',
    );
    return '$_temp0';
  }

  @override
  String get pi2ListEmpty =>
      'There are no workouts here yet. Check again later.';

  @override
  String get pi2PromoTitle => 'Ready for today\'s workout?';

  @override
  String get pi2PromoBody =>
      'Here is a short session we picked for you. Start it now or close this and look around.';

  @override
  String get pi2PromoGo => 'Let\'s start!';

  @override
  String get pi2PromoClose => 'Close';

  @override
  String get pi2bQuitRestartExercise => 'Restart this exercise';

  @override
  String get pi2bGroupArmShoulder => 'Arm & shoulder';

  @override
  String get pi2bGroupGluteLeg => 'Glutes & legs';

  @override
  String get pi2bGroupArmShoulderIntro =>
      'Arm, forearm and shoulder workouts for every level.';

  @override
  String get pi2bGroupGluteLegIntro =>
      'Glute and leg workouts, from first squats to harder sets.';

  @override
  String get pi2bBannerGo => 'View all';

  @override
  String pi2bTileSemantics(String title) {
    return '$title. Opens the list';
  }

  @override
  String get pi2bTypeMuscleBuilding => 'Build muscle';

  @override
  String get pi2bTypeHiit => 'HIIT';

  @override
  String get pi2bTypeWarmUp => 'Warm-up';

  @override
  String get pi2bTypeStretch => 'Stretching';

  @override
  String get pi2bTypeMobility => 'Mobility';

  @override
  String get dr10PlanErrorTitle => 'Your plan didn\'t load';

  @override
  String get dr10PlanErrorSubtitle =>
      'Try again, or go to the homepage and choose a plan later.';

  @override
  String get dr6DayListDay => 'Day';

  @override
  String dr6DayListOrdinal(int day) {
    return 'Day $day';
  }

  @override
  String get dr6DayListRest => 'Rest day';

  @override
  String get dr6DayListStart => 'Start';

  @override
  String get dr5PreviewAbout => 'About this day';

  @override
  String get dr5EditAbout => 'About your changes';

  @override
  String get dr5InfoClose => 'Close';

  @override
  String get dr8QuitStartHeadline =>
      'Your workout will be here whenever you\'re ready.';

  @override
  String get dr8QuitMore => 'More';

  @override
  String get dr8QuitInfo => 'About these reasons';

  @override
  String get dr8ResultInfo => 'About this result';

  @override
  String dr8WeekdayShort(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      'mon': 'Mon',
      'tue': 'Tue',
      'wed': 'Wed',
      'thu': 'Thu',
      'fri': 'Fri',
      'sat': 'Sat',
      'other': 'Sun',
    });
    return '$_temp0';
  }

  @override
  String get dr4CustomHeader => 'Custom workouts';

  @override
  String get media1ModelRow => 'Exercise model';

  @override
  String get media1ModelHint =>
      'Who shows the exercises. Kept on this device only.';

  @override
  String get dr7cRestartPlan => 'Restart plan';

  @override
  String get dr7cRestartBody =>
      'Your progress in this plan starts again from day 1. Your workout history and streak stay.';

  @override
  String get dr7cRestartNewRelease =>
      'This plan has been updated. Restarting moves you to its newest version.';

  @override
  String get dr7cRestartOffline =>
      'You\'re offline. Nothing changed. Connect and try again.';

  @override
  String dr7cRestartFailed(String reason) {
    return 'Couldn\'t restart the plan. $reason';
  }

  @override
  String get dr7cRestartBlocked =>
      'A workout in this plan is still open. End it or discard it first, then restart the plan.';

  @override
  String get dr7cRestartOpenWorkout => 'Open the workout to end it';

  @override
  String get dr7cRestartDiscard => 'Discard the workout and restart';

  @override
  String get dr7cRestartDiscardNote =>
      'Sets you already logged stay in your history.';

  @override
  String get dr7cRestartDone => 'Plan restarted from day 1.';

  @override
  String get dr7cRestartDoneNewRelease =>
      'Plan restarted from day 1 on its newest version.';

  @override
  String get dr20TabVideo => 'Video';

  @override
  String get dr20TabMuscles => 'Muscles';

  @override
  String get dr20TabTutorial => 'Tutorial';

  @override
  String get dr20MuscleArtworkUnavailable => 'Muscle illustration unavailable';

  @override
  String get dr20TutorialUnavailable => 'Tutorial video unavailable';

  @override
  String get dr20PrimaryMuscles => 'Primary muscles';

  @override
  String get dr20SecondaryMuscles => 'Secondary muscles';

  @override
  String get ct24PersonalPlanReadError =>
      'Your personal plan could not be loaded. Other challenges are still available.';

  @override
  String get b62PlanControls => 'Plan controls';
}
