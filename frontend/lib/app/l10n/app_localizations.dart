import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppL10n
/// returned by `AppL10n.of(context)`.
///
/// Applications need to include `AppL10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppL10n.localizationsDelegates,
///   supportedLocales: AppL10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppL10n.supportedLocales
/// property.
abstract class AppL10n {
  AppL10n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppL10n of(BuildContext context) {
    return Localizations.of<AppL10n>(context, AppL10n)!;
  }

  static const LocalizationsDelegate<AppL10n> delegate = _AppL10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// Application name shown in the task switcher.
  ///
  /// In en, this message translates to:
  /// **'AZM'**
  String get appTitle;

  /// Arabic language name, always written in Arabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get languageArabic;

  /// English language name, always written in English.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get actionRetry;

  /// No description provided for @actionContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get actionContinue;

  /// No description provided for @actionSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get actionSignIn;

  /// No description provided for @actionSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get actionSignOut;

  /// No description provided for @actionResumeWorkout.
  ///
  /// In en, this message translates to:
  /// **'Resume workout'**
  String get actionResumeWorkout;

  /// No description provided for @actionDiscardWorkout.
  ///
  /// In en, this message translates to:
  /// **'Discard workout'**
  String get actionDiscardWorkout;

  /// No description provided for @actionSwitchLanguage.
  ///
  /// In en, this message translates to:
  /// **'Switch language'**
  String get actionSwitchLanguage;

  /// No description provided for @actionSwitchTheme.
  ///
  /// In en, this message translates to:
  /// **'Switch theme'**
  String get actionSwitchTheme;

  /// No description provided for @actionClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get actionClearFilters;

  /// No description provided for @actionClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get actionClearSearch;

  /// No description provided for @authTitleSignUp.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authTitleSignUp;

  /// No description provided for @authTitleForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get authTitleForgotPassword;

  /// No description provided for @authTitleResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Set a new password'**
  String get authTitleResetPassword;

  /// No description provided for @authTitleConfirmationPending.
  ///
  /// In en, this message translates to:
  /// **'Confirm your email'**
  String get authTitleConfirmationPending;

  /// No description provided for @authFieldEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authFieldEmail;

  /// No description provided for @authFieldPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authFieldPassword;

  /// No description provided for @authFieldConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get authFieldConfirmPassword;

  /// No description provided for @authActionCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authActionCreateAccount;

  /// No description provided for @authActionSendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get authActionSendResetLink;

  /// No description provided for @authActionResendConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Resend confirmation email'**
  String get authActionResendConfirmation;

  /// No description provided for @authActionSetNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Set password'**
  String get authActionSetNewPassword;

  /// No description provided for @authLinkForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authLinkForgotPassword;

  /// No description provided for @authLinkCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Create one'**
  String get authLinkCreateAccount;

  /// No description provided for @authLinkHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get authLinkHaveAccount;

  /// No description provided for @authLinkBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get authLinkBackToSignIn;

  /// Body of the confirmation-pending panel after sign-up.
  ///
  /// In en, this message translates to:
  /// **'We sent a confirmation link to {email}. Open it to activate your account.'**
  String authConfirmationPendingBody(String email);

  /// No description provided for @authConfirmationResentNotice.
  ///
  /// In en, this message translates to:
  /// **'We re-sent the confirmation email.'**
  String get authConfirmationResentNotice;

  /// No description provided for @authForgotPasswordBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your email and we will send you a password reset link.'**
  String get authForgotPasswordBody;

  /// No description provided for @authResetRequestedNotice.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for that email, we sent a reset link.'**
  String get authResetRequestedNotice;

  /// No description provided for @authConfirmVerifying.
  ///
  /// In en, this message translates to:
  /// **'Confirming your email…'**
  String get authConfirmVerifying;

  /// No description provided for @authConfirmSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Your email is confirmed'**
  String get authConfirmSuccessTitle;

  /// No description provided for @authConfirmSuccessBody.
  ///
  /// In en, this message translates to:
  /// **'Your account is ready. Continue to finish setting up your profile.'**
  String get authConfirmSuccessBody;

  /// No description provided for @authLinkProblemTitle.
  ///
  /// In en, this message translates to:
  /// **'There\'s a problem with this link'**
  String get authLinkProblemTitle;

  /// No description provided for @authLinkMissingToken.
  ///
  /// In en, this message translates to:
  /// **'This link is incomplete.'**
  String get authLinkMissingToken;

  /// No description provided for @authResetWaiting.
  ///
  /// In en, this message translates to:
  /// **'Opening your reset link…'**
  String get authResetWaiting;

  /// No description provided for @authResetSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Your password was updated'**
  String get authResetSuccessTitle;

  /// No description provided for @authResetSuccessBody.
  ///
  /// In en, this message translates to:
  /// **'You can now sign in with your new password.'**
  String get authResetSuccessBody;

  /// No description provided for @validationEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an email address.'**
  String get validationEmailRequired;

  /// No description provided for @validationEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get validationEmailInvalid;

  /// No description provided for @validationPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a password.'**
  String get validationPasswordRequired;

  /// No description provided for @validationPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters.'**
  String get validationPasswordTooShort;

  /// No description provided for @validationPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get validationPasswordMismatch;

  /// No description provided for @authErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'That email or password is not correct.'**
  String get authErrorInvalidCredentials;

  /// No description provided for @authErrorEmailAlreadyRegistered.
  ///
  /// In en, this message translates to:
  /// **'That email is already registered. Sign in instead.'**
  String get authErrorEmailAlreadyRegistered;

  /// No description provided for @authErrorEmailNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirm your email first. Check your inbox.'**
  String get authErrorEmailNotConfirmed;

  /// No description provided for @authErrorWeakPassword.
  ///
  /// In en, this message translates to:
  /// **'That password is too weak. Use at least 8 characters.'**
  String get authErrorWeakPassword;

  /// No description provided for @authErrorInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'That email address is not valid.'**
  String get authErrorInvalidEmail;

  /// No description provided for @authErrorLinkExpired.
  ///
  /// In en, this message translates to:
  /// **'This link has expired. Request a new one.'**
  String get authErrorLinkExpired;

  /// No description provided for @authErrorLinkInvalid.
  ///
  /// In en, this message translates to:
  /// **'This link is not valid.'**
  String get authErrorLinkInvalid;

  /// No description provided for @authErrorTooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again later.'**
  String get authErrorTooManyRequests;

  /// No description provided for @onboardingSectionGoal.
  ///
  /// In en, this message translates to:
  /// **'What\'s your main goal?'**
  String get onboardingSectionGoal;

  /// No description provided for @onboardingSectionLevel.
  ///
  /// In en, this message translates to:
  /// **'What\'s your fitness level?'**
  String get onboardingSectionLevel;

  /// No description provided for @onboardingSectionEquipment.
  ///
  /// In en, this message translates to:
  /// **'What equipment do you have?'**
  String get onboardingSectionEquipment;

  /// No description provided for @onboardingEquipmentHint.
  ///
  /// In en, this message translates to:
  /// **'Select all that apply. It\'s fine to select none.'**
  String get onboardingEquipmentHint;

  /// No description provided for @onboardingSectionAvailability.
  ///
  /// In en, this message translates to:
  /// **'When can you train?'**
  String get onboardingSectionAvailability;

  /// No description provided for @onboardingDaysPerWeekLabel.
  ///
  /// In en, this message translates to:
  /// **'Training days per week'**
  String get onboardingDaysPerWeekLabel;

  /// No description provided for @onboardingSessionDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Preferred session length'**
  String get onboardingSessionDurationLabel;

  /// No description provided for @onboardingSectionPreferences.
  ///
  /// In en, this message translates to:
  /// **'Language and units'**
  String get onboardingSectionPreferences;

  /// No description provided for @onboardingLocaleLabel.
  ///
  /// In en, this message translates to:
  /// **'Content language'**
  String get onboardingLocaleLabel;

  /// No description provided for @onboardingUnitsLabel.
  ///
  /// In en, this message translates to:
  /// **'Unit system'**
  String get onboardingUnitsLabel;

  /// No description provided for @unitSystemMetric.
  ///
  /// In en, this message translates to:
  /// **'Metric (kg)'**
  String get unitSystemMetric;

  /// No description provided for @unitSystemImperial.
  ///
  /// In en, this message translates to:
  /// **'Imperial (lb)'**
  String get unitSystemImperial;

  /// No description provided for @fitnessLevelBeginner.
  ///
  /// In en, this message translates to:
  /// **'Beginner'**
  String get fitnessLevelBeginner;

  /// No description provided for @fitnessLevelIntermediate.
  ///
  /// In en, this message translates to:
  /// **'Intermediate'**
  String get fitnessLevelIntermediate;

  /// No description provided for @fitnessLevelAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get fitnessLevelAdvanced;

  /// No description provided for @onboardingSectionConsents.
  ///
  /// In en, this message translates to:
  /// **'Required consents'**
  String get onboardingSectionConsents;

  /// No description provided for @onboardingAgeYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get onboardingAgeYes;

  /// No description provided for @onboardingAgeNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get onboardingAgeNo;

  /// No description provided for @onboardingAgeRefusedTitle.
  ///
  /// In en, this message translates to:
  /// **'You can\'t use AZM yet'**
  String get onboardingAgeRefusedTitle;

  /// No description provided for @onboardingAgeRefusedBody.
  ///
  /// In en, this message translates to:
  /// **'AZM requires users to be 18 years old or older.'**
  String get onboardingAgeRefusedBody;

  /// No description provided for @onboardingValidationSelectGoal.
  ///
  /// In en, this message translates to:
  /// **'Choose a goal.'**
  String get onboardingValidationSelectGoal;

  /// No description provided for @onboardingValidationSelectLevel.
  ///
  /// In en, this message translates to:
  /// **'Choose your fitness level.'**
  String get onboardingValidationSelectLevel;

  /// No description provided for @onboardingValidationSelectDays.
  ///
  /// In en, this message translates to:
  /// **'Choose your training days.'**
  String get onboardingValidationSelectDays;

  /// No description provided for @onboardingValidationSelectDuration.
  ///
  /// In en, this message translates to:
  /// **'Choose a session length.'**
  String get onboardingValidationSelectDuration;

  /// A preferred session duration option, in minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String sessionDurationMinutes(int minutes);

  /// A training-days-per-week option.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day} other{{days} days}}'**
  String daysPerWeekValue(int days);

  /// No description provided for @stateLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get stateLoading;

  /// No description provided for @stateEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get stateEmpty;

  /// No description provided for @stateOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline. Showing saved data.'**
  String get stateOffline;

  /// No description provided for @stateSyncPending.
  ///
  /// In en, this message translates to:
  /// **'Sync pending'**
  String get stateSyncPending;

  /// No description provided for @stateSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get stateSyncFailed;

  /// No description provided for @catalogSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search exercises'**
  String get catalogSearchHint;

  /// No description provided for @catalogFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get catalogFilters;

  /// No description provided for @catalogDifficulty.
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get catalogDifficulty;

  /// No description provided for @catalogMuscles.
  ///
  /// In en, this message translates to:
  /// **'Muscles'**
  String get catalogMuscles;

  /// No description provided for @catalogEquipment.
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get catalogEquipment;

  /// No description provided for @catalogAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get catalogAll;

  /// No description provided for @catalogLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get catalogLoadMore;

  /// No description provided for @catalogNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No exercises match your search or filters.'**
  String get catalogNoMatches;

  /// No description provided for @catalogNoEquipment.
  ///
  /// In en, this message translates to:
  /// **'No equipment required'**
  String get catalogNoEquipment;

  /// No description provided for @catalogNoMuscles.
  ///
  /// In en, this message translates to:
  /// **'Muscle information unavailable'**
  String get catalogNoMuscles;

  /// No description provided for @catalogNoSummary.
  ///
  /// In en, this message translates to:
  /// **'No summary available.'**
  String get catalogNoSummary;

  /// No description provided for @catalogInstructions.
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get catalogInstructions;

  /// No description provided for @catalogInstructionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Instructions are not available in this release.'**
  String get catalogInstructionsUnavailable;

  /// No description provided for @catalogMediaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Media is unavailable'**
  String get catalogMediaUnavailable;

  /// No description provided for @catalogBundledPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Bundled placeholder: {key}'**
  String catalogBundledPlaceholder(String key);

  /// No description provided for @catalogMediaLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading media…'**
  String get catalogMediaLoading;

  /// No description provided for @catalogCoachingCues.
  ///
  /// In en, this message translates to:
  /// **'Coaching cues'**
  String get catalogCoachingCues;

  /// No description provided for @catalogAlternatives.
  ///
  /// In en, this message translates to:
  /// **'Alternatives'**
  String get catalogAlternatives;

  /// No description provided for @catalogAlternativesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 alternative exercise} other{{count} alternative exercises}}'**
  String catalogAlternativesCount(int count);

  /// No description provided for @catalogResultCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No exercises} =1{1 exercise} other{{count} exercises}}'**
  String catalogResultCount(int count);

  /// No description provided for @difficultyBeginner.
  ///
  /// In en, this message translates to:
  /// **'Beginner'**
  String get difficultyBeginner;

  /// No description provided for @difficultyIntermediate.
  ///
  /// In en, this message translates to:
  /// **'Intermediate'**
  String get difficultyIntermediate;

  /// No description provided for @difficultyAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get difficultyAdvanced;

  /// No description provided for @catalogOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get catalogOther;

  /// No description provided for @actionStartWorkout.
  ///
  /// In en, this message translates to:
  /// **'Start workout'**
  String get actionStartWorkout;

  /// No description provided for @actionViewSchedule.
  ///
  /// In en, this message translates to:
  /// **'View schedule'**
  String get actionViewSchedule;

  /// No description provided for @actionBrowsePrograms.
  ///
  /// In en, this message translates to:
  /// **'Browse programs'**
  String get actionBrowsePrograms;

  /// No description provided for @actionRetrySync.
  ///
  /// In en, this message translates to:
  /// **'Retry sync'**
  String get actionRetrySync;

  /// No description provided for @actionEnroll.
  ///
  /// In en, this message translates to:
  /// **'Start program'**
  String get actionEnroll;

  /// No description provided for @actionContinueProgram.
  ///
  /// In en, this message translates to:
  /// **'Continue program'**
  String get actionContinueProgram;

  /// No description provided for @actionLeaveProgram.
  ///
  /// In en, this message translates to:
  /// **'Leave program'**
  String get actionLeaveProgram;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get actionConfirm;

  /// No description provided for @actionLogSet.
  ///
  /// In en, this message translates to:
  /// **'Log set'**
  String get actionLogSet;

  /// No description provided for @actionSkipSet.
  ///
  /// In en, this message translates to:
  /// **'Skip set'**
  String get actionSkipSet;

  /// No description provided for @actionSkipRest.
  ///
  /// In en, this message translates to:
  /// **'Skip rest'**
  String get actionSkipRest;

  /// No description provided for @actionExtendRest.
  ///
  /// In en, this message translates to:
  /// **'+20 s'**
  String get actionExtendRest;

  /// No description provided for @actionExtendRestSemantics.
  ///
  /// In en, this message translates to:
  /// **'Add 20 seconds to this rest'**
  String get actionExtendRestSemantics;

  /// No description provided for @actionPreviousSet.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get actionPreviousSet;

  /// No description provided for @actionPreviousSetSemantics.
  ///
  /// In en, this message translates to:
  /// **'Back to the previous set'**
  String get actionPreviousSetSemantics;

  /// No description provided for @actionSkipExercise.
  ///
  /// In en, this message translates to:
  /// **'Skip exercise'**
  String get actionSkipExercise;

  /// No description provided for @actionSkipExerciseSemantics.
  ///
  /// In en, this message translates to:
  /// **'Skip the rest of this exercise and go to the next one'**
  String get actionSkipExerciseSemantics;

  /// No description provided for @playerSkipExerciseConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Skip this exercise?'**
  String get playerSkipExerciseConfirmTitle;

  /// No description provided for @playerSkipExerciseConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Sets logged: {done} of {total}. They are kept, and the other sets are recorded as skipped.'**
  String playerSkipExerciseConfirmBody(int done, int total);

  /// No description provided for @actionPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get actionPause;

  /// No description provided for @actionResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get actionResume;

  /// No description provided for @actionEndWorkout.
  ///
  /// In en, this message translates to:
  /// **'End workout'**
  String get actionEndWorkout;

  /// No description provided for @actionKeepGoing.
  ///
  /// In en, this message translates to:
  /// **'Keep going'**
  String get actionKeepGoing;

  /// No description provided for @actionLeaveForNow.
  ///
  /// In en, this message translates to:
  /// **'Leave for now'**
  String get actionLeaveForNow;

  /// No description provided for @actionEndOtherWorkout.
  ///
  /// In en, this message translates to:
  /// **'End the other workout and continue'**
  String get actionEndOtherWorkout;

  /// No description provided for @actionDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actionDone;

  /// No description provided for @actionKeepForLater.
  ///
  /// In en, this message translates to:
  /// **'Keep for later'**
  String get actionKeepForLater;

  /// No description provided for @actionDiscardUnsynced.
  ///
  /// In en, this message translates to:
  /// **'Discard this workout'**
  String get actionDiscardUnsynced;

  /// No description provided for @actionGoHome.
  ///
  /// In en, this message translates to:
  /// **'Go to Today'**
  String get actionGoHome;

  /// No description provided for @homeNoEnrollmentTitle.
  ///
  /// In en, this message translates to:
  /// **'No program yet'**
  String get homeNoEnrollmentTitle;

  /// No description provided for @homeNoEnrollmentBody.
  ///
  /// In en, this message translates to:
  /// **'Pick a program to see today\'s workout here.'**
  String get homeNoEnrollmentBody;

  /// No description provided for @homeRestDayTitle.
  ///
  /// In en, this message translates to:
  /// **'Rest day'**
  String get homeRestDayTitle;

  /// No description provided for @homeRestDayBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing is scheduled today.'**
  String get homeRestDayBody;

  /// No description provided for @homeNextWorkout.
  ///
  /// In en, this message translates to:
  /// **'Next workout: {label}'**
  String homeNextWorkout(String label);

  /// No description provided for @homeCatchUp.
  ///
  /// In en, this message translates to:
  /// **'You have a workout to catch up on: {label}'**
  String homeCatchUp(String label);

  /// No description provided for @homeProgramCompletedTitle.
  ///
  /// In en, this message translates to:
  /// **'Program complete'**
  String get homeProgramCompletedTitle;

  /// No description provided for @homeProgramCompletedBody.
  ///
  /// In en, this message translates to:
  /// **'Every day of this program is done. Browse programs to pick the next one.'**
  String get homeProgramCompletedBody;

  /// No description provided for @homeTodayWorkoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s workout'**
  String get homeTodayWorkoutTitle;

  /// No description provided for @homeTodayWorkoutDone.
  ///
  /// In en, this message translates to:
  /// **'Today\'s workout is done. Well done!'**
  String get homeTodayWorkoutDone;

  /// No description provided for @homeActiveWorkoutTitle.
  ///
  /// In en, this message translates to:
  /// **'A workout is in progress'**
  String get homeActiveWorkoutTitle;

  /// No description provided for @homeActiveWorkoutBody.
  ///
  /// In en, this message translates to:
  /// **'Pick up where you stopped.'**
  String get homeActiveWorkoutBody;

  /// No description provided for @homePendingSyncTitle.
  ///
  /// In en, this message translates to:
  /// **'A finished workout is waiting to sync'**
  String get homePendingSyncTitle;

  /// No description provided for @homePendingSyncBody.
  ///
  /// In en, this message translates to:
  /// **'It is saved on this device and will reach the server when you reconnect.'**
  String get homePendingSyncBody;

  /// No description provided for @homeProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} workouts done'**
  String homeProgress(int done, int total);

  /// No description provided for @homeHeaderTitle.
  ///
  /// In en, this message translates to:
  /// **'Home Workouts'**
  String get homeHeaderTitle;

  /// No description provided for @homeWeeklyGoalTitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly goal'**
  String get homeWeeklyGoalTitle;

  /// No description provided for @homeWeeklyGoalCounter.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total}'**
  String homeWeeklyGoalCounter(int done, int total);

  /// No description provided for @homeWeeklyGoalHelper.
  ///
  /// In en, this message translates to:
  /// **'{remaining, plural, =0{You reached this week\'s goal} =1{1 session left to reach your goal this week} other{{remaining} sessions left to reach your goal this week}}'**
  String homeWeeklyGoalHelper(int remaining);

  /// No description provided for @homeProgramsTitle.
  ///
  /// In en, this message translates to:
  /// **'Your challenges'**
  String get homeProgramsTitle;

  /// No description provided for @homeViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get homeViewAll;

  /// No description provided for @homeChallengeCta.
  ///
  /// In en, this message translates to:
  /// **'Start today'**
  String get homeChallengeCta;

  /// No description provided for @scheduleWeekDay.
  ///
  /// In en, this message translates to:
  /// **'Week {week} · Day {day}'**
  String scheduleWeekDay(int week, int day);

  /// No description provided for @scheduleWeek.
  ///
  /// In en, this message translates to:
  /// **'Week {week}'**
  String scheduleWeek(int week);

  /// No description provided for @scheduleDayCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get scheduleDayCompleted;

  /// No description provided for @scheduleDayToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get scheduleDayToday;

  /// No description provided for @scheduleDayUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get scheduleDayUpcoming;

  /// No description provided for @scheduleDayMissed.
  ///
  /// In en, this message translates to:
  /// **'Not done yet'**
  String get scheduleDayMissed;

  /// No description provided for @scheduleDayActiveOnServer.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get scheduleDayActiveOnServer;

  /// No description provided for @scheduleNotYourProgram.
  ///
  /// In en, this message translates to:
  /// **'This is not your active program.'**
  String get scheduleNotYourProgram;

  /// No description provided for @scheduleStartedOn.
  ///
  /// In en, this message translates to:
  /// **'Started {date}'**
  String scheduleStartedOn(String date);

  /// No description provided for @scheduleEmpty.
  ///
  /// In en, this message translates to:
  /// **'This program has no scheduled days.'**
  String get scheduleEmpty;

  /// No description provided for @programsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No programs are published yet.'**
  String get programsEmpty;

  /// No description provided for @programUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This program is not available.'**
  String get programUnavailable;

  /// No description provided for @programDurationWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week} other{{count} weeks}}'**
  String programDurationWeeks(int count);

  /// No description provided for @programSessionsPerWeek.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 session per week} other{{count} sessions per week}}'**
  String programSessionsPerWeek(int count);

  /// No description provided for @programEnrolledBadge.
  ///
  /// In en, this message translates to:
  /// **'Enrolled'**
  String get programEnrolledBadge;

  /// No description provided for @programLeaveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave this program?'**
  String get programLeaveConfirmTitle;

  /// No description provided for @programLeaveConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Your completed workouts stay in your history. You can enroll again later.'**
  String get programLeaveConfirmBody;

  /// No description provided for @programNoDescription.
  ///
  /// In en, this message translates to:
  /// **'No description available.'**
  String get programNoDescription;

  /// No description provided for @workoutEstimatedMinutes.
  ///
  /// In en, this message translates to:
  /// **'About {minutes} min'**
  String workoutEstimatedMinutes(int minutes);

  /// No description provided for @workoutExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String workoutExerciseCount(int count);

  /// No description provided for @workoutUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This workout is not available.'**
  String get workoutUnavailable;

  /// No description provided for @workoutDayNotInProgram.
  ///
  /// In en, this message translates to:
  /// **'That training day is not part of your program.'**
  String get workoutDayNotInProgram;

  /// No description provided for @workoutNoEnrollment.
  ///
  /// In en, this message translates to:
  /// **'Enroll in a program before starting a workout.'**
  String get workoutNoEnrollment;

  /// No description provided for @workoutAlreadyRunning.
  ///
  /// In en, this message translates to:
  /// **'A workout is already running. Resume it first.'**
  String get workoutAlreadyRunning;

  /// No description provided for @blockKindWarmup.
  ///
  /// In en, this message translates to:
  /// **'Warm-up'**
  String get blockKindWarmup;

  /// No description provided for @blockKindStraight.
  ///
  /// In en, this message translates to:
  /// **'Main sets'**
  String get blockKindStraight;

  /// No description provided for @blockKindCircuit.
  ///
  /// In en, this message translates to:
  /// **'Circuit'**
  String get blockKindCircuit;

  /// No description provided for @blockKindCooldown.
  ///
  /// In en, this message translates to:
  /// **'Cool-down'**
  String get blockKindCooldown;

  /// No description provided for @blockKindOther.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get blockKindOther;

  /// No description provided for @workoutRounds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 round} other{{count} rounds}}'**
  String workoutRounds(int count);

  /// No description provided for @workoutSets.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 set} other{{count} sets}}'**
  String workoutSets(int count);

  /// No description provided for @workoutTargetRepsRange.
  ///
  /// In en, this message translates to:
  /// **'{min}–{max} reps'**
  String workoutTargetRepsRange(String min, String max);

  /// No description provided for @workoutTargetReps.
  ///
  /// In en, this message translates to:
  /// **'{count} reps'**
  String workoutTargetReps(String count);

  /// No description provided for @workoutTargetSeconds.
  ///
  /// In en, this message translates to:
  /// **'{count} s'**
  String workoutTargetSeconds(String count);

  /// No description provided for @workoutTargetMetres.
  ///
  /// In en, this message translates to:
  /// **'{count} m'**
  String workoutTargetMetres(String count);

  /// No description provided for @workoutLoadKg.
  ///
  /// In en, this message translates to:
  /// **'{value} kg'**
  String workoutLoadKg(String value);

  /// No description provided for @workoutLoadLb.
  ///
  /// In en, this message translates to:
  /// **'{value} lb'**
  String workoutLoadLb(String value);

  /// No description provided for @workoutTargetUnknown.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get workoutTargetUnknown;

  /// No description provided for @workoutRestSeconds.
  ///
  /// In en, this message translates to:
  /// **'Rest {seconds} s'**
  String workoutRestSeconds(int seconds);

  /// No description provided for @workoutRestBetweenRounds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s between rounds'**
  String workoutRestBetweenRounds(int seconds);

  /// No description provided for @workoutExerciseFallback.
  ///
  /// In en, this message translates to:
  /// **'Exercise'**
  String get workoutExerciseFallback;

  /// No description provided for @workoutSubstituted.
  ///
  /// In en, this message translates to:
  /// **'Substituted'**
  String get workoutSubstituted;

  /// No description provided for @workoutPreviewBlocksTitle.
  ///
  /// In en, this message translates to:
  /// **'What you\'ll train'**
  String get workoutPreviewBlocksTitle;

  /// No description provided for @playerSetOf.
  ///
  /// In en, this message translates to:
  /// **'Set {set} of {total}'**
  String playerSetOf(int set, int total);

  /// No description provided for @playerRoundOf.
  ///
  /// In en, this message translates to:
  /// **'Round {round} of {total}'**
  String playerRoundOf(int round, int total);

  /// No description provided for @playerProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} sets'**
  String playerProgress(int done, int total);

  /// No description provided for @playerRestTitle.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get playerRestTitle;

  /// No description provided for @playerNextUp.
  ///
  /// In en, this message translates to:
  /// **'Next: {name}'**
  String playerNextUp(String name);

  /// No description provided for @playerNextTitle.
  ///
  /// In en, this message translates to:
  /// **'Next up'**
  String get playerNextTitle;

  /// No description provided for @playerRestExtended.
  ///
  /// In en, this message translates to:
  /// **'Rest extended by {seconds} s'**
  String playerRestExtended(int seconds);

  /// No description provided for @playerEditingLoggedSet.
  ///
  /// In en, this message translates to:
  /// **'Already logged. Log it again to correct it.'**
  String get playerEditingLoggedSet;

  /// No description provided for @playerPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get playerPausedTitle;

  /// No description provided for @playerGetReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Get ready'**
  String get playerGetReadyTitle;

  /// No description provided for @playerGetReadySemantics.
  ///
  /// In en, this message translates to:
  /// **'Get ready. The set starts in {seconds} s'**
  String playerGetReadySemantics(int seconds);

  /// No description provided for @actionStartNow.
  ///
  /// In en, this message translates to:
  /// **'Start now'**
  String get actionStartNow;

  /// No description provided for @playerActiveTime.
  ///
  /// In en, this message translates to:
  /// **'Active time'**
  String get playerActiveTime;

  /// No description provided for @playerRepsLabel.
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get playerRepsLabel;

  /// No description provided for @playerLoadLabel.
  ///
  /// In en, this message translates to:
  /// **'Load (kg)'**
  String get playerLoadLabel;

  /// No description provided for @playerLoadLabelImperial.
  ///
  /// In en, this message translates to:
  /// **'Load (lb)'**
  String get playerLoadLabelImperial;

  /// No description provided for @playerDistanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Distance (m)'**
  String get playerDistanceLabel;

  /// No description provided for @playerDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration (s)'**
  String get playerDurationLabel;

  /// No description provided for @playerStepperIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase {label}'**
  String playerStepperIncrease(String label);

  /// No description provided for @playerStepperDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease {label}'**
  String playerStepperDecrease(String label);

  /// No description provided for @playerOfflineNotice.
  ///
  /// In en, this message translates to:
  /// **'Offline. Your sets are saved on this device and will sync when you reconnect.'**
  String get playerOfflineNotice;

  /// No description provided for @playerSyncFailedNotice.
  ///
  /// In en, this message translates to:
  /// **'Sync failed: {message}'**
  String playerSyncFailedNotice(String message);

  /// No description provided for @playerConflictOtherSession.
  ///
  /// In en, this message translates to:
  /// **'Another workout is still open on the server. End it to continue syncing this one.'**
  String get playerConflictOtherSession;

  /// No description provided for @playerLeaveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave the workout?'**
  String get playerLeaveConfirmTitle;

  /// No description provided for @playerLeaveConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Your progress is saved. You can resume from Today.'**
  String get playerLeaveConfirmBody;

  /// No description provided for @playerAbandonConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'End this workout?'**
  String get playerAbandonConfirmTitle;

  /// No description provided for @playerAbandonConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The sets you logged are kept. The workout is recorded as not completed.'**
  String get playerAbandonConfirmBody;

  /// No description provided for @playerNoActiveWorkout.
  ///
  /// In en, this message translates to:
  /// **'No workout is running.'**
  String get playerNoActiveWorkout;

  /// No description provided for @playerResumedNotice.
  ///
  /// In en, this message translates to:
  /// **'Resumed where you stopped. The timer was paused while the app was closed.'**
  String get playerResumedNotice;

  /// No description provided for @playerMediaVideoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Video playback is not available in this build.'**
  String get playerMediaVideoUnavailable;

  /// No description provided for @playerInstructionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get playerInstructionsLabel;

  /// No description provided for @playerInstructionsStepsTitle.
  ///
  /// In en, this message translates to:
  /// **'How to perform'**
  String get playerInstructionsStepsTitle;

  /// No description provided for @playerInstructionsCuesTitle.
  ///
  /// In en, this message translates to:
  /// **'Coaching cues'**
  String get playerInstructionsCuesTitle;

  /// No description provided for @playerInstructionsClose.
  ///
  /// In en, this message translates to:
  /// **'Back to exercise'**
  String get playerInstructionsClose;

  /// No description provided for @playerLoggedSets.
  ///
  /// In en, this message translates to:
  /// **'Logged sets'**
  String get playerLoggedSets;

  /// No description provided for @playerLoggedSetLine.
  ///
  /// In en, this message translates to:
  /// **'Set {set}: {value}'**
  String playerLoggedSetLine(int set, String value);

  /// No description provided for @playerSkippedSet.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get playerSkippedSet;

  /// No description provided for @setOutcomeCreated.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get setOutcomeCreated;

  /// No description provided for @setOutcomeUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get setOutcomeUpdated;

  /// No description provided for @setOutcomeUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Already saved'**
  String get setOutcomeUnchanged;

  /// No description provided for @setSyncPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync'**
  String get setSyncPending;

  /// No description provided for @setSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Not saved: {message}'**
  String setSyncFailed(String message);

  /// No description provided for @summaryCompletedTitle.
  ///
  /// In en, this message translates to:
  /// **'Workout complete'**
  String get summaryCompletedTitle;

  /// No description provided for @summaryAbandonedTitle.
  ///
  /// In en, this message translates to:
  /// **'Workout ended early'**
  String get summaryAbandonedTitle;

  /// No description provided for @summaryFinishingTitle.
  ///
  /// In en, this message translates to:
  /// **'Finishing up…'**
  String get summaryFinishingTitle;

  /// No description provided for @summaryActiveDuration.
  ///
  /// In en, this message translates to:
  /// **'Active time {duration}'**
  String summaryActiveDuration(String duration);

  /// No description provided for @summaryCompletedSets.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 set completed} other{{count} sets completed}}'**
  String summaryCompletedSets(int count);

  /// No description provided for @summarySkippedSets.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No sets skipped} =1{1 set skipped} other{{count} sets skipped}}'**
  String summarySkippedSets(int count);

  /// No description provided for @summaryTotalReps.
  ///
  /// In en, this message translates to:
  /// **'{count} reps in total'**
  String summaryTotalReps(int count);

  /// No description provided for @summaryTotalVolume.
  ///
  /// In en, this message translates to:
  /// **'{kg} kg total volume'**
  String summaryTotalVolume(String kg);

  /// No description provided for @summaryTotalVolumeImperial.
  ///
  /// In en, this message translates to:
  /// **'{lb} lb total volume'**
  String summaryTotalVolumeImperial(String lb);

  /// No description provided for @summaryTotalDuration.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s of timed work'**
  String summaryTotalDuration(int seconds);

  /// No description provided for @summarySyncPendingBody.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device. Waiting for the server to confirm.'**
  String get summarySyncPendingBody;

  /// No description provided for @summarySyncedBody.
  ///
  /// In en, this message translates to:
  /// **'Saved to your history.'**
  String get summarySyncedBody;

  /// No description provided for @summarySyncFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server: {message}'**
  String summarySyncFailedBody(String message);

  /// No description provided for @summaryLocalTotalsNote.
  ///
  /// In en, this message translates to:
  /// **'Totals are from this device until the server confirms.'**
  String get summaryLocalTotalsNote;

  /// No description provided for @summaryProgramCompleted.
  ///
  /// In en, this message translates to:
  /// **'That was the last workout of your program. Program complete!'**
  String get summaryProgramCompleted;

  /// No description provided for @summaryPlanProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan progress'**
  String get summaryPlanProgressTitle;

  /// No description provided for @summaryDiscardConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this workout?'**
  String get summaryDiscardConfirmTitle;

  /// No description provided for @summaryDiscardConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'It has not reached the server and will not appear in your history.'**
  String get summaryDiscardConfirmBody;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get navHome;

  /// No description provided for @navExercises.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get navExercises;

  /// No description provided for @navPrograms.
  ///
  /// In en, this message translates to:
  /// **'Programs'**
  String get navPrograms;

  /// No description provided for @navProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get navProgress;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// SD1-D01 four-tab bottom navigation, first destination (Navigation/Bottom 6:31/65:177); routes to AzmRoutes.homePath.
  ///
  /// In en, this message translates to:
  /// **'Train'**
  String get shellTabTrain;

  /// SD1-D01 bottom navigation, second destination; routes to AzmRoutes.exercisesPath.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get shellTabDiscover;

  /// SD1-D01 bottom navigation, third destination; routes to AzmRoutes.progressPath.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get shellTabReports;

  /// SD1-D01 bottom navigation, fourth destination; routes to AzmRoutes.profilePath.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get shellTabSettings;

  /// No description provided for @screenLaunch.
  ///
  /// In en, this message translates to:
  /// **'Starting AZM'**
  String get screenLaunch;

  /// SYS-01 (86:268) launch tagline, authored English copy (D-020): the frame carries only the Arabic 'ابدأ اليوم. استمر بعزم.'
  ///
  /// In en, this message translates to:
  /// **'Start today. Keep going with resolve.'**
  String get launchTagline;

  /// No description provided for @screenAuth.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get screenAuth;

  /// No description provided for @screenOnboarding.
  ///
  /// In en, this message translates to:
  /// **'Set up your training'**
  String get screenOnboarding;

  /// No description provided for @screenExerciseDetail.
  ///
  /// In en, this message translates to:
  /// **'Exercise'**
  String get screenExerciseDetail;

  /// No description provided for @screenProgramDetail.
  ///
  /// In en, this message translates to:
  /// **'Program'**
  String get screenProgramDetail;

  /// No description provided for @screenSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get screenSchedule;

  /// No description provided for @screenWorkoutPreview.
  ///
  /// In en, this message translates to:
  /// **'Workout preview'**
  String get screenWorkoutPreview;

  /// No description provided for @screenWorkoutPlayer.
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get screenWorkoutPlayer;

  /// No description provided for @screenWorkoutSummary.
  ///
  /// In en, this message translates to:
  /// **'Workout summary'**
  String get screenWorkoutSummary;

  /// No description provided for @screenHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get screenHistory;

  /// No description provided for @historyEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Your workout history will show up here once you finish your first session.'**
  String get historyEmptyBody;

  /// No description provided for @historyNoEnrollmentBody.
  ///
  /// In en, this message translates to:
  /// **'Enroll in a program to start building your workout history.'**
  String get historyNoEnrollmentBody;

  /// No description provided for @historySessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent sessions'**
  String get historySessionsTitle;

  /// No description provided for @historySessionStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get historySessionStatusCompleted;

  /// No description provided for @historySessionStatusAbandoned.
  ///
  /// In en, this message translates to:
  /// **'Ended early'**
  String get historySessionStatusAbandoned;

  /// No description provided for @historySessionStatusActive.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get historySessionStatusActive;

  /// No description provided for @progressStreakTitle.
  ///
  /// In en, this message translates to:
  /// **'Current streak'**
  String get progressStreakTitle;

  /// No description provided for @progressStreakDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No streak yet} =1{1 day trained in a row} other{{count} days trained in a row}}'**
  String progressStreakDays(int count);

  /// No description provided for @progressStreakCompletedToday.
  ///
  /// In en, this message translates to:
  /// **'Workout done today'**
  String get progressStreakCompletedToday;

  /// No description provided for @progressWeeklyGoalNoTarget.
  ///
  /// In en, this message translates to:
  /// **'Set a weekly training-day goal in onboarding to track this.'**
  String get progressWeeklyGoalNoTarget;

  /// No description provided for @progressSessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get progressSessionsTitle;

  /// No description provided for @progressSessionsCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get progressSessionsCompleted;

  /// No description provided for @progressSessionsAbandoned.
  ///
  /// In en, this message translates to:
  /// **'Ended early'**
  String get progressSessionsAbandoned;

  /// No description provided for @progressActiveDuration.
  ///
  /// In en, this message translates to:
  /// **'Active time'**
  String get progressActiveDuration;

  /// No description provided for @progressSetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Sets'**
  String get progressSetsTitle;

  /// No description provided for @progressSetsCompleted.
  ///
  /// In en, this message translates to:
  /// **'Sets completed'**
  String get progressSetsCompleted;

  /// No description provided for @progressSetsSkipped.
  ///
  /// In en, this message translates to:
  /// **'Sets skipped'**
  String get progressSetsSkipped;

  /// No description provided for @progressTotalReps.
  ///
  /// In en, this message translates to:
  /// **'Total reps'**
  String get progressTotalReps;

  /// No description provided for @progressTotalVolume.
  ///
  /// In en, this message translates to:
  /// **'Total load (kg)'**
  String get progressTotalVolume;

  /// No description provided for @progressTotalVolumeImperial.
  ///
  /// In en, this message translates to:
  /// **'Total load (lb)'**
  String get progressTotalVolumeImperial;

  /// No description provided for @progressProgramsTitle.
  ///
  /// In en, this message translates to:
  /// **'Programs'**
  String get progressProgramsTitle;

  /// No description provided for @progressNoProgramsBody.
  ///
  /// In en, this message translates to:
  /// **'Start a program to see your progress here.'**
  String get progressNoProgramsBody;

  /// No description provided for @progressUnnamedProgram.
  ///
  /// In en, this message translates to:
  /// **'Program'**
  String get progressUnnamedProgram;

  /// No description provided for @progressProgramDaysCounter.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} days'**
  String progressProgramDaysCounter(int done, int total);

  /// No description provided for @progressProgramStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get progressProgramStatusActive;

  /// No description provided for @progressProgramStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get progressProgramStatusCompleted;

  /// No description provided for @progressProgramStatusAbandoned.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get progressProgramStatusAbandoned;

  /// No description provided for @screenNotFound.
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get screenNotFound;

  /// Body text of the placeholder screens the S05 router wires up.
  ///
  /// In en, this message translates to:
  /// **'This screen is part of the S05 foundation. Its content arrives in a later session.'**
  String get foundationPlaceholder;

  /// No description provided for @foundationBackendMock.
  ///
  /// In en, this message translates to:
  /// **'Mock backend (contract fixtures)'**
  String get foundationBackendMock;

  /// Shows the matched route path on a placeholder screen.
  ///
  /// In en, this message translates to:
  /// **'Route: {path}'**
  String foundationRoute(String path);

  /// Generic fallback for the network client kind.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your network and try again.'**
  String get error_kind_network;

  /// No description provided for @error_kind_auth_expired.
  ///
  /// In en, this message translates to:
  /// **'Your session expired. Sign in again to continue.'**
  String get error_kind_auth_expired;

  /// No description provided for @error_kind_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You do not have access to this.'**
  String get error_kind_forbidden;

  /// No description provided for @error_kind_not_found.
  ///
  /// In en, this message translates to:
  /// **'This is no longer available.'**
  String get error_kind_not_found;

  /// No description provided for @error_kind_conflict.
  ///
  /// In en, this message translates to:
  /// **'This changed elsewhere. Refresh and try again.'**
  String get error_kind_conflict;

  /// No description provided for @error_kind_validation.
  ///
  /// In en, this message translates to:
  /// **'Some of the details are not valid.'**
  String get error_kind_validation;

  /// No description provided for @error_kind_precondition.
  ///
  /// In en, this message translates to:
  /// **'Finish the earlier step first.'**
  String get error_kind_precondition;

  /// No description provided for @error_kind_server.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong on our side. Try again shortly.'**
  String get error_kind_server;

  /// No description provided for @error_kind_unknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get error_kind_unknown;

  /// No description provided for @error_auth_required.
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue.'**
  String get error_auth_required;

  /// No description provided for @error_entitlement_required.
  ///
  /// In en, this message translates to:
  /// **'This content is not included in your access.'**
  String get error_entitlement_required;

  /// No description provided for @error_release_not_available.
  ///
  /// In en, this message translates to:
  /// **'This content is no longer published.'**
  String get error_release_not_available;

  /// No description provided for @error_enrollment_not_found.
  ///
  /// In en, this message translates to:
  /// **'That enrollment no longer exists.'**
  String get error_enrollment_not_found;

  /// No description provided for @error_program_day_not_found.
  ///
  /// In en, this message translates to:
  /// **'That training day is not part of your program.'**
  String get error_program_day_not_found;

  /// No description provided for @error_session_not_found.
  ///
  /// In en, this message translates to:
  /// **'That workout was not found.'**
  String get error_session_not_found;

  /// No description provided for @error_enrollment_active_exists.
  ///
  /// In en, this message translates to:
  /// **'You are already enrolled in a program. Leave it before starting another.'**
  String get error_enrollment_active_exists;

  /// No description provided for @error_enrollment_not_active.
  ///
  /// In en, this message translates to:
  /// **'That enrollment is no longer active.'**
  String get error_enrollment_not_active;

  /// No description provided for @error_session_active_exists.
  ///
  /// In en, this message translates to:
  /// **'A workout is already running. Resume it or end it first.'**
  String get error_session_active_exists;

  /// No description provided for @error_session_not_active.
  ///
  /// In en, this message translates to:
  /// **'That workout is no longer running.'**
  String get error_session_not_active;

  /// No description provided for @error_set_slot_conflict.
  ///
  /// In en, this message translates to:
  /// **'That set was already recorded.'**
  String get error_set_slot_conflict;

  /// No description provided for @error_idempotency_payload_mismatch.
  ///
  /// In en, this message translates to:
  /// **'This request does not match the one already sent.'**
  String get error_idempotency_payload_mismatch;

  /// No description provided for @error_onboarding_incomplete.
  ///
  /// In en, this message translates to:
  /// **'Finish setting up your profile first.'**
  String get error_onboarding_incomplete;

  /// No description provided for @error_consents_missing.
  ///
  /// In en, this message translates to:
  /// **'Accept the required documents to continue.'**
  String get error_consents_missing;

  /// No description provided for @error_payload_too_large.
  ///
  /// In en, this message translates to:
  /// **'Too much data was sent at once.'**
  String get error_payload_too_large;

  /// No description provided for @error_invalid_argument.
  ///
  /// In en, this message translates to:
  /// **'A required value was missing.'**
  String get error_invalid_argument;

  /// No description provided for @error_timestamp_out_of_range.
  ///
  /// In en, this message translates to:
  /// **'That time is outside the allowed range.'**
  String get error_timestamp_out_of_range;

  /// No description provided for @error_session_duration_invalid.
  ///
  /// In en, this message translates to:
  /// **'The workout duration is not valid.'**
  String get error_session_duration_invalid;

  /// No description provided for @error_substitution_invalid.
  ///
  /// In en, this message translates to:
  /// **'That exercise cannot replace the prescribed one.'**
  String get error_substitution_invalid;

  /// No description provided for @error_set_log_invalid.
  ///
  /// In en, this message translates to:
  /// **'One of the recorded sets is not valid.'**
  String get error_set_log_invalid;

  /// No description provided for @error_consent_version_not_current.
  ///
  /// In en, this message translates to:
  /// **'These documents were updated. Reload and accept the current version.'**
  String get error_consent_version_not_current;

  /// No description provided for @error_profile_timezone_invalid.
  ///
  /// In en, this message translates to:
  /// **'That time zone is not recognised.'**
  String get error_profile_timezone_invalid;

  /// No description provided for @error_profile_invalid.
  ///
  /// In en, this message translates to:
  /// **'Some profile details are not valid.'**
  String get error_profile_invalid;

  /// S14-D06: the enrolled release was superseded; the enrollment keeps running on it.
  ///
  /// In en, this message translates to:
  /// **'Program updated'**
  String get programUpdatedTitle;

  /// No description provided for @programUpdatedBody.
  ///
  /// In en, this message translates to:
  /// **'A newer version of this program was published. Your current plan continues unchanged and your progress is kept.'**
  String get programUpdatedBody;

  /// No description provided for @playerStartRefusedNotice.
  ///
  /// In en, this message translates to:
  /// **'This workout cannot be recorded: {message}'**
  String playerStartRefusedNotice(String message);

  /// No description provided for @summaryClosedElsewhere.
  ///
  /// In en, this message translates to:
  /// **'This workout was closed from another device or session. The server\'s record is shown.'**
  String get summaryClosedElsewhere;

  /// No description provided for @authResetRequestedTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get authResetRequestedTitle;

  /// No description provided for @settingsRowLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsRowLanguage;

  /// No description provided for @settingsRowTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get settingsRowTheme;

  /// No description provided for @settingsRowSounds.
  ///
  /// In en, this message translates to:
  /// **'Sounds'**
  String get settingsRowSounds;

  /// No description provided for @settingsRowPrivacyTerms.
  ///
  /// In en, this message translates to:
  /// **'Privacy & terms'**
  String get settingsRowPrivacyTerms;

  /// No description provided for @settingsRowAbout.
  ///
  /// In en, this message translates to:
  /// **'About AZM'**
  String get settingsRowAbout;

  /// No description provided for @settingsRowWeeklyGoal.
  ///
  /// In en, this message translates to:
  /// **'Weekly goal'**
  String get settingsRowWeeklyGoal;

  /// No description provided for @settingsRowAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsRowAccount;

  /// No description provided for @settingsAccountCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account'**
  String get settingsAccountCardTitle;

  /// No description provided for @settingsNoDisplayName.
  ///
  /// In en, this message translates to:
  /// **'No display name yet'**
  String get settingsNoDisplayName;

  /// No description provided for @settingsAboutVersionRow.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsAboutVersionRow;

  /// No description provided for @settingsAboutVersionValue.
  ///
  /// In en, this message translates to:
  /// **'0.1'**
  String get settingsAboutVersionValue;

  /// No description provided for @settingsAboutSupportRow.
  ///
  /// In en, this message translates to:
  /// **'Contact and support'**
  String get settingsAboutSupportRow;

  /// No description provided for @settingsAboutSupportValue.
  ///
  /// In en, this message translates to:
  /// **'support@azm.app'**
  String get settingsAboutSupportValue;

  /// No description provided for @settingsAboutLicensesRow.
  ///
  /// In en, this message translates to:
  /// **'Licenses'**
  String get settingsAboutLicensesRow;

  /// No description provided for @settingsAboutWebsiteRow.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get settingsAboutWebsiteRow;

  /// No description provided for @settingsAboutWebsiteComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Added before launch'**
  String get settingsAboutWebsiteComingSoon;

  /// No description provided for @settingsAccountSignedInBadge.
  ///
  /// In en, this message translates to:
  /// **'You\'re signed in'**
  String get settingsAccountSignedInBadge;

  /// No description provided for @settingsAccountDeleteRowTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage data and delete account'**
  String get settingsAccountDeleteRowTitle;

  /// No description provided for @settingsAccountDeleteRowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account and all of its data'**
  String get settingsAccountDeleteRowSubtitle;

  /// No description provided for @settingsWeeklyGoalHint.
  ///
  /// In en, this message translates to:
  /// **'Choose how many days you want to train each week. You can change this later.'**
  String get settingsWeeklyGoalHint;

  /// No description provided for @actionSaveGoal.
  ///
  /// In en, this message translates to:
  /// **'Save goal'**
  String get actionSaveGoal;

  /// No description provided for @homeSuggestedProgramTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggested program'**
  String get homeSuggestedProgramTitle;

  /// No description provided for @programSuitsYou.
  ///
  /// In en, this message translates to:
  /// **'Suits you'**
  String get programSuitsYou;

  /// No description provided for @actionViewProgram.
  ///
  /// In en, this message translates to:
  /// **'View program'**
  String get actionViewProgram;

  /// No description provided for @actionChooseNextProgram.
  ///
  /// In en, this message translates to:
  /// **'Choose your next program'**
  String get actionChooseNextProgram;

  /// No description provided for @homeChallengeDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get homeChallengeDetails;

  /// App bar title of the D-029 "before you start" consent screen.
  ///
  /// In en, this message translates to:
  /// **'Before you start'**
  String get welcomeTitle;

  /// No description provided for @welcomeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Your first workout, no account needed'**
  String get welcomeHeadline;

  /// No description provided for @welcomeIntro.
  ///
  /// In en, this message translates to:
  /// **'Confirm the four points below to train as a guest. You can save your progress with Google or email afterwards.'**
  String get welcomeIntro;

  /// No description provided for @welcomeConsentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Please confirm each one'**
  String get welcomeConsentsTitle;

  /// Discloses guest retention (30 idle days, ADR-0008 §3) and Google as optional (§5).
  ///
  /// In en, this message translates to:
  /// **'As a guest, your training data is kept on AZM\'s servers under an anonymous ID and deleted after 30 days without use. Saving your progress with Google or an email keeps it. Google is optional. Details are in the privacy policy.'**
  String get welcomeGuestNote;

  /// No description provided for @welcomeStart.
  ///
  /// In en, this message translates to:
  /// **'Start training'**
  String get welcomeStart;

  /// No description provided for @welcomeStartHint.
  ///
  /// In en, this message translates to:
  /// **'Tick all four to continue.'**
  String get welcomeStartHint;

  /// No description provided for @welcomeHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get welcomeHaveAccount;

  /// No description provided for @welcomeOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Connect to the internet to start; nothing has been saved yet.'**
  String get welcomeOfflineMessage;

  /// No description provided for @authActionContinueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get authActionContinueWithGoogle;

  /// No description provided for @authLinkStartAsGuest.
  ///
  /// In en, this message translates to:
  /// **'New to AZM? Start without an account'**
  String get authLinkStartAsGuest;

  /// No description provided for @authErrorIdentityAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'This Google account already belongs to another AZM account.'**
  String get authErrorIdentityAlreadyExists;

  /// No description provided for @authErrorGoogleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in isn\'t available right now.'**
  String get authErrorGoogleUnavailable;

  /// No description provided for @authErrorGoogleCancelled.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in was cancelled.'**
  String get authErrorGoogleCancelled;

  /// No description provided for @onboardingGuestIntro.
  ///
  /// In en, this message translates to:
  /// **'Three quick questions so we can suggest a programme. We picked a gentle start; change anything you like.'**
  String get onboardingGuestIntro;

  /// No description provided for @saveProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Save your progress'**
  String get saveProgressTitle;

  /// No description provided for @saveProgressBody.
  ///
  /// In en, this message translates to:
  /// **'You\'re training as a guest. Link Google or an email so your history stays yours on any phone.'**
  String get saveProgressBody;

  /// No description provided for @saveProgressGuestRetention.
  ///
  /// In en, this message translates to:
  /// **'Guest data is deleted after 30 days without use.'**
  String get saveProgressGuestRetention;

  /// No description provided for @saveProgressOrEmail.
  ///
  /// In en, this message translates to:
  /// **'or use your email'**
  String get saveProgressOrEmail;

  /// No description provided for @saveProgressWithEmail.
  ///
  /// In en, this message translates to:
  /// **'Save with email'**
  String get saveProgressWithEmail;

  /// No description provided for @saveProgressNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get saveProgressNotNow;

  /// No description provided for @saveProgressEmailSentTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your inbox'**
  String get saveProgressEmailSentTitle;

  /// Shown after a guest asked to link an email.
  ///
  /// In en, this message translates to:
  /// **'We sent a link to {email}. Open it on this phone to finish saving your progress, then set a password in Settings → Account.'**
  String saveProgressEmailSentBody(String email);

  /// No description provided for @saveProgressSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Progress saved'**
  String get saveProgressSavedTitle;

  /// No description provided for @saveProgressSavedBody.
  ///
  /// In en, this message translates to:
  /// **'Your history is now linked to your account. Nothing was lost.'**
  String get saveProgressSavedBody;

  /// No description provided for @saveProgressConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'This account already exists'**
  String get saveProgressConflictTitle;

  /// Identity conflict: no merge in the MVP (ADR-0008 §1).
  ///
  /// In en, this message translates to:
  /// **'That email or Google account already belongs to an AZM account. Accounts can\'t be merged: if you sign in to it, the progress you made on this phone as a guest will not move with you.'**
  String get saveProgressConflictBody;

  /// No description provided for @saveProgressConflictWorkoutRunning.
  ///
  /// In en, this message translates to:
  /// **'Finish or end your current workout first.'**
  String get saveProgressConflictWorkoutRunning;

  /// No description provided for @saveProgressConflictSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to that account'**
  String get saveProgressConflictSignIn;

  /// No description provided for @saveProgressConflictKeepGuest.
  ///
  /// In en, this message translates to:
  /// **'Keep training as a guest'**
  String get saveProgressConflictKeepGuest;

  /// No description provided for @settingsAccountGuestBadge.
  ///
  /// In en, this message translates to:
  /// **'You\'re training as a guest'**
  String get settingsAccountGuestBadge;

  /// No description provided for @settingsAccountSetPassword.
  ///
  /// In en, this message translates to:
  /// **'Set a password'**
  String get settingsAccountSetPassword;

  /// No description provided for @settingsAccountSavePassword.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get settingsAccountSavePassword;

  /// No description provided for @settingsAccountPasswordSaved.
  ///
  /// In en, this message translates to:
  /// **'Password saved.'**
  String get settingsAccountPasswordSaved;

  /// Progress label shown above each SF3c onboarding question (DEF-21).
  ///
  /// In en, this message translates to:
  /// **'Question {current} of {total}'**
  String onboardingStepProgress(int current, int total);

  /// No description provided for @actionNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get actionNext;

  /// No description provided for @actionBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get actionBack;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @onboardingPlanReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your plan is ready'**
  String get onboardingPlanReadyTitle;

  /// No description provided for @onboardingPlanReadySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Here\'s what we\'ll start you on. You can change anything in Settings later.'**
  String get onboardingPlanReadySubtitle;

  /// No description provided for @onboardingPlanReadyGoalRow.
  ///
  /// In en, this message translates to:
  /// **'Goal: {value}'**
  String onboardingPlanReadyGoalRow(String value);

  /// No description provided for @onboardingPlanReadyLevelRow.
  ///
  /// In en, this message translates to:
  /// **'Level: {value}'**
  String onboardingPlanReadyLevelRow(String value);

  /// No description provided for @onboardingPlanReadyEquipmentRow.
  ///
  /// In en, this message translates to:
  /// **'Equipment: {value}'**
  String onboardingPlanReadyEquipmentRow(String value);

  /// No description provided for @onboardingPlanReadyDaysRow.
  ///
  /// In en, this message translates to:
  /// **'Training days: {value}'**
  String onboardingPlanReadyDaysRow(String value);

  /// No description provided for @onboardingPlanReadyDurationRow.
  ///
  /// In en, this message translates to:
  /// **'Session length: {value}'**
  String onboardingPlanReadyDurationRow(String value);

  /// No description provided for @onboardingPlanReadyNoEquipment.
  ///
  /// In en, this message translates to:
  /// **'Bodyweight only'**
  String get onboardingPlanReadyNoEquipment;

  /// No description provided for @onboardingGoalsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No goals to choose from'**
  String get onboardingGoalsEmptyTitle;

  /// No description provided for @onboardingGoalsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load any goals. Check your connection and try again.'**
  String get onboardingGoalsEmptyMessage;

  /// No description provided for @onboardingEquipmentEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'No equipment options to show. Most exercises use just your bodyweight, so you can continue.'**
  String get onboardingEquipmentEmptyMessage;

  /// No description provided for @paywallTitle.
  ///
  /// In en, this message translates to:
  /// **'Train without limits with Premium'**
  String get paywallTitle;

  /// No description provided for @paywallSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every programme, now and as new ones arrive.'**
  String get paywallSubtitle;

  /// No description provided for @paywallBenefitPrograms.
  ///
  /// In en, this message translates to:
  /// **'All Premium programmes, including dumbbell strength and advanced conditioning'**
  String get paywallBenefitPrograms;

  /// No description provided for @paywallBenefitNew.
  ///
  /// In en, this message translates to:
  /// **'New programmes as they are released'**
  String get paywallBenefitNew;

  /// No description provided for @paywallBenefitFreeStays.
  ///
  /// In en, this message translates to:
  /// **'The exercise library, the free programmes and your history stay free'**
  String get paywallBenefitFreeStays;

  /// No description provided for @paywallClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get paywallClose;

  /// No description provided for @paywallPlanAnnual.
  ///
  /// In en, this message translates to:
  /// **'Annual'**
  String get paywallPlanAnnual;

  /// No description provided for @paywallPlanMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get paywallPlanMonthly;

  /// No description provided for @paywallAnnualTrialTerms.
  ///
  /// In en, this message translates to:
  /// **'{days}-day free trial, then {price} a year. Renews every year until you cancel.'**
  String paywallAnnualTrialTerms(int days, String price);

  /// No description provided for @paywallAnnualTerms.
  ///
  /// In en, this message translates to:
  /// **'{price} a year. Renews every year until you cancel.'**
  String paywallAnnualTerms(String price);

  /// No description provided for @paywallMonthlyTerms.
  ///
  /// In en, this message translates to:
  /// **'{price} a month. Renews every month until you cancel.'**
  String paywallMonthlyTerms(String price);

  /// No description provided for @paywallRenewalTerms.
  ///
  /// In en, this message translates to:
  /// **'Payment is charged to your Google Play account. The subscription renews automatically unless you cancel at least 24 hours before the period ends. Cancel any time in Google Play.'**
  String get paywallRenewalTerms;

  /// No description provided for @paywallPlansError.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load the plans from the store. Check your connection and try again.'**
  String get paywallPlansError;

  /// No description provided for @paywallPlansEmpty.
  ///
  /// In en, this message translates to:
  /// **'No plans are available right now.'**
  String get paywallPlansEmpty;

  /// No description provided for @paywallPurchase.
  ///
  /// In en, this message translates to:
  /// **'Subscribe'**
  String get paywallPurchase;

  /// No description provided for @paywallComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get paywallComingSoon;

  /// No description provided for @paywallComingSoonBody.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions open soon. Nothing is charged today.'**
  String get paywallComingSoonBody;

  /// No description provided for @paywallRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get paywallRestore;

  /// No description provided for @paywallRestoreDone.
  ///
  /// In en, this message translates to:
  /// **'Your purchases were restored.'**
  String get paywallRestoreDone;

  /// No description provided for @paywallRestoreNone.
  ///
  /// In en, this message translates to:
  /// **'No purchases to restore for this account.'**
  String get paywallRestoreNone;

  /// No description provided for @paywallRestoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Restoring purchases isn\'t available right now. Try again later.'**
  String get paywallRestoreUnavailable;

  /// No description provided for @paywallGuestTitle.
  ///
  /// In en, this message translates to:
  /// **'Save your progress first'**
  String get paywallGuestTitle;

  /// No description provided for @paywallGuestBody.
  ///
  /// In en, this message translates to:
  /// **'A subscription belongs to an account. Save your progress so Premium stays yours on any device.'**
  String get paywallGuestBody;

  /// No description provided for @paywallGuestAction.
  ///
  /// In en, this message translates to:
  /// **'Save progress'**
  String get paywallGuestAction;

  /// No description provided for @paywallFoundersTitle.
  ///
  /// In en, this message translates to:
  /// **'Founders\' membership'**
  String get paywallFoundersTitle;

  /// No description provided for @paywallFoundersBody.
  ///
  /// In en, this message translates to:
  /// **'You have Premium until {date}.'**
  String paywallFoundersBody(String date);

  /// No description provided for @paywallFoundersEndingBody.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Your founders\' membership ends today ({date}).} =1{Your founders\' membership ends in 1 day, on {date}.} other{Your founders\' membership ends in {days} days, on {date}.}} After that, the free programmes stay yours.'**
  String paywallFoundersEndingBody(int days, String date);

  /// No description provided for @paywallPremiumBadge.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get paywallPremiumBadge;

  /// No description provided for @paywallLockedBody.
  ///
  /// In en, this message translates to:
  /// **'This programme is part of Premium. You can browse it; enrolling needs Premium.'**
  String get paywallLockedBody;

  /// No description provided for @paywallUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock with Premium'**
  String get paywallUnlockAction;

  /// No description provided for @freeWorkoutDiscoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Ready workouts'**
  String get freeWorkoutDiscoverTitle;

  /// No description provided for @freeWorkoutDiscoverSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick a body area and level and train without a programme'**
  String get freeWorkoutDiscoverSubtitle;

  /// No description provided for @freeWorkoutListTitle.
  ///
  /// In en, this message translates to:
  /// **'Ready workouts'**
  String get freeWorkoutListTitle;

  /// No description provided for @freeWorkoutFocusLabel.
  ///
  /// In en, this message translates to:
  /// **'Body area'**
  String get freeWorkoutFocusLabel;

  /// No description provided for @freeWorkoutLevelLabel.
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get freeWorkoutLevelLabel;

  /// No description provided for @freeWorkoutFocusFullBody.
  ///
  /// In en, this message translates to:
  /// **'Full body'**
  String get freeWorkoutFocusFullBody;

  /// No description provided for @freeWorkoutFocusUpperBody.
  ///
  /// In en, this message translates to:
  /// **'Upper body'**
  String get freeWorkoutFocusUpperBody;

  /// No description provided for @freeWorkoutFocusLowerBody.
  ///
  /// In en, this message translates to:
  /// **'Lower body'**
  String get freeWorkoutFocusLowerBody;

  /// No description provided for @freeWorkoutFocusCore.
  ///
  /// In en, this message translates to:
  /// **'Core'**
  String get freeWorkoutFocusCore;

  /// No description provided for @freeWorkoutFocusConditioning.
  ///
  /// In en, this message translates to:
  /// **'Conditioning'**
  String get freeWorkoutFocusConditioning;

  /// No description provided for @freeWorkoutRowMeta.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 min} other{{minutes} min}} · {level}'**
  String freeWorkoutRowMeta(int minutes, String level);

  /// No description provided for @freeWorkoutPremium.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get freeWorkoutPremium;

  /// No description provided for @freeWorkoutLockedLabel.
  ///
  /// In en, this message translates to:
  /// **'{title}, Premium, locked'**
  String freeWorkoutLockedLabel(String title);

  /// No description provided for @freeWorkoutEmptyCellTitle.
  ///
  /// In en, this message translates to:
  /// **'No workout at this level yet'**
  String get freeWorkoutEmptyCellTitle;

  /// No description provided for @freeWorkoutEmptyCellMessage.
  ///
  /// In en, this message translates to:
  /// **'Try another level for this body area.'**
  String get freeWorkoutEmptyCellMessage;

  /// No description provided for @freeWorkoutEmptyCellAction.
  ///
  /// In en, this message translates to:
  /// **'Show {level}'**
  String freeWorkoutEmptyCellAction(String level);

  /// No description provided for @freeWorkoutOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get freeWorkoutOfflineTitle;

  /// No description provided for @freeWorkoutOfflineMessage.
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to see the ready workouts.'**
  String get freeWorkoutOfflineMessage;

  /// No description provided for @freeWorkoutErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the workouts'**
  String get freeWorkoutErrorTitle;

  /// No description provided for @freeWorkoutHistoryChip.
  ///
  /// In en, this message translates to:
  /// **'Free workout'**
  String get freeWorkoutHistoryChip;

  /// No description provided for @freeWorkoutNotFound.
  ///
  /// In en, this message translates to:
  /// **'This workout is no longer available.'**
  String get freeWorkoutNotFound;

  /// SR6/RFC-0002: the local reminder notification title. Static: no name, streak, weight or workout title (TM-30).
  ///
  /// In en, this message translates to:
  /// **'Your workout time'**
  String get reminderNotificationTitle;

  /// The reminder notification body. Static (TM-30), never promotional.
  ///
  /// In en, this message translates to:
  /// **'Today\'s session is ready — a few minutes is enough.'**
  String get reminderNotificationBody;

  /// The notification's 30-minute snooze action (SR6b).
  ///
  /// In en, this message translates to:
  /// **'Remind me in 30 min'**
  String get reminderSnoozeAction;

  /// The Android notification channel name shown in system settings.
  ///
  /// In en, this message translates to:
  /// **'Workout reminders'**
  String get reminderChannelName;

  /// The Android notification channel description.
  ///
  /// In en, this message translates to:
  /// **'Reminders at the workout times you chose.'**
  String get reminderChannelDescription;

  /// The Settings row that opens the reminders list (SET-04).
  ///
  /// In en, this message translates to:
  /// **'Workout reminders'**
  String get reminderSettingsRow;

  /// Settings row value: at least one reminder is on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get reminderSettingsValueOn;

  /// Settings row value: no reminder is on.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get reminderSettingsValueOff;

  /// Settings row value (badge): reminders are saved but the OS permission is off.
  ///
  /// In en, this message translates to:
  /// **'Notifications off'**
  String get reminderSettingsValueSilenced;

  /// SET-04 empty state title.
  ///
  /// In en, this message translates to:
  /// **'No reminders yet'**
  String get reminderEmptyTitle;

  /// SET-04 empty state value line.
  ///
  /// In en, this message translates to:
  /// **'A reminder at the time and on the days that suit your training. It arrives around that time and turns off with one tap.'**
  String get reminderEmptyBody;

  /// SET-04 primary action.
  ///
  /// In en, this message translates to:
  /// **'Add a reminder'**
  String get reminderAddAction;

  /// Shown when the five-reminder cap is reached.
  ///
  /// In en, this message translates to:
  /// **'Up to five reminders can be kept.'**
  String get reminderLimitReached;

  /// The next planned occurrence of a reminder.
  ///
  /// In en, this message translates to:
  /// **'Next: {when}'**
  String reminderNextLabel(String when);

  /// A reminder row whose scheduling failed; settings are kept.
  ///
  /// In en, this message translates to:
  /// **'Not scheduled'**
  String get reminderNotScheduled;

  /// A reminder repeating on all seven days.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get reminderEveryDay;

  /// Separator between weekday names in a reminder row.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get reminderListSeparator;

  /// Delete a reminder (row icon and editor action).
  ///
  /// In en, this message translates to:
  /// **'Delete reminder'**
  String get reminderDeleteAction;

  /// Accessibility label of a reminder's on/off switch.
  ///
  /// In en, this message translates to:
  /// **'Reminder at {time}'**
  String reminderSwitchSemantics(String time);

  /// SET-04 error state title (device store unreadable).
  ///
  /// In en, this message translates to:
  /// **'Reminders couldn\'t be loaded'**
  String get reminderLoadErrorTitle;

  /// SET-04 error state body.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed. Try again.'**
  String get reminderLoadErrorBody;

  /// Shown when the stored reminder document is corrupt or of an unknown version.
  ///
  /// In en, this message translates to:
  /// **'Saved reminders couldn\'t be read, so none are scheduled. Adding a reminder replaces them.'**
  String get reminderUnreadableNotice;

  /// Honest timing note: Android reminders are inexact.
  ///
  /// In en, this message translates to:
  /// **'Reminders arrive around the chosen time, not to the minute.'**
  String get reminderAroundNote;

  /// Neutral help line about OEM battery killers.
  ///
  /// In en, this message translates to:
  /// **'Some phones stop apps in the background, which can delay or block reminders. The phone\'s battery settings control this.'**
  String get reminderOemHelp;

  /// STATE-04 title: the OS notification permission is off.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off'**
  String get reminderDeniedTitle;

  /// STATE-04 body.
  ///
  /// In en, this message translates to:
  /// **'Your reminders are saved but silent. Notifications can be turned on in the phone\'s settings.'**
  String get reminderDeniedBody;

  /// STATE-04 action: opens the app's notification settings.
  ///
  /// In en, this message translates to:
  /// **'Open notification settings'**
  String get reminderOpenSettingsAction;

  /// ONB-13 pre-permission explanation title.
  ///
  /// In en, this message translates to:
  /// **'A reminder from AZM at the right time'**
  String get reminderExplainTitle;

  /// ONB-13 body. SR6-D04: the RFC draft's "stays on your device" clause is dropped until S19 decides Auto Backup (RFC-0002 answer 8).
  ///
  /// In en, this message translates to:
  /// **'One reminder at the time you pick, nothing more, and never a promotion.'**
  String get reminderExplainBody;

  /// ONB-13 second card title.
  ///
  /// In en, this message translates to:
  /// **'Only at the times you choose'**
  String get reminderExplainPointTitle;

  /// ONB-13 second card body.
  ///
  /// In en, this message translates to:
  /// **'No random notifications and no offers.'**
  String get reminderExplainPointBody;

  /// Accessibility label of the notification preview card.
  ///
  /// In en, this message translates to:
  /// **'Preview of a reminder'**
  String get reminderExplainPreviewLabel;

  /// ONB-13 primary action: shows the OS permission prompt where one exists.
  ///
  /// In en, this message translates to:
  /// **'Turn on reminders'**
  String get reminderExplainEnable;

  /// ONB-13 secondary action.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get reminderExplainNotNow;

  /// ONB-13 error state: the OS call failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t ask for permission'**
  String get reminderPermissionErrorTitle;

  /// ONB-13 error state body.
  ///
  /// In en, this message translates to:
  /// **'Nothing was saved. Try again.'**
  String get reminderPermissionErrorBody;

  /// Editor title for a new reminder.
  ///
  /// In en, this message translates to:
  /// **'New reminder'**
  String get reminderEditorNewTitle;

  /// Editor title for an existing reminder.
  ///
  /// In en, this message translates to:
  /// **'Edit reminder'**
  String get reminderEditorEditTitle;

  /// Editor weekday section title.
  ///
  /// In en, this message translates to:
  /// **'Training days'**
  String get reminderEditorDays;

  /// Editor time section title.
  ///
  /// In en, this message translates to:
  /// **'Reminder time'**
  String get reminderEditorTime;

  /// Optional line under the time picker (RFC-0002 §6); no prayer calculation.
  ///
  /// In en, this message translates to:
  /// **'A time that fits around prayer times works best.'**
  String get reminderEditorTimeHint;

  /// Accessibility label of the time card.
  ///
  /// In en, this message translates to:
  /// **'Change reminder time, now {time}'**
  String reminderEditorChangeTime(String time);

  /// Editor primary action.
  ///
  /// In en, this message translates to:
  /// **'Save reminder'**
  String get reminderEditorSave;

  /// Editor validation: no weekday selected.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one day.'**
  String get reminderEditorNoDays;

  /// Editor validation: the three-per-day cap.
  ///
  /// In en, this message translates to:
  /// **'{day} already has three reminders.'**
  String reminderEditorDayFull(String day);

  /// Editor/list: the device store failed to write.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. Try again.'**
  String get reminderSaveError;

  /// Accessibility label of a selected weekday toggle.
  ///
  /// In en, this message translates to:
  /// **'{day}, selected'**
  String reminderWeekdaySelected(String day);

  /// Accessibility label of an unselected weekday toggle.
  ///
  /// In en, this message translates to:
  /// **'{day}, not selected'**
  String reminderWeekdayNotSelected(String day);

  /// No description provided for @paywallOfferWorkoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Three workouts done'**
  String get paywallOfferWorkoutTitle;

  /// No description provided for @paywallOfferWorkoutBody.
  ///
  /// In en, this message translates to:
  /// **'You\'re building a real habit. When you want more, Premium adds more programmes.'**
  String get paywallOfferWorkoutBody;

  /// No description provided for @paywallOfferWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get paywallOfferWelcomeTitle;

  /// No description provided for @paywallOfferWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Your free programmes are ready. When you want more, Premium adds more programmes.'**
  String get paywallOfferWelcomeBody;

  /// No description provided for @paywallOfferSeePlans.
  ///
  /// In en, this message translates to:
  /// **'See Premium plans'**
  String get paywallOfferSeePlans;

  /// No description provided for @paywallOfferNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get paywallOfferNotNow;

  /// No description provided for @paywallOfferPlayerLocked.
  ///
  /// In en, this message translates to:
  /// **'This workout is part of Premium, so it can\'t be saved without it. See the plans, or discard it.'**
  String get paywallOfferPlayerLocked;

  /// No description provided for @freeWorkoutPlayerMoreWorkouts.
  ///
  /// In en, this message translates to:
  /// **'More workouts'**
  String get freeWorkoutPlayerMoreWorkouts;

  /// No description provided for @freeWorkoutPlayerHomeResumeBody.
  ///
  /// In en, this message translates to:
  /// **'Pick up {title} where you stopped.'**
  String freeWorkoutPlayerHomeResumeBody(String title);

  /// SR6b/RFC-0002 §8: the post-workout reminder offer card's title, on the summary of a confirmed completed workout (from the second one, SR6-D02).
  ///
  /// In en, this message translates to:
  /// **'A reminder for your next workout'**
  String get reminderOfferTitle;

  /// The reminder offer card's value line. Never promotional.
  ///
  /// In en, this message translates to:
  /// **'Choose the days and a time, and AZM will remind you. You can change it any time in Settings.'**
  String get reminderOfferBody;

  /// The reminder offer's primary action: opens the ONB-13 explanation, then the editor.
  ///
  /// In en, this message translates to:
  /// **'Pick a time'**
  String get reminderOfferPickTime;

  /// Closes the reminder offer for good; Settings keeps the same function.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get reminderOfferNotNow;

  /// No description provided for @coreFixExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String coreFixExerciseCount(int count);

  /// No description provided for @coreFixWorkoutsWithExercise.
  ///
  /// In en, this message translates to:
  /// **'Workouts with this exercise'**
  String get coreFixWorkoutsWithExercise;

  /// No description provided for @coreFixWorkoutsWithExerciseEmpty.
  ///
  /// In en, this message translates to:
  /// **'No workout includes this exercise yet.'**
  String get coreFixWorkoutsWithExerciseEmpty;

  /// No description provided for @coreFixWorkoutsWithExerciseError.
  ///
  /// In en, this message translates to:
  /// **'The workouts could not be loaded.'**
  String get coreFixWorkoutsWithExerciseError;

  /// No description provided for @coreFixWorkoutInYourProgram.
  ///
  /// In en, this message translates to:
  /// **'In your program'**
  String get coreFixWorkoutInYourProgram;

  /// No description provided for @coreFixWorkoutInProgram.
  ///
  /// In en, this message translates to:
  /// **'In a program'**
  String get coreFixWorkoutInProgram;

  /// No description provided for @coreFixWorkoutFree.
  ///
  /// In en, this message translates to:
  /// **'Ready-made workout'**
  String get coreFixWorkoutFree;

  /// No description provided for @coreFixWorkoutMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 min} other{{minutes} min}}'**
  String coreFixWorkoutMinutes(int minutes);

  /// RFC-0004 §D.1 (WKO-21): the result screen's question, below the totals.
  ///
  /// In en, this message translates to:
  /// **'How did that feel?'**
  String get feedbackFeelTitle;

  /// Feel option, stored as too_easy.
  ///
  /// In en, this message translates to:
  /// **'Too easy'**
  String get feedbackFeelTooEasy;

  /// Feel option, stored as just_right.
  ///
  /// In en, this message translates to:
  /// **'Just right'**
  String get feedbackFeelJustRight;

  /// Feel option, stored as too_hard.
  ///
  /// In en, this message translates to:
  /// **'Too hard'**
  String get feedbackFeelTooHard;

  /// Quiet skip on the feel question and the quit sheet; nothing is sent.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get feedbackSkip;

  /// Shown under the selected feel option.
  ///
  /// In en, this message translates to:
  /// **'Thanks — we\'ll use this to suggest what fits you.'**
  String get feedbackFeelThanks;

  /// RFC-0004 §D.2: the quit-reason sheet title.
  ///
  /// In en, this message translates to:
  /// **'Why are you stopping?'**
  String get feedbackQuitTitle;

  /// Quit sheet subtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional — it helps us improve your plan'**
  String get feedbackQuitSubtitle;

  /// Quit reason, stored as just_looking.
  ///
  /// In en, this message translates to:
  /// **'Just looking around'**
  String get feedbackQuitJustLooking;

  /// Quit reason, stored as too_hard.
  ///
  /// In en, this message translates to:
  /// **'It\'s too hard'**
  String get feedbackQuitTooHard;

  /// Quit reason, stored as dont_know_how.
  ///
  /// In en, this message translates to:
  /// **'I don\'t know how to do the exercises'**
  String get feedbackQuitDontKnowHow;

  /// Quit reason, stored as no_time.
  ///
  /// In en, this message translates to:
  /// **'No time right now'**
  String get feedbackQuitNoTime;

  /// Quit option handled on the device only, never stored or sent (RFC-0004 §E.2).
  ///
  /// In en, this message translates to:
  /// **'I felt pain or discomfort'**
  String get feedbackQuitPain;

  /// Quit reason, stored as other.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get feedbackQuitOther;

  /// Safety copy after the pain option. Pending physiotherapist and legal review (RFC-0004 §C.5).
  ///
  /// In en, this message translates to:
  /// **'Stop exercising now. If the pain is severe or doesn\'t go away, see a doctor or physiotherapist.'**
  String get feedbackPainSafety;

  /// Summary hint after the dont_know_how quit reason; points at the WKO-15 button.
  ///
  /// In en, this message translates to:
  /// **'Next time, tap the book icon next to the exercise name to see how it\'s done.'**
  String get feedbackDontKnowHowHint;

  /// RFC-0004 §D.4 suggestion card (hidden until FB2b, FB2a-D01).
  ///
  /// In en, this message translates to:
  /// **'Your last two workouts felt too easy. Make the plan a little harder?'**
  String get feedbackSuggestHarder;

  /// RFC-0004 §D.4 suggestion card, the mirror text (hidden until FB2b).
  ///
  /// In en, this message translates to:
  /// **'Your last two workouts felt too hard. Make the plan a little easier?'**
  String get feedbackSuggestEasier;

  /// Suggestion card action: opens the adjust-plan preview (FB2b).
  ///
  /// In en, this message translates to:
  /// **'Preview change'**
  String get feedbackSuggestPreview;

  /// Suggestion card dismiss action.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get feedbackSuggestNotNow;

  /// A level change never rescales a workout already started (FB1-D12).
  ///
  /// In en, this message translates to:
  /// **'Applies from your next workout'**
  String get feedbackLevelAppliesNext;

  /// Shown under a swapped exercise in the preview.
  ///
  /// In en, this message translates to:
  /// **'Instead of {exercise}'**
  String substitutionInsteadOf(String exercise);

  /// error-codes 1.3.0 FEEDBACK_INVALID (FB2b, FB2a-D03). The answer is dropped silently; this string exists for completeness.
  ///
  /// In en, this message translates to:
  /// **'Your answer could not be saved for this workout.'**
  String get error_feedback_invalid;

  /// error-codes 1.3.0 ADJUSTMENT_INVALID (out of range, no change or too many changes today).
  ///
  /// In en, this message translates to:
  /// **'That plan change is not possible right now.'**
  String get error_adjustment_invalid;

  /// error-codes 1.3.0 ADJUSTMENT_UNAVAILABLE: no coach-approved rule; the entry is hidden.
  ///
  /// In en, this message translates to:
  /// **'Adjusting the plan is not available yet.'**
  String get error_adjustment_unavailable;

  /// RFC-0004 §D.3: the schedule row and the sheet title (FB2b).
  ///
  /// In en, this message translates to:
  /// **'Adjust plan difficulty'**
  String get adjustPlanTitle;

  /// The schedule row's subtitle with the enrolment's level.
  ///
  /// In en, this message translates to:
  /// **'Current: {level}'**
  String adjustPlanCurrent(String level);

  /// No description provided for @adjustLevelMuchEasier.
  ///
  /// In en, this message translates to:
  /// **'Much easier'**
  String get adjustLevelMuchEasier;

  /// No description provided for @adjustLevelLittleEasier.
  ///
  /// In en, this message translates to:
  /// **'A little easier'**
  String get adjustLevelLittleEasier;

  /// No description provided for @adjustLevelAsDesigned.
  ///
  /// In en, this message translates to:
  /// **'As designed'**
  String get adjustLevelAsDesigned;

  /// No description provided for @adjustLevelLittleHarder.
  ///
  /// In en, this message translates to:
  /// **'A little harder'**
  String get adjustLevelLittleHarder;

  /// No description provided for @adjustLevelMuchHarder.
  ///
  /// In en, this message translates to:
  /// **'Much harder'**
  String get adjustLevelMuchHarder;

  /// No description provided for @adjustBackToOriginal.
  ///
  /// In en, this message translates to:
  /// **'Back to the original plan'**
  String get adjustBackToOriginal;

  /// Under a disabled option that would leave the -2..+2 range.
  ///
  /// In en, this message translates to:
  /// **'This is the largest change available'**
  String get adjustLimitReached;

  /// No description provided for @adjustPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Preview: {level}'**
  String adjustPreviewTitle(String level);

  /// No description provided for @adjustColumnExercise.
  ///
  /// In en, this message translates to:
  /// **'Exercise'**
  String get adjustColumnExercise;

  /// No description provided for @adjustColumnNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get adjustColumnNow;

  /// No description provided for @adjustColumnAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get adjustColumnAfter;

  /// A preview cell: the target, then the number of sets.
  ///
  /// In en, this message translates to:
  /// **'{target} × {sets}'**
  String adjustTargetSets(String target, String sets);

  /// One preview row read as one screen-reader node.
  ///
  /// In en, this message translates to:
  /// **'{exercise}, now {now}, after {after}'**
  String adjustRowSemantics(String exercise, String now, String after);

  /// How many remaining days use one previewed workout.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String adjustWorkoutDays(int count);

  /// No description provided for @adjustNoteWarmup.
  ///
  /// In en, this message translates to:
  /// **'Warm-up and cool-down stay the same.'**
  String get adjustNoteWarmup;

  /// No description provided for @adjustNoteCompleted.
  ///
  /// In en, this message translates to:
  /// **'Workouts you\'ve completed don\'t change.'**
  String get adjustNoteCompleted;

  /// No description provided for @adjustAppliesToDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Applies to your 1 remaining training day} other{Applies to your {count} remaining training days}}'**
  String adjustAppliesToDays(int count);

  /// No description provided for @adjustNothingRemaining.
  ///
  /// In en, this message translates to:
  /// **'No remaining workouts to change.'**
  String get adjustNothingRemaining;

  /// No description provided for @adjustApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get adjustApply;

  /// No description provided for @adjustCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get adjustCancel;

  /// No description provided for @adjustOffline.
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to change your plan'**
  String get adjustOffline;

  /// No description provided for @adjustUpdated.
  ///
  /// In en, this message translates to:
  /// **'Your plan was updated'**
  String get adjustUpdated;

  /// No description provided for @adjustUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get adjustUndo;

  /// Persistent schedule row until the next change (Q-9: the last change only).
  ///
  /// In en, this message translates to:
  /// **'Undo last change'**
  String get adjustUndoLast;

  /// Player and history label from the snapshot's adjustment level.
  ///
  /// In en, this message translates to:
  /// **'{level, select, muchEasier{Adjusted: much easier} littleEasier{Adjusted: a little easier} littleHarder{Adjusted: a little harder} muchHarder{Adjusted: much harder} other{Adjusted}}'**
  String adjustedLabel(String level);

  /// Title of the SET-12 account deletion screen.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDeletionTitle;

  /// No description provided for @accountDeletionWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Permanent deletion'**
  String get accountDeletionWarningTitle;

  /// No description provided for @accountDeletionWarningBody.
  ///
  /// In en, this message translates to:
  /// **'Your account and all of its data will be deleted from our servers and from this device. This cannot be undone.'**
  String get accountDeletionWarningBody;

  /// No description provided for @accountDeletionScopeTitle.
  ///
  /// In en, this message translates to:
  /// **'What is deleted'**
  String get accountDeletionScopeTitle;

  /// No description provided for @accountDeletionScopeBody.
  ///
  /// In en, this message translates to:
  /// **'Your profile, goals and consents; your programmes and plan changes; every workout, set and answer you logged; any membership; and the reminders and settings saved on this device.'**
  String get accountDeletionScopeBody;

  /// Checkbox the user must tick before the delete button is enabled.
  ///
  /// In en, this message translates to:
  /// **'I understand that my account and its data will be deleted permanently.'**
  String get accountDeletionConfirm;

  /// No description provided for @accountDeletionAction.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get accountDeletionAction;

  /// No description provided for @accountDeletionChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking your connection…'**
  String get accountDeletionChecking;

  /// No description provided for @accountDeletionOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to delete'**
  String get accountDeletionOfflineTitle;

  /// No description provided for @accountDeletionOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account needs an internet connection. Connect, then try again. Nothing has been deleted.'**
  String get accountDeletionOfflineBody;

  /// No description provided for @accountDeletionDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account…'**
  String get accountDeletionDeleting;

  /// No description provided for @accountDeletionFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account was not deleted'**
  String get accountDeletionFailedTitle;

  /// No description provided for @accountDeletionDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Your account was deleted'**
  String get accountDeletionDoneTitle;

  /// No description provided for @accountDeletionDoneBody.
  ///
  /// In en, this message translates to:
  /// **'Everything we held about you is gone from our servers and from this device.'**
  String get accountDeletionDoneBody;

  /// Secondary help line under the deletion flow.
  ///
  /// In en, this message translates to:
  /// **'Need help? Email {supportEmail}.'**
  String accountDeletionHelp(String supportEmail);

  /// Paywall subtitle when it opens from a Premium free workout (UX1). The programme-origin subtitle is paywallSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This workout is part of Premium, along with every other Premium workout and programme.'**
  String get ux1PaywallWorkoutSubtitle;

  /// No description provided for @ux1PaywallWorkoutBenefitPremium.
  ///
  /// In en, this message translates to:
  /// **'All Premium workouts and programmes, including dumbbell and kettlebell training'**
  String get ux1PaywallWorkoutBenefitPremium;

  /// No description provided for @ux1PaywallWorkoutBenefitNew.
  ///
  /// In en, this message translates to:
  /// **'New workouts and programmes as they are released'**
  String get ux1PaywallWorkoutBenefitNew;

  /// No description provided for @ux1PaywallWorkoutBenefitFreeStays.
  ///
  /// In en, this message translates to:
  /// **'The exercise library, the free workouts and programmes and your history stay free'**
  String get ux1PaywallWorkoutBenefitFreeStays;

  /// Secondary link on Home without an enrolment, under the suggested programme; opens the free-workout list (RFC-0003 §3.4).
  ///
  /// In en, this message translates to:
  /// **'Or try a free workout'**
  String get ux1HomeTryFreeWorkout;

  /// RFC-0004 §D.2 (FB2c): the follow-up after the too_hard and pain quit answers; opens the adjust-plan preview one step easier.
  ///
  /// In en, this message translates to:
  /// **'Make the plan easier?'**
  String get fb2cEasierPlanOffer;

  /// FB2c: the line under the offer; nothing changes until Apply.
  ///
  /// In en, this message translates to:
  /// **'You\'ll see the change before it applies, from your next workout.'**
  String get fb2cEasierPlanBody;

  /// FB2c: below the pain safety copy; ends the workout like End workout, then opens the easier preview. Pain itself is never sent.
  ///
  /// In en, this message translates to:
  /// **'End and preview an easier plan'**
  String get fb2cPainEndAndPreview;

  /// SEC1/S19-F01: the under-18 refusal's only action. Returns to the age question with the answer cleared; it never records an answer.
  ///
  /// In en, this message translates to:
  /// **'Back to the age question'**
  String get sec1AgeRefusedBack;

  /// UX2/QA2-F09: offline title of a screen that shows no saved data (adjust-plan preview)
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get ux2OfflineTitle;

  /// UX2/QA2-F16: adjust-plan preview row at large text, the current target
  ///
  /// In en, this message translates to:
  /// **'Now: {value}'**
  String ux2AdjustStackedNow(String value);

  /// UX2/QA2-F16: adjust-plan preview row at large text, the target after the change
  ///
  /// In en, this message translates to:
  /// **'After: {value}'**
  String ux2AdjustStackedAfter(String value);

  /// UX2/QA2-F12: pain screen on the summary of a workout that already ended; opens the easier preview
  ///
  /// In en, this message translates to:
  /// **'Preview an easier plan'**
  String get ux2PainPreviewEasier;

  /// UX2/QA2-F17: spoken name of a busy spinner
  ///
  /// In en, this message translates to:
  /// **'Please wait'**
  String get ux2Busy;

  /// UX2/QA2-F16: screen-reader label of a free-workout row
  ///
  /// In en, this message translates to:
  /// **'{title}, {meta}'**
  String ux2FreeWorkoutRowSemantics(String title, String meta);

  /// UX2/QA2-F22: the free-workout list after a successful read with no rows
  ///
  /// In en, this message translates to:
  /// **'No free workouts are available right now.'**
  String get ux2FreeWorkoutsEmpty;

  /// UX2/QA2-F16: account deletion failure line; message is the error text
  ///
  /// In en, this message translates to:
  /// **'Your account was not deleted. {message}'**
  String ux2AccountDeletionFailed(String message);

  /// UX2/QA2-F16: date and time of a reminder's next alert, inside reminderNextLabel
  ///
  /// In en, this message translates to:
  /// **'{date} {time}'**
  String ux2ReminderNextWhen(String date, String time);

  /// UX2/QA2-F18: switch label naming the row's time and days
  ///
  /// In en, this message translates to:
  /// **'Reminder at {time}, {days}'**
  String ux2ReminderSwitchFor(String time, String days);

  /// UX2/QA2-F18: delete button label naming the row's time and days
  ///
  /// In en, this message translates to:
  /// **'Delete the reminder at {time}, {days}'**
  String ux2ReminderDeleteFor(String time, String days);

  /// UX2/QA2-F16: player header, active time with its clock
  ///
  /// In en, this message translates to:
  /// **'Active time {clock}'**
  String ux2PlayerActiveTimeValue(String clock);

  /// error-codes 1.5.0 CONSENT_STATE_INVALID (SB3b)
  ///
  /// In en, this message translates to:
  /// **'This consent can\'t be changed that way right now. Refresh and try again.'**
  String get error_consent_state_invalid;

  /// error-codes 1.5.0 RATE_LIMITED (SB3b)
  ///
  /// In en, this message translates to:
  /// **'You\'ve done this too many times today. Try again later.'**
  String get error_rate_limited;

  /// SB3b/RFC-0005 §E: Settings row and screen title (was Privacy & terms)
  ///
  /// In en, this message translates to:
  /// **'Privacy & your data'**
  String get privacyTitle;

  /// SB3b/RFC-0005 §E: section header
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get privacySectionDocuments;

  /// SB3b/RFC-0005 §E: section header
  ///
  /// In en, this message translates to:
  /// **'Your data'**
  String get privacySectionData;

  /// SB3b/RFC-0005 §E: section header
  ///
  /// In en, this message translates to:
  /// **'Your consents'**
  String get privacySectionConsents;

  /// SB3b/RFC-0005 §E: document status line
  ///
  /// In en, this message translates to:
  /// **'Accepted {date}'**
  String privacyStatusAccepted(String date);

  /// SB3b/RFC-0005 §E: document status line
  ///
  /// In en, this message translates to:
  /// **'Withdrawn {date}'**
  String privacyStatusWithdrawn(String date);

  /// SB3b/RFC-0005 §E: document status with no current grant
  ///
  /// In en, this message translates to:
  /// **'Not accepted'**
  String get privacyStatusNotAccepted;

  /// SB3b/RFC-0005 §E: spoken status while the consent read loads (skeleton row)
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get privacyStatusLoading;

  /// SB3b/RFC-0005 §E: status line after a failed consent read
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load'**
  String get privacyStatusLoadFailed;

  /// SB3b/RFC-0005 §E: error note above the rows, with Retry
  ///
  /// In en, this message translates to:
  /// **'Your consent statuses couldn\'t be loaded.'**
  String get privacyLoadFailedNote;

  /// SB3b/RFC-0005 §E: offline note above the rows, with Retry
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Statuses may be out of date, and changes need a connection.'**
  String get privacyOfflineNote;

  /// SB3b/RFC-0005 §E: row
  ///
  /// In en, this message translates to:
  /// **'Download my data'**
  String get privacyExportRow;

  /// SB3b/RFC-0005 §E: row subtitle
  ///
  /// In en, this message translates to:
  /// **'A copy of everything AZM\'s server holds about you'**
  String get privacyExportHint;

  /// SB3b/RFC-0005 §E: export row and sheet offline
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to download your data'**
  String get privacyExportOffline;

  /// SB3b/RFC-0005 §E: row (SET-10)
  ///
  /// In en, this message translates to:
  /// **'Delete my training history'**
  String get privacyResetRow;

  /// SB3b/RFC-0005 §E: row subtitle
  ///
  /// In en, this message translates to:
  /// **'Workouts, programs and body measurements'**
  String get privacyResetHint;

  /// SB3b/RFC-0005 §E: reset row offline
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to delete your training history'**
  String get privacyResetOffline;

  /// SB3b/RFC-0005 §E: row and health-notice action
  ///
  /// In en, this message translates to:
  /// **'Stop recording my training'**
  String get privacyStopRecordingRow;

  /// SB3b/RFC-0005 §E: row and health-notice action when withdrawn
  ///
  /// In en, this message translates to:
  /// **'Resume recording'**
  String get privacyResumeRecordingRow;

  /// SB3b/RFC-0005 §E: recording row subtitle while in force
  ///
  /// In en, this message translates to:
  /// **'Your workouts and feedback are being recorded.'**
  String get privacyRecordingOnHint;

  /// SB3b/RFC-0005 §E: recording row subtitle while withdrawn
  ///
  /// In en, this message translates to:
  /// **'Recording is stopped. Workouts can\'t be started until you resume.'**
  String get privacyRecordingOffHint;

  /// SB3b/RFC-0005 §E: recording row offline
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to change this'**
  String get privacyConsentOffline;

  /// SB3b/RFC-0005 §E: row
  ///
  /// In en, this message translates to:
  /// **'Withdraw the terms, privacy notice or age confirmation'**
  String get privacyWithdrawOthersRow;

  /// SB3b/RFC-0005 §E: row subtitle
  ///
  /// In en, this message translates to:
  /// **'This means deleting your account'**
  String get privacyWithdrawOthersHint;

  /// SB3b/RFC-0005 §E: sheet title
  ///
  /// In en, this message translates to:
  /// **'Withdraw the terms, privacy notice or age confirmation'**
  String get privacyWithdrawOthersTitle;

  /// SB3b/RFC-0005 §E: sheet body
  ///
  /// In en, this message translates to:
  /// **'AZM can\'t keep an account without these. Withdrawing any of them means deleting your account and all its data. If you are under 18, please delete your account.'**
  String get privacyWithdrawOthersBody;

  /// SB3b/RFC-0005 §E: document sheet for terms, privacy and age confirmation
  ///
  /// In en, this message translates to:
  /// **'Withdrawing this means deleting your account and all its data.'**
  String get privacyWithdrawMeansDeletion;

  /// SB3b/RFC-0005 §E: opens SET-12
  ///
  /// In en, this message translates to:
  /// **'Go to delete account'**
  String get privacyGoToDeleteAccount;

  /// SB3b/RFC-0005 §E: withdrawal sheet title
  ///
  /// In en, this message translates to:
  /// **'Stop recording your training?'**
  String get privacyWithdrawTitle;

  /// SB3b/RFC-0005 §E: what stops
  ///
  /// In en, this message translates to:
  /// **'AZM stops recording workouts, feedback and body measurements. You can\'t start a workout or a program until you resume recording.'**
  String get privacyWithdrawStops;

  /// SB3b/RFC-0005 §E: what is destroyed
  ///
  /// In en, this message translates to:
  /// **'Your training history, programs and body measurements are deleted from AZM\'s server and this device. This can\'t be undone.'**
  String get privacyWithdrawDestroys;

  /// SB3b/RFC-0005 §E: what stays
  ///
  /// In en, this message translates to:
  /// **'Your account, profile, preferences, reminders and Premium access stay.'**
  String get privacyWithdrawKeeps;

  /// SB3b/RFC-0005 §E: opens the export sheet from a destructive sheet
  ///
  /// In en, this message translates to:
  /// **'Download my data first'**
  String get privacyExportFirst;

  /// SB3b/RFC-0005 §E: withdrawal checkbox
  ///
  /// In en, this message translates to:
  /// **'I understand my training history will be deleted'**
  String get privacyWithdrawConfirm;

  /// SB3b/RFC-0005 §E: destructive button
  ///
  /// In en, this message translates to:
  /// **'Stop recording and delete'**
  String get privacyWithdrawAction;

  /// SB3b/RFC-0005 §E: withdrawal success title
  ///
  /// In en, this message translates to:
  /// **'Recording stopped'**
  String get privacyWithdrawDoneTitle;

  /// SB3b/RFC-0005 §E: withdrawal success
  ///
  /// In en, this message translates to:
  /// **'Recording stopped. Your training history was deleted.'**
  String get privacyWithdrawDoneBody;

  /// SB3b/RFC-0005 §E: re-consent sheet title
  ///
  /// In en, this message translates to:
  /// **'Resume recording your training'**
  String get privacyRenewTitle;

  /// SB3b/RFC-0005 §E: re-consent sheet body
  ///
  /// In en, this message translates to:
  /// **'Accepting the health notice again lets AZM record your workouts, feedback and body measurements.'**
  String get privacyRenewBody;

  /// SB3b/RFC-0005 §E: re-consent checkbox (unticked)
  ///
  /// In en, this message translates to:
  /// **'I have read the health notice and agree to AZM recording my training'**
  String get privacyRenewConfirm;

  /// SB3b/RFC-0005 §E: re-consent button
  ///
  /// In en, this message translates to:
  /// **'Accept and continue'**
  String get privacyRenewAction;

  /// SB3b/RFC-0005 §E: re-consent success title
  ///
  /// In en, this message translates to:
  /// **'Recording resumed'**
  String get privacyRenewDoneTitle;

  /// SB3b/RFC-0005 §E: re-consent success
  ///
  /// In en, this message translates to:
  /// **'You can start workouts and programs again.'**
  String get privacyRenewDoneBody;

  /// SB3b/RFC-0005 §E: SET-10 title
  ///
  /// In en, this message translates to:
  /// **'Delete your training history?'**
  String get privacyResetTitle;

  /// SB3b/RFC-0005 §E: SET-10 body
  ///
  /// In en, this message translates to:
  /// **'Every workout, program and body measurement is deleted from AZM\'s server and this device. This can\'t be undone.'**
  String get privacyResetBody;

  /// SB3b/RFC-0005 §E: SET-10 what stays
  ///
  /// In en, this message translates to:
  /// **'Your account, profile, consents, reminders and Premium access stay.'**
  String get privacyResetKeeps;

  /// SB3b/RFC-0005 §E: SET-10 checkbox
  ///
  /// In en, this message translates to:
  /// **'I understand this can\'t be undone'**
  String get privacyResetConfirm;

  /// SB3b/RFC-0005 §E: SET-10 destructive button
  ///
  /// In en, this message translates to:
  /// **'Delete training history'**
  String get privacyResetAction;

  /// SB3b/RFC-0005 §E: SET-10 success title
  ///
  /// In en, this message translates to:
  /// **'History deleted'**
  String get privacyResetDoneTitle;

  /// SB3b/RFC-0005 §E: SET-10 success
  ///
  /// In en, this message translates to:
  /// **'Your training history was deleted.'**
  String get privacyResetDoneBody;

  /// SB3b/RFC-0005 §E: offline line in a confirmation sheet; nothing is queued
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to continue. Nothing has changed.'**
  String get privacyConnectToContinue;

  /// SB3b/RFC-0005 §E: disabled button label offline
  ///
  /// In en, this message translates to:
  /// **'Connect to continue'**
  String get privacyConnectAction;

  /// SB3b/RFC-0005 §E: spoken label of a button spinner
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get privacyWorking;

  /// SB3b/RFC-0005 §E: RATE_LIMITED for a generic action
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{You\'ve changed this too often today. Try again in 1 hour.} other{You\'ve changed this too often today. Try again in {hours} hours.}}'**
  String privacyRateLimited(int hours);

  /// SB3b/RFC-0005 §E: RATE_LIMITED from change_consent
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{You\'ve changed your consent too often today. Try again in 1 hour.} other{You\'ve changed your consent too often today. Try again in {hours} hours.}}'**
  String privacyChangeRateLimited(int hours);

  /// SB3b/RFC-0005 §E: CONSENT_STATE_INVALID: the status was re-read
  ///
  /// In en, this message translates to:
  /// **'This changed on another device. The status is now up to date.'**
  String get privacyStateChanged;

  /// SB3b/RFC-0005 §E: failure line; message is the error text
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work. {message}'**
  String privacyActionFailed(String message);

  /// SB3b/RFC-0005 §E: ONBOARDING_INCOMPLETE missing [consents] on start/enrol: the renew path
  ///
  /// In en, this message translates to:
  /// **'Recording your training is stopped because the health notice was withdrawn. Resume it in Profile → Privacy & your data.'**
  String get privacyRecordingPausedError;

  /// SB3b/RFC-0005 §E: export sheet title
  ///
  /// In en, this message translates to:
  /// **'Download your data'**
  String get privacyExportTitle;

  /// SB3b/RFC-0005 §E: what is included
  ///
  /// In en, this message translates to:
  /// **'Included: your account, profile, preferences, consents, programs, workouts with their sets and feedback, body measurements and Premium access.'**
  String get privacyExportIncluded;

  /// SB3b/RFC-0005 §E: what is not included
  ///
  /// In en, this message translates to:
  /// **'Not included: passwords and sign-in tokens, and AZM\'s own exercise content.'**
  String get privacyExportExcluded;

  /// SB3b/RFC-0005 §E: the two files and the delivery
  ///
  /// In en, this message translates to:
  /// **'You get two files: a complete copy (JSON) and a readable summary (HTML). Nothing is emailed or uploaded; you choose where to save them.'**
  String get privacyExportFiles;

  /// SB3b/RFC-0005 §E: warning, bold
  ///
  /// In en, this message translates to:
  /// **'Anyone you share these files with can read them.'**
  String get privacyExportWarning;

  /// SB3b/RFC-0005 §E: starts the export
  ///
  /// In en, this message translates to:
  /// **'Prepare my file'**
  String get privacyExportAction;

  /// SB3b/RFC-0005 §E: progress
  ///
  /// In en, this message translates to:
  /// **'Preparing your file…'**
  String get privacyExportPreparing;

  /// SB3b/RFC-0005 §E: progress while the system share sheet opens
  ///
  /// In en, this message translates to:
  /// **'Opening the share sheet…'**
  String get privacyExportSharing;

  /// SB3b/RFC-0005 §E: fallback after the share sheet was dismissed
  ///
  /// In en, this message translates to:
  /// **'Your file is ready'**
  String get privacyExportReadyTitle;

  /// SB3b/RFC-0005 §E: fallback body
  ///
  /// In en, this message translates to:
  /// **'Share it to save it where you choose. It is removed from this device when you tap Done.'**
  String get privacyExportReadyBody;

  /// SB3b/RFC-0005 §E: reopens the share sheet
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get privacyExportShareAgain;

  /// SB3b/RFC-0005 §E: success title
  ///
  /// In en, this message translates to:
  /// **'Data shared'**
  String get privacyExportSharedTitle;

  /// SB3b/RFC-0005 §E: success body
  ///
  /// In en, this message translates to:
  /// **'Your data was shared. The files were removed from this device.'**
  String get privacyExportSharedBody;

  /// SB3b/RFC-0005 §E: RATE_LIMITED from export_my_data (3 per 24 h)
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{You can download your data again in 1 hour.} other{You can download your data again in {hours} hours.}}'**
  String privacyExportRateLimited(int hours);

  /// SB3b/RFC-0005 §E: PAYLOAD_TOO_LARGE: the support path
  ///
  /// In en, this message translates to:
  /// **'Your data is too large to download in the app. Email {email} and we\'ll send you a copy within 30 days.'**
  String privacyExportTooLarge(String email);

  /// SB3b/RFC-0005 §E: server error or statement timeout (SB3a-F01); retryable
  ///
  /// In en, this message translates to:
  /// **'Preparing your file took too long. Nothing was lost; try again.'**
  String get privacyExportTimedOut;

  /// SB3b/RFC-0005 §E: other failure; message is the error text
  ///
  /// In en, this message translates to:
  /// **'Your file couldn\'t be prepared. {message}'**
  String privacyExportFailed(String message);

  /// SB3b/RFC-0005 §E: support line under an export failure
  ///
  /// In en, this message translates to:
  /// **'If this keeps happening, email {email}.'**
  String privacyExportSupport(String email);

  /// SB3b/RFC-0005 §E: HTML summary title and share subject
  ///
  /// In en, this message translates to:
  /// **'Your AZM data'**
  String get privacySummaryTitle;

  /// SB3b/RFC-0005 §E: HTML summary intro
  ///
  /// In en, this message translates to:
  /// **'A readable summary of the data AZM\'s server holds about you. The JSON file shared with it is the complete copy.'**
  String get privacySummaryIntro;

  /// SB3b/RFC-0005 §E: HTML summary date
  ///
  /// In en, this message translates to:
  /// **'Created {date}'**
  String privacySummaryGeneratedAt(String date);

  /// SB3b/RFC-0005 §E: HTML empty table
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get privacySummaryNone;

  /// SB3b/RFC-0005 §E: HTML section
  ///
  /// In en, this message translates to:
  /// **'What the file contains'**
  String get privacySummaryCounts;

  /// SB3b/RFC-0005 §E: HTML count row
  ///
  /// In en, this message translates to:
  /// **'Workouts'**
  String get privacySummaryCountWorkouts;

  /// SB3b/RFC-0005 §E: HTML count row
  ///
  /// In en, this message translates to:
  /// **'Programs'**
  String get privacySummaryCountPrograms;

  /// SB3b/RFC-0005 §E: HTML count row
  ///
  /// In en, this message translates to:
  /// **'Consents'**
  String get privacySummaryCountConsents;

  /// SB3b/RFC-0005 §E: HTML count row
  ///
  /// In en, this message translates to:
  /// **'Body measurements'**
  String get privacySummaryCountMeasurements;

  /// SB3b/RFC-0005 §E: HTML count row
  ///
  /// In en, this message translates to:
  /// **'Premium access records'**
  String get privacySummaryCountEntitlements;

  /// SB3b/RFC-0005 §E: HTML section
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get privacySummaryAccount;

  /// SB3b/RFC-0005 §E: HTML row
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get privacySummaryEmail;

  /// SB3b/RFC-0005 §E: HTML: a guest has no email
  ///
  /// In en, this message translates to:
  /// **'Guest account (no email)'**
  String get privacySummaryGuestAccount;

  /// SB3b/RFC-0005 §E: HTML row
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get privacySummaryAccountCreated;

  /// SB3b/RFC-0005 §E: HTML section
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get privacySummaryProfile;

  /// SB3b/RFC-0005 §E: HTML row
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get privacySummaryDisplayName;

  /// SB3b/RFC-0005 §E: HTML row
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get privacySummaryLanguage;

  /// SB3b/RFC-0005 §E: HTML row
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get privacySummaryTimezone;

  /// SB3b/RFC-0005 §E: HTML row
  ///
  /// In en, this message translates to:
  /// **'Training days per week'**
  String get privacySummaryTrainingDays;

  /// SB3b/RFC-0005 §E: HTML section
  ///
  /// In en, this message translates to:
  /// **'Consents'**
  String get privacySummaryConsents;

  /// SB3b/RFC-0005 §E: HTML column
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get privacySummaryDocument;

  /// SB3b/RFC-0005 §E: HTML column
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get privacySummaryState;

  /// SB3b/RFC-0005 §E: HTML section
  ///
  /// In en, this message translates to:
  /// **'Workout history'**
  String get privacySummaryWorkouts;

  /// SB3b/RFC-0005 §E: HTML column
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get privacySummaryDate;

  /// SB3b/RFC-0005 §E: HTML column
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get privacySummaryWorkout;

  /// SB3b/RFC-0005 §E: HTML column
  ///
  /// In en, this message translates to:
  /// **'Active minutes'**
  String get privacySummaryActiveMinutes;

  /// SB3b/RFC-0005 §E: HTML session status
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get privacySummaryStatusCompleted;

  /// SB3b/RFC-0005 §E: HTML session status
  ///
  /// In en, this message translates to:
  /// **'Ended early'**
  String get privacySummaryStatusAbandoned;

  /// SB3b/RFC-0005 §E: HTML session status
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get privacySummaryStatusActive;

  /// SB3b/RFC-0005 §E: HTML device section
  ///
  /// In en, this message translates to:
  /// **'On this device only'**
  String get privacySummaryDevice;

  /// SB3b/RFC-0005 §E: HTML device section note
  ///
  /// In en, this message translates to:
  /// **'Kept on your phone, not on AZM\'s server, and not in the JSON file.'**
  String get privacySummaryDeviceNote;

  /// SB3b/RFC-0005 §E: HTML device line
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No workout reminders} =1{1 workout reminder} other{{count} workout reminders}}'**
  String privacySummaryDeviceReminders(int count);

  /// SB3b/RFC-0005 §E: HTML footer
  ///
  /// In en, this message translates to:
  /// **'Anyone you share this file with can read it.'**
  String get privacySummaryFooter;

  /// SB3d/data-export 1.1.0: progress while the paged export arrives; count is the workout sessions received so far (never 0)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Preparing your file… 1 workout so far} other{Preparing your file… {count} workouts so far}}'**
  String exportPagePreparingSessions(int count);

  /// SB3d/data-export 1.1.0: one page answered a server error or timeout and is being asked again with the same request id
  ///
  /// In en, this message translates to:
  /// **'Part of your file is taking longer than usual. Trying that part again…'**
  String get exportPageRetrying;

  /// RP2/d097: the plan's bottom pill; opens the current day (enrols first on a programme not started)
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get rp2PlanGo;

  /// RP2/d097: tooltip of the plan's ⋮ menu
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get rp2PlanMenu;

  /// RP2/d097: hero line, calendar days left in the plan
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No days left} =1{1 day left} other{{count} days left}}'**
  String rp2PlanDaysLeft(int count);

  /// RP2/d097: hero percentage of training days done
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String rp2PlanPercent(int percent);

  /// RP2/d097: spoken name of the hero progress bar
  ///
  /// In en, this message translates to:
  /// **'Plan {percent}% done'**
  String rp2PlanProgressSemantics(int percent);

  /// Grid week header, numbered current day within the week
  ///
  /// In en, this message translates to:
  /// **'Current day {day} of {total} in this week'**
  String planCurrentWeekSlot(int day, int total);

  /// RP2/d097: spoken trophy of a finished week
  ///
  /// In en, this message translates to:
  /// **'Week {week} trophy, earned'**
  String rp2PlanTrophyEarned(int week);

  /// RP2/d097: spoken trophy of an unfinished week
  ///
  /// In en, this message translates to:
  /// **'Week {week} trophy, not earned yet'**
  String rp2PlanTrophyLocked(int week);

  /// RP2/d097: spoken name of a plan slot without a workout (CNT1-D03)
  ///
  /// In en, this message translates to:
  /// **'Day {day}, rest day'**
  String rp2PlanRestDay(int day);

  /// RP2/d097, BR-07: state of a future plan day in its spoken name
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get rp2PlanDayLockedState;

  /// RP2/d098, BR-07: snackbar after tapping a locked plan day
  ///
  /// In en, this message translates to:
  /// **'Finish the days before this one first'**
  String get rp2PlanDayLockedHint;

  /// RP2/d103: line under the coach on the adjust screen
  ///
  /// In en, this message translates to:
  /// **'Tell your coach…'**
  String get rp2AdjustTellCoach;

  /// RP2/d103: adjust screen question
  ///
  /// In en, this message translates to:
  /// **'How do you want to adjust your plan?'**
  String get rp2AdjustQuestion;

  /// RP2/d103: confirms the chosen adjustment and opens the preview
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get rp2AdjustDone;

  /// RP2/d104: title while the preview is read
  ///
  /// In en, this message translates to:
  /// **'Your coach is working on it…'**
  String get rp2AdjustWorkingTitle;

  /// RP2/d104: line under the ring while the preview is read
  ///
  /// In en, this message translates to:
  /// **'Rescheduling your remaining workouts…'**
  String get rp2AdjustWorkingBody;

  /// RP2/d104: disabled bottom pill while the preview is read
  ///
  /// In en, this message translates to:
  /// **'Wait a moment…'**
  String get rp2AdjustWait;

  /// RP2/d107: prefix before the workout name above a before/after table (keep the trailing space)
  ///
  /// In en, this message translates to:
  /// **'Preview · '**
  String get rp2AdjustPreviewLabel;

  /// RP2/d107: spoken heading of a before/after table
  ///
  /// In en, this message translates to:
  /// **'Preview · {title}'**
  String rp2AdjustPreviewOf(String title);

  /// RP2/d107: left table header
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get rp2AdjustBefore;

  /// RP2/d107: right table header
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get rp2AdjustAfter;

  /// RP2/d107: link under Apply; closes the preview without changing the plan
  ///
  /// In en, this message translates to:
  /// **'No, keep my current plan'**
  String get rp2AdjustKeepPrevious;

  /// RP2/d096: tooltip of the weekly-goal pencil
  ///
  /// In en, this message translates to:
  /// **'Edit weekly goal'**
  String get rp2HomeEditGoal;

  /// RP2/d096: state of a past day without a workout, in its spoken name
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get rp2HomeDayPast;

  /// RP2/d096: coach line after today's workout
  ///
  /// In en, this message translates to:
  /// **'You\'re doing great! Don\'t forget to come back tomorrow.'**
  String get rp2HomeCoachDoneToday;

  /// RP2/d096: coach line once the weekly goal is met
  ///
  /// In en, this message translates to:
  /// **'You reached this week\'s goal. Keep it up!'**
  String get rp2HomeCoachGoalMet;

  /// RP2/d096: under the level tabs when the level has no listed workout
  ///
  /// In en, this message translates to:
  /// **'No workouts at this level yet.'**
  String get rp2HomeLevelEmpty;

  /// RP2/d096: level card duration
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 min} other{{minutes} min}}'**
  String rp2HomeWorkoutMeta(int minutes);

  /// RP3 d129: the share of the running workout already done, under Continue
  ///
  /// In en, this message translates to:
  /// **'{percent}% done'**
  String rp3PreviewProgressDone(int percent);

  /// RP3 d023: screen-reader label of an exercise row's drag handle
  ///
  /// In en, this message translates to:
  /// **'Reorder {name}'**
  String rp3PreviewDragHandle(String name);

  /// RP3 d130: info sheet row title for a reps target
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get rp3InfoRepeat;

  /// RP3 d130: info sheet row title for a timed target
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get rp3InfoDuration;

  /// RP3 d130: info sheet section title (instruction steps)
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get rp3InfoInstructions;

  /// RP3 d043: info sheet section title (coaching cues)
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get rp3InfoTips;

  /// RP3 d130: info sheet section title (muscles)
  ///
  /// In en, this message translates to:
  /// **'Focus area'**
  String get rp3InfoFocusArea;

  /// RP3: info sheet when the exercise carries no steps, cues or muscles
  ///
  /// In en, this message translates to:
  /// **'No instructions for this exercise yet.'**
  String get rp3InfoNoDetails;

  /// RP3 d130: the sheet's position among the workout's exercises
  ///
  /// In en, this message translates to:
  /// **'{index}/{total}'**
  String rp3InfoPosition(int index, int total);

  /// RP3 d130: info sheet previous button
  ///
  /// In en, this message translates to:
  /// **'Previous exercise'**
  String get rp3InfoPrevious;

  /// RP3 d130: info sheet next button
  ///
  /// In en, this message translates to:
  /// **'Next exercise'**
  String get rp3InfoNext;

  /// RP3 d043/d130: info sheet close pill
  ///
  /// In en, this message translates to:
  /// **'CLOSE'**
  String get rp3InfoClose;

  /// RP3 d031: the get-ready title
  ///
  /// In en, this message translates to:
  /// **'READY TO GO!'**
  String get rp3ReadyTitle;

  /// RP3 d031: live-region label of the get-ready countdown
  ///
  /// In en, this message translates to:
  /// **'Ready to go. {name} starts in {seconds} seconds'**
  String rp3ReadySemantics(String name, int seconds);

  /// RP3 d034/d121: the reps step's main pill (logs the set)
  ///
  /// In en, this message translates to:
  /// **'DONE'**
  String get rp3ActionDone;

  /// RP3 d120: the timed step's main pill
  ///
  /// In en, this message translates to:
  /// **'PAUSE'**
  String get rp3ActionPause;

  /// RP3: the main pill while paused
  ///
  /// In en, this message translates to:
  /// **'RESUME'**
  String get rp3ActionResume;

  /// RP3 d034: text action under the pill (skips the exercise)
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get rp3ActionSkip;

  /// RP3 d034: line above a per-side exercise's count
  ///
  /// In en, this message translates to:
  /// **'Each side × {count}'**
  String rp3EachSide(String count);

  /// RP3: line above the count when an exercise has more than one set
  ///
  /// In en, this message translates to:
  /// **'Set {set}/{total}'**
  String rp3SetOf(int set, int total);

  /// RP3 d031: thumbs-up on the media
  ///
  /// In en, this message translates to:
  /// **'Like this exercise'**
  String get rp3Like;

  /// RP3 d031: thumbs-down on the media
  ///
  /// In en, this message translates to:
  /// **'Dislike this exercise'**
  String get rp3Dislike;

  /// RP3 d082/d122: sound dialog title and settings row
  ///
  /// In en, this message translates to:
  /// **'Sound options'**
  String get rp3SoundOptions;

  /// RP3 d082: voice coach switch
  ///
  /// In en, this message translates to:
  /// **'Voice guide'**
  String get rp3VoiceGuide;

  /// RP3 d082: cue tones switch
  ///
  /// In en, this message translates to:
  /// **'Sound effects'**
  String get rp3SoundEffects;

  /// RP3 d082: dialog confirm
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get rp3Ok;

  /// RP3 d035: rest screen, the next exercise's position
  ///
  /// In en, this message translates to:
  /// **'NEXT {index}/{total}'**
  String rp3RestNext(int index, int total);

  /// RP3 d035: rest screen title above the countdown
  ///
  /// In en, this message translates to:
  /// **'REST'**
  String get rp3RestTitle;

  /// RP3 d035: rest screen skip pill
  ///
  /// In en, this message translates to:
  /// **'SKIP'**
  String get rp3RestSkip;

  /// RP3 d035: live-region label of the rest countdown
  ///
  /// In en, this message translates to:
  /// **'Rest, {seconds} seconds left'**
  String rp3RestSemantics(int seconds);

  /// RP3 d127: quit overlay title
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get rp3QuitTitle;

  /// RP3 d127: the overlay's quit link (ends without a reason)
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get rp3QuitAction;

  /// RP3 d127: screen-reader label of the overlay's back arrow
  ///
  /// In en, this message translates to:
  /// **'Continue workout'**
  String get rp3QuitContinue;

  /// RP3 d056: result hero title
  ///
  /// In en, this message translates to:
  /// **'Nice, you\'ve completed the workout!'**
  String get rp3ResultTitle;

  /// RP3 d056: stats card column
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get rp3ResultExercises;

  /// RP3 d056: stats card column
  ///
  /// In en, this message translates to:
  /// **'Calories'**
  String get rp3ResultCalories;

  /// RP3 d056: stats card column
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get rp3ResultTime;

  /// RP3 RFC-0006 §B.4: the calorie estimate figure
  ///
  /// In en, this message translates to:
  /// **'≈ {kcal}'**
  String rp3ResultCaloriesValue(int kcal);

  /// RP3 RFC-0006 §B.4: screen-reader label of the calorie figure
  ///
  /// In en, this message translates to:
  /// **'About {kcal} calories, an estimate'**
  String rp3ResultCaloriesSemantics(int kcal);

  /// RP3 RFC-0006 §B.4 honesty rule 1
  ///
  /// In en, this message translates to:
  /// **'Calories are an estimate (≈) from your active time and your weight, not a measurement.'**
  String get rp3ResultCaloriesNote;

  /// RP3 RFC-0006 §B.4: no weight, no calories
  ///
  /// In en, this message translates to:
  /// **'Add your weight below to see a calorie estimate.'**
  String get rp3ResultCaloriesNeedWeight;

  /// RP3: screen-reader label of the empty calorie figure
  ///
  /// In en, this message translates to:
  /// **'Not estimated'**
  String get rp3ResultCaloriesNone;

  /// RP3 d056: weight card title
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get rp3WeightTitle;

  /// RP3 d056: weight field before a value
  ///
  /// In en, this message translates to:
  /// **'Add your weight'**
  String get rp3WeightEmpty;

  /// RP3 d056: weight in kilograms
  ///
  /// In en, this message translates to:
  /// **'{value} kg'**
  String rp3WeightValueKg(String value);

  /// RP3 d056: weight in pounds
  ///
  /// In en, this message translates to:
  /// **'{value} lb'**
  String rp3WeightValueLb(String value);

  /// RP3 d056: unit toggle
  ///
  /// In en, this message translates to:
  /// **'KG'**
  String get rp3UnitKg;

  /// RP3 d056: unit toggle
  ///
  /// In en, this message translates to:
  /// **'LB'**
  String get rp3UnitLb;

  /// RP3 d056: screen-reader label of the weight field
  ///
  /// In en, this message translates to:
  /// **'Edit weight'**
  String get rp3WeightEdit;

  /// RP3: where the weight and height are stored
  ///
  /// In en, this message translates to:
  /// **'Kept on this phone only.'**
  String get rp3WeightPrivacy;

  /// RP3 d056: BMI row title
  ///
  /// In en, this message translates to:
  /// **'BMI (kg/m²)'**
  String get rp3BmiTitle;

  /// RP3 d057: BMI without a weight
  ///
  /// In en, this message translates to:
  /// **'Add your weight to see your BMI.'**
  String get rp3BmiNeedWeight;

  /// RP3 d056: BMI row pencil
  ///
  /// In en, this message translates to:
  /// **'Edit height'**
  String get rp3BmiEditHeight;

  /// RP3 d056: BMI row arrow (collapsed)
  ///
  /// In en, this message translates to:
  /// **'Show the BMI scale'**
  String get rp3BmiShowScale;

  /// RP3 d056: BMI row arrow (expanded)
  ///
  /// In en, this message translates to:
  /// **'Hide the BMI scale'**
  String get rp3BmiHideScale;

  /// RP3 d057: screen-reader label of the BMI scale
  ///
  /// In en, this message translates to:
  /// **'BMI {value}, {band}'**
  String rp3BmiValueSemantics(String value, String band);

  /// RP3 BR-10 band, BMI below 16
  ///
  /// In en, this message translates to:
  /// **'Severely underweight'**
  String get rp3BmiSeverelyUnderweight;

  /// RP3 BR-10 band, BMI 16–18.5
  ///
  /// In en, this message translates to:
  /// **'Underweight'**
  String get rp3BmiUnderweight;

  /// RP3 BR-10 band, BMI 18.5–25
  ///
  /// In en, this message translates to:
  /// **'Healthy weight'**
  String get rp3BmiHealthy;

  /// RP3 BR-10 band, BMI 25–30
  ///
  /// In en, this message translates to:
  /// **'Overweight'**
  String get rp3BmiOverweight;

  /// RP3 BR-10 band, BMI 30–35
  ///
  /// In en, this message translates to:
  /// **'Obese'**
  String get rp3BmiObese;

  /// RP3 BR-10 band, BMI 35 and over
  ///
  /// In en, this message translates to:
  /// **'Severely obese'**
  String get rp3BmiSeverelyObese;

  /// RP3 d056: the result screen's bottom pill
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get rp3ActionNext;

  /// RP3 d077: the settings row opening the workout settings
  ///
  /// In en, this message translates to:
  /// **'Workout settings'**
  String get rp3SettingsRow;

  /// RP3 d079: screen title
  ///
  /// In en, this message translates to:
  /// **'Workout settings'**
  String get rp3SettingsTitle;

  /// RP3: what the rest setting changes
  ///
  /// In en, this message translates to:
  /// **'Between two different exercises. Rests between sets follow your programme.'**
  String get rp3SettingsRestHint;

  /// RP3: keep-screen-on switch
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get rp3SettingsKeepScreenOn;

  /// RP3 d079: row value in seconds
  ///
  /// In en, this message translates to:
  /// **'{count} secs'**
  String rp3SecondsValue(int count);

  /// RP3 F5: spoken when get-ready starts
  ///
  /// In en, this message translates to:
  /// **'Ready to go! Start with {name}.'**
  String rp3VoiceReady(String name);

  /// RP3 F5: spoken when get-ready ends
  ///
  /// In en, this message translates to:
  /// **'Go!'**
  String get rp3VoiceGo;

  /// RP3 F5: spoken when an exercise starts
  ///
  /// In en, this message translates to:
  /// **'{name}. {target}.'**
  String rp3VoiceExercise(String name, String target);

  /// RP3 F5: spoken reps target
  ///
  /// In en, this message translates to:
  /// **'{count} times'**
  String rp3VoiceReps(String count);

  /// RP3 F5: spoken timed target
  ///
  /// In en, this message translates to:
  /// **'{count} seconds'**
  String rp3VoiceSeconds(String count);

  /// RP3 F5: spoken distance target
  ///
  /// In en, this message translates to:
  /// **'{count} metres'**
  String rp3VoiceMetres(String count);

  /// RP3 F5: spoken when a rest starts
  ///
  /// In en, this message translates to:
  /// **'Rest for {seconds} seconds. Next: {name}, {target}.'**
  String rp3VoiceRest(int seconds, String name, String target);

  /// RP3 F5: spoken halfway through a per-side timed exercise
  ///
  /// In en, this message translates to:
  /// **'Switch sides.'**
  String get rp3VoiceSwitchSides;

  /// RP3 F5: spoken when the workout completes
  ///
  /// In en, this message translates to:
  /// **'Well done! Workout complete.'**
  String get rp3VoiceComplete;

  /// RP3 d130: link from the preview's info sheet to the exercise detail (D-028)
  ///
  /// In en, this message translates to:
  /// **'Exercise details'**
  String get rp3InfoMoreDetails;

  /// RP3: summary hint after the dont_know_how quit reason; points at the player's ? button (d034), replacing the book-icon copy
  ///
  /// In en, this message translates to:
  /// **'Next time, tap the ? next to the exercise name to see how it\'s done.'**
  String get rp3DontKnowHowHint;

  /// RP4/d063: the Report tab's page title (the reference writes it in capitals)
  ///
  /// In en, this message translates to:
  /// **'REPORT'**
  String get rp4ReportTitle;

  /// RP4/d063: label under the completed-workout count
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Workout} other{Workouts}}'**
  String rp4TotalsWorkouts(int count);

  /// RP4/d063 + RFC-0006 §B.4: label under the estimated calories; always says estimate
  ///
  /// In en, this message translates to:
  /// **'Kcal (est.)'**
  String get rp4TotalsKcal;

  /// RP4: screen-reader text of the calorie tile when no weight is logged
  ///
  /// In en, this message translates to:
  /// **'Calories are estimated once you log your weight'**
  String get rp4TotalsKcalNone;

  /// RP4/d063: label under the active minutes
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Minute} other{Minutes}}'**
  String rp4TotalsMinutes(int count);

  /// RP4/d063: link from the Report's history card to the full history
  ///
  /// In en, this message translates to:
  /// **'All records'**
  String get rp4AllRecords;

  /// RP4/d063: words after the big current-streak number
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Day streak} other{Day streak}}'**
  String rp4DayStreak(int count);

  /// RP4/d063: label of the longest streak
  ///
  /// In en, this message translates to:
  /// **'Personal best'**
  String get rp4PersonalBest;

  /// RP4/d063: the longest streak's length
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{0 days} =1{1 day} other{{count} days}}'**
  String rp4BestDays(int count);

  /// RP4: screen-reader text of the streak row
  ///
  /// In en, this message translates to:
  /// **'Current streak {current} days, personal best {best} days'**
  String rp4StreakSemantics(int current, int best);

  /// RP4: screen-reader text of a day chip with a completed workout
  ///
  /// In en, this message translates to:
  /// **'{date}, workout done'**
  String rp4DayDone(String date);

  /// RP4: screen-reader text of today's day chip
  ///
  /// In en, this message translates to:
  /// **'{date}, today'**
  String rp4DayToday(String date);

  /// RP4/d063: Weight section title and the log sheet's title
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get rp4WeightTitle;

  /// RP4/d063: small pill that opens the weight sheet
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get rp4WeightLog;

  /// RP4/d063: label of the latest weight
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get rp4WeightCurrent;

  /// RP4/d063: label of the highest logged weight
  ///
  /// In en, this message translates to:
  /// **'Heaviest'**
  String get rp4WeightHeaviest;

  /// RP4/d063: label of the lowest logged weight
  ///
  /// In en, this message translates to:
  /// **'Lightest'**
  String get rp4WeightLightest;

  /// RP4: screen-reader text of the weight chart
  ///
  /// In en, this message translates to:
  /// **'Weight chart, {count} entries, latest {value}'**
  String rp4WeightChartSemantics(int count, String value);

  /// RP4: kilogram unit
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get rp4UnitKg;

  /// RP4: pound unit
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get rp4UnitLb;

  /// RP4: centimetre unit
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get rp4UnitCm;

  /// RP4: height in feet and inches
  ///
  /// In en, this message translates to:
  /// **'{feet} ft {inches} in'**
  String rp4UnitFtIn(int feet, int inches);

  /// RP4/d064: BMI section title
  ///
  /// In en, this message translates to:
  /// **'BMI'**
  String get rp4BmiTitle;

  /// RP4/d064: small pill that opens the height sheet
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get rp4BmiEdit;

  /// RP4: screen-reader text of the BMI figure and its class
  ///
  /// In en, this message translates to:
  /// **'BMI {value}, {category}'**
  String rp4BmiSemantics(String value, String category);

  /// RP4/BR-10: WHO class below 16
  ///
  /// In en, this message translates to:
  /// **'Severely underweight'**
  String get rp4BmiSeverelyUnderweight;

  /// RP4/BR-10: WHO class 16–18.5
  ///
  /// In en, this message translates to:
  /// **'Underweight'**
  String get rp4BmiUnderweight;

  /// RP4/BR-10: WHO class 18.5–25
  ///
  /// In en, this message translates to:
  /// **'Healthy weight'**
  String get rp4BmiHealthy;

  /// RP4/BR-10: WHO class 25–30
  ///
  /// In en, this message translates to:
  /// **'Overweight'**
  String get rp4BmiOverweight;

  /// RP4/BR-10: WHO class 30–35
  ///
  /// In en, this message translates to:
  /// **'Obese'**
  String get rp4BmiObese;

  /// RP4/BR-10: WHO class 35 and above
  ///
  /// In en, this message translates to:
  /// **'Severely obese'**
  String get rp4BmiSeverelyObese;

  /// RP4/d064: height row label and the height sheet's title
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get rp4Height;

  /// RP4: screen-reader text of the height row
  ///
  /// In en, this message translates to:
  /// **'Edit height, {value}'**
  String rp4HeightEdit(String value);

  /// RP4/d066: save pill of the weight and height sheets
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get rp4Save;

  /// RP4: the weight or height write failed
  ///
  /// In en, this message translates to:
  /// **'Not saved. Check your connection and try again.'**
  String get rp4SaveFailed;

  /// RP4/d066: screen-reader text of the date pill
  ///
  /// In en, this message translates to:
  /// **'Change date, {date}'**
  String rp4PickDate(String date);

  /// RP4: hint of the weight/height ruler
  ///
  /// In en, this message translates to:
  /// **'{label}, use swipe up or down to adjust'**
  String rp4RulerSemantics(String label);

  /// RP4/d060: calendar arrow
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get rp4PreviousMonth;

  /// RP4/d060: calendar arrow
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get rp4NextMonth;

  /// RP4/d060: history section title
  ///
  /// In en, this message translates to:
  /// **'Weekly summary'**
  String get rp4WeeklySummary;

  /// RP4/d060: a week's date range
  ///
  /// In en, this message translates to:
  /// **'{start} - {end}'**
  String rp4WeekRange(String start, String end);

  /// RP4/d060: completed workouts in a week
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No workouts} =1{1 workout} other{{count} workouts}}'**
  String rp4WeekWorkouts(int count);

  /// RP4: screen-reader text of a history row
  ///
  /// In en, this message translates to:
  /// **'{title}, {date}, {duration}, {status}. Opens the details'**
  String rp4SessionRowSemantics(
    String title,
    String date,
    String duration,
    String status,
  );

  /// RP4: session detail row
  ///
  /// In en, this message translates to:
  /// **'Started'**
  String get rp4DetailStarted;

  /// RP4: session detail row
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get rp4DetailFinished;

  /// RP4: session detail row
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get rp4DetailDuration;

  /// RP4: session detail row
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get rp4DetailStatus;

  /// RP4: session detail row
  ///
  /// In en, this message translates to:
  /// **'Programme'**
  String get rp4DetailProgramme;

  /// RP4: session detail row
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get rp4DetailDay;

  /// RP4: session detail row; value is Free workout or the programme day
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get rp4DetailType;

  /// RP4: session detail for a session with no finish time
  ///
  /// In en, this message translates to:
  /// **'Not finished'**
  String get rp4DetailNoFinish;

  /// RP4/d067: the Discover tab's page title
  ///
  /// In en, this message translates to:
  /// **'DISCOVER'**
  String get rp4DiscoverTitle;

  /// RP4/d067: history icon's tooltip and the sheet's title
  ///
  /// In en, this message translates to:
  /// **'Recent workouts'**
  String get rp4Recent;

  /// RP4: recent sheet with nothing yet
  ///
  /// In en, this message translates to:
  /// **'Free workouts you do appear here.'**
  String get rp4RecentEmpty;

  /// RP4/d067: section title
  ///
  /// In en, this message translates to:
  /// **'Picks for you'**
  String get rp4PicksTitle;

  /// RP4/d067: the collection banner's title
  ///
  /// In en, this message translates to:
  /// **'All free workouts'**
  String get rp4CollectionTitle;

  /// RP4/d067: the collection banner's count
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout} other{{count} workouts}}'**
  String rp4CollectionCount(int count);

  /// RP4/d068: section title
  ///
  /// In en, this message translates to:
  /// **'For beginners'**
  String get rp4BeginnersTitle;

  /// RP4/d068: section title
  ///
  /// In en, this message translates to:
  /// **'Fast workout'**
  String get rp4FastTitle;

  /// RP4/d068: section title
  ///
  /// In en, this message translates to:
  /// **'Body focus'**
  String get rp4BodyFocusTitle;

  /// RP4/CNT1: body area
  ///
  /// In en, this message translates to:
  /// **'Abs'**
  String get rp4AreaAbs;

  /// RP4/CNT1: body area
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get rp4AreaChest;

  /// RP4/CNT1: body area
  ///
  /// In en, this message translates to:
  /// **'Arm'**
  String get rp4AreaArm;

  /// RP4/CNT1: body area
  ///
  /// In en, this message translates to:
  /// **'Leg'**
  String get rp4AreaLeg;

  /// RP4/CNT1: body area
  ///
  /// In en, this message translates to:
  /// **'Shoulder & back'**
  String get rp4AreaShoulderBack;

  /// RP4: screen-reader text of a Discover card that opens one workout
  ///
  /// In en, this message translates to:
  /// **'{title}, {meta}. Opens the workout'**
  String rp4FeaturedSemantics(String title, String meta);

  /// RP4: screen-reader text of a Discover card that opens a list
  ///
  /// In en, this message translates to:
  /// **'{title}, {count}. Opens the list'**
  String rp4GroupSemantics(String title, String count);

  /// RP4: entry to the exercise catalog and that screen's title
  ///
  /// In en, this message translates to:
  /// **'Exercise library'**
  String get rp4LibraryTitle;

  /// RP4: subtitle of the exercise library entry
  ///
  /// In en, this message translates to:
  /// **'Every exercise, by muscle and equipment'**
  String get rp4LibrarySubtitle;

  /// RP5/d002: the stepper's Skip link
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get rp5OnboardingSkip;

  /// RP5/d002: the stepper's bottom pill
  ///
  /// In en, this message translates to:
  /// **'NEXT'**
  String get rp5OnboardingNext;

  /// RP5/d002: gender question
  ///
  /// In en, this message translates to:
  /// **'What\'s your gender?'**
  String get rp5GenderTitle;

  /// RP5/d002: gender subtitle
  ///
  /// In en, this message translates to:
  /// **'Let us know you better'**
  String get rp5GenderSubtitle;

  /// RP5/d002, F23: gender option
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get rp5GenderMale;

  /// RP5/d002, F23: gender option
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get rp5GenderFemale;

  /// RP5/d005: focus-area question
  ///
  /// In en, this message translates to:
  /// **'Please choose your focus area'**
  String get rp5FocusTitle;

  /// RP5/d005: focus area
  ///
  /// In en, this message translates to:
  /// **'Full body'**
  String get rp5FocusFullBody;

  /// RP5/d005: focus area
  ///
  /// In en, this message translates to:
  /// **'Arm'**
  String get rp5FocusArm;

  /// RP5/d005: focus area
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get rp5FocusChest;

  /// RP5/d005: focus area
  ///
  /// In en, this message translates to:
  /// **'Abs'**
  String get rp5FocusAbs;

  /// RP5/d005: focus area
  ///
  /// In en, this message translates to:
  /// **'Leg'**
  String get rp5FocusLeg;

  /// RP5/d006: goal question
  ///
  /// In en, this message translates to:
  /// **'What are your main goals?'**
  String get rp5GoalTitle;

  /// RP5/d008: level question
  ///
  /// In en, this message translates to:
  /// **'How many push-ups can you do at one time?'**
  String get rp5LevelTitle;

  /// RP5/d008: beginner detail
  ///
  /// In en, this message translates to:
  /// **'3-5 push-ups'**
  String get rp5LevelBeginnerDetail;

  /// RP5/d008: intermediate detail
  ///
  /// In en, this message translates to:
  /// **'5-10 push-ups'**
  String get rp5LevelIntermediateDetail;

  /// RP5/d008: advanced detail
  ///
  /// In en, this message translates to:
  /// **'At least 10'**
  String get rp5LevelAdvancedDetail;

  /// RP5/d009: activity question
  ///
  /// In en, this message translates to:
  /// **'What\'s your activity level?'**
  String get rp5ActivityTitle;

  /// RP5/d009: activity option
  ///
  /// In en, this message translates to:
  /// **'Sedentary'**
  String get rp5ActivitySedentary;

  /// RP5/d009: activity option
  ///
  /// In en, this message translates to:
  /// **'Lightly active'**
  String get rp5ActivityLightly;

  /// RP5/d009: activity option
  ///
  /// In en, this message translates to:
  /// **'Moderately active'**
  String get rp5ActivityModerately;

  /// RP5/d009: activity option
  ///
  /// In en, this message translates to:
  /// **'Very active'**
  String get rp5ActivityVery;

  /// RP5/d010: weekly goal question
  ///
  /// In en, this message translates to:
  /// **'Set your weekly goal'**
  String get rp5WeeklyGoalTitle;

  /// RP5/d010: weekly goal subtitle
  ///
  /// In en, this message translates to:
  /// **'We recommend training at least 3 days weekly for a better result.'**
  String get rp5WeeklyGoalSubtitle;

  /// RP5/d010: day-count label
  ///
  /// In en, this message translates to:
  /// **'Weekly training days'**
  String get rp5WeeklyTrainingDays;

  /// RP5/d010, d011: first-day label and sheet title
  ///
  /// In en, this message translates to:
  /// **'First day of week'**
  String get rp5FirstDayOfWeek;

  /// RP5/d011: sheet cancel pill
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get rp5Cancel;

  /// RP5/d011: sheet save pill
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get rp5Save;

  /// RP5/d013: weight and height question
  ///
  /// In en, this message translates to:
  /// **'Let us know you better'**
  String get rp5BodyTitle;

  /// RP5/d013: weight and height subtitle
  ///
  /// In en, this message translates to:
  /// **'Let us know you better to help boost your workout results'**
  String get rp5BodySubtitle;

  /// RP5: weight, height, gender and birth year stay on the device (RP5-B01..B04)
  ///
  /// In en, this message translates to:
  /// **'Saved on this phone only.'**
  String get rp5BodyDeviceNote;

  /// RP5/d013: weight ruler title
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get rp5Weight;

  /// RP5/d013: height ruler title
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get rp5Height;

  /// RP5/d013: kilogram unit
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get rp5UnitKg;

  /// RP5/d013: pound unit
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get rp5UnitLb;

  /// RP5/d013: centimetre unit
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get rp5UnitCm;

  /// RP5/d013: foot unit
  ///
  /// In en, this message translates to:
  /// **'ft'**
  String get rp5UnitFt;

  /// RP5/d013: inch unit
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get rp5UnitIn;

  /// RP5/d013: last question's pill
  ///
  /// In en, this message translates to:
  /// **'GET MY PLAN'**
  String get rp5GetMyPlan;

  /// RP5/d015: plan generation title
  ///
  /// In en, this message translates to:
  /// **'GENERATING THE PLAN FOR YOU'**
  String get rp5GeneratingTitle;

  /// RP5/d015: plan generation subtitle
  ///
  /// In en, this message translates to:
  /// **'Preparing your plan based on your goal..'**
  String get rp5GeneratingSubtitle;

  /// RP5/d015: first generation step; areas is a comma-separated list of focus areas
  ///
  /// In en, this message translates to:
  /// **'Select targeted workout: {areas}'**
  String rp5GeneratingFocus(String areas);

  /// RP5/d015: last generation step
  ///
  /// In en, this message translates to:
  /// **'Your personalized plan is ready!'**
  String get rp5GeneratingReady;

  /// RP5/d016: plan title
  ///
  /// In en, this message translates to:
  /// **'Your plan is ready!'**
  String get rp5PlanReadyTitle;

  /// RP5/d016: plan subtitle
  ///
  /// In en, this message translates to:
  /// **'We have selected this plan that suits you best'**
  String get rp5PlanReadySubtitle;

  /// RP5/d016: card title when no programme can be read
  ///
  /// In en, this message translates to:
  /// **'YOUR STARTER PLAN'**
  String get rp5PlanFallbackTitle;

  /// Onboarding plan details after multiple focus groups led to an exact full-body template match.
  ///
  /// In en, this message translates to:
  /// **'Your plan covers the whole body because you chose areas from different muscle groups.'**
  String get planMixedFocusReason;

  /// RP5/d016: card body when no programme can be read
  ///
  /// In en, this message translates to:
  /// **'Short bodyweight workouts that build up week by week.'**
  String get rp5PlanFallbackBody;

  /// RP5/d016: plan pill
  ///
  /// In en, this message translates to:
  /// **'START NOW'**
  String get rp5StartNow;

  /// RP5/d016: plan link
  ///
  /// In en, this message translates to:
  /// **'Go to homepage'**
  String get rp5GoToHomepage;

  /// RP5/d077: Settings tab title
  ///
  /// In en, this message translates to:
  /// **'SETTINGS'**
  String get rp5SettingsTitle;

  /// RP5/d077, d086b: general settings row and screen title
  ///
  /// In en, this message translates to:
  /// **'General settings'**
  String get rp5SettingsGeneral;

  /// RP5/F23: profile row and dialog title
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get rp5SettingsGender;

  /// RP5/F23: profile row and dialog title
  ///
  /// In en, this message translates to:
  /// **'Birth year'**
  String get rp5SettingsBirthYear;

  /// RP5: a profile row with no value
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get rp5SettingsNotSet;

  /// RP5/d080: dialog cancel action
  ///
  /// In en, this message translates to:
  /// **'CANCEL'**
  String get rp5DialogCancel;

  /// RP5/d080: dialog confirm action
  ///
  /// In en, this message translates to:
  /// **'SET'**
  String get rp5DialogSet;

  /// RP5/d080: birth-year stepper, previous
  ///
  /// In en, this message translates to:
  /// **'Earlier year'**
  String get rp5BirthYearEarlier;

  /// RP5/d080: birth-year stepper, next
  ///
  /// In en, this message translates to:
  /// **'Later year'**
  String get rp5BirthYearLater;

  /// RP5/d086b: units row
  ///
  /// In en, this message translates to:
  /// **'Metric & Imperial Units'**
  String get rp5SettingsUnits;

  /// RP5/d088: metric value
  ///
  /// In en, this message translates to:
  /// **'kg, cm'**
  String get rp5SettingsUnitsMetric;

  /// RP5/d088: imperial value
  ///
  /// In en, this message translates to:
  /// **'lb, ft'**
  String get rp5SettingsUnitsImperial;

  /// RP5/d078: settings footer
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String rp5SettingsVersion(String version);

  /// RP2b/p002: the header flame's spoken name and tooltip
  ///
  /// In en, this message translates to:
  /// **'Streak: {count, plural, =1{1 day} other{{count} days}}'**
  String rp2bStreakTooltip(int count);

  /// RP2b/p011: streak screen title under the flame
  ///
  /// In en, this message translates to:
  /// **'Day streak'**
  String get rp2bStreakTitle;

  /// RP2b/p011: the longest streak
  ///
  /// In en, this message translates to:
  /// **'Best: {count, plural, =1{1 day} other{{count} days}}'**
  String rp2bStreakBest(int count);

  /// RP2b/p011: line when the streak is 0
  ///
  /// In en, this message translates to:
  /// **'Ready to get back on track? Today is your new chance to beat yourself!'**
  String get rp2bStreakIdle;

  /// RP2b/p011: line when a streak runs but today is not done
  ///
  /// In en, this message translates to:
  /// **'Keep it going! Train today to grow your streak.'**
  String get rp2bStreakGoing;

  /// RP2b/p011: line when today is done
  ///
  /// In en, this message translates to:
  /// **'You trained today. Come back tomorrow to keep your streak!'**
  String get rp2bStreakDoneToday;

  /// RP2b/p011: bottom pill
  ///
  /// In en, this message translates to:
  /// **'Start workout'**
  String get rp2bStreakStart;

  /// RP2b/p002/p012: search field hint
  ///
  /// In en, this message translates to:
  /// **'Search workouts, plans…'**
  String get rp2bSearchHint;

  /// RP2b/p015: clear button in the field
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get rp2bSearchClear;

  /// RP2b/p012/p065: section title
  ///
  /// In en, this message translates to:
  /// **'Body focus'**
  String get rp2bBodyFocus;

  /// RP2b/p012: section title
  ///
  /// In en, this message translates to:
  /// **'Workout type'**
  String get rp2bSearchType;

  /// RP2b/p012: section title
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get rp2bSearchLevel;

  /// RP2b/p012: section title
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get rp2bSearchDuration;

  /// RP2b/p012: duration tile ≤ 10 minutes
  ///
  /// In en, this message translates to:
  /// **'Up to 10 min'**
  String get rp2bSearchDurationShort;

  /// RP2b/p012: duration tile
  ///
  /// In en, this message translates to:
  /// **'11–20 min'**
  String get rp2bSearchDurationMedium;

  /// RP2b/p012: duration tile
  ///
  /// In en, this message translates to:
  /// **'21–30 min'**
  String get rp2bSearchDurationLong;

  /// RP2b/p015: result group of programmes
  ///
  /// In en, this message translates to:
  /// **'Plans'**
  String get rp2bSearchPlans;

  /// RP2b/p015: result group of free workouts
  ///
  /// In en, this message translates to:
  /// **'Workouts'**
  String get rp2bSearchWorkouts;

  /// RP2b/p015: no-results title
  ///
  /// In en, this message translates to:
  /// **'Sorry, no results found.'**
  String get rp2bSearchNoResultsTitle;

  /// RP2b/p015: no-results body
  ///
  /// In en, this message translates to:
  /// **'Try other keywords to find the workout you like.'**
  String get rp2bSearchNoResultsBody;

  /// RP2b/p014: empty filtered list
  ///
  /// In en, this message translates to:
  /// **'No workouts match this filter yet.'**
  String get rp2bSearchFilterEmpty;

  /// RP2b/p009: editor title
  ///
  /// In en, this message translates to:
  /// **'Set your weekly goal'**
  String get rp2bWeekGoalTitle;

  /// RP2b/p009: editor hint
  ///
  /// In en, this message translates to:
  /// **'We recommend training at least 3 days a week for better results.'**
  String get rp2bWeekGoalHint;

  /// RP2b/p009: grid label
  ///
  /// In en, this message translates to:
  /// **'Weekly training days'**
  String get rp2bWeekGoalDays;

  /// RP2b/p009/p010: drop-down label and wheel title
  ///
  /// In en, this message translates to:
  /// **'First day of the week'**
  String get rp2bWeekGoalFirstDay;

  /// RP2b/p009/p010: save pill
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get rp2bWeekGoalSave;

  /// RP2b/p009: save failure line
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your goal. Check your connection and try again.'**
  String get rp2bWeekGoalSaveFailed;

  /// RP2b/p065: when the workout was last completed
  ///
  /// In en, this message translates to:
  /// **'Last time: {date}'**
  String rp2bBodyFocusLastTime(String date);

  /// RP2b/p002: challenge section link to the list
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get rp2bChallengeMore;

  /// RP2b/p016: programme length in days
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String rp2bChallengeDays(int count);

  /// RP2b/p002/p016: card pill
  ///
  /// In en, this message translates to:
  /// **'Start day {day}'**
  String rp2bChallengeStartDay(int day);

  /// RP2b/p016: the round arrow beside the title
  ///
  /// In en, this message translates to:
  /// **'Open the plan of {title}'**
  String rp2bChallengeOpenPlan(String title);

  /// RP2b/p016: programme list title
  ///
  /// In en, this message translates to:
  /// **'Challenges'**
  String get rp2bProgramsTitle;

  /// RP2b/p016: filter tab
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get rp2bProgramsAll;

  /// RP2b/p141: level picker title
  ///
  /// In en, this message translates to:
  /// **'Choose the challenge level'**
  String get rp2bLevelPickerTitle;

  /// RP2b/p141: the hero's level pencil spoken name
  ///
  /// In en, this message translates to:
  /// **'Change the level, now {level}'**
  String rp2bLevelPickerEdit(String level);

  /// RP3b p022: list title above the sections
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get rp3bPreviewExercisesTitle;

  /// RP3b p022: opens the edit page (the reference's mistranslated «الملحق»)
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get rp3bPreviewEdit;

  /// RP3b p093: the workout's description title
  ///
  /// In en, this message translates to:
  /// **'Introduction'**
  String get rp3bPreviewIntro;

  /// RP3b p093: stat with the flame glyph
  ///
  /// In en, this message translates to:
  /// **'{count} exercises'**
  String rp3bPreviewStatExercises(int count);

  /// RP3b p093: stat with the timer glyph
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String rp3bPreviewStatMinutes(int minutes);

  /// RP3b p022: section title
  ///
  /// In en, this message translates to:
  /// **'Warm-up'**
  String get rp3bSectionWarmup;

  /// RP3b p022: section title
  ///
  /// In en, this message translates to:
  /// **'Training'**
  String get rp3bSectionTraining;

  /// RP3b p022: section title
  ///
  /// In en, this message translates to:
  /// **'Cool-down'**
  String get rp3bSectionCooldown;

  /// RP3b p022: a row whose target the user changed
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get rp3bPreviewEdited;

  /// RP3b p104: restart the workout left for later
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get rp3bPreviewRestart;

  /// RP3b p104: continue the workout left for later
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get rp3bPreviewContinue;

  /// RP3b p026: back to the plan's targets
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get rp3bEditReset;

  /// RP3b p026: note under the title
  ///
  /// In en, this message translates to:
  /// **'Changes stay on this phone and apply the next time you start this workout. The plan itself does not change.'**
  String get rp3bEditNote;

  /// RP3b p026: stepper's spoken label
  ///
  /// In en, this message translates to:
  /// **'Target for {name}'**
  String rp3bEditTargetLabel(String name);

  /// RP3b p033: sheet title and the gear's label
  ///
  /// In en, this message translates to:
  /// **'Workout settings'**
  String get rp3bSettingsSheetTitle;

  /// RP3b p033: closes the sheet
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get rp3bSettingsDone;

  /// RP3b p033: the X
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get rp3bSettingsClose;

  /// RP3b p033/p118: rest row (the reference's mistranslated «إعادة تعيين المؤقت»)
  ///
  /// In en, this message translates to:
  /// **'Rest timer'**
  String get rp3bRestTimer;

  /// RP3b p033/p118: get-ready row
  ///
  /// In en, this message translates to:
  /// **'Get-ready timer'**
  String get rp3bGetReadyTimer;

  /// RP3b p036: rest tab
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get rp3bRestDefault;

  /// RP3b p036: rest tab
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get rp3bRestCustom;

  /// RP3b p036: switch
  ///
  /// In en, this message translates to:
  /// **'Enable rest'**
  String get rp3bRestEnable;

  /// RP3b p033: rest row value when rests are off
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get rp3bRestOff;

  /// RP3b p036: AZM's note under the wheel (RP3-D01)
  ///
  /// In en, this message translates to:
  /// **'Applies to the rest between two different exercises; rests between sets and rounds keep the plan\'s length.'**
  String get rp3bRestScope;

  /// RP3b p036: the default tab's value
  ///
  /// In en, this message translates to:
  /// **'{seconds} seconds between exercises'**
  String rp3bRestDefaultBody(int seconds);

  /// RP3b p036: wheel label
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String rp3bSecondsShort(int seconds);

  /// RP3b p036/p037: wheel's spoken label
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get rp3bWheelLabel;

  /// RP3b p139: mode chip
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get rp3bModeReps;

  /// RP3b p139: mode chip in time mode
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get rp3bModeTime;

  /// RP3b p139: the chip's spoken hint
  ///
  /// In en, this message translates to:
  /// **'Choose mode'**
  String get rp3bModeChipHint;

  /// RP3b p140: sheet title
  ///
  /// In en, this message translates to:
  /// **'Choose mode'**
  String get rp3bModeSheetTitle;

  /// RP3b p140: sheet subtitle
  ///
  /// In en, this message translates to:
  /// **'Some exercises can be done by reps or by time'**
  String get rp3bModeSheetBody;

  /// RP3b p140: option
  ///
  /// In en, this message translates to:
  /// **'Reps mode'**
  String get rp3bModeRepsTitle;

  /// RP3b p140: option body
  ///
  /// In en, this message translates to:
  /// **'Do a set number of reps'**
  String get rp3bModeRepsBody;

  /// RP3b p140: option
  ///
  /// In en, this message translates to:
  /// **'Time mode'**
  String get rp3bModeTimeTitle;

  /// RP3b p140: option body
  ///
  /// In en, this message translates to:
  /// **'Do the exercise for a set time'**
  String get rp3bModeTimeBody;

  /// RP3b p140: note
  ///
  /// In en, this message translates to:
  /// **'This setting applies to all exercises that support both modes'**
  String get rp3bModeNote;

  /// RP3b p140: confirm
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get rp3bModeConfirm;

  /// RP3b p097: the pause pill's spoken progress
  ///
  /// In en, this message translates to:
  /// **'{percent}% of this set done'**
  String rp3bPillProgress(int percent);

  /// RP3b p098: opens the rest sheet
  ///
  /// In en, this message translates to:
  /// **'Edit rest time'**
  String get rp3bRestEdit;

  /// RP3b p102: count of exercises done
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No exercises done yet} =1{1 exercise done!} other{{count} exercises done!}}'**
  String rp3bQuitDone(int count);

  /// RP3b p102: headline
  ///
  /// In en, this message translates to:
  /// **'You\'re doing great! Keep going!'**
  String get rp3bQuitMotivate;

  /// RP3b p102: primary
  ///
  /// In en, this message translates to:
  /// **'Continue workout'**
  String get rp3bQuitContinue;

  /// RP3b p102: link to the reasons
  ///
  /// In en, this message translates to:
  /// **'Do it later'**
  String get rp3bQuitLater;

  /// RP3b p107: hero action
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get rp3bResultReminder;

  /// RP3b p111: BMI with no height
  ///
  /// In en, this message translates to:
  /// **'Tap here to enter your height'**
  String get rp3bBmiEnterHeight;

  /// RP3b p106: sheet title
  ///
  /// In en, this message translates to:
  /// **'Set your next workout time'**
  String get rp3bNextTitle;

  /// RP3b p106: saves the reminder
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get rp3bNextDone;

  /// RP3b p106: closes without a reminder
  ///
  /// In en, this message translates to:
  /// **'Don\'t remind me'**
  String get rp3bNextNoReminder;

  /// RP3b p106: wheel label
  ///
  /// In en, this message translates to:
  /// **'Hour'**
  String get rp3bNextHour;

  /// RP3b p106: wheel label
  ///
  /// In en, this message translates to:
  /// **'Minute'**
  String get rp3bNextMinute;

  /// RP3b p106: wheel label
  ///
  /// In en, this message translates to:
  /// **'AM or PM'**
  String get rp3bNextPeriod;

  /// RP3b p106: wheel value
  ///
  /// In en, this message translates to:
  /// **'AM'**
  String get rp3bAm;

  /// RP3b p106: wheel value
  ///
  /// In en, this message translates to:
  /// **'PM'**
  String get rp3bPm;

  /// RP3b p106: AZM's note
  ///
  /// In en, this message translates to:
  /// **'A daily reminder on this phone. Change it any time in Settings > Reminders.'**
  String get rp3bNextNote;

  /// RP3b p106: confirmation
  ///
  /// In en, this message translates to:
  /// **'Reminder set for {time} every day'**
  String rp3bNextSaved(String time);

  /// RP4b/p087: Discover's search glyph tooltip
  ///
  /// In en, this message translates to:
  /// **'Search workouts'**
  String get rp4bSearch;

  /// RP4b/p012: the search field's hint
  ///
  /// In en, this message translates to:
  /// **'Search workouts'**
  String get rp4bSearchHint;

  /// RP4b/p015: nothing matched the search
  ///
  /// In en, this message translates to:
  /// **'Sorry, no results found.'**
  String get rp4bSearchNoResultsTitle;

  /// RP4b/p015: tip under no results
  ///
  /// In en, this message translates to:
  /// **'Check the spelling or try a shorter word.'**
  String get rp4bSearchNoResultsTip;

  /// RP4b/p089: Discover section of AZM's programmes
  ///
  /// In en, this message translates to:
  /// **'Challenge'**
  String get rp4bChallengeTitle;

  /// RP4b/p089: a programme card's length (screen readers)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week} other{{count} weeks}}'**
  String rp4bChallengeWeeks(int count);

  /// RP4b/p089: a programme card
  ///
  /// In en, this message translates to:
  /// **'{title}, {length}. Opens the programme'**
  String rp4bChallengeSemantics(String title, String length);

  /// RP4b/p092: abs area page introduction
  ///
  /// In en, this message translates to:
  /// **'Build a stronger core with focused abs workouts for every level.'**
  String get rp4bAreaAbsIntro;

  /// RP4b/p092: chest area page introduction
  ///
  /// In en, this message translates to:
  /// **'Push-up based chest workouts, from first reps to harder sets.'**
  String get rp4bAreaChestIntro;

  /// RP4b/p092: arm area page introduction
  ///
  /// In en, this message translates to:
  /// **'Stronger arms with bodyweight moves, for every level.'**
  String get rp4bAreaArmIntro;

  /// RP4b/p092: leg area page introduction
  ///
  /// In en, this message translates to:
  /// **'Squats, lunges and holds for stronger legs, for every level.'**
  String get rp4bAreaLegIntro;

  /// RP4b/p092: shoulder and back area page introduction
  ///
  /// In en, this message translates to:
  /// **'Shoulder and back workouts for better posture, for every level.'**
  String get rp4bAreaShoulderBackIntro;

  /// RP4b/p072: a history row that opens the workout preview
  ///
  /// In en, this message translates to:
  /// **'{title}, {date}, {duration}, {status}. Opens the workout'**
  String rp4bSessionRowSemantics(
    String title,
    String date,
    String duration,
    String status,
  );

  /// RP4b/p072: a history row whose workout cannot be opened
  ///
  /// In en, this message translates to:
  /// **'{title}, {date}, {duration}, {status}'**
  String rp4bSessionRowStatic(
    String title,
    String date,
    String duration,
    String status,
  );

  /// RP5b/p117, p126: settings row and screen title
  ///
  /// In en, this message translates to:
  /// **'Voice options (TTS)'**
  String get rp5bSettingsVoice;

  /// RP5b/p121: general settings switch
  ///
  /// In en, this message translates to:
  /// **'Keep the screen on all the time'**
  String get rp5bKeepScreenOnAlways;

  /// RP5b/p121: general settings row
  ///
  /// In en, this message translates to:
  /// **'Manage account'**
  String get rp5bManageAccount;

  /// RP5b/p125: units row
  ///
  /// In en, this message translates to:
  /// **'Weight unit'**
  String get rp5bWeightUnit;

  /// RP5b/p125: units row
  ///
  /// In en, this message translates to:
  /// **'Height unit'**
  String get rp5bHeightUnit;

  /// RP5b/p125: weight unit value
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get rp5bUnitKg;

  /// RP5b/p125: weight unit value
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get rp5bUnitLb;

  /// RP5b/p125: height unit value
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get rp5bUnitCm;

  /// RP5b/p125: height unit value
  ///
  /// In en, this message translates to:
  /// **'ft, in'**
  String get rp5bUnitFtIn;

  /// RP5b/p125: note under the units rows (RP5-D04)
  ///
  /// In en, this message translates to:
  /// **'Weight and height change together.'**
  String get rp5bUnitsTogether;

  /// RP5b/p123: reminder card, the weekdays' heading
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get rp5bReminderRepeat;

  /// RP5b/p122: notification primer title
  ///
  /// In en, this message translates to:
  /// **'Turn on notifications'**
  String get rp5bPrimerTitle;

  /// RP5b/p122: notification primer body
  ///
  /// In en, this message translates to:
  /// **'So we can help you keep training and stay motivated every day.'**
  String get rp5bPrimerBody;

  /// RP5b/p122: primer button, then the system prompt
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get rp5bPrimerAllow;

  /// RP5b/p122: primer link
  ///
  /// In en, this message translates to:
  /// **'Maybe later'**
  String get rp5bPrimerLater;

  /// RP5b/p122: primer close button
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get rp5bPrimerClose;

  /// RP5b/p122: primer illustration
  ///
  /// In en, this message translates to:
  /// **'Picture: the app\'s notification switch turned on'**
  String get rp5bPrimerIllustrationLabel;

  /// RP5b/p122: illustration header
  ///
  /// In en, this message translates to:
  /// **'App notifications'**
  String get rp5bPrimerAppNotifications;

  /// RP5b/p122: illustration switch label
  ///
  /// In en, this message translates to:
  /// **'Show notifications'**
  String get rp5bPrimerShowNotifications;

  /// RP5b/p126: the one voice engine
  ///
  /// In en, this message translates to:
  /// **'Device TTS engine'**
  String get rp5bVoiceDeviceEngine;

  /// RP5b/p126: speaks a sample line
  ///
  /// In en, this message translates to:
  /// **'Test voice'**
  String get rp5bVoiceTest;

  /// RP5b/p126: the sample line spoken by Test voice
  ///
  /// In en, this message translates to:
  /// **'Get ready. Next exercise, thirty seconds.'**
  String get rp5bVoiceTestLine;

  /// RP5b/p126: row title
  ///
  /// In en, this message translates to:
  /// **'Voice language'**
  String get rp5bVoiceLanguage;

  /// RP5b/p126: the voice follows the app language
  ///
  /// In en, this message translates to:
  /// **'{language}, as the app'**
  String rp5bVoiceLanguageValue(String language);

  /// RP5b/p126: note under the voice rows
  ///
  /// In en, this message translates to:
  /// **'AZM speaks with the voice engine on this phone. Nothing is downloaded and nothing leaves the phone.'**
  String get rp5bVoiceDeviceNote;

  /// BEP1c/RFC-0007 §C.1: weight card note for a permanent account with the health notice in force
  ///
  /// In en, this message translates to:
  /// **'Saved to your AZM account under the health notice. You can delete it in Privacy & your data.'**
  String get bep1cWeightPrivacyAccount;

  /// BEP1c: weight card message when the health notice is not in force
  ///
  /// In en, this message translates to:
  /// **'Training recording is off, so this wasn\'t saved. Turn it on in Privacy & your data.'**
  String get bep1cWeightNotRecording;

  /// BEP1c: snack bar action that opens Privacy & your data
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get bep1cWeightOpenPrivacy;

  /// BEP1c: weight card message when the account write failed
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. Check your connection and try again.'**
  String get bep1cWeightSaveFailed;

  /// BEP1c/RFC-0007 Q-5: a history row's calorie estimate
  ///
  /// In en, this message translates to:
  /// **'{kcal} kcal'**
  String bep1cHistoryKcal(int kcal);

  /// BEP1c/RFC-0007 §E: export summary device value when nothing is chosen
  ///
  /// In en, this message translates to:
  /// **'not set'**
  String get bep1cDeviceNotSet;

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'Workout settings (rest, countdown, sounds and voice)'**
  String get bep1cDeviceWorkoutSettings;

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No liked exercises} =1{1 liked exercise} other{{count} liked exercises}}'**
  String bep1cDeviceLikes(int count);

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No disliked exercises} =1{1 disliked exercise} other{{count} disliked exercises}}'**
  String bep1cDeviceDislikes(int count);

  /// BEP1c/RFC-0007 §E: export summary device line (preview edits)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No workouts with your own order or targets} =1{1 workout with your own order or targets} other{{count} workouts with your own order or targets}}'**
  String bep1cDeviceEdits(int count);

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'Gender: {value}'**
  String bep1cDeviceGender(String value);

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'Birth year: {value}'**
  String bep1cDeviceBirthYear(String value);

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'Focus areas: {value}'**
  String bep1cDeviceFocusAreas(String value);

  /// BEP1c/RFC-0007 §E: export summary device line
  ///
  /// In en, this message translates to:
  /// **'Activity level: {value}'**
  String bep1cDeviceActivity(String value);

  /// BEP1c/RFC-0007 §E: export summary device line (guest)
  ///
  /// In en, this message translates to:
  /// **'Weight: {value} kg'**
  String bep1cDeviceWeight(String value);

  /// BEP1c/RFC-0007 §E: export summary device line (guest)
  ///
  /// In en, this message translates to:
  /// **'Height: {value} cm'**
  String bep1cDeviceHeight(String value);

  /// BEP1c/data-export 1.2.0: export summary profile row
  ///
  /// In en, this message translates to:
  /// **'First day of the week'**
  String get bep1cSummaryWeekStart;

  /// BEP1c/RFC-0007 §E: export summary table title
  ///
  /// In en, this message translates to:
  /// **'Weight and height'**
  String get bep1cSummaryBody;

  /// BEP1c: export summary column
  ///
  /// In en, this message translates to:
  /// **'Weight (kg)'**
  String get bep1cSummaryWeightKg;

  /// BEP1c: export summary column
  ///
  /// In en, this message translates to:
  /// **'Height (cm)'**
  String get bep1cSummaryHeightCm;

  /// HC1/RFC-0006 §G.3, p117: the Settings and result row title
  ///
  /// In en, this message translates to:
  /// **'Sync to Health Connect'**
  String get healthConnectRowLabel;

  /// HC1 §G.2: off state line
  ///
  /// In en, this message translates to:
  /// **'Save finished workouts to Health Connect'**
  String get healthConnectStateOff;

  /// HC1 §G.2: on state line
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get healthConnectStateOn;

  /// HC1 §G.2: on state line with the time of the last write; time is a formatted clock time or date, never personal
  ///
  /// In en, this message translates to:
  /// **'On · last saved {time}'**
  String healthConnectStateOnSaved(String time);

  /// HC1 §G.2: exercise granted, calories denied
  ///
  /// In en, this message translates to:
  /// **'On · calories not shared'**
  String get healthConnectStateNoCalories;

  /// HC1 §G.2: outbox entries not written yet
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout waiting to be saved} other{{count} workouts waiting to be saved}}'**
  String healthConnectStatePending(int count);

  /// HC1 §G.2: the permission was revoked later
  ///
  /// In en, this message translates to:
  /// **'Health Connect access was turned off'**
  String get healthConnectStateRevoked;

  /// HC1 §G.2/§C.3: opens the Play Store page
  ///
  /// In en, this message translates to:
  /// **'Install or update Health Connect'**
  String get healthConnectStateInstall;

  /// HC1 §E.2: shown once after 5 failed attempts
  ///
  /// In en, this message translates to:
  /// **'A workout couldn\'t be saved to Health Connect'**
  String get healthConnectStateFailed;

  /// HC1 §C.3 step 5: the insufficient-access panel after two cancels
  ///
  /// In en, this message translates to:
  /// **'AZM can\'t save workouts until access is allowed in Health Connect.'**
  String get healthConnectInsufficient;

  /// HC1 §C.3: opens Health Connect's settings for AZM
  ///
  /// In en, this message translates to:
  /// **'Open Health Connect'**
  String get healthConnectOpen;

  /// HC1 §C.3: opens Health Connect's settings for AZM
  ///
  /// In en, this message translates to:
  /// **'Manage in Health Connect'**
  String get healthConnectManage;

  /// HC1 §G.2: hides the write-failed notice
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get healthConnectDismiss;

  /// HC1 §G.3: explanation sheet title (prominent disclosure)
  ///
  /// In en, this message translates to:
  /// **'Save your AZM workouts to Health Connect'**
  String get healthConnectExplainTitle;

  /// HC1 §G.3: explanation body
  ///
  /// In en, this message translates to:
  /// **'When you finish a workout, AZM adds it to Health Connect on this phone: the workout name, its start and end time and, if you have entered your weight in AZM, an estimate of the calories burned. Apps you allow in Health Connect can see these workouts. AZM reads nothing from Health Connect, and you can stop syncing at any time in Settings.'**
  String get healthConnectExplainBody;

  /// HC1 §G.3/§B.4: the estimate honesty line
  ///
  /// In en, this message translates to:
  /// **'Calories are a general estimate from the workout\'s length and your weight, not a measurement.'**
  String get healthConnectExplainCalories;

  /// HC1 §G.3: shows Health Connect's permission screen
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get healthConnectExplainContinue;

  /// HC1 §G.3: leaves the switch off
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get healthConnectExplainNotNow;

  /// HC1 §C.3 step 7: the Disconnect sheet title
  ///
  /// In en, this message translates to:
  /// **'Stop syncing with Health Connect?'**
  String get healthConnectDisconnectTitle;

  /// HC1 §C.3 step 7: the Disconnect sheet body
  ///
  /// In en, this message translates to:
  /// **'AZM stops saving workouts and gives up its access to Health Connect. Workouts already saved stay there unless you remove them below.'**
  String get healthConnectDisconnectBody;

  /// HC1 §C.3 step 7: confirms the disconnect
  ///
  /// In en, this message translates to:
  /// **'Stop syncing'**
  String get healthConnectDisconnectAction;

  /// HC1 §F.2/§G.3: Health Connect's own deletion path
  ///
  /// In en, this message translates to:
  /// **'Workouts saved to Health Connect stay there even after you delete your account. You can delete them in Health Connect → App permissions → AZM → Delete app data.'**
  String get healthConnectKeepNote;

  /// HC1 §F.2: the unticked removal checkbox
  ///
  /// In en, this message translates to:
  /// **'Also remove AZM workouts from Health Connect on this phone'**
  String get healthConnectRemoveCheckbox;

  /// HC1 §F.2: the removal failed; followed by the keep note
  ///
  /// In en, this message translates to:
  /// **'AZM couldn\'t remove its workouts from Health Connect, so they may still be there.'**
  String get healthConnectRemoveFailed;

  /// HC1 §F.2: the removal succeeded
  ///
  /// In en, this message translates to:
  /// **'AZM\'s workouts were removed from Health Connect on this phone.'**
  String get healthConnectRemoved;

  /// HC1 §B.2/Q-4: the record title when the workout has none
  ///
  /// In en, this message translates to:
  /// **'AZM workout'**
  String get healthConnectFallbackTitle;

  /// RX1/p026: the ⇄ button on an edit row (tooltip)
  ///
  /// In en, this message translates to:
  /// **'Replace exercise'**
  String get rx1ReplaceAction;

  /// RX1/p027: the line above the sheet title
  ///
  /// In en, this message translates to:
  /// **'Current: {name}'**
  String rx1ReplaceCurrent(String name);

  /// RX1/p027: replace sheet title
  ///
  /// In en, this message translates to:
  /// **'Replace with…'**
  String get rx1ReplaceTitle;

  /// RX1/p027: filter pill with no filter set
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get rx1FilterButton;

  /// RX1/p027: filter pill; count = exercises matching the filter
  ///
  /// In en, this message translates to:
  /// **'Filtered ({count})'**
  String rx1FilterButtonCount(int count);

  /// RX1/p027: clears the filter and the search
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get rx1FilterClear;

  /// RX1/p027: the × on an active filter chip (screen reader)
  ///
  /// In en, this message translates to:
  /// **'Remove the filter {name}'**
  String rx1FilterRemove(String name);

  /// RX1/p027: search field hint
  ///
  /// In en, this message translates to:
  /// **'Search exercises'**
  String get rx1SearchHint;

  /// RX1/p027: section title
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get rx1Recommended;

  /// RX1/p027: section title
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get rx1All;

  /// RX1/p027: recommendation label
  ///
  /// In en, this message translates to:
  /// **'Similar'**
  String get rx1LabelSimilar;

  /// RX1/p027: recommendation label
  ///
  /// In en, this message translates to:
  /// **'Harder'**
  String get rx1LabelHarder;

  /// RX1: label on the row that brings back the planned exercise
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get rx1LabelPlanned;

  /// RX1: empty list
  ///
  /// In en, this message translates to:
  /// **'No exercise matches. Try another word or clear the filter.'**
  String get rx1NoResults;

  /// RX1: error state
  ///
  /// In en, this message translates to:
  /// **'The exercise list could not be loaded. Check your connection and try again.'**
  String get rx1LoadError;

  /// RX1/p028: filter sheet title
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get rx1FilterTitle;

  /// RX1/p028: exercises matching the filter being edited
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String rx1FilterCount(int count);

  /// RX1/p028: group title
  ///
  /// In en, this message translates to:
  /// **'Focus area'**
  String get rx1FilterArea;

  /// RX1/p028: group title
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get rx1FilterDifficulty;

  /// RX1/p028: group title (1.8.0 has Type; AZM filters by equipment)
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get rx1FilterEquipment;

  /// RX1/p028: equipment choice
  ///
  /// In en, this message translates to:
  /// **'No equipment'**
  String get rx1EquipmentNone;

  /// RX1/p028: difficulty choice (beginner)
  ///
  /// In en, this message translates to:
  /// **'Easy'**
  String get rx1DifficultyEasy;

  /// RX1/p028: difficulty choice (intermediate)
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get rx1DifficultyMedium;

  /// RX1/p028: difficulty choice (advanced)
  ///
  /// In en, this message translates to:
  /// **'Hard'**
  String get rx1DifficultyHard;

  /// RX1/p028: closes without changing the filter
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get rx1FilterCancel;

  /// RX1/p028: applies the filter
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get rx1FilterSave;

  /// RX1/p028: the bin beside the title (tooltip)
  ///
  /// In en, this message translates to:
  /// **'Clear the filter'**
  String get rx1FilterClearAll;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Abs'**
  String get rx1AreaAbs;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get rx1AreaChest;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get rx1AreaBack;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Arm'**
  String get rx1AreaArm;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Legs'**
  String get rx1AreaLegs;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Glutes'**
  String get rx1AreaGlutes;

  /// RX1/p028: area
  ///
  /// In en, this message translates to:
  /// **'Shoulders'**
  String get rx1AreaShoulders;

  /// RX1: AZM's extra area
  ///
  /// In en, this message translates to:
  /// **'Full body'**
  String get rx1AreaFullBody;

  /// RX1: line under a replaced exercise on the preview and edit rows
  ///
  /// In en, this message translates to:
  /// **'Replaced · instead of {name}'**
  String rx1ReplacedInsteadOf(String name);

  /// RX1: note at the bottom of the replace sheet
  ///
  /// In en, this message translates to:
  /// **'A replacement is kept on this phone for this workout. Your plan itself does not change.'**
  String get rx1ReplaceNote;

  /// MUS1 p095: the music card's title, its switch and the player's music button
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get mus1Music;

  /// MUS1 p095/p039: the line under a track's name
  ///
  /// In en, this message translates to:
  /// **'From your phone'**
  String get mus1TrackSource;

  /// MUS1 p095: round play button
  ///
  /// In en, this message translates to:
  /// **'Play music'**
  String get mus1Play;

  /// MUS1 p095: round pause button
  ///
  /// In en, this message translates to:
  /// **'Pause music'**
  String get mus1Pause;

  /// MUS1 p095: next button
  ///
  /// In en, this message translates to:
  /// **'Next track'**
  String get mus1Next;

  /// MUS1 p095: previous button
  ///
  /// In en, this message translates to:
  /// **'Previous track'**
  String get mus1Previous;

  /// MUS1 p095: opens the playlist sheet (p039)
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get mus1Playlist;

  /// MUS1 p095: the music volume slider
  ///
  /// In en, this message translates to:
  /// **'Music volume'**
  String get mus1Volume;

  /// MUS1 p039: the playlist's title
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get mus1UpNext;

  /// MUS1 p039: opens the system picker for audio files
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get mus1Import;

  /// MUS1 p039: while picked files are copied
  ///
  /// In en, this message translates to:
  /// **'Importing…'**
  String get mus1Importing;

  /// MUS1: the playlist is empty
  ///
  /// In en, this message translates to:
  /// **'No music yet'**
  String get mus1EmptyTitle;

  /// MUS1: the music card while the playlist is empty
  ///
  /// In en, this message translates to:
  /// **'Import audio files from your phone to play them during workouts.'**
  String get mus1EmptyHint;

  /// MUS1: the playlist's empty state
  ///
  /// In en, this message translates to:
  /// **'AZM has no music of its own. Import audio files from your phone to play them during workouts. They stay on this phone and are never uploaded.'**
  String get mus1EmptyBody;

  /// MUS1: the picker or the copy failed
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t import that file. Try another audio file.'**
  String get mus1ImportFailed;

  /// MUS1: a track could not be played
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play this track. Remove it or import it again.'**
  String get mus1PlaybackFailed;

  /// MUS1: screen-reader value of the playing row
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get mus1NowPlaying;

  /// MUS1: screen-reader label while the playlist is read
  ///
  /// In en, this message translates to:
  /// **'Loading your playlist'**
  String get mus1Loading;

  /// MUS1 p039: removes a track from the playlist and the phone
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String mus1Remove(String name);

  /// CW1b/p077 entry: Home card title
  ///
  /// In en, this message translates to:
  /// **'Create your own plan'**
  String get cw1bHomeTitle;

  /// CW1b: Home card body
  ///
  /// In en, this message translates to:
  /// **'Pick exercises from the library and set your own reps and times.'**
  String get cw1bHomeBody;

  /// CW1b/p080: the custom workouts list title
  ///
  /// In en, this message translates to:
  /// **'Custom workouts'**
  String get cw1bListTitle;

  /// CW1b/p080: empty list body
  ///
  /// In en, this message translates to:
  /// **'You can design your own plans to match your goals.'**
  String get cw1bEmptyBody;

  /// CW1b/p080: the create pill (with a plus icon)
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get cw1bCreate;

  /// CW1b: create disabled at the limit
  ///
  /// In en, this message translates to:
  /// **'You can keep up to 50 custom workouts.'**
  String get cw1bLimitNote;

  /// CW1b: offline; create, edit, delete and add are disabled
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to change your workouts.'**
  String get cw1bOfflineBanner;

  /// CW1b: offline with nothing saved on this phone
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to see your custom workouts.'**
  String get cw1bOfflineEmpty;

  /// CW1b: list load error
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your custom workouts.'**
  String get cw1bLoadError;

  /// CW1b: number of exercises in a workout
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String cw1bExerciseCount(int count);

  /// CW1b: card and builder summary; exercises = cw1bExerciseCount
  ///
  /// In en, this message translates to:
  /// **'{exercises} · ~{minutes} min'**
  String cw1bSummary(String exercises, int minutes);

  /// CW1b: card overflow menu tooltip
  ///
  /// In en, this message translates to:
  /// **'More options for {name}'**
  String cw1bMoreFor(String name);

  /// CW1b: overflow menu
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get cw1bEdit;

  /// CW1b: overflow menu and confirm button
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get cw1bDelete;

  /// CW1b: cancel
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cw1bCancel;

  /// CW1b §D.9: delete confirmation title
  ///
  /// In en, this message translates to:
  /// **'Delete this workout?'**
  String get cw1bDeleteTitle;

  /// CW1b §D.9: delete confirmation body
  ///
  /// In en, this message translates to:
  /// **'Your history stays.'**
  String get cw1bDeleteBody;

  /// CW1b: snackbar after a delete
  ///
  /// In en, this message translates to:
  /// **'Workout deleted'**
  String get cw1bDeleted;

  /// CW1b: name field label
  ///
  /// In en, this message translates to:
  /// **'Workout name'**
  String get cw1bNameLabel;

  /// CW1b: pencil tooltip and rename dialog title
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get cw1bRename;

  /// CW1b: invalid name
  ///
  /// In en, this message translates to:
  /// **'Enter a name of up to 50 characters.'**
  String get cw1bNameInvalid;

  /// CW1b: builder with no exercise
  ///
  /// In en, this message translates to:
  /// **'Add exercises to build your workout.'**
  String get cw1bBuilderEmpty;

  /// CW1b/p077: builder button and add sheet title
  ///
  /// In en, this message translates to:
  /// **'Add exercises'**
  String get cw1bAddExercises;

  /// CW1b: row trash tooltip
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String cw1bRemoveExercise(String name);

  /// CW1b: undo snackbar
  ///
  /// In en, this message translates to:
  /// **'{name} removed'**
  String cw1bRemoved(String name);

  /// CW1b: undo snackbar action
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get cw1bUndo;

  /// CW1b: TalkBack custom action
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get cw1bMoveUp;

  /// CW1b: TalkBack custom action
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get cw1bMoveDown;

  /// CW1b: drag handle label
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get cw1bReorder;

  /// CW1b: target chip label
  ///
  /// In en, this message translates to:
  /// **'Change the target of {name}'**
  String cw1bEditTarget(String name);

  /// CW1b §D.7: marked row
  ///
  /// In en, this message translates to:
  /// **'No longer available'**
  String get cw1bUnavailable;

  /// CW1b §D.7: CUSTOM_EXERCISE_UNAVAILABLE
  ///
  /// In en, this message translates to:
  /// **'Remove the exercises marked “No longer available” to save.'**
  String get cw1bUnavailableMessage;

  /// CW1b §D.6: rest row and sheet title
  ///
  /// In en, this message translates to:
  /// **'Rest between exercises'**
  String get cw1bRest;

  /// CW1b: a number of seconds
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String cw1bSeconds(int seconds);

  /// CW1b §B.5: soft hint when no warm-up is first
  ///
  /// In en, this message translates to:
  /// **'Start with a warm-up exercise.'**
  String get cw1bHintWarmup;

  /// CW1b §B.5: soft hint over 45 minutes
  ///
  /// In en, this message translates to:
  /// **'This is a long workout. Make sure you are used to this amount of training.'**
  String get cw1bHintLong;

  /// CW1b: save pill and filter save
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get cw1bSave;

  /// CW1b: screen-reader label of the save spinner
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get cw1bSaving;

  /// CW1b §D.7: network error while saving
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. Check your connection and try again.'**
  String get cw1bSaveFailed;

  /// CW1b §D.6: back with unsaved changes
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get cw1bDiscardTitle;

  /// CW1b: discard
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get cw1bDiscard;

  /// CW1b: keep editing
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get cw1bKeepEditing;

  /// CW1b §B.5: one-time safety sheet title
  ///
  /// In en, this message translates to:
  /// **'Your own workout'**
  String get cw1bSafetyTitle;

  /// CW1b §B.5: safety copy (coach and legal review pending)
  ///
  /// In en, this message translates to:
  /// **'You built this workout yourself. AZM\'s coaches have not reviewed it. Warm up first, start with lower numbers than you think, and stop at once if you feel sharp pain, dizziness or chest tightness.'**
  String get cw1bSafetyBody;

  /// CW1b §B.5: safety sheet button
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get cw1bSafetyAck;

  /// CW1b §D.7: CUSTOM_WORKOUT_CONFLICT
  ///
  /// In en, this message translates to:
  /// **'This workout changed on another device'**
  String get cw1bConflictTitle;

  /// CW1b §D.7
  ///
  /// In en, this message translates to:
  /// **'Load latest'**
  String get cw1bLoadLatest;

  /// CW1b §D.7
  ///
  /// In en, this message translates to:
  /// **'Keep mine'**
  String get cw1bKeepMine;

  /// CW1b §D.7: CUSTOM_WORKOUT_NOT_FOUND
  ///
  /// In en, this message translates to:
  /// **'This workout was deleted on another device'**
  String get cw1bNotFoundTitle;

  /// CW1b §D.7
  ///
  /// In en, this message translates to:
  /// **'Save as new'**
  String get cw1bSaveAsNew;

  /// CW1b: opening the builder for a definition that is gone
  ///
  /// In en, this message translates to:
  /// **'This workout no longer exists.'**
  String get cw1bNotFound;

  /// CW1b: target sheet switch
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get cw1bTargetReps;

  /// CW1b: target sheet switch
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get cw1bTargetSeconds;

  /// CW1b: stepper minus
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get cw1bDecrease;

  /// CW1b: stepper plus
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get cw1bIncrease;

  /// CW1b: stepper sheet button
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get cw1bDone;

  /// CW1b/p077: filter pill with no filter; count = library size
  ///
  /// In en, this message translates to:
  /// **'All areas ({count})'**
  String cw1bAllAreas(int count);

  /// CW1b: filter pill with a filter; count = matches
  ///
  /// In en, this message translates to:
  /// **'Filtered ({count})'**
  String cw1bFilteredCount(int count);

  /// CW1b/p077: search field
  ///
  /// In en, this message translates to:
  /// **'Search exercises'**
  String get cw1bSearchHint;

  /// CW1b/p077: ranked entries
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get cw1bRecommended;

  /// CW1b/p077: every entry
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get cw1bAll;

  /// CW1b/p077: bottom pill with nothing selected
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get cw1bClose;

  /// CW1b/p079: bottom pill; AZM pluralises (RFC-0008 §D)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add 1 exercise} other{Add {count} exercises}}'**
  String cw1bAddCount(int count);

  /// CW1b: the row body opens the exercise sheet
  ///
  /// In en, this message translates to:
  /// **'About {name}'**
  String cw1bExerciseInfo(String name);

  /// CW1b: no results
  ///
  /// In en, this message translates to:
  /// **'No exercises match.'**
  String get cw1bNoResults;

  /// CW1b: no results action and filter bin
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get cw1bClearFilters;

  /// CW1b: library load error
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the exercises.'**
  String get cw1bLibraryError;

  /// CW1b/p078: filter sheet title
  ///
  /// In en, this message translates to:
  /// **'All exercises'**
  String get cw1bFilterTitle;

  /// CW1b/p078
  ///
  /// In en, this message translates to:
  /// **'Focus area'**
  String get cw1bFilterArea;

  /// CW1b/p078
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get cw1bFilterDifficulty;

  /// CW1b/p078
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get cw1bFilterType;

  /// CW1b/p078
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get cw1bFilterEquipment;

  /// CW1b/p078: library kind warmup
  ///
  /// In en, this message translates to:
  /// **'Warm-up'**
  String get cw1bTypeWarmup;

  /// CW1b/p078: library kind stretch
  ///
  /// In en, this message translates to:
  /// **'Stretch'**
  String get cw1bTypeStretch;

  /// CW1b/p078: library kind training
  ///
  /// In en, this message translates to:
  /// **'Training'**
  String get cw1bTypeTraining;

  /// error-codes 1.7.0 CUSTOM_WORKOUT_NOT_FOUND
  ///
  /// In en, this message translates to:
  /// **'This workout was deleted on another device.'**
  String get error_custom_workout_not_found;

  /// error-codes 1.7.0 CUSTOM_WORKOUT_CONFLICT
  ///
  /// In en, this message translates to:
  /// **'This workout changed on another device.'**
  String get error_custom_workout_conflict;

  /// error-codes 1.7.0 CUSTOM_WORKOUT_LIMIT_REACHED
  ///
  /// In en, this message translates to:
  /// **'You can keep up to 50 custom workouts.'**
  String get error_custom_workout_limit_reached;

  /// error-codes 1.7.0 CUSTOM_EXERCISE_UNAVAILABLE
  ///
  /// In en, this message translates to:
  /// **'An exercise in this workout is no longer available.'**
  String get error_custom_exercise_unavailable;

  /// PF6/p117: settings row; opens a mail to support
  ///
  /// In en, this message translates to:
  /// **'Suggest a feature'**
  String get pf6SettingsSuggest;

  /// PF6/p117: settings row; opens the share sheet
  ///
  /// In en, this message translates to:
  /// **'Share AZM with friends'**
  String get pf6SettingsShare;

  /// PF6/p117: settings row; the store review flow (SR5)
  ///
  /// In en, this message translates to:
  /// **'Rate AZM'**
  String get pf6SettingsRate;

  /// PF6/p117: settings row; opens a mail to support
  ///
  /// In en, this message translates to:
  /// **'Send feedback'**
  String get pf6SettingsFeedback;

  /// PF6: mail subject of Suggest a feature
  ///
  /// In en, this message translates to:
  /// **'AZM feature suggestion (version {version})'**
  String pf6SuggestSubject(String version);

  /// PF6: mail subject of Send feedback
  ///
  /// In en, this message translates to:
  /// **'AZM feedback (version {version})'**
  String pf6FeedbackSubject(String version);

  /// PF6: text handed to the share sheet
  ///
  /// In en, this message translates to:
  /// **'I work out at home with AZM. Try it: {link}'**
  String pf6ShareText(String link);

  /// PF6: dialog when no mail app opens
  ///
  /// In en, this message translates to:
  /// **'Write to us'**
  String get pf6MailFallbackTitle;

  /// PF6: dialog body when no mail app opens
  ///
  /// In en, this message translates to:
  /// **'No mail app opened on this phone. You can write to us at {address}.'**
  String pf6MailFallbackBody(String address);

  /// PF6: copies the support address
  ///
  /// In en, this message translates to:
  /// **'Copy address'**
  String get pf6CopyAddress;

  /// PF6: snackbar after copying the address
  ///
  /// In en, this message translates to:
  /// **'Address copied'**
  String get pf6AddressCopied;

  /// PF6: closes a dialog
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get pf6ActionClose;

  /// PF6: snackbar when neither the review prompt nor the store opens
  ///
  /// In en, this message translates to:
  /// **'Rating isn\'t available on this phone.'**
  String get pf6RateUnavailable;

  /// PF6: snackbar when the share sheet fails
  ///
  /// In en, this message translates to:
  /// **'Sharing isn\'t available right now.'**
  String get pf6ShareFailed;

  /// PF6/p126: row and dialog title
  ///
  /// In en, this message translates to:
  /// **'Choose engine'**
  String get pf6VoiceEngine;

  /// PF6/p126: engine subtitle before a choice
  ///
  /// In en, this message translates to:
  /// **'Phone default'**
  String get pf6VoiceEngineDefault;

  /// PF6/p126: opens the store's TTS engines
  ///
  /// In en, this message translates to:
  /// **'Download a voice engine'**
  String get pf6VoiceEngineDownload;

  /// PF6/p126: opens the engine's voice-data installer
  ///
  /// In en, this message translates to:
  /// **'Download more voice data'**
  String get pf6VoiceData;

  /// PF6/p126: opens the phone's text-to-speech settings
  ///
  /// In en, this message translates to:
  /// **'Phone voice settings'**
  String get pf6VoicePhoneSettings;

  /// PF6: empty engine list
  ///
  /// In en, this message translates to:
  /// **'No voice engine is installed. Download one, then come back.'**
  String get pf6VoiceEnginesEmpty;

  /// PF6: engine or language list failed
  ///
  /// In en, this message translates to:
  /// **'The phone\'s voice list couldn\'t be read.'**
  String get pf6VoiceListError;

  /// PF6/p127: no regional voice
  ///
  /// In en, this message translates to:
  /// **'This engine has no other {language} voice. Download more voice data to add one.'**
  String pf6VoiceLanguagesEmpty(String language);

  /// PF6/p127: note at the top of the language dialog
  ///
  /// In en, this message translates to:
  /// **'AZM speaks in the app\'s language. Choose the voice it uses.'**
  String get pf6VoiceLanguageHint;

  /// PF6/p127: one voice, the language name and its region code
  ///
  /// In en, this message translates to:
  /// **'{language} - {region}'**
  String pf6VoiceLanguageOption(String language, String region);

  /// PF6: snackbar when an intent finds no activity
  ///
  /// In en, this message translates to:
  /// **'This phone has no screen for that.'**
  String get pf6VoiceOpenFailed;

  /// PF6/p126: note under the voice rows
  ///
  /// In en, this message translates to:
  /// **'AZM speaks with the voice engine on this phone. The download rows open the engine\'s or the store\'s own screens; AZM downloads nothing itself and nothing leaves the phone.'**
  String get pf6VoiceDeviceNote;

  /// CW1b-2/REA4 C42: default name of a new custom workout, lowest free number
  ///
  /// In en, this message translates to:
  /// **'Custom workout {number}'**
  String cw1b2DefaultName(int number);

  /// CW1b-2/REA4 C42: a custom workout name already used by another of the user's workouts
  ///
  /// In en, this message translates to:
  /// **'You already have a workout named “{name}”. Choose another name.'**
  String cw1b2NameTaken(String name);

  /// CW1b-2 RFC-0008 §B.5/§D.10: permanent line on the custom preview
  ///
  /// In en, this message translates to:
  /// **'Built by you · not reviewed by a coach'**
  String get cw1b2PreviewBuiltBy;

  /// CW1b-2 §D.10: Start is disabled while an exercise left the library
  ///
  /// In en, this message translates to:
  /// **'Remove the exercises marked “No longer available” to start.'**
  String get cw1b2PreviewUnavailableNote;

  /// CW1b-2 §B.3: a custom workout whose definition no longer exists (history tap, preview)
  ///
  /// In en, this message translates to:
  /// **'This workout was deleted.'**
  String get cw1b2WorkoutDeleted;

  /// CW1b-2 §B.3: chip on a custom history row
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get cw1b2HistoryChip;

  /// CW1b-2: CUSTOM_EXERCISE_UNAVAILABLE during a replay is final (S15-D05)
  ///
  /// In en, this message translates to:
  /// **'An exercise in this custom workout is no longer available, so this session can\'t be saved. Discard it, then edit the workout.'**
  String get cw1b2StartUnavailable;

  /// PF4/p002/p129: Home challenge section title
  ///
  /// In en, this message translates to:
  /// **'Challenge'**
  String get pf4ChallengeTitle;

  /// PF4/p002: challenge card fact caption
  ///
  /// In en, this message translates to:
  /// **'Daily time'**
  String get pf4FactDailyTime;

  /// PF4/p002: challenge card fact caption
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get pf4FactLevel;

  /// PF4/p002: challenge card fact caption (programme length)
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get pf4FactLength;

  /// PF4/p002: challenge card fact caption (training days a week)
  ///
  /// In en, this message translates to:
  /// **'Each week'**
  String get pf4FactPerWeek;

  /// PF4/p002: daily time range
  ///
  /// In en, this message translates to:
  /// **'{min}–{max} min'**
  String pf4FactMinutesRange(int min, int max);

  /// PF4/p007: Home banner to Discover
  ///
  /// In en, this message translates to:
  /// **'Explore more workouts'**
  String get pf4ExploreMoreTitle;

  /// PF4/p007: Home banner button
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get pf4ExploreMoreGo;

  /// PF4/p007/p012: footer line
  ///
  /// In en, this message translates to:
  /// **'Can\'t find what you want?'**
  String get pf4TellUsPrompt;

  /// PF4/p007/p012: footer button, opens e-mail
  ///
  /// In en, this message translates to:
  /// **'Tell us what you want'**
  String get pf4TellUsButton;

  /// PF4: e-mail subject of the Tell us footer
  ///
  /// In en, this message translates to:
  /// **'AZM: a workout I\'d like'**
  String get pf4TellUsSubject;

  /// PF4: snackbar when no mail app opens
  ///
  /// In en, this message translates to:
  /// **'No e-mail app opened. Write to us at {email}.'**
  String pf4TellUsUnavailable(String email);

  /// PF4/p065: body area label
  ///
  /// In en, this message translates to:
  /// **'Abs'**
  String get pf4AreaAbs;

  /// PF4/p065: body area label
  ///
  /// In en, this message translates to:
  /// **'Legs'**
  String get pf4AreaLeg;

  /// PF4/p065: body area label
  ///
  /// In en, this message translates to:
  /// **'Back & shoulders'**
  String get pf4AreaShoulderBack;

  /// PF4/p087: Discover section title
  ///
  /// In en, this message translates to:
  /// **'Picked for you'**
  String get pf4PicksTitle;

  /// PF4/p088: Discover section title
  ///
  /// In en, this message translates to:
  /// **'Quick workout'**
  String get pf4FastTitle;

  /// PF4/p091: Discover section title
  ///
  /// In en, this message translates to:
  /// **'Body focus'**
  String get pf4BodyFocusTitle;

  /// PF4/p011: streak week, short weekday name
  ///
  /// In en, this message translates to:
  /// **'{day, select, mon{Mon} tue{Tue} wed{Wed} thu{Thu} fri{Fri} sat{Sat} other{Sun}}'**
  String pf4WeekdayShort(String day);

  /// PF5/Q10: note under the empty weight card for an account without the health notice
  ///
  /// In en, this message translates to:
  /// **'Weight and BMI are kept only while training recording is on in Privacy & your data.'**
  String get pf5BodyNotRecordingNote;

  /// PF5/p123: reminders page title
  ///
  /// In en, this message translates to:
  /// **'Set reminder'**
  String get pf5ReminderListTitle;

  /// RM2/C35: notification action that reminds again in 10 minutes
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get pf5ReminderLaterAction;

  /// RM2/C36: snack bar when the next-workout sheet saved a reminder and opens the notification settings
  ///
  /// In en, this message translates to:
  /// **'Reminder set for {time}. Turn on notifications so it can ring.'**
  String pf5NextOpenSettings(String time);

  /// PF5/Q5: language option that follows the phone's language
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get pf5LanguageSystemDefault;

  /// PF1 (p022/p137): a programme day's preview title
  ///
  /// In en, this message translates to:
  /// **'Day {day}'**
  String pf1DayTitle(int day);

  /// PF1 (p022/p137): the preview's Start pill
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get pf1Start;

  /// PF1 (p022/p025): the ⋮ button in the preview hero and bar
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get pf1MoreOptions;

  /// PF1 (p025/p026): the ⋮ menu item and the edit page title
  ///
  /// In en, this message translates to:
  /// **'Edit plan'**
  String get pf1EditPlan;

  /// PF1 (p075): unfolds the exercise list after its first three rows
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get pf1ShowAll;

  /// PF1: folds the exercise list back to three rows
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get pf1ShowLess;

  /// PF1 (p075): related workouts under the preview's exercise list
  ///
  /// In en, this message translates to:
  /// **'You may like'**
  String get pf1YouMayLike;

  /// PF1 (p029): the info sheet's replace action at the top end
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get pf1InfoReplace;

  /// RX2 (REA4 C39): a recommended replacement one or more levels easier
  ///
  /// In en, this message translates to:
  /// **'Easier'**
  String get pf1ReplaceLabelEasier;

  /// RX2 (REA4 C39): replacements the user chose for this exercise before
  ///
  /// In en, this message translates to:
  /// **'Your past choices'**
  String get pf1ReplacePast;

  /// RX2: how often the user chose this replacement before
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Chosen once} other{Chosen {count} times}}'**
  String pf1ReplacePastCount(int count);

  /// error-codes 1.8.0 PROGRAM_DAY_LOCKED (RFC-0010 §E.3)
  ///
  /// In en, this message translates to:
  /// **'Finish the days before this one first. Your plan was refreshed.'**
  String get error_program_day_locked;

  /// PRG2/RFC-0010 §E.3: screen-reader state of the programme's frontier day
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get prg2ScheduleDayCurrent;

  /// PRG2/§E.3: Home plan card, the frontier day's number and workout
  ///
  /// In en, this message translates to:
  /// **'Day {day}: {label}'**
  String prg2HomeNextDay(int day, String label);

  /// PRG2/§F.4 (p118, p135): Settings row and programme menu item
  ///
  /// In en, this message translates to:
  /// **'Restart progress'**
  String get prg2RestartRow;

  /// PRG2/§F.4: subtitle of the Restart progress row
  ///
  /// In en, this message translates to:
  /// **'Workouts, plans and streak start over'**
  String get prg2RestartHint;

  /// PRG2/§F.4: confirmation sheet title
  ///
  /// In en, this message translates to:
  /// **'Restart your progress?'**
  String get prg2RestartTitle;

  /// PRG2/§F.1: what Restart progress deletes
  ///
  /// In en, this message translates to:
  /// **'Your workouts, plans, streak and weekly-goal history are deleted from AZM\'s server and this phone. This can\'t be undone.'**
  String get prg2RestartClears;

  /// PRG2/§F.1: what Restart progress keeps
  ///
  /// In en, this message translates to:
  /// **'Your weight, height, body goals, custom workouts, settings and reminders stay.'**
  String get prg2RestartKeeps;

  /// PRG2/§F.2: shown when a workout is in progress on this phone
  ///
  /// In en, this message translates to:
  /// **'The workout in progress is discarded too.'**
  String get prg2RestartActiveWorkout;

  /// PRG2/§F.4: destructive confirm button
  ///
  /// In en, this message translates to:
  /// **'Restart progress'**
  String get prg2RestartAction;

  /// PRG2/§F.4: offline state; a reset is never queued
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to restart your progress.'**
  String get prg2RestartOffline;

  /// PRG2/§F.4: error line with the localized reason
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restart your progress. {reason}'**
  String prg2RestartFailed(String reason);

  /// PRG2/§F.4: success title
  ///
  /// In en, this message translates to:
  /// **'Progress restarted'**
  String get prg2RestartDoneTitle;

  /// PRG2/§F.4: success body
  ///
  /// In en, this message translates to:
  /// **'Everything starts over. Choose a plan when you\'re ready.'**
  String get prg2RestartDoneBody;

  /// BOD1a/RFC-0007 A1 §3: screen-reader text for the '--' empty value on the Report
  ///
  /// In en, this message translates to:
  /// **'No value yet'**
  String get bod1aNoValue;

  /// BOD1a/RFC-0007 A1 §3: screen-reader text for the empty BMI figure
  ///
  /// In en, this message translates to:
  /// **'BMI: no value yet'**
  String get bod1aBmiNone;

  /// BOD1a/RFC-0007 A1 §3: screen-reader text of the empty weight chart
  ///
  /// In en, this message translates to:
  /// **'No weight recorded yet'**
  String get bod1aWeightChartEmpty;

  /// BOD1a/RFC-0007 A1 §2: note under the weight card for a guest, whose weight and height stay on the device
  ///
  /// In en, this message translates to:
  /// **'Kept on this phone only. Save your progress to keep them in an account.'**
  String get bod1aBodyDeviceNote;

  /// BOD1a/RFC-0007 A1 §2: title of the weight or height sheet while the health notice is withdrawn
  ///
  /// In en, this message translates to:
  /// **'Recording of training and body data is stopped'**
  String get bod1aStoppedTitle;

  /// BOD1a/RFC-0007 A1 §2: body of the weight or height sheet while the health notice is withdrawn
  ///
  /// In en, this message translates to:
  /// **'While recording is stopped, AZM keeps no weight or height, on this phone or in your account. Resume recording to log them again.'**
  String get bod1aStoppedBody;

  /// BOD1a: closes the recording-stopped sheet
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bod1aClose;

  /// HC2/RFC-0006 A1 §G: the Health Connect explanation sheet body, replacing healthConnectExplainBody
  ///
  /// In en, this message translates to:
  /// **'When you finish a workout, or end one after doing part of it, AZM adds it to Health Connect on this phone: the workout name, its start and end time and, if your weight is recorded, a calorie estimate. AZM also saves the weight and height you enter in AZM there, and reads the weight and height other apps save there to add them to your AZM weight log. AZM reads nothing else from Health Connect, and you can stop syncing at any time in Settings.'**
  String get hc2ExplainBody;

  /// HC2/A1 §G: explanation sheet note shown to account holders
  ///
  /// In en, this message translates to:
  /// **'With an account, your AZM weight log is stored on AZM\'s servers with your training and body data, and is deleted when you delete your training history or withdraw consent.'**
  String get hc2ExplainServerNote;

  /// HC2/A1 §C.2: Health Connect row state when only workouts are shared
  ///
  /// In en, this message translates to:
  /// **'On · workouts only'**
  String get hc2StateWorkoutsOnly;

  /// HC2/A1 §C.2: row state when workouts and weight are shared
  ///
  /// In en, this message translates to:
  /// **'On · workouts and weight'**
  String get hc2StateWorkoutsWeight;

  /// HC2/A1 §C.2: row state when workouts and height (not weight) are shared
  ///
  /// In en, this message translates to:
  /// **'On · workouts and height'**
  String get hc2StateWorkoutsHeight;

  /// HC2/A1 §C.2: row state when workouts, weight and height are shared
  ///
  /// In en, this message translates to:
  /// **'On · workouts, weight and height'**
  String get hc2StateWorkoutsWeightHeight;

  /// HC2/A1 §C.2: one-time Settings card title for existing Health Connect users
  ///
  /// In en, this message translates to:
  /// **'Sync weight and height too?'**
  String get hc2AllowBodyCardTitle;

  /// HC2/A1 §C.2: one-time card body
  ///
  /// In en, this message translates to:
  /// **'AZM can save your weight and height to Health Connect and read what other apps record.'**
  String get hc2AllowBodyCardBody;

  /// HC2/A1 §C.2: one-time card action that opens the Health Connect permission screen
  ///
  /// In en, this message translates to:
  /// **'Allow weight and height'**
  String get hc2AllowBodyCardAllow;

  /// HC2/A1 §C.2: one-time card action that keeps workouts only
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get hc2AllowBodyCardNotNow;

  /// HC2/A1 §E.3: line on the weight sheet for a day imported from Health Connect
  ///
  /// In en, this message translates to:
  /// **'From Health Connect'**
  String get hc2FromHealthConnect;

  /// HC2/A1 §F: removal checkbox in account deletion, delete-history, withdrawal and Disconnect
  ///
  /// In en, this message translates to:
  /// **'Also remove the workouts, weight and height AZM saved to Health Connect on this phone'**
  String get hc2RemoveCheckboxAll;

  /// PRG1 (error-codes 1.8.0): SESSION_NOT_RESUMABLE from resume_workout
  ///
  /// In en, this message translates to:
  /// **'This workout can no longer be continued. Restart it instead.'**
  String get prg1ErrorSessionNotResumable;

  /// PRG1 (error-codes 1.8.0, D-057): SESSION_EMPTY from complete_workout
  ///
  /// In en, this message translates to:
  /// **'No set was completed, so this workout was not saved.'**
  String get prg1ErrorSessionEmpty;

  /// PRG1 (RFC-0010 §C.5): History status of a partial session, followed by its % done
  ///
  /// In en, this message translates to:
  /// **'Partly done'**
  String get prg1HistoryStatusPartial;

  /// PRG1 (RFC-0010 §C.5): result line after quitting with at least one completed set; the server's verdict
  ///
  /// In en, this message translates to:
  /// **'Saved as {percent}% done. It counts toward your streak and weekly goal.'**
  String prg1QuitSavedPartial(int percent);

  /// PRG1: result line after quitting with a completed set, before the server answers
  ///
  /// In en, this message translates to:
  /// **'At least one set is done, so this workout will be saved as partly done once it syncs.'**
  String get prg1QuitSavingPartial;

  /// PRG1 (RFC-0010 §C.1): result line after quitting with no completed set
  ///
  /// In en, this message translates to:
  /// **'Not saved: no set was completed.'**
  String get prg1QuitNotSaved;

  /// PRG1 (RFC-0010 §C.5): snack bar when Continue from History is tapped offline
  ///
  /// In en, this message translates to:
  /// **'Continue needs a connection. Restart works offline.'**
  String get prg1ContinueOffline;

  /// CL1a (RFC-0001 per_side): after a library row's target, the target is done on each side
  ///
  /// In en, this message translates to:
  /// **'each side'**
  String get cl1aPerSide;

  /// ONB2/d016, p002: pill on the onboarding plan card when PLN1's rule found a personal-plan template (RFC-0010 §G.1)
  ///
  /// In en, this message translates to:
  /// **'Customised for you'**
  String get onb2PlanCustomisedBadge;

  /// ONB2/d016: error state of the onboarding plan card when the programme listings read fails
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load your plan. Check your connection and try again.'**
  String get onb2PlanLoadError;

  /// PF2/CL1a-F04 (snapshot v3 per_side): a target done on each side, e.g. '×10 each side' or '10 reps each side'
  ///
  /// In en, this message translates to:
  /// **'{target} each side'**
  String pf2TargetPerSide(String target);

  /// PF2/CL1a-F04: player line over a timed per-side set; the voice says 'switch sides' halfway
  ///
  /// In en, this message translates to:
  /// **'Each side'**
  String get pf2EachSideTimed;

  /// PF2/CL1a-F04 (snapshot v3 target_rpe): the optional effort ceiling under the exercise in the player
  ///
  /// In en, this message translates to:
  /// **'Effort: up to {rpe} out of 10'**
  String pf2TargetRpe(int rpe);

  /// PF2/p107: the 'How do you feel' card's line before an answer; AZM's own wording
  ///
  /// In en, this message translates to:
  /// **'Your answer helps us suggest workouts that suit you.'**
  String get pf2FeelSubtitle;

  /// PF2/p110: tooltip and screen-reader label of the '?' next to BMI in the BMI sheet
  ///
  /// In en, this message translates to:
  /// **'What is BMI?'**
  String get pf2BmiHelpLabel;

  /// PF2/p110: the BMI explanation under the '?'; AZM's own wording, no medical claim
  ///
  /// In en, this message translates to:
  /// **'Body mass index (BMI) relates your weight to your height. It is a rough guide to whether a weight is in a healthy range, not a diagnosis: it does not tell muscle from fat.'**
  String get pf2BmiHelp;

  /// CL1b (p016): challenge-list tab for programmes whose goal is muscle gain
  ///
  /// In en, this message translates to:
  /// **'Muscle building'**
  String get cl1bProgramTabMuscle;

  /// CL1b (p016): challenge-list tab for programmes whose goal is fat loss
  ///
  /// In en, this message translates to:
  /// **'Weight loss'**
  String get cl1bProgramTabWeightLoss;

  /// CL1b (p016): challenge-list tab for full-body programmes
  ///
  /// In en, this message translates to:
  /// **'Full body'**
  String get cl1bProgramTabFullBody;

  /// CL1b: challenge-list tab with no programme
  ///
  /// In en, this message translates to:
  /// **'No challenge in this tab yet.'**
  String get cl1bProgramTabEmpty;

  /// CL1b (p016): badge on the personal-plan template card (RFC-0010 §G.1)
  ///
  /// In en, this message translates to:
  /// **'Customised for you'**
  String get cl1bForYouPersonalised;

  /// CL1b: badge on the full-body challenge card at the profile level (RFC-0009 Q-8)
  ///
  /// In en, this message translates to:
  /// **'For you'**
  String get cl1bForYou;

  /// CL1b (RFC-0009 §C.3.3): title of the sheet before switching an enrolment with progress to another level
  ///
  /// In en, this message translates to:
  /// **'Start {level}?'**
  String cl1bLevelSwitchTitle(String level);

  /// CL1b (RFC-0009 Q-9): what switching level does
  ///
  /// In en, this message translates to:
  /// **'The new level starts at day 1. Your workout history is kept.'**
  String get cl1bLevelSwitchBody;

  /// CL1b: confirms the level switch; also the plan button while a sibling level is followed
  ///
  /// In en, this message translates to:
  /// **'Switch level'**
  String get cl1bLevelSwitchAction;

  /// CL1b: snack bar after a level switch
  ///
  /// In en, this message translates to:
  /// **'You\'re now on {level}.'**
  String cl1bLevelSwitchDone(String level);

  /// CL1b: snack bar when the level switch fails before anything changed, offline
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Your level was not changed.'**
  String get cl1bLevelSwitchOffline;

  /// CL1b: dialog title when the old level was left but the new one failed to start
  ///
  /// In en, this message translates to:
  /// **'The new level did not start'**
  String get cl1bLevelSwitchFailedTitle;

  /// CL1b: dialog body; Retry repeats the enrolment
  ///
  /// In en, this message translates to:
  /// **'You left your previous level, but {level} has not started yet. Try again to start it.'**
  String cl1bLevelSwitchFailedBody(String level);

  /// CL1b: closes the level-switch failure dialog
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get cl1bClose;

  /// CL1b (PAR1-Q4): plan menu entry for the RFC-0004 relative adjustment, with the current step
  ///
  /// In en, this message translates to:
  /// **'Adjust difficulty ({level})'**
  String cl1bAdjustDifficulty(String level);

  /// CL1b (p065): body-focus tab for the forearm area
  ///
  /// In en, this message translates to:
  /// **'Forearm'**
  String get cl1bAreaForearm;

  /// CL1b (p065): body-focus tab for the glute area
  ///
  /// In en, this message translates to:
  /// **'Glutes'**
  String get cl1bAreaGlute;

  /// CL1b: intro line of the forearm area list
  ///
  /// In en, this message translates to:
  /// **'Grip and forearm workouts for every level.'**
  String get cl1bAreaForearmIntro;

  /// CL1b: intro line of the glute area list
  ///
  /// In en, this message translates to:
  /// **'Hip and glute workouts for every level.'**
  String get cl1bAreaGluteIntro;

  /// PF3 (REA4 C13): spoken when a rest starts
  ///
  /// In en, this message translates to:
  /// **'Rest for {seconds} seconds.'**
  String pf3VoiceRest(int seconds);

  /// PF3 (REA4 C13): spoken one second into a rest of 10 s or more
  ///
  /// In en, this message translates to:
  /// **'Next: {name}, {target}.'**
  String pf3VoiceNext(String name, String target);

  /// PF3 (REA4 C13): the next line when the next exercise has no count
  ///
  /// In en, this message translates to:
  /// **'Next: {name}.'**
  String pf3VoiceNextName(String name);

  /// PF3 (REA4 C11): halfway through a timed step of 30 s or more, first of three
  ///
  /// In en, this message translates to:
  /// **'Halfway there. Keep going!'**
  String get pf3VoiceHalfway1;

  /// PF3 (REA4 C11): second halfway line
  ///
  /// In en, this message translates to:
  /// **'Half done. You\'re doing great.'**
  String get pf3VoiceHalfway2;

  /// PF3 (REA4 C11): third halfway line
  ///
  /// In en, this message translates to:
  /// **'Halfway. Keep your form steady.'**
  String get pf3VoiceHalfway3;

  /// PF3 (p120): the master mute switch; turning it off restores the other switches
  ///
  /// In en, this message translates to:
  /// **'Mute all sounds'**
  String get pf3SoundMute;

  /// PF3 (p120): label of the voice volume slider
  ///
  /// In en, this message translates to:
  /// **'Voice guide volume'**
  String get pf3SoundVoiceVolume;

  /// PF3 (p120): label of the effects volume slider
  ///
  /// In en, this message translates to:
  /// **'Sound effects volume'**
  String get pf3SoundEffectsVolume;

  /// PF3 (REA4 C12): switch for the spoken coaching cue
  ///
  /// In en, this message translates to:
  /// **'Coach tips'**
  String get pf3SoundCoachTips;

  /// PF3 (REA4 C12): hint under the coach tips switch
  ///
  /// In en, this message translates to:
  /// **'A form tip at the 7th second of an exercise'**
  String get pf3SoundCoachTipsHint;

  /// PF3 (REA4 C14): switch that keeps the last-seconds ticks while the voice counts
  ///
  /// In en, this message translates to:
  /// **'Countdown ticks with the voice'**
  String get pf3SoundTicks;

  /// PF3 (REA4 C14): hint under the ticks switch
  ///
  /// In en, this message translates to:
  /// **'When off, the last 3 seconds tick only while the voice guide is off'**
  String get pf3SoundTicksHint;

  /// PF3 (p037): subtitle of the get-ready timer sheet
  ///
  /// In en, this message translates to:
  /// **'Choose how long to get ready before the exercises'**
  String get pf3GetReadySubtitle;

  /// PF3 (p118): value of the Music row when the music is on
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get pf3SettingOn;

  /// PF3 (p118): value of the Music row when the music is off
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get pf3SettingOff;

  /// PF3 (p033): repeat button tooltip, the playlist repeats
  ///
  /// In en, this message translates to:
  /// **'Repeat the playlist'**
  String get pf3MusicRepeatAll;

  /// PF3 (p033): repeat button tooltip, the track repeats
  ///
  /// In en, this message translates to:
  /// **'Repeat this track'**
  String get pf3MusicRepeatOne;

  /// PF3 (p033): repeat button tooltip, a random track follows
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get pf3MusicShuffle;

  /// PF3 (p033): switch that lets another app's audio keep playing
  ///
  /// In en, this message translates to:
  /// **'Play sound from other apps'**
  String get pf3MusicOtherApps;

  /// PF3 (p033): hint under the other-apps switch
  ///
  /// In en, this message translates to:
  /// **'Other apps\' music keeps playing during your workout'**
  String get pf3MusicOtherAppsHint;

  /// PI2 p004: the quick chip that opens History
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get pi2ChipRecent;

  /// PI2 p004: the quick chip that opens the fat-burn topic page
  ///
  /// In en, this message translates to:
  /// **'Fat burn'**
  String get pi2ChipFatBurn;

  /// PI2 p004: the quick chip that opens the with-equipment list
  ///
  /// In en, this message translates to:
  /// **'With equipment'**
  String get pi2ChipWithEquipment;

  /// PI2 p004: the quick chip that opens the keep-fit topic page
  ///
  /// In en, this message translates to:
  /// **'Keep fit'**
  String get pi2ChipKeepFit;

  /// PI2 p005: the header above the recommended collection banner
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get pi2RecommendedHeader;

  /// PI2 p006: fallback header of the popular-goals tabs
  ///
  /// In en, this message translates to:
  /// **'Popular goals'**
  String get pi2PopularGoalsHeader;

  /// PI2 p005: the workout count pill on a collection banner
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout} other{{count} workouts}}'**
  String pi2WorkoutCount(int count);

  /// PI2 p076/p081: empty state of a curated list page
  ///
  /// In en, this message translates to:
  /// **'There are no workouts here yet. Check again later.'**
  String get pi2ListEmpty;

  /// PI2 p001: launch promo title
  ///
  /// In en, this message translates to:
  /// **'Ready for today\'s workout?'**
  String get pi2PromoTitle;

  /// PI2 p001: launch promo line
  ///
  /// In en, this message translates to:
  /// **'Here is a short session we picked for you. Start it now or close this and look around.'**
  String get pi2PromoBody;

  /// PI2 p001: launch promo button that opens the workout preview
  ///
  /// In en, this message translates to:
  /// **'Let\'s start!'**
  String get pi2PromoGo;

  /// PI2 p001: launch promo close button tooltip
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get pi2PromoClose;

  /// PI2b PF2-F04 (D-055 C26): quit overlay button; restarts the current exercise, not the workout
  ///
  /// In en, this message translates to:
  /// **'Restart this exercise'**
  String get pi2bQuitRestartExercise;

  /// PI2b PI3 p091/p092: combined body-focus tile and area page (arm, forearm, shoulder & back)
  ///
  /// In en, this message translates to:
  /// **'Arm & shoulder'**
  String get pi2bGroupArmShoulder;

  /// PI2b PI3 p091: combined body-focus tile and area page (glutes and legs)
  ///
  /// In en, this message translates to:
  /// **'Glutes & legs'**
  String get pi2bGroupGluteLeg;

  /// PI2b PI3 p092: introduction under the combined area page title
  ///
  /// In en, this message translates to:
  /// **'Arm, forearm and shoulder workouts for every level.'**
  String get pi2bGroupArmShoulderIntro;

  /// PI2b PI3: introduction under the combined area page title
  ///
  /// In en, this message translates to:
  /// **'Glute and leg workouts, from first squats to harder sets.'**
  String get pi2bGroupGluteLegIntro;

  /// PI2b p089: button on the With equipment banner that opens its list
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get pi2bBannerGo;

  /// PI2b p091: spoken label of a curated body-focus tile
  ///
  /// In en, this message translates to:
  /// **'{title}. Opens the list'**
  String pi2bTileSemantics(String title);

  /// PI2b p012: search workout type (topic muscle_building)
  ///
  /// In en, this message translates to:
  /// **'Build muscle'**
  String get pi2bTypeMuscleBuilding;

  /// PI2b p012: search workout type (topic hiit)
  ///
  /// In en, this message translates to:
  /// **'HIIT'**
  String get pi2bTypeHiit;

  /// PI2b p012: search workout type (topic warm_up)
  ///
  /// In en, this message translates to:
  /// **'Warm-up'**
  String get pi2bTypeWarmUp;

  /// PI2b p012: search workout type (topic stretch)
  ///
  /// In en, this message translates to:
  /// **'Stretching'**
  String get pi2bTypeStretch;

  /// PI2b p012: search workout type (topic mobility)
  ///
  /// In en, this message translates to:
  /// **'Mobility'**
  String get pi2bTypeMobility;

  /// DR10/d016: plan step header when the programme listings read fails (replaces 'Your plan is ready!')
  ///
  /// In en, this message translates to:
  /// **'Your plan didn\'t load'**
  String get dr10PlanErrorTitle;

  /// DR10/d016: plan step subtitle in the error state; START NOW is off until a retry finds a plan
  ///
  /// In en, this message translates to:
  /// **'Try again, or go to the homepage and choose a plan later.'**
  String get dr10PlanErrorSubtitle;

  /// DR6/p043: small caption above a day-list row's number
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get dr6DayListDay;

  /// DR6/p043: spoken name of a day-list row by its ordinal (RFC-0011 §E.2)
  ///
  /// In en, this message translates to:
  /// **'Day {day}'**
  String dr6DayListOrdinal(int day);

  /// DR6/p043: a numbered rest row of the day list (RFC-0011 §E.2)
  ///
  /// In en, this message translates to:
  /// **'Rest day'**
  String get dr6DayListRest;

  /// DR6/p043: the gradient pill inside the current day's row
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get dr6DayListStart;

  /// DR5/p022 (D-060 Q4): the ⓘ beside a programme day's title and the title of its sheet (programme, level, notes)
  ///
  /// In en, this message translates to:
  /// **'About this day'**
  String get dr5PreviewAbout;

  /// DR5/p026 (D-060 Q4): the ⓘ in the edit plan's bar and the title of its sheet, which holds the device-only note
  ///
  /// In en, this message translates to:
  /// **'About your changes'**
  String get dr5EditAbout;

  /// DR5/p029: the exercise information sheet's close button (sentence case)
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get dr5InfoClose;

  /// DR8/p102: the quit overlay's neutral headline when no exercise is done yet (replaces the praise at 0)
  ///
  /// In en, this message translates to:
  /// **'Your workout will be here whenever you\'re ready.'**
  String get dr8QuitStartHeadline;

  /// DR8/p103: link under the first three quit reasons that shows the other three
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get dr8QuitMore;

  /// DR8/p103 (D-060 Q4): tooltip of the info button beside Quit that opens the question and the optional note
  ///
  /// In en, this message translates to:
  /// **'About these reasons'**
  String get dr8QuitInfo;

  /// DR8/p107 (D-060 Q4): tooltip and sheet title of the result's info button (saved state, calorie note)
  ///
  /// In en, this message translates to:
  /// **'About this result'**
  String get dr8ResultInfo;

  /// DR8/p114: three-letter weekday over the Report's week strip and History's calendar
  ///
  /// In en, this message translates to:
  /// **'{weekday, select, mon{Mon} tue{Tue} wed{Wed} thu{Thu} fri{Fri} sat{Sat} other{Sun}}'**
  String dr8WeekdayShort(String weekday);

  /// DR4/p004: the section title above Home's blue Create-your-own hero
  ///
  /// In en, this message translates to:
  /// **'Custom workouts'**
  String get dr4CustomHeader;

  /// MEDIA1 (D-061 Q-5): Workout settings › Gender row and dialog title choosing who demonstrates the exercises (female or male 3D model)
  ///
  /// In en, this message translates to:
  /// **'Exercise model'**
  String get media1ModelRow;

  /// MEDIA1 (D-061 Q-5): subtitle of the Exercise model row
  ///
  /// In en, this message translates to:
  /// **'Who shows the exercises. Kept on this device only.'**
  String get media1ModelHint;

  /// DR7c/p042 (RFC-0011 §F): the programme ⋮ item, the sheet title and its confirm action; restarts this plan only (not the global 'Restart progress')
  ///
  /// In en, this message translates to:
  /// **'Restart plan'**
  String get dr7cRestartPlan;

  /// DR7c/§F.6: what a restart does and keeps
  ///
  /// In en, this message translates to:
  /// **'Your progress in this plan starts again from day 1. Your workout history and streak stay.'**
  String get dr7cRestartBody;

  /// DR7c/§F.3 step 6, Q-10: shown when the pinned release was superseded
  ///
  /// In en, this message translates to:
  /// **'This plan has been updated. Restarting moves you to its newest version.'**
  String get dr7cRestartNewRelease;

  /// DR7c/§F.6: a restart is never queued offline
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Nothing changed. Connect and try again.'**
  String get dr7cRestartOffline;

  /// DR7c: error line with the localized reason
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restart the plan. {reason}'**
  String dr7cRestartFailed(String reason);

  /// DR7c/§F.3 step 5: SESSION_ACTIVE_EXISTS
  ///
  /// In en, this message translates to:
  /// **'A workout in this plan is still open. End it or discard it first, then restart the plan.'**
  String get dr7cRestartBlocked;

  /// DR7c: opens the player of the open workout, where the user ends it
  ///
  /// In en, this message translates to:
  /// **'Open the workout to end it'**
  String get dr7cRestartOpenWorkout;

  /// DR7c: ends the open workout as not finished, then restarts the plan
  ///
  /// In en, this message translates to:
  /// **'Discard the workout and restart'**
  String get dr7cRestartDiscard;

  /// DR7c: what discarding keeps (abandon_workout keeps logged sets)
  ///
  /// In en, this message translates to:
  /// **'Sets you already logged stay in your history.'**
  String get dr7cRestartDiscardNote;

  /// DR7c: toast after a restart
  ///
  /// In en, this message translates to:
  /// **'Plan restarted from day 1.'**
  String get dr7cRestartDone;

  /// DR7c: toast after a restart that moved to a newer release (release_changed)
  ///
  /// In en, this message translates to:
  /// **'Plan restarted from day 1 on its newest version.'**
  String get dr7cRestartDoneNewRelease;

  /// No description provided for @dr20TabVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get dr20TabVideo;

  /// No description provided for @dr20TabMuscles.
  ///
  /// In en, this message translates to:
  /// **'Muscles'**
  String get dr20TabMuscles;

  /// No description provided for @dr20TabTutorial.
  ///
  /// In en, this message translates to:
  /// **'Tutorial'**
  String get dr20TabTutorial;

  /// No description provided for @dr20MuscleArtworkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Muscle illustration unavailable'**
  String get dr20MuscleArtworkUnavailable;

  /// No description provided for @dr20TutorialUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Tutorial video unavailable'**
  String get dr20TutorialUnavailable;

  /// No description provided for @dr20PrimaryMuscles.
  ///
  /// In en, this message translates to:
  /// **'Primary muscles'**
  String get dr20PrimaryMuscles;

  /// No description provided for @dr20SecondaryMuscles.
  ///
  /// In en, this message translates to:
  /// **'Secondary muscles'**
  String get dr20SecondaryMuscles;

  /// No description provided for @ct24PersonalPlanReadError.
  ///
  /// In en, this message translates to:
  /// **'Your personal plan could not be loaded. Other challenges are still available.'**
  String get ct24PersonalPlanReadError;

  /// No description provided for @b62PlanControls.
  ///
  /// In en, this message translates to:
  /// **'Plan controls'**
  String get b62PlanControls;
}

class _AppL10nDelegate extends LocalizationsDelegate<AppL10n> {
  const _AppL10nDelegate();

  @override
  Future<AppL10n> load(Locale locale) {
    return SynchronousFuture<AppL10n>(lookupAppL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppL10nDelegate old) => false;
}

AppL10n lookupAppL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppL10nAr();
    case 'en':
      return AppL10nEn();
  }

  throw FlutterError(
    'AppL10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
