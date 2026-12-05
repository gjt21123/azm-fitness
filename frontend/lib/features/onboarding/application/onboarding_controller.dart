import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/legal_document.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/reference_option.dart';
import '../domain/personal_plan_rule.dart';
import '../../auth/application/session_controller.dart';
import '../../profile/application/device_profile.dart';
import '../../programs/application/personal_plan.dart';
import '../../progress/application/body_metrics.dart';
import '../../catalog/application/exercise_catalog_controller.dart'
    show activeContentLocaleProvider;

/// The reference data UI-03 renders: goals, equipment and the current legal
/// document versions, all translated for the active content locale.
class OnboardingReferenceData {
  const OnboardingReferenceData({
    required this.goals,
    required this.equipment,
    required this.legalDocuments,
  });

  final List<Goal> goals;
  final List<EquipmentOption> equipment;
  final List<LegalDocumentVersion> legalDocuments;
}

final onboardingReferenceDataProvider =
    FutureProvider.autoDispose<OnboardingReferenceData>((ref) async {
      final backend = ref.watch(backendProvider);
      final locale = ref.watch(activeContentLocaleProvider);
      final goals = await backend.fetchGoals(locale: locale);
      final equipment = await backend.fetchEquipment(locale: locale);
      final legalDocuments = await backend.fetchCurrentLegalDocuments(
        locale: locale,
      );
      return OnboardingReferenceData(
        goals: goals,
        equipment: equipment,
        legalDocuments: legalDocuments,
      );
    });

/// Fields missing from the plain (non-consent) part of the form.
enum OnboardingMissingField { fitnessLevel, trainingDays }

/// One question per step (DEF-21), in the reference's order (RP5, d002–d016,
/// ANALYSIS.md F1/F2). AZM keeps two gates the reference does not have: the
/// 18+ attestation first (D-041) and the four versioned consents before the
/// body measurements, so weight and height are asked only once the health
/// notice is accepted (SB3c). `generating` is the "Generating the plan"
/// screen (d015); `planReady` the closing "Your plan is ready!" (d016).
enum OnboardingStep {
  ageEligibility,
  gender,
  focusAreas,
  goal,
  fitnessLevel,
  activityLevel,
  weeklyGoal,
  consents,
  bodyMetrics,
  generating,
  planReady,
}

/// The full (non-guest) onboarding: every question, then the plan screens.
const List<OnboardingStep> fullOnboardingSteps = <OnboardingStep>[
  OnboardingStep.ageEligibility,
  OnboardingStep.gender,
  OnboardingStep.focusAreas,
  OnboardingStep.goal,
  OnboardingStep.fitnessLevel,
  OnboardingStep.activityLevel,
  OnboardingStep.weeklyGoal,
  OnboardingStep.consents,
  OnboardingStep.bodyMetrics,
  OnboardingStep.generating,
  OnboardingStep.planReady,
];

/// The guest's onboarding (ONB2, PAR1-Q1 / D-056, amending ADR-0008 §5
/// step 4 and SA1f-D02): every question the reference asks (d002–d013), as
/// for an account, without the two gates the welcome screen already
/// recorded before the guest existed (the 18+ attestation and the
/// consents). The device-only answers stay on this phone until sign-up.
const List<OnboardingStep> guestOnboardingSteps = <OnboardingStep>[
  OnboardingStep.gender,
  OnboardingStep.focusAreas,
  OnboardingStep.goal,
  OnboardingStep.fitnessLevel,
  OnboardingStep.activityLevel,
  OnboardingStep.weeklyGoal,
  OnboardingStep.bodyMetrics,
  OnboardingStep.generating,
  OnboardingStep.planReady,
];

/// The steps that are questions: they show the stepper header (back, the
/// progress pill, Skip) and the bottom "Next" pill.
const Set<OnboardingStep> onboardingQuestionSteps = <OnboardingStep>{
  OnboardingStep.ageEligibility,
  OnboardingStep.gender,
  OnboardingStep.focusAreas,
  OnboardingStep.goal,
  OnboardingStep.fitnessLevel,
  OnboardingStep.activityLevel,
  OnboardingStep.weeklyGoal,
  OnboardingStep.consents,
  OnboardingStep.bodyMetrics,
};

/// The questions the reference lets the user skip ("Skip", d002–d013). The
/// age and consent gates are never skippable.
const Set<OnboardingStep> onboardingSkippableSteps = <OnboardingStep>{
  OnboardingStep.gender,
  OnboardingStep.focusAreas,
  OnboardingStep.goal,
  OnboardingStep.fitnessLevel,
  OnboardingStep.activityLevel,
  OnboardingStep.weeklyGoal,
  OnboardingStep.bodyMetrics,
};

/// The ruler's starting values when nothing was entered yet, in canonical
/// units: the reference's ≈75 kg (d013's 165.0 lb) and 175 cm (5 ft 9 in;
/// ONB2, PAR1 d013).
const double onboardingDefaultWeightKg = 75;
const double onboardingDefaultHeightCm = 175;

/// The first day of the week onboarding suggests and writes when the user
/// kept it: Sunday in both languages (ONB2: D-056 Q12 and D-057 SC-1 over
/// D-055 C20; d010 shows SUNDAY). ISO numbering, like `DateTime.weekday`.
int onboardingDefaultFirstDay(String locale) => DateTime.sunday;

/// The ruler bounds (canonical units).
const double onboardingMinWeightKg = 20;
const double onboardingMaxWeightKg = 300;
const double onboardingMinHeightCm = 100;
const double onboardingMaxHeightCm = 250;

/// The four legal document kinds every account must consent to
/// (`docs/architecture/DATA_MODEL.md`, S04-D09).
const Set<LegalDocumentKind> onboardingRequiredConsentKinds =
    <LegalDocumentKind>{
      LegalDocumentKind.terms,
      LegalDocumentKind.privacy,
      LegalDocumentKind.healthNotice,
      LegalDocumentKind.ageEligibility,
    };

/// The defaults behind every question the reference lets the user skip:
/// the gentlest level, four days a week (d010 preselects 4; D-055 C19,
/// RFC-0010 §M), a 20-minute session (the reference never asks a duration),
/// no equipment (bodyweight). Every value can be changed later in Settings.
const FitnessLevel guestDefaultFitnessLevel = FitnessLevel.beginner;
const int guestDefaultTrainingDaysPerWeek = 4;
const int guestDefaultSessionDurationSeconds = 20 * 60;

/// The goal written when none is chosen (the reference's goal step allows
/// "Next" without a choice, d006): `user_goals` needs a row for onboarding
/// to complete (`T-004`), and D-026 keeps the goal out of ranking.
/// `general_fitness` when the catalogue has it, else the first goal.
const String guestDefaultGoalCode = 'general_fitness';

class OnboardingFormState {
  OnboardingFormState({
    this.shortened = false,
    this.selectedGoalId,
    this.fitnessLevel,
    this.trainingDaysPerWeek = guestDefaultTrainingDaysPerWeek,
    this.preferredSessionDurationSeconds = guestDefaultSessionDurationSeconds,
    this.locale,
    this.unitSystem = UnitSystem.metric,
    this.ageEligible,
    this.consentedKinds = const <LegalDocumentKind>{},
    this.gender,
    this.focusAreas = const <AzmFocusArea>{},
    this.activityLevel,
    this.firstDayOfWeek,
    this.weightKg,
    this.heightCm,
    this.submitting = false,
    this.submitError,
    int? stepIndex,
  }) : stepIndex = (stepIndex ?? 0).clamp(
         0,
         (shortened ? guestOnboardingSteps : fullOnboardingSteps).length - 1,
       );

  /// The guest form: the questions without the two gates
  /// ([guestOnboardingSteps]).
  final bool shortened;

  final String? selectedGoalId;
  final FitnessLevel? fitnessLevel;
  final int trainingDaysPerWeek;
  final int preferredSessionDurationSeconds;
  final String? locale;

  /// Set by the kg/lb and cm/ft switches (d013); AZM keeps one unit system
  /// for both (RP5-D04).
  final UnitSystem unitSystem;

  /// null: not answered yet. false: the user attested to being under 18
  /// (D-041) and onboarding is refused.
  final bool? ageEligible;
  final Set<LegalDocumentKind> consentedKinds;

  /// Device-only answers (RP5, [DeviceProfile]).
  final AzmGender? gender;
  final Set<AzmFocusArea> focusAreas;
  final AzmActivityLevel? activityLevel;

  /// `DateTime.monday` … `DateTime.sunday`; null shows the locale's own.
  final int? firstDayOfWeek;

  /// Null until the ruler step is answered; "Skip" leaves them null.
  final double? weightKg;
  final double? heightCm;
  final bool submitting;
  final Object? submitError;

  /// The index into [steps] the stepper currently shows.
  final int stepIndex;

  List<OnboardingStep> get steps =>
      shortened ? guestOnboardingSteps : fullOnboardingSteps;

  OnboardingStep get currentStep => steps[stepIndex];
  bool get isFirstStep => stepIndex == 0;
  bool get isLastStep => stepIndex == steps.length - 1;

  bool get isRefused => ageEligible == false;

  List<OnboardingMissingField> get missingFields => <OnboardingMissingField>[
    if (fitnessLevel == null) OnboardingMissingField.fitnessLevel,
    if (trainingDaysPerWeek < 1 || trainingDaysPerWeek > 7)
      OnboardingMissingField.trainingDays,
  ];

  bool get hasAllRequiredConsents =>
      consentedKinds.containsAll(onboardingRequiredConsentKinds);

  bool get canSubmit =>
      missingFields.isEmpty && ageEligible == true && hasAllRequiredConsents;

  /// Whether "Next" may leave [step]. As in the reference, the gender and
  /// level questions need an answer (d002, d008 grey "NEXT"); focus areas,
  /// goal and activity do not (d004, d006, d009 blue "NEXT"). The gates
  /// need theirs.
  bool isStepAnswered(OnboardingStep step) {
    switch (step) {
      case OnboardingStep.ageEligibility:
        return ageEligible == true;
      case OnboardingStep.gender:
        return gender != null;
      case OnboardingStep.focusAreas:
      case OnboardingStep.goal:
      case OnboardingStep.activityLevel:
      case OnboardingStep.weeklyGoal:
      case OnboardingStep.bodyMetrics:
      case OnboardingStep.generating:
        return true;
      case OnboardingStep.fitnessLevel:
        return fitnessLevel != null;
      case OnboardingStep.consents:
        return hasAllRequiredConsents;
      case OnboardingStep.planReady:
        return canSubmit;
    }
  }

  /// The device-only answers as the profile the device keeps. The first
  /// day of the week goes to `profiles.week_starts_on` instead (BEP1c), and
  /// weight and height stay here only when [keepBody] (a guest, or a write
  /// to the account that failed, which the Q-6 copy retries).
  DeviceProfile applyTo(DeviceProfile profile, {bool keepBody = true}) =>
      DeviceProfile(
        gender: gender ?? profile.gender,
        birthYear: profile.birthYear,
        focusAreas: focusAreas.isEmpty ? profile.focusAreas : focusAreas,
        activityLevel: activityLevel ?? profile.activityLevel,
        weightKg: keepBody ? (weightKg ?? profile.weightKg) : profile.weightKg,
        heightCm: keepBody ? (heightCm ?? profile.heightCm) : profile.heightCm,
      );

  OnboardingFormState copyWith({
    String? selectedGoalId,
    FitnessLevel? fitnessLevel,
    int? trainingDaysPerWeek,
    String? locale,
    UnitSystem? unitSystem,
    bool? ageEligible,
    Set<LegalDocumentKind>? consentedKinds,
    AzmGender? gender,
    Set<AzmFocusArea>? focusAreas,
    AzmActivityLevel? activityLevel,
    int? firstDayOfWeek,
    double? weightKg,
    double? heightCm,
    bool clearBody = false,
    bool? submitting,
    Object? submitError,
    bool clearSubmitError = false,
    bool clearAgeEligible = false,
    int? stepIndex,
  }) {
    return OnboardingFormState(
      shortened: shortened,
      selectedGoalId: selectedGoalId ?? this.selectedGoalId,
      fitnessLevel: fitnessLevel ?? this.fitnessLevel,
      trainingDaysPerWeek: trainingDaysPerWeek ?? this.trainingDaysPerWeek,
      preferredSessionDurationSeconds: preferredSessionDurationSeconds,
      locale: locale ?? this.locale,
      unitSystem: unitSystem ?? this.unitSystem,
      ageEligible: clearAgeEligible ? null : (ageEligible ?? this.ageEligible),
      consentedKinds: consentedKinds ?? this.consentedKinds,
      gender: gender ?? this.gender,
      focusAreas: focusAreas ?? this.focusAreas,
      activityLevel: activityLevel ?? this.activityLevel,
      firstDayOfWeek: firstDayOfWeek ?? this.firstDayOfWeek,
      weightKg: clearBody ? null : (weightKg ?? this.weightKg),
      heightCm: clearBody ? null : (heightCm ?? this.heightCm),
      submitting: submitting ?? this.submitting,
      submitError: clearSubmitError ? null : (submitError ?? this.submitError),
      stepIndex: stepIndex ?? this.stepIndex,
    );
  }
}

/// Owns the onboarding answers and the completion sequence (data access
/// contract v1, "Onboarding completion sequence"): profile preferences, then
/// goals, then equipment, then one consent per current document, then the
/// device-only answers (after the consents, so weight and height follow the
/// health notice), then `onboarding_completed_at`.
class OnboardingFormController
    extends AutoDisposeNotifier<OnboardingFormState> {
  /// d012: Health Connect is offered over the body step once per run.
  bool healthConnectOffered = false;

  @override
  OnboardingFormState build() {
    final locale = ref.read(activeContentLocaleProvider);
    if (ref.read(sessionControllerProvider).isGuest) {
      // The consents were given before the guest existed (ADR-0008 §5); the
      // submit records them again with `ignore-duplicates`, which also covers
      // a guest whose first consent write was cut off. The questions start
      // unanswered, as for an account (ONB2).
      return OnboardingFormState(
        shortened: true,
        locale: locale,
        ageEligible: true,
        consentedKinds: onboardingRequiredConsentKinds,
      );
    }
    return OnboardingFormState(locale: locale);
  }

  /// Advances when the current step is answered; a no-op otherwise (the
  /// "Next" pill is disabled then, so this is only a safety net).
  void goNext() {
    if (state.isLastStep || !state.isStepAnswered(state.currentStep)) return;
    state = state.copyWith(stepIndex: state.stepIndex + 1);
  }

  /// "Skip" (d002–d013): leaves the question unanswered, or on its default
  /// where the server needs one, and advances. The gates are not skippable.
  void skip() {
    final step = state.currentStep;
    if (!onboardingSkippableSteps.contains(step)) return;
    state = state.copyWith(
      fitnessLevel: step == OnboardingStep.fitnessLevel
          ? (state.fitnessLevel ?? guestDefaultFitnessLevel)
          : null,
      clearBody: step == OnboardingStep.bodyMetrics,
      stepIndex: state.stepIndex + 1,
      clearSubmitError: true,
    );
  }

  /// Back needs no validation. It never lands on the "generating" screen:
  /// from the plan it returns to the last question.
  void goBack() {
    if (state.isFirstStep) return;
    var index = state.stepIndex - 1;
    if (state.steps[index] == OnboardingStep.generating && index > 0) index--;
    state = state.copyWith(stepIndex: index);
  }

  void selectGoal(String goalId) =>
      state = state.copyWith(selectedGoalId: goalId, clearSubmitError: true);

  void selectFitnessLevel(FitnessLevel level) =>
      state = state.copyWith(fitnessLevel: level, clearSubmitError: true);

  void selectTrainingDaysPerWeek(int days) =>
      state = state.copyWith(trainingDaysPerWeek: days, clearSubmitError: true);

  void selectFirstDayOfWeek(int weekday) =>
      state = state.copyWith(firstDayOfWeek: weekday, clearSubmitError: true);

  void selectGender(AzmGender gender) =>
      state = state.copyWith(gender: gender, clearSubmitError: true);

  void selectActivityLevel(AzmActivityLevel level) =>
      state = state.copyWith(activityLevel: level, clearSubmitError: true);

  /// Multi-select; "Full body" and the single areas exclude each other.
  void toggleFocusArea(AzmFocusArea area) {
    final selected = Set<AzmFocusArea>.from(state.focusAreas);
    if (!selected.remove(area)) {
      if (area == AzmFocusArea.fullBody) {
        selected.clear();
      } else {
        selected.remove(AzmFocusArea.fullBody);
      }
      selected.add(area);
    }
    state = state.copyWith(focusAreas: selected, clearSubmitError: true);
  }

  void selectUnitSystem(UnitSystem unitSystem) =>
      state = state.copyWith(unitSystem: unitSystem, clearSubmitError: true);

  /// The ruler values, clamped to the ruler bounds (canonical units).
  void setBodyMetrics({double? weightKg, double? heightCm}) {
    state = state.copyWith(
      weightKg: weightKg?.clamp(onboardingMinWeightKg, onboardingMaxWeightKg),
      heightCm: heightCm?.clamp(onboardingMinHeightCm, onboardingMaxHeightCm),
      clearSubmitError: true,
    );
  }

  /// "Get my plan" on the ruler step: what the rulers show is the answer,
  /// including the starting values the user did not move.
  void confirmBodyMetrics() {
    state = state.copyWith(
      weightKg: state.weightKg ?? onboardingDefaultWeightKg,
      heightCm: state.heightCm ?? onboardingDefaultHeightCm,
    );
    goNext();
  }

  /// The age-eligibility attestation IS the `age_eligibility` consent
  /// (S04-D09: a versioned consent, not a birth date), so answering "yes"
  /// also marks that document consented.
  void setAgeEligible(bool value) {
    final kinds = Set<LegalDocumentKind>.from(state.consentedKinds);
    if (value) {
      kinds.add(LegalDocumentKind.ageEligibility);
    } else {
      kinds.remove(LegalDocumentKind.ageEligibility);
    }
    state = state.copyWith(
      ageEligible: value,
      consentedKinds: kinds,
      clearSubmitError: true,
    );
  }

  /// Leaving the under-18 refusal (S19-F01): the answer goes back to
  /// unanswered and the `age_eligibility` consent is withdrawn, so only a new
  /// explicit "yes" on the age step can record it.
  void resetAgeAnswer() {
    final kinds = Set<LegalDocumentKind>.from(state.consentedKinds)
      ..remove(LegalDocumentKind.ageEligibility);
    final ageStep = state.steps.indexOf(OnboardingStep.ageEligibility);
    state = state.copyWith(
      clearAgeEligible: true,
      consentedKinds: kinds,
      stepIndex: ageStep < 0 ? state.stepIndex : ageStep,
      clearSubmitError: true,
    );
  }

  void toggleConsent(LegalDocumentKind kind) {
    final kinds = Set<LegalDocumentKind>.from(state.consentedKinds);
    if (!kinds.remove(kind)) kinds.add(kind);
    state = state.copyWith(consentedKinds: kinds, clearSubmitError: true);
  }

  Future<void> submit() async {
    if (!state.canSubmit) return;

    state = state.copyWith(submitting: true, clearSubmitError: true);
    try {
      final backend = ref.read(backendProvider);
      final reference = ref.read(onboardingReferenceDataProvider).valueOrNull;
      final currentProfile = ref.read(sessionControllerProvider).profile;

      final locale = state.locale ?? currentProfile?.locale ?? 'ar';
      await backend.upsertProfilePreferences(
        locale: locale,
        timezone: currentProfile?.timezone ?? 'Asia/Riyadh',
        unitSystem: state.unitSystem,
        fitnessLevel: state.fitnessLevel!,
        trainingDaysPerWeek: state.trainingDaysPerWeek,
        preferredSessionDurationSeconds: state.preferredSessionDurationSeconds,
        displayName: currentProfile?.displayName,
        // RFC-0007 §C.2 / Q-9: the answer, else the locale's first day.
        weekStartsOn: state.firstDayOfWeek ?? onboardingDefaultFirstDay(locale),
      );
      final goals = reference?.goals ?? const <Goal>[];
      final goalId =
          state.selectedGoalId ??
          goals
              .where((goal) => goal.code == guestDefaultGoalCode)
              .followedBy(goals)
              .first
              .id;
      await backend.replaceUserGoals(<String>[goalId]);
      // The reference asks no equipment question: bodyweight only.
      await backend.replaceUserEquipment(const <String>[]);

      final versionIds =
          (reference?.legalDocuments ?? const <LegalDocumentVersion>[])
              .where(
                (document) =>
                    document.isCurrent &&
                    state.consentedKinds.contains(document.documentKind),
              )
              .map((document) => document.id)
              .toList();
      await backend.insertConsents(versionIds);
      // After the consents: weight and height only follow the health
      // notice (SB3c). A permanent account whose notice is now in force
      // stores them in `body_measurements` (BEP1c, RFC-0007 §C.1); a guest
      // keeps them on this device (ADR-0008 §2). The device answers apply
      // at once; the device write is not awaited, so a slow or missing store
      // never holds up onboarding.
      final answers = state;
      final inAccount = await _storeBodyInAccount(answers);
      if (!inAccount) await _storeBodyOnDevice(answers);
      unawaited(
        ref
            .read(deviceProfileControllerProvider.notifier)
            .update(
              (profile) => answers.applyTo(profile, keepBody: !inAccount),
            ),
      );
      await backend.completeOnboarding();

      await ref.read(sessionControllerProvider.notifier).refreshProfile();
    } catch (error) {
      state = state.copyWith(submitting: false, submitError: error);
      return;
    }
    state = state.copyWith(submitting: false);
  }

  /// HC2-F05: a guest's rulers go through the body-metrics save path, so
  /// Report shows them and Health Connect (when on) receives them like any
  /// other save. Never throws; the device profile keeps them as before.
  Future<void> _storeBodyOnDevice(OnboardingFormState answers) async {
    if (!ref.read(sessionControllerProvider).isGuest) return;
    try {
      final writer = ref.read(bodyMetricsWriterProvider);
      final now = ref.read(bodyMetricsClockProvider)();
      if (answers.weightKg case final kg?) {
        await writer.logWeight(day: now.toLocal(), kg: kg);
      }
      if (answers.heightCm case final cm?) await writer.setHeight(cm: cm);
    } on Object {
      // The device profile still holds them.
    }
  }

  /// Writes the rulers' weight and height to the account when it may hold
  /// them; true when both were stored there. Never throws: a failure leaves
  /// them on the device for the Q-6 copy.
  Future<bool> _storeBodyInAccount(OnboardingFormState answers) async {
    if (answers.weightKg == null && answers.heightCm == null) return true;
    if (ref.read(sessionControllerProvider).isGuest) return false;
    try {
      // The consents were just inserted: read the notice again.
      ref.invalidate(healthNoticeInForceProvider);
      await ref.read(healthNoticeInForceProvider.future);
      final source = ref.read(bodyMetricsSourceProvider);
      if (!source.connected) return false;
      final now = ref.read(bodyMetricsClockProvider)();
      if (answers.weightKg case final kg?) {
        await source.logWeight(day: now.toLocal(), kg: kg);
      }
      if (answers.heightCm case final cm?) await source.setHeight(cm: cm);
      ref.read(bodyMetricsRefreshTickProvider.notifier).state++;
      return true;
    } on Object {
      return false;
    }
  }
}

final onboardingFormControllerProvider =
    NotifierProvider.autoDispose<OnboardingFormController, OnboardingFormState>(
      OnboardingFormController.new,
    );

/// The plan the "Your plan is ready!" step suggests (d016; RFC-0010 §G.1,
/// M.6): PLN1's rule over the listed programmes, and the published release
/// it names.
class OnboardingPlanSuggestion {
  const OnboardingPlanSuggestion({required this.match, required this.release});

  final PersonalPlanMatch match;
  final ProgramReleaseView release;

  /// "Customised for you" only for one of the twelve templates (PLN1-F03).
  bool get isPersonalised => match.isPersonalised;

  /// An exact full-body match for multiple non-full-body areas means the
  /// rule resolved different groups. An unavailable listing has its own cause.
  bool explainsMixedFocus(Set<AzmFocusArea> areas) =>
      match.step == PersonalPlanMatchStep.exact &&
      match.selection.focus == PersonalPlanFocus.fullBody &&
      areas.length > 1 &&
      !areas.contains(AzmFocusArea.fullBody);

  /// Day 1: the first day of the first week, which START NOW previews.
  ProgramDayView? get firstDay {
    ProgramDayView? first;
    for (final day in release.days) {
      if (first == null ||
          day.weekNumber < first.weekNumber ||
          (day.weekNumber == first.weekNumber &&
              day.dayNumber < first.dayNumber)) {
        first = day;
      }
    }
    return first;
  }
}

/// The answers the plan step's rule reads; a value type so the provider
/// below recomputes only when one of them changes.
class OnboardingPlanInputs {
  const OnboardingPlanInputs({
    required this.fitnessLevel,
    required this.activityLevel,
    required this.focusAreas,
  });

  factory OnboardingPlanInputs.of(OnboardingFormState form) =>
      OnboardingPlanInputs(
        fitnessLevel: form.fitnessLevel,
        activityLevel: form.activityLevel,
        focusAreas: form.focusAreas,
      );

  final FitnessLevel? fitnessLevel;
  final AzmActivityLevel? activityLevel;
  final Set<AzmFocusArea> focusAreas;

  @override
  bool operator ==(Object other) =>
      other is OnboardingPlanInputs &&
      other.fitnessLevel == fitnessLevel &&
      other.activityLevel == activityLevel &&
      other.focusAreas.length == focusAreas.length &&
      other.focusAreas.containsAll(focusAreas);

  @override
  int get hashCode => Object.hash(
    fitnessLevel,
    activityLevel,
    Object.hashAllUnordered(focusAreas),
  );
}

/// The device's local year, for the rule's age step. Overridden in tests.
final onboardingCurrentYearProvider = Provider<int Function()>(
  (ref) =>
      () => DateTime.now().year,
);

/// The suggested plan (PLN1-F03): `recommendPersonalPlan` with the answers
/// just given (the profile's `fitness_level` is written only on submit), the
/// birth year this phone may hold, the listed programmes (PI1a's markers,
/// data-access 1.10.0) and the device's local year. Null when nothing
/// matches (the screen's empty state, which offers no enrolment); a failed
/// read is the screen's error state with a retry.
final onboardingPlanSuggestionProvider = FutureProvider.autoDispose
    .family<OnboardingPlanSuggestion?, OnboardingPlanInputs>((
      ref,
      inputs,
    ) async {
      final backend = ref.watch(backendProvider);
      final locale = ref.watch(activeContentLocaleProvider);
      final rows = await backend.fetchProgramListingRows();
      final listings = <PersonalPlanListing>[];
      final releaseIds = <String, String>{};
      for (final row in rows) {
        final releaseId = row.publishedReleaseId;
        if (releaseId == null) continue;
        listings.add(PersonalPlanListing.fromJson(row.toJson()));
        releaseIds[row.programId] = releaseId;
      }
      final stored = ref.read(deviceProfileControllerProvider);
      final match = recommendPersonalPlan(
        profile: Profile(
          userId: '',
          locale: locale,
          timezone: '',
          unitSystem: UnitSystem.metric,
          fitnessLevel: inputs.fitnessLevel,
        ),
        answers: DeviceProfile(
          activityLevel: inputs.activityLevel,
          focusAreas: inputs.focusAreas,
          birthYear: stored.birthYear,
        ),
        listings: listings,
        currentYear: ref.read(onboardingCurrentYearProvider)(),
      );
      if (match == null) return null;
      final releaseId = releaseIds[match.listing.programId];
      final releases = await backend.fetchPublishedProgramReleases(
        locale: locale,
      );
      for (final release in releases) {
        if (release.id == releaseId) {
          return OnboardingPlanSuggestion(match: match, release: release);
        }
      }
      return null;
    });
