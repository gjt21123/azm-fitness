import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/unit_system.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/metrics.dart';
import '../../../core/models/workout.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_day_chip.dart';
import '../../../core/ui/azm_pill.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../../core/ui/azm_tab_page_header.dart';
import '../../programs/application/plan_adjustment.dart';
import '../../programs/application/program_controller.dart';
import '../../programs/presentation/program_dates.dart';
import '../../reminders/application/first_weekday.dart';
import '../../workout/domain/body_metrics.dart' show BmiBand, bmiOf;
import '../../workout/domain/calorie_estimate.dart';
import '../../workout/presentation/adjusted_plan_label.dart';
import '../../workout/presentation/workout_labels.dart';
import '../application/body_metrics.dart';
import '../application/progress_controller.dart';
import '../application/report_math.dart';
import 'body_metric_sheets.dart';
import 'report_widgets.dart';

/// The reference's empty value (p114/p115): two dashes, read as "no value".
const String _noValue = '--';

/// The cards' 16 dp inset from the screen edge (d063: card x 16..395 dp).
const EdgeInsets _cardMargin = EdgeInsets.symmetric(
  horizontal: AzmTokens.spaceMd,
);

/// UI-14: the Report tab, rebuilt to d063/d064 (RP4, D-043, F18). Top to
/// bottom: the "REPORT" title; the totals card (workouts, estimated
/// calories, minutes); "History" with "All records" over the week strip and
/// the current and best streak; "Weight" with "Log" over the current,
/// heaviest and lightest weights and the chart; "BMI" with "Edit" over the
/// figure, its WHO class, the scale and the height. AZM's programme progress
/// follows (no reference slot, kept). PF5 (D-056 PAR1-Q10): the weight and
/// BMI cards show for everyone, with the reference's "--" empty states.
/// BOD1a (RFC-0007 A1 §2): "Log" and "Edit" open the sheets for everyone; a
/// guest's values are kept on this phone and shown here, an account's in
/// `body_measurements` under the health notice (BEP1c, RFC-0007 §C.1,
/// unchanged), and while the notice is withdrawn the sheets explain that
/// nothing is kept ([bodyMetricsWriterProvider] is the one storage gate).
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final totals = ref.watch(metricsTotalsProvider);
    final programProgress = ref.watch(metricsProgramProgressProvider);
    final streak = ref.watch(currentStreakProvider);
    final history = ref.watch(sessionHistoryProvider);
    final storage = bodyMetricsStorageFor(ref.watch(bodyMetricsAccessProvider));
    final body = ref.watch(reportBodyMetricsProvider);

    Future<void> retry() async {
      ref.invalidate(metricsTotalsProvider);
      ref.invalidate(metricsProgramProgressProvider);
      ref.invalidate(currentStreakProvider);
      ref.invalidate(sessionHistoryProvider);
      ref.invalidate(bodyMetricsProvider);
    }

    // The reads are independent calls; a fault in any one of them is
    // reported the same way (`_ErrorState`, offline-aware) rather than
    // letting the screen render half its cards on a partial failure.
    final AsyncValue<Object?> firstError = totals.hasError
        ? totals
        : streak.hasError
        ? streak
        : programProgress.hasError
        ? programProgress
        : history.hasError
        ? history
        : body.hasError
        ? body
        : const AsyncData<Object?>(null);

    final Widget content;
    if (firstError.hasError) {
      content = _ErrorState(error: firstError.error, onRetry: retry);
    } else if (totals.isLoading ||
        programProgress.isLoading ||
        streak.isLoading ||
        history.isLoading ||
        body.isLoading) {
      content = const SingleChildScrollView(child: AzmSkeleton());
    } else {
      content = RefreshIndicator(
        onRefresh: retry,
        child: _ReportContent(
          totals: totals.requireValue,
          programProgress: programProgress.requireValue,
          streak: streak.requireValue,
          sessions: history.requireValue,
          body: body.requireValue,
          storage: storage,
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            AzmTabPageHeader(title: l10n.rp4ReportTitle),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}

class _ReportContent extends ConsumerWidget {
  const _ReportContent({
    required this.totals,
    required this.programProgress,
    required this.streak,
    required this.sessions,
    required this.body,
    required this.storage,
  });

  final MetricsTotals totals;
  final List<MetricsProgramProgress> programProgress;
  final CurrentStreak streak;
  final List<WorkoutSessionSummary> sessions;

  /// The caller's values, wherever they are kept; empty while nothing is
  /// (BOD1a, [reportBodyMetricsProvider]).
  final BodyMetrics body;

  /// Where a value entered now would be kept: the note under the weight
  /// card says so for a guest and while the notice is withdrawn.
  final BodyMetricsStorage storage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final metrics = body;
    void openHistory() =>
        context.go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    return ListView(
      key: const Key('progress-content'),
      padding: const EdgeInsets.only(top: 8, bottom: AzmTokens.spaceLg),
      children: <Widget>[
        _TotalsCard(totals: totals, weightKg: metrics.latestKg),
        // BOD1a: at 200 % the label wraps within half the list's width
        // instead of pushing the header past the screen edge.
        LayoutBuilder(
          builder: (context, constraints) => AzmSectionHeader(
            title: l10n.screenHistory,
            trailing: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
              child: TextButton(
                key: const Key('report-all-records'),
                onPressed: openHistory,
                child: Text(
                  l10n.rp4AllRecords,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: context.azmSurfaces.accent),
                ),
              ),
            ),
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 8, 8),
          ),
        ),
        _HistoryCard(
          streak: streak,
          sessions: sessions,
          onOpenHistory: openHistory,
        ),
        AzmSectionHeader(
          title: l10n.rp4WeightTitle,
          trailing: AzmSmallPillButton(
            key: const Key('report-weight-log'),
            label: l10n.rp4WeightLog,
            onPressed: () => showWeightLogSheet(
              context,
              today: ref.read(nowProvider),
              initialKg: metrics.latestKg,
            ),
          ),
        ),
        _WeightCard(metrics: metrics),
        if (storage == BodyMetricsStorage.device ||
            storage == BodyMetricsStorage.none)
          _StorageNote(storage: storage),
        AzmSectionHeader(
          title: l10n.rp4BmiTitle,
          trailing: AzmSmallPillButton(
            key: const Key('report-bmi-edit'),
            label: l10n.rp4BmiEdit,
            onPressed: () =>
                showHeightSheet(context, initialCm: metrics.heightCm),
          ),
        ),
        _BmiCard(
          metrics: metrics,
          onEditHeight: () =>
              showHeightSheet(context, initialCm: metrics.heightCm),
        ),
        AzmSectionHeader(title: l10n.progressProgramsTitle),
        Padding(
          padding: _cardMargin,
          child: _ProgramProgressSection(rows: programProgress),
        ),
      ],
    );
  }
}

/// The totals card (d063 `current_layout`/`max_layout`): three equal
/// columns, each a 24 dp glyph with its blue dot, the figure (30, bold)
/// and its label (15, secondary). Calories are the RFC-0006 §B.4 estimate
/// over the lifetime active time, shown only with a logged weight. PF5
/// (p114): a caller with nothing logged yet reads three zeros, as in the
/// reference; DEF-10's sentence and "Start a workout" card is retired.
class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.totals, required this.weightKg});

  final MetricsTotals totals;
  final double? weightKg;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final minutes = totals.activeDurationSeconds ~/ 60;
    // No active time burns nothing, whether or not a weight is logged.
    final kcal = totals.activeDurationSeconds == 0
        ? 0
        : CalorieEstimate.activeKcal(
            weightKg: weightKg,
            activeSeconds: totals.activeDurationSeconds,
          );
    return AzmCard(
      key: const Key('progress-totals-section'),
      margin: _cardMargin,
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: <Widget>[
          _TotalColumn(
            icon: Icons.military_tech_outlined,
            value: '${totals.sessionsCompleted}',
            label: l10n.rp4TotalsWorkouts(totals.sessionsCompleted),
          ),
          _TotalColumn(
            icon: Icons.local_fire_department_outlined,
            value: kcal == null ? '-' : '$kcal',
            label: l10n.rp4TotalsKcal,
            semanticsLabel: kcal == null ? l10n.rp4TotalsKcalNone : null,
          ),
          _TotalColumn(
            icon: Icons.schedule,
            value: '$minutes',
            label: l10n.rp4TotalsMinutes(minutes),
          ),
        ],
      ),
    );
  }
}

class _TotalColumn extends StatelessWidget {
  const _TotalColumn({
    required this.icon,
    required this.value,
    required this.label,
    this.semanticsLabel,
  });

  final IconData icon;
  final String value;
  final String label;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final column = Column(
      children: <Widget>[
        // The reference's glyphs carry a small blue disc behind their
        // lower end (d063).
        SizedBox(
          width: 30,
          height: 30,
          child: Stack(
            children: <Widget>[
              const PositionedDirectional(
                end: 0,
                bottom: 0,
                child: CircleAvatar(
                  radius: 7,
                  backgroundColor: AzmTokens.primaryTint,
                ),
              ),
              Icon(icon, size: 26, color: text.bodyLarge?.color),
            ],
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: text.displaySmall?.copyWith(fontSize: AzmTokens.textSizeH1),
          ),
        ),
        // A third of the card: a long label at 200 % shrinks to its
        // column rather than breaking inside a word.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
        ),
      ],
    );
    return Expanded(
      child: semanticsLabel == null
          ? MergeSemantics(child: column)
          : Semantics(
              label: semanticsLabel,
              excludeSemantics: true,
              child: column,
            ),
    );
  }
}

/// The history card (d063 `calendarLayout`, 1.8.0 p114): the week strip, a
/// rule, then "Day streak" over the flame and the count, and "Personal best"
/// over the days at the end. The best streak is the server's
/// `metrics_best_streak()` (BEP1c, replacing RP4-D03's local figure); while
/// it loads or fails the current streak stands in, never a shorter number.
class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({
    required this.streak,
    required this.sessions,
    required this.onOpenHistory,
  });

  final CurrentStreak streak;
  final List<WorkoutSessionSummary> sessions;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final days = completedDays(sessions);
    final current = streak.streakDays;
    final server = ref.watch(bestStreakProvider).valueOrNull?.bestStreakDays;
    final best = server != null && server > current ? server : current;
    return AzmCard(
      key: const Key('progress-streak-card'),
      margin: _cardMargin,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      child: Column(
        children: <Widget>[
          ReportWeekStrip(
            today: ref.watch(nowProvider),
            firstWeekday: ref.watch(userFirstWeekdayProvider),
            doneDays: days,
            onOpen: onOpenHistory,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Divider(height: 1),
          ),
          MergeSemantics(
            child: Semantics(
              label: l10n.rp4StreakSemantics(current, best),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                // p114: "Day streak" over the flame and the count at the
                // start, "Personal best" over the days at the end; each
                // half wraps its own text when it is large (200 %).
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            l10n.rp4DayStreak(current),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: context.azmSurfaces.mutedText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: <Widget>[
                              const Icon(
                                Icons.local_fire_department,
                                color: AzmTokens.warning,
                                size: 21,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$current',
                                key: const Key('report-streak-current'),
                                style: theme.textTheme.titleLarge,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Text(
                            l10n.rp4PersonalBest,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: context.azmSurfaces.mutedText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.rp4BestDays(best),
                            key: const Key('report-streak-best'),
                            textAlign: TextAlign.end,
                            style: theme.textTheme.titleLarge,
                          ),
                        ],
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

/// The weight card (d063 `ly_weight_chart`): "Current" over the latest
/// weight (30 bold with its unit), "Heaviest"/"Lightest" at the end, the
/// chart under them. PF5 (p114/p115): with no weight, "--" in all three
/// places over the chart's empty grid.
class _WeightCard extends ConsumerWidget {
  const _WeightCard({required this.metrics});

  final BodyMetrics metrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final unit = ref.watch(unitSystemProvider);
    final unitLabel = weightUnitLabel(l10n, unit);
    final latest = metrics.latestKg;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: context.azmSurfaces.mutedText,
    );
    String shown(double? kg) =>
        kg == null ? _noValue : formatWeightNumber(kg, unit);
    return AzmCard(
      key: const Key('report-weight-card'),
      margin: _cardMargin,
      padding: const EdgeInsets.fromLTRB(21, 20, 21, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Heaviest/lightest move under the current weight when the
          // text is too large for one line (200 %).
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 8,
            children: <Widget>[
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(l10n.rp4WeightCurrent, style: muted),
                    // The figure in Outfit, the unit in the
                    // locale's face: "كجم" has no Outfit glyphs.
                    Semantics(
                      label: latest == null ? l10n.bod1aNoValue : null,
                      excludeSemantics: latest == null,
                      child: Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: shown(latest),
                              style: theme.textTheme.displaySmall?.copyWith(
                                fontSize: AzmTokens.textSizeH1,
                              ),
                            ),
                            if (latest != null)
                              TextSpan(
                                text: ' $unitLabel',
                                style: theme.textTheme.headlineMedium,
                              ),
                          ],
                        ),
                        key: const Key('report-weight-current'),
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  _ExtremeRow(
                    label: l10n.rp4WeightHeaviest,
                    value: shown(metrics.heaviestKg),
                  ),
                  _ExtremeRow(
                    label: l10n.rp4WeightLightest,
                    value: shown(metrics.lightestKg),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          WeightChart(
            entries: metrics.weights,
            today: ref.watch(nowProvider),
            unitSystem: unit,
          ),
        ],
      ),
    );
  }
}

class _ExtremeRow extends StatelessWidget {
  const _ExtremeRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: text.bodyMedium?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
          const SizedBox(width: 12),
          // "--" reads as "no value" (PF5).
          Text(
            value,
            semanticsLabel: value == _noValue
                ? AppL10n.of(context).bod1aNoValue
                : null,
            style: text.titleSmall,
          ),
        ],
      ),
    );
  }
}

/// The BMI card (d064): the figure (30 bold), the class with its colour
/// dot (17 dp) at the end, the scale, a rule, then the height row that
/// opens the height sheet. PF5 (p115): with no BMI, "--" over the whole
/// scale without its pointer. BOD1a (RFC-0007 A1 §3): with no height the
/// row reads "--" too.
class _BmiCard extends ConsumerWidget {
  const _BmiCard({required this.metrics, required this.onEditHeight});

  final BodyMetrics metrics;

  /// The height row's tap: the height sheet (BOD1a).
  final VoidCallback onEditHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final unit = ref.watch(unitSystemProvider);
    final bmi = bmiOf(weightKg: metrics.latestKg, heightCm: metrics.heightCm);
    final height = metrics.heightCm;
    final heightText = height == null
        ? _noValue
        : formatHeight(l10n, height, unit);
    return AzmCard(
      key: const Key('report-bmi-card'),
      margin: _cardMargin,
      padding: const EdgeInsets.fromLTRB(21, 20, 21, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (bmi == null) ...<Widget>[
            Text(
              _noValue,
              key: const Key('report-bmi-value'),
              semanticsLabel: l10n.bod1aBmiNone,
              style: theme.textTheme.displaySmall?.copyWith(
                fontSize: AzmTokens.textSizeH1,
              ),
            ),
            const SizedBox(height: 8),
            const BmiScale(bmi: null),
            const SizedBox(height: 8),
          ] else ...<Widget>[
            Semantics(
              label: l10n.rp4BmiSemantics(
                bmi.toStringAsFixed(1),
                bmiClassLabel(l10n, BmiBand.of(bmi)),
              ),
              excludeSemantics: true,
              // The class moves under the figure when the text is too
              // large for one line (200 %).
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: <Widget>[
                  Text(
                    bmi.toStringAsFixed(1),
                    key: const Key('report-bmi-value'),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontSize: AzmTokens.textSizeH1,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AzmTokens.bmiScale[BmiBand.of(bmi).index],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        bmiClassLabel(l10n, BmiBand.of(bmi)),
                        key: const Key('report-bmi-class'),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            BmiScale(bmi: bmi),
            const SizedBox(height: 8),
          ],
          const Divider(height: 1),
          Semantics(
            button: true,
            label: l10n.rp4HeightEdit(
              height == null ? l10n.bod1aNoValue : heightText,
            ),
            excludeSemantics: true,
            onTap: onEditHeight,
            child: InkWell(
              key: const Key('report-height-row'),
              onTap: onEditHeight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 49),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.rp4Height,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: context.azmSurfaces.mutedText,
                        ),
                      ),
                    ),
                    Text(heightText, style: theme.textTheme.titleLarge),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.edit,
                      size: 16,
                      color: context.azmSurfaces.tertiaryText,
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

/// One muted line under the weight card saying where values are kept when
/// that is not the account (PF5, Q10; BOD1a): on this phone only for a
/// guest, nowhere while the health notice is withdrawn. AZM's own line; the
/// reference has none.
class _StorageNote extends StatelessWidget {
  const _StorageNote({required this.storage});

  final BodyMetricsStorage storage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 0),
      child: Text(
        storage == BodyMetricsStorage.device
            ? l10n.bod1aBodyDeviceNote
            : l10n.pf5BodyNotRecordingNote,
        key: const Key('report-body-not-stored'),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: context.azmSurfaces.mutedText),
      ),
    );
  }
}

/// `metrics_program_progress`: one row per enrollment ever held. The active
/// enrollment's real title comes from `activeEnrollmentProvider` (already
/// fetched for Home/the schedule); a past enrollment's title is looked up in
/// `publishedProgramsProvider` (already fetched for the catalog) by id, and
/// falls back to a generic label when neither resolves — a program retired
/// after the caller left it has no other title source in this session's
/// allowed paths.
class _ProgramProgressSection extends ConsumerWidget {
  const _ProgramProgressSection({required this.rows});

  final List<MetricsProgramProgress> rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    if (rows.isEmpty) {
      return AzmStateView(
        icon: Icons.flag_outlined,
        title: l10n.stateEmpty,
        message: l10n.progressNoProgramsBody,
      );
    }

    final active = ref.watch(activeEnrollmentProvider).valueOrNull;
    final published =
        ref.watch(publishedProgramsProvider).valueOrNull ??
        const <ProgramReleaseView>[];

    String titleFor(MetricsProgramProgress row) {
      if (active != null && active.id == row.enrollmentId) {
        final translation = active.release.translations.isEmpty
            ? null
            : active.release.translations.first;
        if (translation != null) return translation.title;
      }
      for (final release in published) {
        if (release.id == row.programReleaseId) {
          final translation = release.translations.isEmpty
              ? null
              : release.translations.first;
          if (translation != null) return translation.title;
        }
      }
      return l10n.progressUnnamedProgram;
    }

    return Column(
      key: const Key('progress-program-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final row in rows) ...<Widget>[
          _ProgramProgressCard(row: row, title: titleFor(row)),
          const SizedBox(height: AzmTokens.spaceSm),
        ],
      ],
    );
  }
}

class _ProgramProgressCard extends StatelessWidget {
  const _ProgramProgressCard({required this.row, required this.title});

  final MetricsProgramProgress row;
  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final statusLabel = switch (row.enrollmentStatus) {
      EnrollmentStatus.active => l10n.progressProgramStatusActive,
      EnrollmentStatus.completed => l10n.progressProgramStatusCompleted,
      EnrollmentStatus.abandoned => l10n.progressProgramStatusAbandoned,
    };
    return AzmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                statusLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: row.enrollmentStatus == EnrollmentStatus.active
                      ? context.azmSurfaces.accent
                      : context.azmSurfaces.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
            child: LinearProgressIndicator(
              value: row.fraction.clamp(0, 1),
              minHeight: 8,
              backgroundColor: context.azmSurfaces.track,
              valueColor: AlwaysStoppedAnimation<Color>(
                context.azmSurfaces.accent,
              ),
            ),
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(
            l10n.progressProgramDaysCounter(
              row.completedDays,
              row.programTotalDays,
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.azmSurfaces.mutedText),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object? error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error! as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    return Center(
      child: SingleChildScrollView(
        child: AzmStateView(
          icon: failure.kind == AzmErrorKind.network
              ? Icons.cloud_off_outlined
              : Icons.error_outline,
          tone: AzmStateTone.danger,
          title: failure.kind == AzmErrorKind.network
              ? l10n.stateOffline
              : l10n.error_kind_unknown,
          message: failure.localizedMessage(l10n),
          primaryActionLabel: l10n.actionRetry,
          onPrimaryAction: onRetry,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// UI-13: session history, rebuilt to 1.8.0 p072/p073/p112 (RP4b; RP4 followed
// d060/d062): on the grey page, a white card with the month calendar and its
// previous/next arrows, then "Weekly summary" over a white card: one header
// per week (range, completed workouts, their summed time) over that week's
// sessions (date and time, title, time), and the bottom "Done" pill after a
// workout only (DR3: p112, not p072; a pushed page with no bottom bar). A row
// opens its workout's preview, which offers "Continue · x% done" while that
// workout is still running on this device (p074; RP4b-D01: 1.8.0 has no
// session detail page). The read is the whole history
// (`sessionHistoryProvider`, S18), so a programme the caller left keeps its
// sessions, each labelled from its own embedded programme day.
// ---------------------------------------------------------------------------

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, this.showDone = false});

  /// DR3: the Done pill under the list, shown when the workout result's
  /// "Next" opened History (p112); reached from a chip, Discover or the
  /// Report (p072) the page has its back arrow only.
  final bool showDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final historyAsync = ref.watch(sessionHistoryProvider);
    // Best-effort only: it decides which empty copy to show, never whether
    // the history renders. A caller with no active enrollment can still have
    // a full history.
    final hasEnrollment =
        ref.watch(activeEnrollmentProvider).valueOrNull != null;

    Widget body;
    if (historyAsync.hasError) {
      body = _ErrorState(
        error: historyAsync.error,
        onRetry: () async => ref.invalidate(sessionHistoryProvider),
      );
    } else if (historyAsync.isLoading) {
      body = const SingleChildScrollView(child: AzmSkeleton());
    } else {
      body = _HistoryShell(
        sessions: historyAsync.requireValue,
        hasEnrollment: hasEnrollment,
      );
    }

    // p112: the grey page (the theme's scaffold) under white cards.
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.azmSurfaces.card,
        title: Text(l10n.screenHistory),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(child: body),
            if (showDone)
              Padding(
                padding: const EdgeInsets.fromLTRB(21, 8, 21, 12),
                child: AzmPrimaryButton(
                  key: const Key('history-done'),
                  label: l10n.actionDone,
                  onPressed: () {
                    final router = GoRouter.of(context);
                    if (router.canPop()) {
                      router.pop();
                    } else {
                      router.go(AzmRoutes.progressPath);
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The calendar plus the weekly summary, either empty (nothing trained
/// yet) or populated with every enrollment's and every free session.
class _HistoryShell extends ConsumerStatefulWidget {
  const _HistoryShell({required this.sessions, required this.hasEnrollment});

  final List<WorkoutSessionSummary> sessions;
  final bool hasEnrollment;

  @override
  ConsumerState<_HistoryShell> createState() => _HistoryShellState();
}

class _HistoryShellState extends ConsumerState<_HistoryShell> {
  /// Months back from the current one (0 = this month).
  int _monthsBack = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final today = ref.watch(nowProvider);
    final titles = _programTitles(ref);
    // RFC-0004 §D.3 (FB2b): the level each session was snapshotted at.
    final levels =
        ref.watch(sessionAdjustmentLevelsProvider).valueOrNull ??
        const <String, int>{};
    // RFC-0007 Q-5 (BEP1c): the weight in force on each session's day.
    final weights = ref.watch(calorieWeightsProvider);
    // PF5 (Q12): the onboarding's first day, not the locale's.
    final firstWeekday = ref.watch(userFirstWeekdayProvider);
    final month = DateTime(today.year, today.month - _monthsBack);
    final weeks = weeklySummaries(widget.sessions, firstWeekday: firstWeekday);

    final surfaces = context.azmSurfaces;
    return ListView(
      key: const Key('history-shell'),
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceMd),
      children: <Widget>[
        // p112: the calendar card runs edge to edge, rounded at its foot.
        DecoratedBox(
          decoration: BoxDecoration(
            color: surfaces.card,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(AzmTokens.radiusBanner),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _HistoryCalendar(
              month: month,
              today: today,
              firstWeekday: firstWeekday,
              markedDates: completedDays(widget.sessions),
              onPrevious: () => setState(() => _monthsBack++),
              onNext: _monthsBack == 0
                  ? null
                  : () => setState(() => _monthsBack--),
            ),
          ),
        ),
        if (widget.sessions.isEmpty)
          AzmStateView(
            icon: Icons.history,
            title: l10n.stateEmpty,
            message: widget.hasEnrollment
                ? l10n.historyEmptyBody
                : l10n.historyNoEnrollmentBody,
          )
        else ...<Widget>[
          AzmSectionHeader(
            title: l10n.rp4WeeklySummary,
            padding: const EdgeInsetsDirectional.fromSTEB(19, 21, 16, 13),
          ),
          // The weeks on one white card, rounded at its head.
          DecoratedBox(
            decoration: BoxDecoration(
              color: surfaces.card,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AzmTokens.radiusBanner),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final week in weeks) ...<Widget>[
                  _WeekHeader(week: week, kcal: _weekKcal(week, weights)),
                  for (final session in week.sessions) ...<Widget>[
                    const Divider(height: 1),
                    _HistorySessionRow(
                      session: session,
                      day: session.day,
                      programTitle: titles[session.enrollmentId],
                      adjustmentLevel: levels[session.id] ?? 0,
                      kcal: _sessionKcal(session, weights),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// `enrollment_id` -> the program's own title, resolved entirely from two
  /// reads the app already makes: `metrics_program_progress` maps every
  /// enrollment the caller has ever had to its pinned release, and the
  /// published catalog carries that release's localized title. Best-effort —
  /// a release that is no longer published resolves to null and the row
  /// simply shows its date, as it did before this session.
  Map<String, String> _programTitles(WidgetRef ref) {
    final progress = ref.watch(metricsProgramProgressProvider).valueOrNull;
    final programs = ref.watch(publishedProgramsProvider).valueOrNull;
    if (progress == null || programs == null) return const <String, String>{};
    final byRelease = <String, String>{
      for (final release in programs)
        if (release.translations.isNotEmpty)
          release.id: release.translations.first.title,
    };
    return <String, String>{
      for (final row in progress)
        if (byRelease[row.programReleaseId] != null)
          row.enrollmentId: byRelease[row.programReleaseId]!,
    };
  }
}

/// PF2 (p072, p112): the week's calorie total, the sum of its counted
/// sessions' estimates (RFC-0006 §B.4); null when none has one, so no
/// number is made up without a weight.
int? _weekKcal(WeeklySummary week, BodyMetrics weights) {
  int? total;
  for (final session in week.sessions) {
    if (!countsAsTrained(session)) continue;
    final kcal = _sessionKcal(session, weights);
    if (kcal != null) total = (total ?? 0) + kcal;
  }
  return total;
}

/// A week's header (d060 `clRoot`, 68 dp): the range (17 bold) over the
/// completed count (14, secondary); at the end the summed time with, under
/// it (DR3, p072/p112), the week's calorie estimate when one exists.
class _WeekHeader extends StatelessWidget {
  const _WeekHeader({required this.week, this.kcal});

  final WeeklySummary week;
  final int? kcal;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final activeTime = formatClock(week.elapsed.inSeconds);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.azmSurfaces.mutedText,
    );
    return MergeSemantics(
      child: Padding(
        key: Key(
          'history-week-${week.start.year}-${week.start.month}-${week.start.day}',
        ),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.rp4WeekRange(
                      formatShortDate(context, week.start),
                      formatShortDate(context, week.end),
                    ),
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(l10n.rp4WeekWorkouts(week.completedCount), style: muted),
                ],
              ),
            ),
            // DR3 (p072/p112): the time, then the week's kcal under it.
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                _WeekFigure(
                  icon: Icons.schedule,
                  text: activeTime,
                  semanticsLabel: l10n.summaryActiveDuration(activeTime),
                  style: muted,
                ),
                if (kcal case final int total)
                  _WeekFigure(
                    textKey: const Key('history-week-kcal'),
                    icon: Icons.local_fire_department_outlined,
                    iconColor: AzmTokens.warning,
                    text: l10n.bep1cHistoryKcal(total),
                    style: muted,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One figure at a week header's end: its accent glyph, then the value.
class _WeekFigure extends StatelessWidget {
  const _WeekFigure({
    required this.icon,
    required this.text,
    required this.style,
    this.textKey,
    this.semanticsLabel,
    this.iconColor,
  });

  final IconData icon;
  final String text;
  final TextStyle? style;
  final Key? textKey;
  final String? semanticsLabel;

  /// The glyph's colour; the accent by default.
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          icon,
          size: AzmTokens.spaceMd,
          color: iconColor ?? context.azmSurfaces.accent,
        ),
        const SizedBox(width: AzmTokens.spaceXs),
        Text(text, key: textKey, style: style, semanticsLabel: semanticsLabel),
      ],
    );
  }
}

String _sessionHeading(
  BuildContext context,
  AppL10n l10n,
  WorkoutSessionSummary session,
  ProgramDayView? day,
) {
  // RFC-0008 §B.3: a custom row is labelled by the name it was run under
  // (user content, kept after the definition is deleted). Checked first: it
  // has no programme day either, so `isFree` is true for it too.
  if (session.isCustom) return session.customTitle!;
  // RFC-0003 §2.5: a free row has no programme day; it is labelled by its
  // workout's title and a "Free workout" chip.
  if (session.isFree) {
    return session.workoutRelease?.titleFor(
          Localizations.localeOf(context).languageCode,
        ) ??
        l10n.freeWorkoutHistoryChip;
  }
  if (day == null) return _sessionDate(context, session);
  return scheduleDayLabel(l10n, day);
}

/// DEF-18: the server's own `finished_local_date` (profile time zone) when
/// the session ended, else its start, as a readable local date.
String _sessionDate(BuildContext context, WorkoutSessionSummary session) {
  final finished = session.finishedLocalDate;
  return finished != null
      ? formatLongIsoDate(context, finished)
      : formatLongDate(context, session.startedAt);
}

String _statusLabel(AppL10n l10n, WorkoutSessionStatus status) =>
    switch (status) {
      WorkoutSessionStatus.completed => l10n.historySessionStatusCompleted,
      WorkoutSessionStatus.abandoned => l10n.historySessionStatusAbandoned,
      WorkoutSessionStatus.partial => l10n.prg1HistoryStatusPartial,
      WorkoutSessionStatus.active => l10n.historySessionStatusActive,
      WorkoutSessionStatus.unknown => l10n.historySessionStatusActive,
    };

/// One session (p112, 114 dp): the 66 dp image well, 19 dp, then the start
/// date and time (14, secondary), the title (17 bold) and the time with its
/// glyph; the status when the session did not complete. Opens the workout's
/// preview (p074): the free workout by its release, a programme session by
/// its day; a free row whose release the read did not embed opens nothing.
class _HistorySessionRow extends StatelessWidget {
  const _HistorySessionRow({
    required this.session,
    this.day,
    this.programTitle,
    this.adjustmentLevel = 0,
    this.kcal,
  });

  final WorkoutSessionSummary session;
  final ProgramDayView? day;

  /// The calorie estimate (BEP1c, Q-5); null shows "—" on a completed row.
  final int? kcal;

  /// The program the session belongs to. Shown beside the date so two
  /// programs' "Week 1 · Day 1" rows are told apart once a caller has more
  /// than one enrollment in their history.
  final String? programTitle;

  /// The snapshot's difficulty level; 0 shows no label.
  final int adjustmentLevel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final heading = _sessionHeading(context, l10n, session, day);
    final custom = session.isCustom;
    final freeTitled =
        !custom && session.isFree && session.workoutRelease != null;
    final started = formatDateTime(context, session.startedAt.toLocal());
    final elapsed = sessionElapsed(session);
    final duration = elapsed == null ? '-' : formatClock(elapsed.inSeconds);
    final partialPercent = session.isPartial ? session.progress?.percent : null;
    // PRG1 (RFC-0010 §C.5): a partial row reads "Partly done · x% done".
    final status = partialPercent == null
        ? _statusLabel(l10n, session.status)
        : '${_statusLabel(l10n, session.status)} · '
              '${l10n.rp3PreviewProgressDone(partialPercent)}';
    // Completed and partial rows carry their time and calorie estimate.
    final completed =
        session.status == WorkoutSessionStatus.completed || session.isPartial;
    final kcalText = kcal == null ? '—' : l10n.bep1cHistoryKcal(kcal!);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: surfaces.mutedText,
    );
    final location = sessionPreviewLocation(session);
    // RFC-0008 §B.3: a custom run whose definition was deleted says so.
    final VoidCallback? open = location != null
        ? () => context.push(location)
        : custom
        ? () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                key: Key('history-custom-deleted-${session.id}'),
                content: Text(l10n.cw1b2WorkoutDeleted),
              ),
            )
        : null;
    final rowLabel = open == null
        ? l10n.rp4bSessionRowStatic(heading, started, duration, status)
        : l10n.rp4bSessionRowSemantics(heading, started, duration, status);

    return Semantics(
      button: open != null,
      label: completed ? '$rowLabel, $kcalText' : rowLabel,
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        key: Key('history-session-${session.id}'),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: surfaces.surfaceMuted,
                  borderRadius: BorderRadius.circular(AzmTokens.radiusControl),
                ),
                child: Icon(
                  custom
                      ? Icons.edit_note
                      : session.isFree
                      ? Icons.self_improvement
                      : Icons.calendar_month_outlined,
                  color: surfaces.accent,
                ),
              ),
              const SizedBox(width: 19),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      programTitle == null || session.isFree
                          ? started
                          : '$programTitle · $started',
                      style: muted,
                    ),
                    Text(heading, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AzmTokens.spaceXs),
                    // DR10b (p072, 114 dp rows): one line under the title
                    // carries the time, the calorie estimate, AZM's source
                    // chip and the status. "Completed" is the normal case
                    // and is left to the row's label; other statuses show.
                    // Wraps at large text instead of breaking a word.
                    Wrap(
                      spacing: 12,
                      runSpacing: AzmTokens.spaceXs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.schedule,
                              size: 16,
                              color: surfaces.accent,
                            ),
                            const SizedBox(width: 4),
                            Text(duration, style: muted),
                          ],
                        ),
                        if (completed)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.local_fire_department_outlined,
                                size: 16,
                                // DR10b (p072): the flame is the streak
                                // flame's colour (graphics only).
                                color: AzmTokens.warning,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                kcalText,
                                key: Key('history-kcal-${session.id}'),
                                style: muted,
                              ),
                            ],
                          ),
                        // QA2-F23: an untitled free row already reads "Free
                        // workout" as its heading; the chip would repeat it.
                        if (freeTitled)
                          AzmPill(
                            key: Key('history-free-chip-${session.id}'),
                            label: l10n.freeWorkoutHistoryChip,
                          ),
                        if (custom)
                          AzmPill(
                            key: Key('history-custom-chip-${session.id}'),
                            label: l10n.cw1b2HistoryChip,
                          ),
                        if (session.status != WorkoutSessionStatus.completed)
                          Text(
                            status,
                            key: Key('history-status-${session.id}'),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color:
                                  session.status ==
                                      WorkoutSessionStatus.abandoned
                                  ? theme.colorScheme.error
                                  : surfaces.mutedText,
                            ),
                          ),
                      ],
                    ),
                    if (adjustmentLevel != 0) ...<Widget>[
                      const SizedBox(height: AzmTokens.spaceXs),
                      AdjustedPlanLabel(level: adjustmentLevel),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// RFC-0006 §B.4 for one completed session (RFC-0007 Q-5): the latest
/// weight logged on or before its `finished_local_date`, its active time.
/// Null when there is no such weight or no time (shown as "—").
int? _sessionKcal(WorkoutSessionSummary session, BodyMetrics weights) {
  final day = completedDay(session) ?? _partialDay(session);
  if (day == null) return null;
  return CalorieEstimate.activeKcal(
    weightKg: weights.weightOn(day),
    activeSeconds: session.activeDurationSeconds ?? 0,
  );
}

/// PRG1 (RFC-0010 §C.5, §B.4): a partial session's day for its calorie
/// estimate, the server's `finished_local_date` stamp; null for any other
/// status.
DateTime? _partialDay(WorkoutSessionSummary session) {
  if (!session.isPartial) return null;
  final stamp = session.finishedLocalDate;
  final parsed = stamp == null || stamp.length < 10
      ? null
      : DateTime.tryParse(stamp.substring(0, 10));
  return parsed == null
      ? dateOnly((session.finishedAt ?? session.startedAt).toLocal())
      : dateOnly(parsed);
}

/// Where a history row leads (RP4b-D01/D02): the free workout's preview by
/// its release, or the programme day's preview (`/workout?day=`), which says
/// so when the day is not in the active programme. A custom row leads to
/// its definition's preview (CW1b-2), which says so when it is gone. Null
/// when the row names none of these.
String? sessionPreviewLocation(WorkoutSessionSummary session) {
  if (session.isCustom) {
    final id = session.customWorkoutId;
    return id == null ? null : AzmRoutes.customWorkoutPreviewLocation(id);
  }
  if (session.isFree) {
    final release = session.workoutRelease;
    return release == null
        ? null
        : AzmRoutes.freeWorkoutPreviewLocation(release.id);
  }
  return Uri(
    path: AzmRoutes.workoutPath,
    queryParameters: <String, String>{
      AzmRoutes.workoutDayParameter: session.planDayId!,
    },
  ).toString();
}

/// The month calendar (d060): "yyyy/MM" between the two arrows, the
/// abbreviated weekday names (DR3, p112) over a 0.4 dp rule, then the weeks, 54 dp a row, each
/// day a [_HistoryDay] (p112: a day with a completed session blue, today
/// black, days to come grey). [onNext] is null on the current month.
class _HistoryCalendar extends StatelessWidget {
  const _HistoryCalendar({
    required this.month,
    required this.today,
    required this.firstWeekday,
    required this.onPrevious,
    required this.onNext,
    this.markedDates = const <DateTime>{},
  });

  final DateTime month;
  final DateTime today;
  final int firstWeekday;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final Set<DateTime> markedDates;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final todayDate = dateOnly(today);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final first = DateTime(month.year, month.month);
    final leadingBlanks = (first.weekday - firstWeekday) % 7;
    final cells = leadingBlanks + daysInMonth;
    final rows = (cells / 7).ceil();
    final weekStartDay = weekStart(first, firstWeekday);
    final title = '${month.year}/${month.month.toString().padLeft(2, '0')}';

    return Column(
      key: const Key('history-calendar'),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: <Widget>[
              IconButton(
                key: const Key('history-month-previous'),
                tooltip: l10n.rp4PreviousMonth,
                onPressed: onPrevious,
                // Mirrored by the icon itself in RTL.
                icon: const Icon(Icons.arrow_left),
              ),
              Expanded(
                child: Text(
                  title,
                  key: const Key('history-month-title'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const Key('history-month-next'),
                tooltip: l10n.rp4NextMonth,
                onPressed: onNext,
                icon: const Icon(Icons.arrow_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ExcludeSemantics(
          child: SizedBox(
            height: 33,
            child: Row(
              children: <Widget>[
                for (var i = 0; i < 7; i++)
                  Expanded(
                    // DR3 (p112): the abbreviated name, scaled down to its
                    // column rather than wrapped («الأربعاء»).
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          weekdayShort(
                            context,
                            DateTime(
                              weekStartDay.year,
                              weekStartDay.month,
                              weekStartDay.day + i,
                            ),
                          ),
                          key: Key('history-weekday-$i'),
                          maxLines: 1,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: surfaces.tertiaryText,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        for (var row = 0; row < rows; row++)
          SizedBox(
            height: 54,
            child: Row(
              children: <Widget>[
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: Center(
                      child: _calendarDay(
                        context,
                        row * 7 + column - leadingBlanks + 1,
                        daysInMonth,
                        todayDate,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _calendarDay(
    BuildContext context,
    int dayNumber,
    int daysInMonth,
    DateTime todayDate,
  ) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox.shrink();
    }
    final l10n = AppL10n.of(context);
    final date = DateTime(month.year, month.month, dayNumber);
    final isToday = date == todayDate;
    final isMarked = markedDates.contains(date);
    final name = formatWeekdayLong(context, date);
    final state = isMarked
        ? AzmDayState.done
        : isToday
        ? AzmDayState.today
        : date.isAfter(todayDate)
        ? AzmDayState.upcoming
        : AzmDayState.past;
    // Fixed circles: the number scales to 130 % at most (as on the Report).
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: _HistoryDay(
        key: Key('history-day-$dayNumber'),
        day: dayNumber,
        state: state,
        semanticLabel: isMarked
            ? l10n.rp4DayDone(name)
            : isToday
            ? l10n.rp4DayToday(name)
            : name,
      ),
    );
  }
}

/// A calendar day (p073/p112): a day with a completed session is a blue
/// circle, today without one a black (on-surface) circle, both with the
/// number in the surface colour; past days plain, days to come grey.
class _HistoryDay extends StatelessWidget {
  const _HistoryDay({
    required this.day,
    required this.state,
    required this.semanticLabel,
    super.key,
  });

  final int day;
  final AzmDayState state;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fill = switch (state) {
      AzmDayState.done => AzmTokens.action,
      AzmDayState.today => scheme.onSurface,
      _ => null,
    };
    final figure = switch (state) {
      AzmDayState.done => AzmTokens.surface,
      AzmDayState.today => scheme.surface,
      AzmDayState.past => scheme.onSurface,
      AzmDayState.upcoming => context.azmSurfaces.tertiaryText,
    };
    return Semantics(
      container: true,
      selected: state == AzmDayState.today,
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        width: AzmTokens.dayChipSize,
        height: AzmTokens.dayChipSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
        child: Text(
          '$day',
          // DR10b (p072): plain days are regular weight; only the filled
          // circles (done, today) are bold.
          style: theme.textTheme.displaySmall?.copyWith(
            fontSize: AzmTokens.textSizeOption,
            fontWeight: fill == null ? FontWeight.w400 : FontWeight.w700,
            color: figure,
          ),
        ),
      ),
    );
  }
}
