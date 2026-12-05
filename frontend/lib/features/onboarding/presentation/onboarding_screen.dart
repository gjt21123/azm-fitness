import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/unit_system.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/legal_document.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/reference_option.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_progress.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/welcome_screen.dart' show WelcomeConsentCard;
import '../../catalog/application/exercise_catalog_controller.dart'
    show activeContentLocaleProvider;
import '../../health_connect/application/health_connect_controller.dart';
import '../../health_connect/presentation/health_connect_widgets.dart'
    show turnOnHealthConnect;
import '../../paywall/application/paywall_offer_controller.dart';
import '../../profile/application/device_profile.dart';
import '../../programs/application/program_controller.dart'
    show enrollmentActionControllerProvider;
import '../../reminders/application/reminders_controller.dart';
import '../../reminders/data/reminder_scheduler.dart' show ReminderPermission;
import '../../reminders/presentation/reminder_screens.dart'
    show showReminderPrimerSheet;
import '../application/onboarding_controller.dart';
import '../domain/legal_document_copy.dart';
import 'onboarding_widgets.dart';

/// AZM's own media in the reference's photo slots (D-043: never the
/// reference's photos): the goal cards (d006). The plan card (d016) draws
/// [AzmBodyFigure] (DR10).
const List<String> _goalMedia = <String>[
  'assets/exercise_media/placeholder_jumping_jack.svg',
  'assets/exercise_media/placeholder_push_up.svg',
  'assets/exercise_media/placeholder_plank.svg',
  'assets/exercise_media/placeholder_bodyweight_squat.svg',
  'assets/exercise_media/placeholder_glute_bridge.svg',
];

/// UI-03: onboarding, rebuilt to the reference stepper (RP5, D-043:
/// d002–d016, ANALYSIS.md F1/F2).
///
/// One question per step on a white page: a header with back, the 167 × 4
/// progress pill and "Skip", a centred 30 sp question, its content, and the
/// 60 dp "NEXT" pill 27 dp from the edges. The full flow asks the 18+
/// attestation (D-041), gender, focus areas on a body figure, goal, level,
/// activity, the weekly goal with the first day of the week, the four
/// versioned consents, then weight and height on rulers with unit switches
/// (after the health notice, SB3c); then "Generating the plan" (d015) and
/// "Your plan is ready!" (d016). The guest's shortened flow (ADR-0008 §5,
/// SA1f-D02) opens on that last screen, so its 8-tap device budget stays a
/// single "Start now".
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final reference = ref.watch(onboardingReferenceDataProvider);

    return Scaffold(
      backgroundColor: context.azmSurfaces.card,
      body: SafeArea(
        child: reference.when(
          loading: () => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const CircularProgressIndicator(),
                const SizedBox(height: AzmTokens.spaceMd),
                Text(l10n.stateLoading),
              ],
            ),
          ),
          error: (error, _) {
            final failure = error is AzmFailure
                ? error
                : const AzmFailure(kind: AzmErrorKind.unknown);
            return AzmStateView(
              icon: failure.kind == AzmErrorKind.network
                  ? Icons.cloud_off_outlined
                  : Icons.error_outline,
              tone: AzmStateTone.danger,
              title: failure.kind == AzmErrorKind.network
                  ? l10n.stateOffline
                  : l10n.error_kind_unknown,
              message: failure.localizedMessage(l10n),
              primaryActionLabel: l10n.actionRetry,
              onPrimaryAction: () =>
                  ref.invalidate(onboardingReferenceDataProvider),
            );
          },
          data: (data) => _OnboardingBody(data: data),
        ),
      ),
    );
  }
}

/// Submits the answers, offers ADR-0009 §5 rule 4's soft offer (shown on
/// Home only for a returning user, SP1b), then opens [then] if given. The
/// offer controller and the router are read first: the router leaves this
/// screen as soon as the profile says onboarding is complete.
///
/// The form state is in memory (Riverpod `autoDispose`) for as long as this
/// screen is mounted, so a failed submit keeps every answer (SF3c-D02).
Future<void> _submit(
  BuildContext context,
  OnboardingFormController controller, {
  String? then,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final offers = container.read(paywallOfferControllerProvider.notifier);
  final router = GoRouter.of(context);
  await controller.submit();
  final onboarded =
      container.read(sessionControllerProvider).profile?.isOnboarded ?? false;
  if (then != null && onboarded) _pushOnceHome(router, then);
  await offers.onOnboardingFinished();
}

/// "START NOW" (d017–d022): the notification primer and the OS request
/// first (d020/d021, [showReminderPrimerSheet]; only when the OS was never
/// asked), then the submit, then enrolment in the suggested plan and Day 1's
/// preview over Home. An enrolment that fails opens the programme page
/// instead, where the user can retry; no plan lands on Home.
Future<void> _startPlan(
  BuildContext context,
  OnboardingFormController controller,
  OnboardingPlanSuggestion? plan,
) async {
  await _offerNotifications(context);
  if (!context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);
  final offers = container.read(paywallOfferControllerProvider.notifier);
  final router = GoRouter.of(context);
  await controller.submit();
  final onboarded =
      container.read(sessionControllerProvider).profile?.isOnboarded ?? false;
  if (!onboarded) return;
  if (plan != null) {
    final releaseId = plan.release.id;
    final enrolled = await container
        .read(enrollmentActionControllerProvider.notifier)
        .enroll(releaseId);
    final day = plan.firstDay;
    _pushOnceHome(
      router,
      enrolled && day != null
          ? Uri(
              path: AzmRoutes.workoutPath,
              queryParameters: <String, String>{
                AzmRoutes.workoutDayParameter: day.id,
              },
            ).toString()
          : '${AzmRoutes.programsPath}/$releaseId',
    );
  }
  await offers.onOnboardingFinished();
}

/// d020/d021 (ONB2): the reminders primer as a sheet over the plan, only
/// while the OS has never been asked; its "Allow" shows the OS request
/// (RFC-0002 principle 3). A reminders store that cannot be read, or an
/// answer that takes too long, skips it.
Future<void> _offerNotifications(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await container
        .read(remindersControllerProvider.notifier)
        .start()
        .timeout(const Duration(seconds: 2));
  } on Object {
    return;
  }
  if (!context.mounted) return;
  final reminders = container.read(remindersControllerProvider);
  if (reminders.status != RemindersStatus.ready ||
      reminders.permission != ReminderPermission.notDetermined) {
    return;
  }
  await showReminderPrimerSheet(context);
}

/// Completing onboarding refreshes the profile, and the router's redirect
/// then moves to Home on its own schedule (a redirect replaces the stack);
/// [path] is pushed over Home in the frame after it has landed there, so
/// "back" returns to Home.
void _pushOnceHome(GoRouter router, String path) {
  final delegate = router.routerDelegate;
  void onRoute() {
    if (delegate.currentConfiguration.uri.path != AzmRoutes.homePath) return;
    delegate.removeListener(onRoute);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(router.push(path)),
    );
    WidgetsBinding.instance.scheduleFrame();
  }

  delegate.addListener(onRoute);
  onRoute();
}

class _OnboardingBody extends ConsumerWidget {
  const _OnboardingBody({required this.data});

  final OnboardingReferenceData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(onboardingFormControllerProvider);
    final controller = ref.read(onboardingFormControllerProvider.notifier);

    if (form.isRefused) {
      return _AgeRefusedPanel(onGoBack: controller.resetAgeAnswer);
    }
    return PopScope(
      canPop: form.isFirstStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.goBack();
      },
      child: switch (form.currentStep) {
        OnboardingStep.generating => _GeneratingStep(
          form: form,
          onDone: controller.goNext,
        ),
        OnboardingStep.planReady => _PlanReadyStep(
          form: form,
          controller: controller,
          guest: form.shortened,
        ),
        _ => _QuestionStep(data: data, form: form, controller: controller),
      },
    );
  }
}

/// A question screen: header, the question's scrollable content, then the
/// bottom pill.
class _QuestionStep extends ConsumerWidget {
  const _QuestionStep({
    required this.data,
    required this.form,
    required this.controller,
  });

  final OnboardingReferenceData data;
  final OnboardingFormState form;
  final OnboardingFormController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final step = form.currentStep;
    final questions = form.steps.where(onboardingQuestionSteps.contains);
    final number = questions.toList().indexOf(step) + 1;
    final last = step == OnboardingStep.bodyMetrics;

    return Column(
      children: <Widget>[
        _StepHeader(
          current: number,
          total: questions.length,
          onBack: form.isFirstStep ? null : controller.goBack,
          onSkip: onboardingSkippableSteps.contains(step)
              ? controller.skip
              : null,
        ),
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey<OnboardingStep>(step),
            padding: const EdgeInsets.only(top: 17, bottom: AzmTokens.spaceLg),
            child: _content(context, ref, step),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(27, 8, 27, 21),
          child: AzmPrimaryButton(
            key: const Key('onboarding-next'),
            label: last ? l10n.rp5GetMyPlan : l10n.rp5OnboardingNext,
            minHeight: azmProminentButtonHeight,
            onPressed: form.isStepAnswered(step)
                ? (last ? controller.confirmBodyMetrics : controller.goNext)
                : null,
          ),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, OnboardingStep step) {
    final l10n = AppL10n.of(context);
    switch (step) {
      case OnboardingStep.ageEligibility:
        final locale = ref.watch(activeContentLocaleProvider);
        final copy = LegalDocumentCopy.of(
          LegalDocumentKind.ageEligibility,
          locale,
        );
        return _Question(
          title: copy.title,
          subtitle: copy.summary,
          child: _OptionList(
            height: 81,
            options: <_Option>[
              _Option(
                label: l10n.onboardingAgeYes,
                selected: form.ageEligible == true,
                onTap: () => controller.setAgeEligible(true),
              ),
              _Option(
                label: l10n.onboardingAgeNo,
                selected: form.ageEligible == false,
                onTap: () => controller.setAgeEligible(false),
              ),
            ],
          ),
        );
      case OnboardingStep.gender:
        return _Question(
          title: l10n.rp5GenderTitle,
          subtitle: l10n.rp5GenderSubtitle,
          child: _GenderChoice(
            selected: form.gender,
            onSelected: controller.selectGender,
          ),
        );
      case OnboardingStep.focusAreas:
        return _Question(
          title: l10n.rp5FocusTitle,
          child: Padding(
            padding: const EdgeInsets.only(top: 45),
            child: OnboardingFocusAreaBoard(
              labels: _focusLabels(l10n),
              selected: form.focusAreas,
              onToggle: controller.toggleFocusArea,
              gender: form.gender ?? AzmGender.male,
            ),
          ),
        );
      case OnboardingStep.goal:
        return _Question(
          title: l10n.rp5GoalTitle,
          child: data.goals.isEmpty
              ? AzmStateView(
                  icon: Icons.flag_outlined,
                  title: l10n.onboardingGoalsEmptyTitle,
                  message: l10n.onboardingGoalsEmptyMessage,
                  primaryActionLabel: l10n.actionRetry,
                  onPrimaryAction: () =>
                      ref.invalidate(onboardingReferenceDataProvider),
                )
              : _GoalList(
                  goals: data.goals,
                  selectedId: form.selectedGoalId,
                  onSelected: controller.selectGoal,
                ),
        );
      case OnboardingStep.fitnessLevel:
        return _Question(
          title: l10n.rp5LevelTitle,
          child: _OptionList(
            height: 100,
            options: <_Option>[
              for (final level in FitnessLevel.values)
                _Option(
                  label: fitnessLevelLabel(level, l10n),
                  detail: switch (level) {
                    FitnessLevel.beginner => l10n.rp5LevelBeginnerDetail,
                    FitnessLevel.intermediate =>
                      l10n.rp5LevelIntermediateDetail,
                    FitnessLevel.advanced => l10n.rp5LevelAdvancedDetail,
                  },
                  icon: switch (level) {
                    FitnessLevel.beginner => Icons.spa_outlined,
                    FitnessLevel.intermediate =>
                      Icons.signal_cellular_alt_2_bar,
                    FitnessLevel.advanced => Icons.signal_cellular_alt,
                  },
                  hue: switch (level) {
                    FitnessLevel.beginner => AzmOptionGlyph.green,
                    FitnessLevel.intermediate => AzmOptionGlyph.amber,
                    FitnessLevel.advanced => AzmOptionGlyph.red,
                  },
                  selected: form.fitnessLevel == level,
                  onTap: () => controller.selectFitnessLevel(level),
                ),
            ],
          ),
        );
      case OnboardingStep.activityLevel:
        return _Question(
          title: l10n.rp5ActivityTitle,
          child: _OptionList(
            height: 81,
            options: <_Option>[
              for (final level in AzmActivityLevel.values)
                _Option(
                  label: activityLevelLabel(level, l10n),
                  icon: switch (level) {
                    AzmActivityLevel.sedentary => Icons.weekend_outlined,
                    AzmActivityLevel.lightlyActive => Icons.directions_walk,
                    AzmActivityLevel.moderatelyActive => Icons.directions_run,
                    AzmActivityLevel.veryActive =>
                      Icons.local_fire_department_outlined,
                  },
                  hue: switch (level) {
                    AzmActivityLevel.sedentary => AzmOptionGlyph.purple,
                    AzmActivityLevel.lightlyActive => AzmOptionGlyph.teal,
                    AzmActivityLevel.moderatelyActive => AzmOptionGlyph.blue,
                    AzmActivityLevel.veryActive => AzmOptionGlyph.orange,
                  },
                  selected: form.activityLevel == level,
                  onTap: () => controller.selectActivityLevel(level),
                ),
            ],
          ),
        );
      case OnboardingStep.weeklyGoal:
        return _Question(
          title: l10n.rp5WeeklyGoalTitle,
          subtitle: l10n.rp5WeeklyGoalSubtitle,
          child: _WeeklyGoal(form: form, controller: controller),
        );
      case OnboardingStep.consents:
        return _Question(
          title: l10n.onboardingSectionConsents,
          child: _Consents(
            data: data,
            form: form,
            controller: controller,
            locale: ref.watch(activeContentLocaleProvider),
          ),
        );
      case OnboardingStep.bodyMetrics:
        return _HealthConnectOffer(
          controller: controller,
          child: _Question(
            title: l10n.rp5BodyTitle,
            subtitle: l10n.rp5BodySubtitle,
            child: _BodyMetrics(
              form: form,
              controller: controller,
              guest: form.shortened,
            ),
          ),
        );
      case OnboardingStep.generating:
      case OnboardingStep.planReady:
        return const SizedBox.shrink();
    }
  }
}

/// d002–d013 header: back (47 dp, 8 dp from the start), the progress pill
/// centred, "Skip" at the end. The pill is announced as "Question X of Y".
class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.current,
    required this.total,
    required this.onBack,
    required this.onSkip,
  });

  final int current;
  final int total;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return SizedBox(
      height: AzmTokens.minTapTarget,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          AzmStepProgress(
            value: total == 0 ? 0 : current / total,
            semanticLabel: l10n.onboardingStepProgress(current, total),
          ),
          if (onBack != null)
            PositionedDirectional(
              start: 8,
              child: IconButton(
                key: const Key('onboarding-back'),
                tooltip: l10n.actionBack,
                onPressed: onBack,
                icon: const BackButtonIcon(),
              ),
            ),
          if (onSkip != null)
            PositionedDirectional(
              end: 6,
              child: TextButton(
                key: const Key('onboarding-skip'),
                onPressed: onSkip,
                style: TextButton.styleFrom(
                  foregroundColor: context.azmSurfaces.mutedText,
                  textStyle: Theme.of(context).textTheme.bodyLarge,
                ),
                child: Text(l10n.rp5OnboardingSkip),
              ),
            ),
        ],
      ),
    );
  }
}

/// DR10b (PAR2 d004): the reference keeps a question that nearly fits on
/// one line by setting it smaller ("Please choose your focus area" measures
/// about 26.5 sp in d004 against d002's 30 sp). [style] shrinks to the
/// largest size from 30 down to [_questionMinSize] that fits one line in
/// [maxWidth]; a question that does not fit even then wraps at full size.
/// The user's text scale is applied on top, so 200 % text simply wraps.
const double _questionMinSize = 26;

TextStyle? _fitOneLine(
  BuildContext context,
  String title,
  TextStyle? style,
  double maxWidth,
) {
  final full = style?.fontSize;
  if (style == null || full == null || !maxWidth.isFinite) return style;
  final direction = Directionality.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  bool fits(double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: title,
        style: style.copyWith(fontSize: size),
      ),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout(maxWidth: maxWidth);
    final fitted = !painter.didExceedMaxLines;
    painter.dispose();
    return fitted;
  }

  if (fits(full)) return style;
  for (var size = full - 0.5; size >= _questionMinSize; size -= 0.5) {
    if (fits(size)) return style.copyWith(fontSize: size);
  }
  return style;
}

/// The centred question (`headlineLarge`, 37 dp from the edges) and its
/// subtitle (`bodyLarge`, 43 dp), then the content.
class _Question extends StatelessWidget {
  const _Question({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 21),
          child: Semantics(
            header: true,
            child: LayoutBuilder(
              builder: (context, constraints) => Text(
                title,
                textAlign: TextAlign.center,
                style: _fitOneLine(
                  context,
                  title,
                  text.headlineLarge,
                  constraints.maxWidth,
                ),
              ),
            ),
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(43, 4, 43, 0),
            child: Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: text.bodyLarge,
            ),
          ),
        const SizedBox(height: 45),
        child,
      ],
    );
  }
}

class _Option {
  const _Option({
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
    this.icon,
    this.hue,
  });

  final String label;
  final String? detail;
  final IconData? icon;

  /// The glyph's colour ([AzmOptionGlyph]); required with [icon].
  final Color? hue;
  final bool selected;
  final VoidCallback onTap;
}

/// The stacked option cards of d008/d009: 356 dp wide (28 dp from the
/// edges), 16 dp apart; an optional 36 dp AZM glyph ([AzmOptionGlyph], in
/// the reference's emoji slot) 27 dp in, the bold title and a secondary
/// detail under it.
class _OptionList extends StatelessWidget {
  const _OptionList({required this.options, required this.height});

  final List<_Option> options;
  final double height;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final option in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: OnboardingOptionCard(
                selected: option.selected,
                onTap: option.onTap,
                height: height,
                padding: const EdgeInsetsDirectional.only(start: 27, end: 16),
                child: Row(
                  children: <Widget>[
                    if (option.icon != null) ...<Widget>[
                      AzmOptionGlyph(
                        icon: option.icon!,
                        hue: option.hue ?? context.azmSurfaces.accent,
                        selected: option.selected,
                        tinted: true,
                      ),
                      const SizedBox(width: 16),
                    ],
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            // DR10b: d008/d009 measure 19 sp bold over a
                            // 17 sp detail (1.3.2 ui dumps).
                            Text(
                              option.label,
                              style: text.titleLarge?.copyWith(
                                color: option.selected
                                    ? AzmTokens.surface
                                    : null,
                              ),
                            ),
                            if (option.detail != null)
                              Text(
                                option.detail!,
                                style: text.bodyLarge?.copyWith(
                                  color: option.selected
                                      ? AzmTokens.surface
                                      : context.azmSurfaces.mutedText,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// d002: two figures side by side, each 201 × 431 dp, its label 18 dp
/// under it (`headlineLarge`). The chosen side is drawn in the accent
/// colour with an accent label; the other stays black.
class _GenderChoice extends StatelessWidget {
  const _GenderChoice({required this.selected, required this.onSelected});

  final AzmGender? selected;
  final ValueChanged<AzmGender> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final idle = Theme.of(context).brightness == Brightness.dark
        ? AzmTokens.inkControl
        : AzmTokens.charcoal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Row(
        children: <Widget>[
          for (final gender in AzmGender.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == gender,
                child: InkWell(
                  key: Key('onboarding-gender-${gender.name}'),
                  borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
                  onTap: () => onSelected(gender),
                  child: Column(
                    children: <Widget>[
                      FittedBox(
                        child: AzmBodyFigure(
                          gender: gender,
                          // DR10b: d002's 201 × 431 dp figure box at 425 dp;
                          // FittedBox scales it down on narrower phones.
                          width: 201,
                          height: 431,
                          color: selected == gender ? surfaces.accent : idle,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        gender == AzmGender.male
                            ? l10n.rp5GenderMale
                            : l10n.rp5GenderFemale,
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              color: selected == gender
                                  ? surfaces.accent
                                  : null,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// d006: 356 × 115 dp cards 16 dp apart, the goal name 27 dp in, AZM's
/// image in the end 163 dp.
class _GoalList extends StatelessWidget {
  const _GoalList({
    required this.goals,
    required this.selectedId,
    required this.onSelected,
  });

  final List<Goal> goals;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var index = 0; index < goals.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: OnboardingOptionCard(
                selected: selectedId == goals[index].id,
                onTap: () => onSelected(goals[index].id),
                height: 115,
                padding: const EdgeInsetsDirectional.only(start: 27),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        goals[index].name,
                        // DR10b: d006's goal names measure about 24 sp bold.
                        style: text.headlineSmall?.copyWith(
                          color: selectedId == goals[index].id
                              ? AzmTokens.surface
                              : null,
                        ),
                      ),
                    ),
                    // DR10b (PAR2 d006): the art fills the card's end
                    // 140 dp (D-060 Q2 width rule) at full height with no inner frame. The
                    // placeholder's own frame is drawn at its edge, so the
                    // figure is drawn 1.3× larger and clipped to the slot.
                    ExcludeSemantics(
                      child: SizedBox(
                        width: context.azmDp(140),
                        height: 115,
                        child: ClipRect(
                          child: OverflowBox(
                            maxWidth: 156,
                            maxHeight: 156,
                            child: SvgPicture.asset(
                              _goalMedia[index % _goalMedia.length],
                              width: 156,
                              height: 156,
                              fit: BoxFit.contain,
                              colorFilter: ColorFilter.mode(
                                selectedId == goals[index].id
                                    ? AzmTokens.surface
                                    : Theme.of(context).colorScheme.onSurface,
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// d010: the day count as 85 × 58 dp cells (four, then three centred,
/// 11 dp apart), a divider, then the first day of the week as a 358 × 58 dp
/// dropdown that opens the d011 sheet.
class _WeeklyGoal extends StatelessWidget {
  const _WeeklyGoal({required this.form, required this.controller});

  final OnboardingFormState form;
  final OnboardingFormController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final text = Theme.of(context).textTheme;
    final surfaces = context.azmSurfaces;
    // ONB2 (D-056 Q12): the suggestion and the sheet's order start on
    // Sunday in both languages, as d010/d011 do.
    final suggested = onboardingDefaultFirstDay(
      Localizations.localeOf(context).languageCode,
    );
    final firstDay = form.firstDayOfWeek ?? suggested;

    Widget cell(int days) {
      final selected = form.trainingDaysPerWeek == days;
      return SizedBox(
        width: 85,
        child: OnboardingOptionCard(
          key: Key('onboarding-days-$days'),
          selected: selected,
          height: 57.5,
          padding: EdgeInsets.zero,
          semanticLabel: l10n.daysPerWeekValue(days),
          onTap: () => controller.selectTrainingDaysPerWeek(days),
          child: SizedBox(
            width: double.infinity,
            child: ExcludeSemantics(
              child: Text(
                '$days',
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(
                  color: selected ? AzmTokens.surface : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget label(IconData icon, Color hue, String value) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        AzmOptionGlyph(icon: icon, hue: hue, size: 28),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            style: text.bodyLarge?.copyWith(color: surfaces.mutedText),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 19),
      child: Column(
        children: <Widget>[
          label(
            Icons.track_changes,
            AzmOptionGlyph.rose,
            l10n.rp5WeeklyTrainingDays,
          ),
          const SizedBox(height: 30),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 11,
            runSpacing: 20,
            children: <Widget>[
              for (var days = 1; days <= 7; days++) cell(days),
            ],
          ),
          const SizedBox(height: 52),
          Divider(indent: 8, endIndent: 8, color: surfaces.divider),
          const SizedBox(height: 37),
          label(
            Icons.calendar_month,
            AzmOptionGlyph.blue,
            l10n.rp5FirstDayOfWeek,
          ),
          const SizedBox(height: 27),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: OnboardingOptionCard(
              key: const Key('onboarding-first-day'),
              selected: false,
              height: 57.5,
              padding: const EdgeInsetsDirectional.only(start: 24, end: 6),
              semanticLabel:
                  '${l10n.rp5FirstDayOfWeek}: '
                  '${_dayName(context, firstDay)}',
              onTap: () async {
                final weekdays = <int>[
                  for (var offset = 0; offset < 7; offset++)
                    (suggested - 1 + offset) % 7 + 1,
                ];
                final chosen = await showFirstDayOfWeekSheet(
                  context: context,
                  title: l10n.rp5FirstDayOfWeek,
                  cancelLabel: l10n.rp5Cancel,
                  saveLabel: l10n.rp5Save,
                  initialWeekday: firstDay,
                  weekdays: weekdays,
                  dayName: (weekday) => _dayName(context, weekday),
                );
                if (chosen != null) controller.selectFirstDayOfWeek(chosen);
              },
              child: ExcludeSemantics(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _dayName(context, firstDay).toUpperCase(),
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _dayName(BuildContext context, int weekday) {
  final material = MaterialLocalizations.of(context);
  // 2023-01-01 was a Sunday; formatFullDate gives "Sunday, January 1, …".
  final date = DateTime(2023, 1, weekday == DateTime.sunday ? 1 : 1 + weekday);
  return material.formatFullDate(date).split(RegExp('[,،]')).first.trim();
}

class _Consents extends StatelessWidget {
  const _Consents({
    required this.data,
    required this.form,
    required this.controller,
    required this.locale,
  });

  final OnboardingReferenceData data;
  final OnboardingFormState form;
  final OnboardingFormController controller;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final documents = data.legalDocuments.where(
      (document) => document.documentKind != LegalDocumentKind.ageEligibility,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: <Widget>[
          for (final document in documents)
            Builder(
              builder: (context) {
                final copy = LegalDocumentCopy.of(
                  document.documentKind,
                  locale,
                );
                // DR10b (DR10-F02): the welcome gate's consent card, with
                // the same unchanged legal copy; each consent stays its own
                // control, none pre-ticked (ADR-0008 §5).
                return Padding(
                  padding: const EdgeInsets.only(bottom: AzmTokens.spaceSmMd),
                  child: WelcomeConsentCard(
                    key: Key(
                      'onboarding-consent-${document.documentKind.name}',
                    ),
                    copy: copy,
                    given: form.consentedKinds.contains(document.documentKind),
                    onChanged: () =>
                        controller.toggleConsent(document.documentKind),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// d012: the first time the body step opens, Health Connect is offered
/// over it when it is available and not yet on, through the Settings row's
/// own flow ([turnOnHealthConnect]: AZM's explanation with "Continue" and
/// "Not now" first, then Health Connect's screen). Once per onboarding run.
class _HealthConnectOffer extends ConsumerStatefulWidget {
  const _HealthConnectOffer({required this.controller, required this.child});

  final OnboardingFormController controller;
  final Widget child;

  @override
  ConsumerState<_HealthConnectOffer> createState() =>
      _HealthConnectOfferState();
}

class _HealthConnectOfferState extends ConsumerState<_HealthConnectOffer> {
  @override
  void initState() {
    super.initState();
    if (widget.controller.healthConnectOffered) return;
    if (!ref.read(healthConnectFlagProvider)) return;
    widget.controller.healthConnectOffered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(turnOnHealthConnect(context, ref, onboarding: true));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// d013: weight then height, each a 19 sp bold title with the unit switch
/// at the end (16 dp in), the blue 44 sp value with its small unit, and
/// the ruler. One switch sets AZM's single unit system (RP5-D04).
///
/// "Saved on this phone only." is a guest's privacy line (the device-only
/// answers wait for sign-up, ONB2), so only a guest sees it (DR10,
/// PAR2's copy contradictions): an account's rulers go to the account
/// after the health notice.
class _BodyMetrics extends StatelessWidget {
  const _BodyMetrics({
    required this.form,
    required this.controller,
    required this.guest,
  });

  final OnboardingFormState form;
  final OnboardingFormController controller;
  final bool guest;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final metric = form.unitSystem == UnitSystem.metric;
    final weightKg = form.weightKg ?? onboardingDefaultWeightKg;
    final heightCm = form.heightCm ?? onboardingDefaultHeightCm;
    final weight = metric ? weightKg : _round1(UnitConversion.kgToLb(weightKg));
    final inches = (heightCm / 2.54).round();
    final weightUnit = metric ? l10n.rp5UnitKg : l10n.rp5UnitLb;
    void units(int index) => controller.selectUnitSystem(
      index == 0 ? UnitSystem.metric : UnitSystem.imperial,
    );

    String weightText(double value) => value.toStringAsFixed(1);
    String heightText(double value) => metric
        ? '${value.round()} ${l10n.rp5UnitCm}'
        : '${value.round() ~/ 12} ${l10n.rp5UnitFt} '
              '${value.round() % 12} ${l10n.rp5UnitIn}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _MetricTitle(
          title: l10n.rp5Weight,
          toggle: OnboardingUnitToggle(
            key: const Key('onboarding-weight-units'),
            labels: <String>[l10n.rp5UnitKg, l10n.rp5UnitLb],
            selectedIndex: metric ? 0 : 1,
            onSelected: units,
          ),
        ),
        _MetricValue(
          parts: <(String, String)>[(weightText(weight), weightUnit)],
        ),
        OnboardingRuler(
          key: const Key('onboarding-weight-ruler'),
          value: weight,
          min: metric
              ? onboardingMinWeightKg
              : _round1(UnitConversion.kgToLb(onboardingMinWeightKg)),
          max: metric
              ? onboardingMaxWeightKg
              : _round1(UnitConversion.kgToLb(onboardingMaxWeightKg)),
          step: 0.1,
          ticksPerLabel: 10,
          labelFor: (value) => '${value.round()}',
          semanticLabel: l10n.rp5Weight,
          semanticValue: (value) => '${weightText(value)} $weightUnit',
          semanticStep: 1,
          onChanged: (value) => controller.setBodyMetrics(
            weightKg: metric ? value : _round2(UnitConversion.lbToKg(value)),
          ),
        ),
        const SizedBox(height: 40),
        _MetricTitle(
          title: l10n.rp5Height,
          toggle: OnboardingUnitToggle(
            key: const Key('onboarding-height-units'),
            labels: <String>[l10n.rp5UnitCm, l10n.rp5UnitFt],
            selectedIndex: metric ? 0 : 1,
            onSelected: units,
          ),
        ),
        _MetricValue(
          parts: metric
              ? <(String, String)>[('${heightCm.round()}', l10n.rp5UnitCm)]
              : <(String, String)>[
                  ('${inches ~/ 12}', l10n.rp5UnitFt),
                  ('${inches % 12}', l10n.rp5UnitIn),
                ],
        ),
        OnboardingRuler(
          key: const Key('onboarding-height-ruler'),
          value: metric ? heightCm.roundToDouble() : inches.toDouble(),
          min: metric
              ? onboardingMinHeightCm
              : (onboardingMinHeightCm / 2.54).ceilToDouble(),
          max: metric
              ? onboardingMaxHeightCm
              : (onboardingMaxHeightCm / 2.54).floorToDouble(),
          step: 1,
          ticksPerLabel: metric ? 10 : 12,
          labelFor: (value) =>
              metric ? '${value.round()}' : '${value.round() ~/ 12}',
          semanticLabel: l10n.rp5Height,
          semanticValue: heightText,
          semanticStep: 1,
          onChanged: (value) => controller.setBodyMetrics(
            heightCm: metric ? value : _round2(value * 2.54),
          ),
        ),
        if (guest) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceMd),
          Text(
            l10n.rp5BodyDeviceNote,
            key: const Key('onboarding-body-device-note'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.azmSurfaces.mutedText),
          ),
        ],
      ],
    );
  }

  static double _round1(double value) => (value * 10).roundToDouble() / 10;
  static double _round2(double value) => (value * 100).roundToDouble() / 100;
}

class _MetricTitle extends StatelessWidget {
  const _MetricTitle({required this.title, required this.toggle});

  final String title;
  final Widget toggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
          toggle,
        ],
      ),
    );
  }
}

/// The ruler's value: 44 sp blue figures with their 17 sp units (d013
/// "165.0 lb", "5 ft 9 in").
class _MetricValue extends StatelessWidget {
  const _MetricValue({required this.parts});

  final List<(String, String)> parts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final accent = context.azmSurfaces.accent;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            for (final (figure, unit) in parts) ...<Widget>[
              Text(figure, style: text.displayMedium?.copyWith(color: accent)),
              const SizedBox(width: 6),
              Text(unit, style: text.titleMedium),
              const SizedBox(width: 10),
            ],
          ],
        ),
      ),
    );
  }
}

/// d015: "Generating the plan for you": a 239 dp ring filling to 100 % over
/// about three seconds, the percentage in its centre, and two checked
/// lines (the chosen focus areas, then "ready"), then the plan.
class _GeneratingStep extends StatefulWidget {
  const _GeneratingStep({required this.form, required this.onDone});

  final OnboardingFormState form;
  final VoidCallback onDone;

  @override
  State<_GeneratingStep> createState() => _GeneratingStepState();
}

class _GeneratingStepState extends State<_GeneratingStep>
    with SingleTickerProviderStateMixin {
  /// 3 s of filling, then a short hold at 100 % before the plan opens.
  static const Duration _duration = Duration(milliseconds: 3400);
  static const double _fillShare = 3000 / 3400;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final text = Theme.of(context).textTheme;
    final surfaces = context.azmSurfaces;
    final focus = widget.form.focusAreas.isEmpty
        ? <AzmFocusArea>[AzmFocusArea.fullBody]
        : AzmFocusArea.values.where(widget.form.focusAreas.contains);
    final labels = _focusLabels(l10n);
    final areas = focus
        .map((area) => labels[area]!)
        .join(
          Localizations.localeOf(context).languageCode == 'ar' ? '، ' : ', ',
        );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = (_controller.value / _fillShare).clamp(0.0, 1.0);
        final percent = (progress * 100).round();
        return SingleChildScrollView(
          key: const Key('onboarding-generating'),
          padding: const EdgeInsets.fromLTRB(37, 86, 37, AzmTokens.spaceLg),
          child: Column(
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  l10n.rp5GeneratingTitle,
                  textAlign: TextAlign.center,
                  style: text.headlineLarge,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.rp5GeneratingSubtitle,
                textAlign: TextAlign.center,
                style: text.bodyLarge,
              ),
              const SizedBox(height: 73),
              Semantics(
                liveRegion: true,
                label: l10n.rp5GeneratingTitle,
                value: '$percent%',
                child: SizedBox.square(
                  dimension: 239,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 14,
                        strokeCap: StrokeCap.round,
                        backgroundColor: surfaces.track,
                        color: surfaces.accent,
                      ),
                      Center(
                        child: Text('$percent%', style: text.displayMedium),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 73),
              _GeneratingLine(
                label: l10n.rp5GeneratingFocus(areas),
                done: progress >= 0.5,
              ),
              const SizedBox(height: 11),
              _GeneratingLine(
                label: l10n.rp5GeneratingReady,
                done: progress >= 1,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GeneratingLine extends StatelessWidget {
  const _GeneratingLine({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return AnimatedOpacity(
      opacity: done ? 1 : 0.35,
      duration: AzmTokens.shortMotion,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 18,
            color: done ? surfaces.accent : surfaces.mutedText,
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}

/// d016: "Your plan is ready!": an 80 dp round badge, the title and
/// subtitle, the suggested plan on a 358 × 299 dp blue card (radius 18, its
/// title in white capitals, its description at the bottom, AZM's own
/// illustration at the end; a "Customised for you" pill at the top start
/// for a personal-plan template, as on 1.8.0's p002 card), then
/// "START NOW" (60 dp) and the underlined "Go to homepage".
///
/// The plan is PLN1's rule over the listed programmes
/// ([onboardingPlanSuggestionProvider]): a spinner while it loads, an error
/// with a retry when the read fails, the starter copy when nothing matches.
/// "START NOW" offers notifications first (d020/d021), completes
/// onboarding, enrols in the plan and opens Day 1's preview (d022); with no
/// plan it lands on Home. "Go to homepage" completes onboarding and lands
/// on Home. A guest goes the same way (ONB2, PAR1-Q1).
class _PlanReadyStep extends ConsumerStatefulWidget {
  const _PlanReadyStep({
    required this.form,
    required this.controller,
    required this.guest,
  });

  final OnboardingFormState form;
  final OnboardingFormController controller;
  final bool guest;

  @override
  ConsumerState<_PlanReadyStep> createState() => _PlanReadyStepState();
}

class _PlanReadyStepState extends ConsumerState<_PlanReadyStep> {
  bool _finishing = false;

  Future<void> _finish(Future<void> Function() action) async {
    // The reminder read and its optional primer precede form.submitting.
    if (_finishing) return;
    setState(() => _finishing = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    final controller = widget.controller;
    final guest = widget.guest;
    final l10n = AppL10n.of(context);
    final text = Theme.of(context).textTheme;
    final surfaces = context.azmSurfaces;
    final inputs = OnboardingPlanInputs.of(form);
    final plan = ref.watch(onboardingPlanSuggestionProvider(inputs));
    final suggestion = plan.valueOrNull;
    // DR10 (PAR2 `onb2_plan_error_*`): a failed read says so in the header
    // and keeps START NOW off until the retry finds a plan; "Go to
    // homepage" still completes onboarding.
    final failed = plan.hasError && !plan.isLoading;
    final locked = _finishing || form.submitting || !form.canSubmit;
    final busy = locked || plan.isLoading || failed;

    return Column(
      key: guest ? const Key('onboarding-guest') : null,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(27, 57, 27, AzmTokens.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: surfaces.surfaceMuted,
                    child: Icon(
                      failed
                          ? Icons.cloud_off_outlined
                          : Icons.assignment_turned_in_outlined,
                      size: 40,
                      color: surfaces.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  liveRegion: failed,
                  child: Text(
                    failed ? l10n.dr10PlanErrorTitle : l10n.rp5PlanReadyTitle,
                    key: const Key('onboarding-plan-title'),
                    textAlign: TextAlign.center,
                    style: text.headlineLarge,
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    failed
                        ? l10n.dr10PlanErrorSubtitle
                        : l10n.rp5PlanReadySubtitle,
                    textAlign: TextAlign.center,
                    style: text.bodyLarge,
                  ),
                ),
                const SizedBox(height: 48),
                plan.when(
                  loading: () => _PlanCard.loading(label: l10n.stateLoading),
                  error: (_, _) => _PlanCard.error(
                    message: l10n.onb2PlanLoadError,
                    retryLabel: l10n.actionRetry,
                    onRetry: () => ref.invalidate(
                      onboardingPlanSuggestionProvider(inputs),
                    ),
                  ),
                  data: (value) {
                    final translation =
                        value == null || value.release.translations.isEmpty
                        ? null
                        : value.release.translations.first;
                    return _PlanCard(
                      title: (translation?.title ?? l10n.rp5PlanFallbackTitle)
                          .toUpperCase(),
                      body:
                          translation?.description ?? l10n.rp5PlanFallbackBody,
                      badge: value != null && value.isPersonalised
                          ? l10n.onb2PlanCustomisedBadge
                          : null,
                      gender: form.gender ?? AzmGender.male,
                      focusReason:
                          value?.explainsMixedFocus(inputs.focusAreas) == true
                          ? l10n.planMixedFocusReason
                          : null,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(27, 8, 27, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (form.submitError != null) ...<Widget>[
                _SubmitErrorBanner(error: form.submitError!),
                const SizedBox(height: AzmTokens.spaceSm),
              ],
              AzmPrimaryButton(
                key: Key(
                  guest ? 'onboarding-guest-continue' : 'onboarding-continue',
                ),
                label: _finishing && !form.submitting
                    ? l10n.stateLoading
                    : l10n.rp5StartNow,
                minHeight: azmProminentButtonHeight,
                onPressed: busy
                    ? null
                    : () => _finish(
                        () => _startPlan(context, controller, suggestion),
                      ),
              ),
              if (form.submitting)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    label: l10n.stateLoading,
                    child: const LinearProgressIndicator(),
                  ),
                ),
              const SizedBox(height: 13),
              Center(
                child: TextButton(
                  key: Key(
                    guest ? 'onboarding-guest-go-home' : 'onboarding-go-home',
                  ),
                  onPressed: locked
                      ? null
                      : () => _finish(() => _submit(context, controller)),
                  style: TextButton.styleFrom(
                    foregroundColor: surfaces.mutedText,
                    textStyle: text.bodyLarge?.copyWith(
                      decoration: TextDecoration.underline,
                    ),
                  ),
                  child: Text(l10n.rp5GoToHomepage),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// d016/d017: a growing title above separate description and figure columns.
/// The four-line preview opens the unchanged full description in a scrollable
/// accessible dialog (D-060 Q4). The figure and its disc share a bounded slot.
/// Loading and retry keep their existing neutral/read states.
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.body,
    required this.gender,
    this.badge,
    this.focusReason,
  }) : loadingLabel = null,
       retryLabel = null,
       onRetry = null;

  const _PlanCard.loading({required String label})
    : title = '',
      body = '',
      focusReason = null,
      badge = null,
      gender = AzmGender.male,
      loadingLabel = label,
      retryLabel = null,
      onRetry = null;

  const _PlanCard.error({
    required String message,
    required String this.retryLabel,
    required VoidCallback this.onRetry,
  }) : title = '',
       body = message,
       focusReason = null,
       badge = null,
       gender = AzmGender.male,
       loadingLabel = null;

  final String title;
  final String body;
  final AzmGender gender;

  final String? focusReason;

  /// "Customised for you", only for a personal-plan template.
  final String? badge;
  final String? loadingLabel;
  final String? retryLabel;
  final VoidCallback? onRetry;

  static const double minHeight = 299;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final surfaces = context.azmSurfaces;
    if (onRetry != null) {
      return Container(
        key: const Key('onboarding-plan-card'),
        constraints: const BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.all(AzmTokens.spaceLg),
        decoration: BoxDecoration(
          color: surfaces.surfaceMuted,
          borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.cloud_off_outlined, color: surfaces.mutedText, size: 40),
            const SizedBox(height: AzmTokens.spaceMd),
            Text(body, textAlign: TextAlign.center, style: text.bodyLarge),
            const SizedBox(height: AzmTokens.spaceMd),
            AzmSecondaryButton(
              key: const Key('onboarding-plan-retry'),
              label: retryLabel!,
              onPressed: onRetry,
            ),
          ],
        ),
      );
    }
    final decoration = BoxDecoration(
      gradient: AzmTokens.primaryGradient,
      borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
    );
    if (loadingLabel != null) {
      return Container(
        key: const Key('onboarding-plan-card'),
        height: minHeight,
        decoration: decoration,
        child: Center(
          child: Semantics(
            label: loadingLabel,
            child: const CircularProgressIndicator(color: AzmTokens.surface),
          ),
        ),
      );
    }
    return Container(
      key: const Key('onboarding-plan-card'),
      constraints: const BoxConstraints(minHeight: minHeight),
      decoration: decoration,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (badge != null) ...<Widget>[
            Container(
              key: const Key('onboarding-plan-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AzmTokens.surface,
                borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
              ),
              child: Text(
                badge!,
                style: text.labelLarge?.copyWith(color: AzmTokens.action),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            title,
            key: const Key('onboarding-plan-card-title'),
            style: text.headlineLarge?.copyWith(color: AzmTokens.surface),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      body,
                      key: const Key('onboarding-plan-card-body'),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyLarge?.copyWith(color: AzmTokens.surface),
                    ),
                    IconButton(
                      key: const Key('onboarding-plan-details'),
                      tooltip: AppL10n.of(context).homeChallengeDetails,
                      color: AzmTokens.surface,
                      icon: const Icon(Icons.info_outline),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(title),
                          content: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (focusReason case final reason?) ...[
                                  Text(reason),
                                  const SizedBox(height: 12),
                                ],
                                Text(body),
                              ],
                            ),
                          ),
                          actions: <Widget>[
                            IconButton(
                              tooltip: MaterialLocalizations.of(context)
                                  .closeButtonTooltip,
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 190,
                  child: ExcludeSemantics(
                    child: IgnorePointer(
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: <Widget>[
                          Positioned(
                            bottom: 20,
                            child: Container(
                              width: 120,
                              height: 120,
                              decoration: const BoxDecoration(
                                color: AzmTokens.onPrimaryWash,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: FittedBox(
                              alignment: Alignment.bottomCenter,
                              child: AzmBodyFigure(
                                gender: gender,
                                color: AzmTokens.surface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AgeRefusedPanel extends StatelessWidget {
  const _AgeRefusedPanel({required this.onGoBack});

  final VoidCallback onGoBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(27),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.block_outlined,
              size: 40,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Semantics(
              header: true,
              child: Text(
                l10n.onboardingAgeRefusedTitle,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              l10n.onboardingAgeRefusedBody,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AzmTokens.spaceLg),
            AzmSecondaryButton(
              label: l10n.sec1AgeRefusedBack,
              onPressed: onGoBack,
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmitErrorBanner extends StatelessWidget {
  const _SubmitErrorBanner({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(child: Text(failure.localizedMessage(l10n))),
        ],
      ),
    );
  }
}

Map<AzmFocusArea, String> _focusLabels(AppL10n l10n) => <AzmFocusArea, String>{
  AzmFocusArea.fullBody: l10n.rp5FocusFullBody,
  AzmFocusArea.arm: l10n.rp5FocusArm,
  AzmFocusArea.chest: l10n.rp5FocusChest,
  AzmFocusArea.abs: l10n.rp5FocusAbs,
  AzmFocusArea.leg: l10n.rp5FocusLeg,
};

/// The level's name, shared with Settings.
String fitnessLevelLabel(FitnessLevel level, AppL10n l10n) => switch (level) {
  FitnessLevel.beginner => l10n.fitnessLevelBeginner,
  FitnessLevel.intermediate => l10n.fitnessLevelIntermediate,
  FitnessLevel.advanced => l10n.fitnessLevelAdvanced,
};

String activityLevelLabel(AzmActivityLevel level, AppL10n l10n) =>
    switch (level) {
      AzmActivityLevel.sedentary => l10n.rp5ActivitySedentary,
      AzmActivityLevel.lightlyActive => l10n.rp5ActivityLightly,
      AzmActivityLevel.moderatelyActive => l10n.rp5ActivityModerately,
      AzmActivityLevel.veryActive => l10n.rp5ActivityVery,
    };
