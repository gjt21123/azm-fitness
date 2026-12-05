import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/unit_system.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/profile.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../progress/application/body_metrics.dart'
    show BodyMetricsStorage, bodyMetricsAccessProvider, bodyMetricsStorageFor;
import '../../progress/presentation/body_metric_sheets.dart'
    show showBmiSheet, showWeightLogSheet;
import '../application/active_workout_controller.dart';
import '../application/workout_preferences.dart';
import '../domain/body_metrics.dart';
import '../domain/calorie_estimate.dart';
import 'workout_labels.dart';

/// d056's top of the result page: the dark hero (313 dp under the status
/// bar) with the title (28 bold, white, 55 % wide) and the workout's name,
/// and the white stats card laid over its last 48 dp: Exercises, Calories
/// and Time in blue (24 bold) under their grey titles, split by hairlines.
///
/// Calories follow RFC-0006 §B.4 (D-047): `≈ N` from the active time and
/// the weight the user entered on this device, and nothing ("—") without a
/// weight; the line under the card says it is an estimate, or asks for the
/// weight. The reference's photo is not copied: the hero is AZM's hero
/// near-black.
class ResultHeroWithStats extends ConsumerWidget {
  const ResultHeroWithStats({
    required this.title,
    required this.completed,
    required this.exercises,
    required this.activeSeconds,
    this.subtitle,
    this.titleKey,
    this.onBack,
    this.onReminder,
    this.mediaKey,
    this.saved = false,
    this.infoLines = const <Widget>[],
    super.key,
  });

  /// DR8 (D-060 Q4): the result is confirmed in the history. The info
  /// button then shows a saved cloud and says so to screen readers.
  final bool saved;

  /// DR8 (D-060 Q4): AZM's extra lines (the saved line), shown with the
  /// calorie note in the info sheet instead of above the Weight card.
  final List<Widget> infoLines;

  /// DR2 (p107): the workout's hero for MEDIA1's resolver (RFC-0011 §C.5).
  final AzmMediaKey? mediaKey;

  final String title;
  final String? subtitle;
  final Key? titleKey;
  final bool completed;
  final int exercises;
  final int activeSeconds;

  /// 1.8.0 `p107`'s back arrow at the top start of the hero.
  final VoidCallback? onBack;

  /// 1.8.0 `p107`'s "Reminder" at the top end (the next-workout sheet).
  final VoidCallback? onReminder;

  /// `p107`: the hero ends 327 dp under the status bar; the stats card
  /// covers its last 48 dp.
  static const double _heroHeight = 327;
  static const double _overlap = 48;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final weightKg = ref.watch(
      bodyMetricsControllerProvider.select((m) => m.weightKg),
    );
    final kcal = CalorieEstimate.activeKcal(
      weightKg: weightKg,
      activeSeconds: activeSeconds,
    );
    final top = MediaQuery.paddingOf(context).top;

    Widget stat(String label, String value, {Key? key, String? semantics}) {
      return Expanded(
        child: Semantics(
          container: true,
          label: semantics == null ? null : '$label, $semantics',
          excludeSemantics: semantics != null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: surfaces.mutedText,
                ),
              ),
              const SizedBox(height: AzmTokens.spaceXs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  key: key,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontSize: 24,
                    color: surfaces.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget divider() =>
        Container(width: 1, height: 48, color: surfaces.divider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The hero grows with its text (200 %) instead of clipping it; its
        // colour runs on behind the top 48 dp of the stats card.
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: top + _heroHeight - _overlap),
          child: ColoredBox(
            color: AzmTokens.ink,
            child: Stack(
              children: <Widget>[
                // DR2 (p107): the image layer over the whole hero; until
                // the media arrive, AZM's frameless figure at the end, clear
                // of the title's 60 % column. The ink fill keeps the white
                // text at AA; a resolved photo gets the 60 % ink scrim.
                Positioned.fill(
                  child: AzmMediaSlot(
                    tone: AzmMediaTone.layer,
                    mediaKey: mediaKey,
                    figure: AzmMediaSlot.heroFigure,
                    figureColor: AzmMediaSlot.figureOnInk,
                    figureFraction: 0.62,
                    alignment: const AlignmentDirectional(0.92, 0.3),
                    scrim: AzmMediaSlot.heroScrim,
                  ),
                ),
                // p107's toolbar: back at the start, "Reminder" at the end
                // (1.8.0's share is not built).
                PositionedDirectional(
                  start: 0,
                  end: 0,
                  top: top,
                  height: 56,
                  child: Row(
                    children: <Widget>[
                      if (onBack != null)
                        IconButton(
                          key: const Key('summary-back'),
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          color: AzmTokens.surface,
                          onPressed: onBack,
                          icon: const BackButtonIcon(),
                        ),
                      const Spacer(),
                      // DR8 (D-060 Q4): AZM's extra lines behind one button.
                      // 1.8.0's share is not built (no new data flow, DR8).
                      IconButton(
                        key: Key(saved ? 'summary-synced' : 'summary-info'),
                        tooltip: saved
                            ? l10n.summarySyncedBody
                            : l10n.dr8ResultInfo,
                        color: AzmTokens.surface,
                        onPressed: () => _showInfo(
                          context,
                          kcal == null
                              ? l10n.rp3ResultCaloriesNeedWeight
                              : l10n.rp3ResultCaloriesNote,
                        ),
                        icon: Icon(
                          saved
                              ? Icons.cloud_done_outlined
                              : Icons.info_outline,
                        ),
                      ),
                      if (onReminder != null)
                        TextButton.icon(
                          key: const Key('summary-reminder'),
                          style: TextButton.styleFrom(
                            foregroundColor: AzmTokens.surface,
                          ),
                          onPressed: onReminder,
                          icon: const Icon(Icons.alarm),
                          label: Text(l10n.rp3bResultReminder),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(21, top + 70, 21, 24),
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: FractionallySizedBox(
                      widthFactor: 0.6,
                      alignment: AlignmentDirectional.topStart,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              key: titleKey,
                              // DR8 (p107): 24 bold, two lines in 55 %.
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: AzmTokens.surface,
                              ),
                            ),
                          ),
                          if (subtitle != null) ...<Widget>[
                            const SizedBox(height: AzmTokens.spaceMd),
                            Text(
                              subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: AzmTokens.surface,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Stack(
          children: <Widget>[
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _overlap,
              child: ColoredBox(color: AzmTokens.ink),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: AzmCard(
                key: const Key('summary-stats'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AzmTokens.spaceSm,
                  vertical: 21,
                ),
                child: Row(
                  children: <Widget>[
                    stat(
                      l10n.rp3ResultExercises,
                      '$exercises',
                      key: const Key('summary-exercises'),
                    ),
                    divider(),
                    stat(
                      l10n.rp3ResultCalories,
                      kcal == null ? '—' : l10n.rp3ResultCaloriesValue(kcal),
                      key: const Key('summary-calories'),
                      semantics: kcal == null
                          ? l10n.rp3ResultCaloriesNone
                          : l10n.rp3ResultCaloriesSemantics(kcal),
                    ),
                    divider(),
                    stat(
                      l10n.rp3ResultTime,
                      formatTimer(activeSeconds),
                      key: const Key('summary-time'),
                      semantics: l10n.summaryActiveDuration(
                        formatClock(activeSeconds),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// DR8 (D-060 Q4): the calorie note and [infoLines] in a sheet, so the
  /// Weight card shows at first paint as in `p107`.
  Future<void> _showInfo(BuildContext context, String caloriesNote) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return showAzmBottomSheet<void>(
      context: context,
      builder: (context) => AzmBottomSheetScaffold(
        title: l10n.dr8ResultInfo,
        bodyKey: const Key('summary-info-sheet'),
        children: <Widget>[
          ...infoLines,
          Text(
            caloriesNote,
            key: const Key('summary-calories-note'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceLg),
        ],
      ),
    );
  }
}

/// d056–d058's weight card: "Weight", the value on an underline with the
/// KG | LB toggle, a divider, "BMI(kg/m²)" with the pencil (height) and the
/// arrow that opens the six-band scale with the value's bubble and band.
/// A guest's values stay on this phone (RP3); a permanent account with an
/// in-force health notice stores them in its account (BEP1c), and the card
/// says which. Without the notice nothing is stored and a save points to
/// Privacy & your data. The toggle changes how this card shows and takes the weight;
/// the stored value is always kilograms. Google Fit sync is not built (HC1
/// writes workouts only, D-047).
class WeightBmiCard extends ConsumerStatefulWidget {
  const WeightBmiCard({super.key});

  @override
  ConsumerState<WeightBmiCard> createState() => _WeightBmiCardState();
}

class _WeightBmiCardState extends ConsumerState<WeightBmiCard> {
  UnitSystem? _unit;
  bool _scaleOpen = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final metrics = ref.watch(bodyMetricsControllerProvider);
    final UnitSystem unit = _unit ?? ref.watch(unitSystemProvider);
    final weight = metrics.weightKg;
    final weightText = weight == null
        ? l10n.rp3WeightEmpty
        : switch (unit) {
            UnitSystem.metric => l10n.rp3WeightValueKg(
              UnitConversion.formatLoad(weight, unit),
            ),
            UnitSystem.imperial => l10n.rp3WeightValueLb(
              UnitConversion.formatLoad(weight, unit),
            ),
          };
    final bmi = metrics.bmi;
    final storage = bodyMetricsStorageFor(ref.watch(bodyMetricsAccessProvider));
    final inAccount = storage == BodyMetricsStorage.account;

    return AzmCard(
      key: const Key('summary-weight-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(l10n.rp3WeightTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: AzmTokens.spaceMd),
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  button: true,
                  label: '${l10n.rp3WeightEdit}, $weightText',
                  excludeSemantics: true,
                  child: InkWell(
                    key: const Key('summary-weight-field'),
                    onTap: () => _editWeight(context, weight),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: AzmTokens.minTapTarget,
                      ),
                      alignment: AlignmentDirectional.centerStart,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: surfaces.mutedText),
                        ),
                      ),
                      child: Text(
                        weightText,
                        key: const Key('summary-weight-value'),
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: weight == null ? surfaces.mutedText : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 30),
              _UnitToggle(
                unit: unit,
                onChanged: (next) => setState(() => _unit = next),
              ),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          Divider(height: 1, color: surfaces.divider),
          const SizedBox(height: AzmTokens.spaceSm),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.rp3BmiTitle,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (metrics.heightCm != null)
                IconButton(
                  key: const Key('summary-height-edit'),
                  tooltip: l10n.rp3BmiEditHeight,
                  icon: const Icon(Icons.edit_outlined),
                  color: surfaces.mutedText,
                  onPressed: () =>
                      _editHeight(context, weight, metrics.heightCm),
                ),
              IconButton(
                key: const Key('summary-bmi-toggle'),
                tooltip: _scaleOpen
                    ? l10n.rp3BmiHideScale
                    : l10n.rp3BmiShowScale,
                icon: Icon(
                  _scaleOpen
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                ),
                color: surfaces.mutedText,
                onPressed: () => setState(() => _scaleOpen = !_scaleOpen),
              ),
            ],
          ),
          if (_scaleOpen) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            if (metrics.heightCm == null)
              // p111: "Tap here to enter your height", a 346 × 53 dp grey
              // stadium.
              FilledButton(
                key: const Key('summary-height-enter'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(53),
                  backgroundColor: surfaces.surfaceMuted,
                  foregroundColor: theme.colorScheme.onSurface,
                  shape: StadiumBorder(
                    side: BorderSide(color: surfaces.divider),
                  ),
                  textStyle: theme.textTheme.bodyLarge,
                ),
                onPressed: () => _editHeight(context, weight, null),
                child: Text(
                  l10n.rp3bBmiEnterHeight,
                  textAlign: TextAlign.center,
                ),
              )
            else if (bmi == null)
              Text(
                l10n.rp3BmiNeedWeight,
                key: const Key('summary-bmi-empty'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: surfaces.mutedText,
                ),
              )
            else
              BmiScale(bmi: bmi),
          ],
          const SizedBox(height: AzmTokens.spaceMd),
          Row(
            children: <Widget>[
              Icon(
                inAccount ? Icons.cloud_outlined : Icons.smartphone,
                size: 16,
                color: surfaces.mutedText,
              ),
              const SizedBox(width: AzmTokens.spaceXs),
              Expanded(
                child: Text(
                  // BOD1a-F01: while the health notice is withdrawn nothing
                  // is kept, and the sheets say so too.
                  switch (storage) {
                    BodyMetricsStorage.account =>
                      l10n.bep1cWeightPrivacyAccount,
                    BodyMetricsStorage.device => l10n.rp3WeightPrivacy,
                    BodyMetricsStorage.none ||
                    BodyMetricsStorage.unknown => l10n.pf5BodyNotRecordingNote,
                  },
                  key: const Key('summary-weight-privacy'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.mutedText,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// PF2 (1.8.0 `p108`), BOD1a-F01: the weight opens the Report's ruler
  /// sheet over the whole app (75.0 kg without a weight), saving through
  /// the same storage gate; the card follows the saved value.
  Future<void> _editWeight(BuildContext context, double? currentKg) async {
    await showWeightLogSheet(
      context,
      today: ref.read(workoutClockProvider).now(),
      initialKg: currentKg,
    );
  }

  /// PF2 (`p109`): the height opens the BMI sheet with both rulers.
  Future<void> _editHeight(
    BuildContext context,
    double? currentKg,
    double? currentCm,
  ) async {
    await showBmiSheet(
      context,
      today: ref.read(workoutClockProvider).now(),
      initialKg: currentKg,
      initialCm: currentCm,
    );
  }
}

/// The KG | LB toggle (d056): two 49 × 32 dp halves in a 1 dp blue frame,
/// the selected half solid blue with a white label. Each half's tap target
/// is 48 dp tall around its drawn 32 dp (androidTapTargetGuideline).
class _UnitToggle extends StatelessWidget {
  const _UnitToggle({required this.unit, required this.onChanged});

  final UnitSystem unit;
  final ValueChanged<UnitSystem> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final accent = context.azmSurfaces.accent;
    const radius = Radius.circular(AzmTokens.spaceXs);
    Widget half(UnitSystem value, String label, {required bool first}) {
      final selected = unit == value;
      final start = first;
      return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        button: true,
        child: InkWell(
          key: Key('summary-unit-${value.name}'),
          onTap: () => onChanged(value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AzmTokens.minTapTarget,
              minHeight: AzmTokens.minTapTarget,
            ),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(minWidth: 49, minHeight: 32),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: AzmTokens.spaceSm,
                ),
                decoration: BoxDecoration(
                  color: selected ? accent : null,
                  border: Border.all(color: accent),
                  borderRadius: BorderRadiusDirectional.horizontal(
                    start: start ? radius : Radius.zero,
                    end: start ? Radius.zero : radius,
                  ).resolve(Directionality.of(context)),
                ),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: selected ? AzmTokens.surface : accent),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        half(UnitSystem.metric, l10n.rp3UnitKg, first: true),
        half(UnitSystem.imperial, l10n.rp3UnitLb, first: false),
      ],
    );
  }
}

/// d057's BMI scale: the value's grey bubble over the six coloured bands
/// (`AzmTokens.bmiScale`, BR-10 cut points), the tick values under them,
/// then the band's colour dot and name. CAL1 (REA4 C29): the bands, ticks
/// and marker come from [BmiScaleGeometry], the Report's geometry, so a
/// value sits at the same place on both; like the Report's it reads left
/// to right in both directions (a number line, RP4-D06).
class BmiScale extends StatelessWidget {
  const BmiScale({required this.bmi, super.key});

  final double bmi;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final band = BmiBand.of(bmi);
    final value = bmi.toStringAsFixed(1);
    final label = bmiBandLabel(l10n, band);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.azmSurfaces.mutedText,
    );
    return Semantics(
      container: true,
      label: l10n.rp3BmiValueSemantics(value, label),
      excludeSemantics: true,
      child: Column(
        key: const Key('summary-bmi-scale'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery.withClampedTextScaling(
              // The ticks sit under fixed band edges.
              maxScaleFactor: 1.3,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const bubbleWidth = 44.0;
                  const tickWidth = 32.0;
                  final width = constraints.maxWidth;
                  final geometry = BmiScaleGeometry(width: width, gap: 3);
                  final starts = geometry.starts;
                  final bands = geometry.bandWidths;
                  final x = (geometry.markerX(bmi) - bubbleWidth / 2).clamp(
                    0.0,
                    width - bubbleWidth,
                  );
                  return SizedBox(
                    height: 24 + AzmTokens.spaceXs + 9 + AzmTokens.spaceXs + 20,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Positioned(
                          left: x,
                          top: 0,
                          width: bubbleWidth,
                          height: 22,
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AzmTokens.textSecondary,
                              borderRadius: BorderRadius.circular(
                                AzmTokens.controlRadius,
                              ),
                            ),
                            child: Text(
                              value,
                              key: const Key('summary-bmi-value'),
                              textScaler: TextScaler.noScaling,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AzmTokens.surface,
                              ),
                            ),
                          ),
                        ),
                        for (final (index, color) in AzmTokens.bmiScale.indexed)
                          Positioned(
                            left: starts[index],
                            top: 24 + AzmTokens.spaceXs,
                            width: bands[index],
                            height: 9,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                        for (final (index, tick) in BmiBand.ticks.indexed)
                          Positioned(
                            left:
                                (index == 1
                                        ? geometry.tickX(index) + 2
                                        : geometry.tickX(index) - tickWidth / 2)
                                    .clamp(0.0, width - tickWidth),
                            top: 24 + AzmTokens.spaceXs + 9 + AzmTokens.spaceXs,
                            width: tickWidth,
                            child: Text(
                              formatNumber(tick),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              textAlign: index <= 1
                                  ? TextAlign.left
                                  : index == BmiBand.ticks.length - 1
                                  ? TextAlign.right
                                  : TextAlign.center,
                              style: muted,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          Row(
            children: <Widget>[
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: AzmTokens.bmiScale[band.index],
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AzmTokens.spaceSm),
              Expanded(
                child: Text(
                  label,
                  key: const Key('summary-bmi-band'),
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String bmiBandLabel(AppL10n l10n, BmiBand band) => switch (band) {
  BmiBand.severelyUnderweight => l10n.rp3BmiSeverelyUnderweight,
  BmiBand.underweight => l10n.rp3BmiUnderweight,
  BmiBand.healthy => l10n.rp3BmiHealthy,
  BmiBand.overweight => l10n.rp3BmiOverweight,
  BmiBand.obese => l10n.rp3BmiObese,
  BmiBand.severelyObese => l10n.rp3BmiSeverelyObese,
};
