import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/profile.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_choice_sheet.dart';
import '../../auth/application/session_controller.dart';
import '../../profile/application/device_profile.dart';
import '../../progress/application/progress_controller.dart';
import 'home_week.dart';

/// D-055 C19: the weekly goal shown before the profile holds one (the
/// reference's 4). `metrics_weekly_goal` falls back to the same 4 since
/// metrics 1.3.0 (RFC-0010 §H); every client `??` default uses this.
const int weeklyGoalDefaultDays = 4;

/// Opens the weekly-goal editor (`p009`) above the tab shell.
Future<void> openWeeklyGoalEditor(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(builder: (_) => const WeeklyGoalEditorScreen()),
    );

/// "Set your weekly goal" (1.8.0 `p009`, dump `ui/p009-home-weekgoal-editor
/// .xml`, dp = px × 160 / 476): the back arrow, the 24 bold title and the
/// grey hint centred 37 dp in, "Weekly training days", the 1–7 grid (4 + 3
/// tiles of 85 × 57 dp, 11 dp apart, rows 18 dp apart; the chosen tile the
/// blue gradient with white figures, the others white with the 1 dp
/// outline), the divider, "First day of the week" over the 372 × 57 dp
/// drop-down that opens the wheel sheet (`p010`), and the pinned 60 dp
/// Save, 27 dp from the edges.
///
/// Save writes `profiles.training_days_per_week` (the upsert is idempotent)
/// and `profiles.week_starts_on` (BEP1c, RFC-0007 §C.2), which moves the
/// server's weekly-goal week; a failure keeps the screen with the reason.
class WeeklyGoalEditorScreen extends ConsumerStatefulWidget {
  const WeeklyGoalEditorScreen({super.key});

  @override
  ConsumerState<WeeklyGoalEditorScreen> createState() =>
      _WeeklyGoalEditorScreenState();
}

class _WeeklyGoalEditorScreenState
    extends ConsumerState<WeeklyGoalEditorScreen> {
  int? _days;
  int? _firstDay;
  bool _saving = false;
  AzmFailure? _failure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final profile = ref.watch(sessionControllerProvider).profile;
    final days = _days ?? profile?.trainingDaysPerWeek ?? weeklyGoalDefaultDays;
    final int firstDay = _firstDay ?? ref.watch(homeFirstWeekdayProvider);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: surfaces.mutedText,
    );

    Widget tile(int value) => _GoalTile(
      key: Key('home-goal-days-$value'),
      value: value,
      label: l10n.daysPerWeekValue(value),
      selected: value == days,
      onTap: _saving ? null : () => setState(() => _days = value),
    );

    return Scaffold(
      key: const Key('home-goal-editor'),
      backgroundColor: surfaces.card,
      appBar: AppBar(backgroundColor: surfaces.card),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 27),
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.rp2bWeekGoalTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    l10n.rp2bWeekGoalHint,
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                  const SizedBox(height: 49),
                  _Label(
                    icon: Icons.track_changes,
                    text: l10n.rp2bWeekGoalDays,
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  Row(
                    children: <Widget>[
                      for (var value = 1; value <= 4; value++) ...<Widget>[
                        if (value > 1) const SizedBox(width: 11),
                        Expanded(child: tile(value)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      const Spacer(),
                      for (var value = 5; value <= 7; value++) ...<Widget>[
                        if (value > 5) const SizedBox(width: 11),
                        Expanded(flex: 2, child: tile(value)),
                      ],
                      const Spacer(),
                    ],
                  ),
                  const SizedBox(height: 48),
                  Divider(color: surfaces.divider, height: 1),
                  const SizedBox(height: 34),
                  _Label(
                    icon: Icons.calendar_month_outlined,
                    text: l10n.rp2bWeekGoalFirstDay,
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  _FirstDayField(
                    label: _weekdayName(context, firstDay),
                    semanticLabel:
                        '${l10n.rp2bWeekGoalFirstDay}: '
                        '${_weekdayName(context, firstDay)}',
                    onTap: _saving ? null : () => _pickFirstDay(firstDay),
                  ),
                  if (_failure != null) ...<Widget>[
                    const SizedBox(height: AzmTokens.spaceMd),
                    Row(
                      key: const Key('home-goal-error'),
                      children: <Widget>[
                        Icon(
                          Icons.error_outline,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: AzmTokens.spaceSm),
                        Expanded(
                          child: Text(
                            _failure!.kind == AzmErrorKind.network
                                ? l10n.rp2bWeekGoalSaveFailed
                                : _failure!.localizedMessage(l10n),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AzmTokens.spaceLg),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(27, 0, 27, 21),
              child: _saving
                  ? const SizedBox(
                      height: azmProminentButtonHeight,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : AzmPrimaryButton(
                      key: const Key('home-goal-save'),
                      minHeight: azmProminentButtonHeight,
                      label: l10n.rp2bWeekGoalSave,
                      onPressed: profile == null
                          ? null
                          : () => _save(profile, days, firstDay),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFirstDay(int current) async {
    final l10n = AppL10n.of(context);
    // The reference's wheel (`p010`) shows Sunday with Monday under it; AZM
    // offers all seven on the same scrolling wheel (PF4), Saturday first
    // (the Saudi week), so Sunday sits second.
    const order = <int>[
      DateTime.saturday,
      DateTime.sunday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
    ];
    final picked = await showAzmWheelChoiceSheet<int>(
      context: context,
      title: l10n.rp2bWeekGoalFirstDay,
      icon: Icons.calendar_month_outlined,
      sheetKey: const Key('home-goal-first-day-sheet'),
      confirmKey: const Key('home-goal-first-day-save'),
      cancelKey: const Key('home-goal-first-day-cancel'),
      confirmLabel: l10n.rp2bWeekGoalSave,
      cancelLabel: l10n.actionCancel,
      initial: current,
      wheel: true,
      choices: <AzmWheelChoice<int>>[
        for (final weekday in order)
          AzmWheelChoice<int>(
            key: Key('home-goal-first-day-$weekday'),
            value: weekday,
            label: _weekdayName(context, weekday),
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _firstDay = picked);
  }

  Future<void> _save(Profile profile, int days, int firstDay) async {
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      final backend = ref.read(backendProvider);
      // With no stored day the shown one is the default (PAR1-Q12), and
      // saving stores it so the server's week agrees with the strip.
      final weekChanged = firstDay != profile.weekStartsOn;
      if (days != profile.trainingDaysPerWeek) {
        await backend.upsertProfilePreferences(
          locale: profile.locale,
          timezone: profile.timezone,
          unitSystem: profile.unitSystem,
          fitnessLevel: profile.fitnessLevel ?? FitnessLevel.beginner,
          trainingDaysPerWeek: days,
          preferredSessionDurationSeconds:
              profile.preferredSessionDurationSeconds ?? 1800,
          displayName: profile.displayName,
          weekStartsOn: weekChanged ? firstDay : null,
        );
      } else if (weekChanged) {
        await backend.updateWeekStartsOn(firstDay);
      }
      if (days != profile.trainingDaysPerWeek || weekChanged) {
        await ref.read(sessionControllerProvider.notifier).refreshProfile();
        ref.invalidate(metricsWeeklyGoalProvider);
      }
      // The account holds the choice now; a device copy would shadow it.
      await ref
          .read(deviceProfileControllerProvider.notifier)
          .clearFirstDayOfWeek();
    } on AzmFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = failure;
      });
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }
}

/// A weekday's full name in the active locale ("السبت" / "Saturday").
String _weekdayName(BuildContext context, int weekday) {
  // 2024-01-01 was a Monday.
  final date = DateTime(2024, 1, weekday);
  return DateFormat.EEEE(Localizations.localeOf(context).toLanguageTag())
      .format(date);
}

class _Label extends StatelessWidget {
  const _Label({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: surfaces.mutedText),
          ),
        ),
        const SizedBox(width: AzmTokens.spaceSm),
        ExcludeSemantics(child: Icon(icon, size: 20, color: surfaces.accent)),
      ],
    );
  }
}

/// A `p009` count tile: 57 dp, radius 12; selected, the blue gradient with
/// white figures; otherwise white with the 1 dp outline.
class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.value,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final int value;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: selected ? AzmTokens.primaryGradient : null,
              color: selected ? null : surfaces.card,
              border: selected ? null : Border.all(color: AzmTokens.outline),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 57),
              child: Center(
                child: Text(
                  '$value',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: selected
                        ? AzmTokens.surface
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The `p009` drop-down: 57 dp, radius 12, the outline, the day centred
/// in bold and the ▾ at the end.
class _FirstDayField extends StatelessWidget {
  const _FirstDayField({
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('home-goal-first-day'),
          borderRadius: radius,
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: surfaces.card,
              border: Border.all(color: AzmTokens.outline),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 57),
              child: Row(
                children: <Widget>[
                  const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Icon(
                      Icons.arrow_drop_down,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
