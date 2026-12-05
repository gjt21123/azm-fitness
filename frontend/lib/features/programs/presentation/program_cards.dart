import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_pill.dart';
import '../../../core/ui/azm_text.dart';
import '../../catalog/presentation/exercise_screens.dart' show difficultyLabel;
import '../../workout/application/active_workout_controller.dart';
import '../../workout/presentation/workout_screens.dart';
import '../../../core/models/program_listing.dart';
import '../application/program_catalog.dart';
import '../application/program_controller.dart';
import 'program_screens.dart';

/// `program_releases.difficulty` as the catalog's enum ("unknown is data").
ExerciseDifficulty programDifficulty(String value) => switch (value) {
  'beginner' => ExerciseDifficulty.beginner,
  'intermediate' => ExerciseDifficulty.intermediate,
  'advanced' => ExerciseDifficulty.advanced,
  _ => ExerciseDifficulty.unknown,
};

/// The challenge card's height: the reference's 266 dp, grown with the
/// text scale so the 48 dp pill never clips at 200 % (QA-12).
double programChallengeCardHeight(
  BuildContext context, {
  double? cardWidth,
  Iterable<String> personalTitles = const <String>[],
  Iterable<String> ordinaryTitles = const <String>[],
  bool expandPersonalTitles = false,
}) {
  final textScale = MediaQuery.textScalerOf(context).scale(1);
  final growth = (textScale - 1).clamp(0.0, 2.0);
  // DR15: reserve the wrapped badge and four real-content fact rows. The
  // original growth clipped the last row at 200% (AR and narrow EN).
  var extraTitleHeight = 0.0;
  if (expandPersonalTitles && textScale <= 1.3 && cardWidth != null) {
    for (final title in personalTitles) {
      final shown = Localizations.localeOf(context).languageCode == 'en'
          ? title.toUpperCase()
          : title;
      final full = TextPainter(
        text: TextSpan(
          text: shown,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(height: 1.25),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.localeOf(context),
      )..layout(maxWidth: cardWidth - 30);
      // The old title/arrow row was 48 dp; a full-width title above that
      // same arrow adds its measured height while preserving facts and CTA.
      if (full.height > extraTitleHeight) extraTitleHeight = full.height;
      full.dispose();
    }
  }
  if (textScale > 1.3 && cardWidth != null) {
    for (final title in [...personalTitles, ...ordinaryTitles]) {
      final shown = Localizations.localeOf(context).languageCode == 'en'
          ? title.toUpperCase()
          : title;
      TextPainter measure(int? maxLines) => TextPainter(
        text: TextSpan(
          text: shown,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(height: 1.25),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.localeOf(context),
        maxLines: maxLines,
      )..layout(maxWidth: cardWidth - 30);
      final full = measure(null);
      final capped = measure(2);
      // Full-width title, then the independent 48 dp map target. Keep the
      // original two-line allocation and grow by every additional line.
      // A further 24 dp keeps the four fact rows clear at intermediate scales.
      final extra =
          (full.height - capped.height).clamp(0.0, double.infinity) + 72;
      if (extra > extraTitleHeight) extraTitleHeight = extra;
      full.dispose();
      capped.dispose();
    }
  }
  // Switching to four single-column facts needs a minimum enlarged
  // allocation immediately above 130%, rather than waiting until 150%.
  final layoutGrowth = textScale > 1.3 && extraTitleHeight > 0 && growth < 0.5
      ? 0.5
      : growth;
  return 266 +
      layoutGrowth * 360 +
      (textScale > 1.3 ? layoutGrowth * 96 : 0) +
      extraTitleHeight;
}

/// The 1.8.0 challenge card (`p002` carousel, `p016` list; dumps
/// `ui/p002-home-top.xml`, `ui/p016-challenges-list.xml`, dp = px × 160 /
/// 476): radius 18 on the programme's own colour
/// ([AzmTokens.challengeCardGradientFor]), the personalised badge in the top
/// **start** corner (PF4; the reference's "personalised for you"), the
/// title (one line) with the round arrow beside it, the 2 × 2 fact grid
/// (daily time, level, length, days a week; PF4), and the white 48 dp
/// "Start day N ➜" pill 15 dp from the card's sides. English shows the
/// badge, title and pill in capitals as the reference does (`p129`); screen
/// readers hear the normal case. The photo slot is DR2's image layer.
///
/// The reference's grid names the target area and the equipment; the
/// programme read carries neither (`goal`/area are RFC-0009/PI1, PF4-F02),
/// so AZM shows the programme's length and days a week there, and the
/// description stays on the map.
///
/// RP2b behaviour (`ANALYSIS-1.8.0.md` §1.2):
/// - the card body opens today's day when the caller follows this
///   programme (the running workout first); any other programme opens its
///   map, where "Go" enrols (a tap never enrols by itself);
/// - the round arrow opens the map (the schedule when enrolled here);
/// - the pill starts: "Start day 1" enrols and opens day 1, "Start day N"
///   opens the day "Go" would; it reads "Details" (→ the map) while another
///   programme is active, the programme is locked, or it is finished.
class ProgramChallengeCard extends ConsumerWidget {
  /// DR2 (p002): how far the image layer rises above the card's top edge
  /// (the reference's figure overhangs by about 12 dp). A parent that clips
  /// (a horizontal list) gives the card this much room above it.
  static const double breakOut = 12;

  const ProgramChallengeCard({
    required this.release,
    super.key,
    this.keyPrefix = 'home-challenge',
    this.onOpenMap,
    this.onOpenDay,
    this.suitsYou = false,
    this.locked = false,
    this.premiumBadge = false,
    this.forYouLabel,
    this.expandPersonalTitle = false,
  });

  final ProgramReleaseView release;

  /// Catalog callers preserve their category and the Home below it.
  /// Other surfaces keep their existing navigation when omitted.
  final VoidCallback? onOpenMap;

  /// The challenge list pushes the day's preview above its selected tab.
  /// Home and other entry points retain their existing root navigation.
  final ValueChanged<String>? onOpenDay;

  /// CL1b (1.8.0 `p016` «مخصصة لك»): "Customised for you".
  /// Only a personalised template supplies this localized label.
  /// Premium remains a separate access badge and takes precedence.
  final String? forYouLabel;

  /// The approved Muscle list shows the full identifying personal title
  /// at normal scale too; other surfaces retain their compact composition.
  final bool expandPersonalTitle;

  /// `home-challenge` on Home (RP2's keys), `program-card` in the list.
  final String keyPrefix;

  /// Ranking metadata retained for callers; DR15 does not draw a match badge.
  final bool suitsYou;

  /// ADR-0009 §5 rule 2: the start goes through the map's paywall.
  final bool locked;

  /// SP1: the Premium badge; never while free access holds (D-044).
  final bool premiumBadge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final translation = release.translations.isEmpty
        ? null
        : release.translations.first;
    final title = translation?.title ?? l10n.screenProgramDetail;
    final active = ref.watch(activeEnrollmentProvider).valueOrNull;
    final busy = ref.watch(enrollmentActionControllerProvider).busy;
    final enrolledHere = active?.release.id == release.id;
    final enrolledElsewhere = active != null && !enrolledHere;
    final schedule = enrolledHere
        ? ref.watch(programScheduleProvider).valueOrNull
        : null;
    final goDay = schedule == null ? null : scheduleGoDay(schedule);
    final finished = schedule?.allCompleted ?? false;
    // DR6 (RFC-0011 §E.2): "Start day N" names the day by its ordinal, as
    // the map numbers it, not by its index among the workout days.
    final days = sortedProgramDays(release);
    final dayNumber = goDay != null
        ? programDayOrdinal(goDay.day)
        : days.isEmpty
        ? 1
        : programDayOrdinal(days.first);
    final showDetails =
        enrolledElsewhere ||
        locked ||
        finished ||
        (enrolledHere && goDay == null);
    final radius = BorderRadius.circular(AzmTokens.radiusCardLarge);
    final caps = Localizations.localeOf(context).languageCode == 'en';
    final largeText = programFactsLargeText(context);
    String shout(String text) => caps ? text.toUpperCase() : text;
    final cta = showDetails
        ? l10n.homeChallengeDetails
        : l10n.rp2bChallengeStartDay(dayNumber);

    void openMap() {
      if (onOpenMap != null) {
        onOpenMap!();
        return;
      }
      context.go(
        enrolledHere
            ? programScheduleLocation(release.id)
            : programDetailLocation(release.id),
      );
    }

    void openToday() {
      final workout = ref.read(activeWorkoutControllerProvider);
      if (enrolledHere && workout != null && workout.isRunning) {
        context.go(workoutPlayerLocation);
      } else if (enrolledHere && goDay != null) {
        _openDay(context, goDay.day.id);
      } else {
        openMap();
      }
    }

    // DR4 (X9, `p002`, `p016`): the personalised card (the first, «مخصصة
    // لك») is the reference's blue card with the 2 × 2 fact grid; every
    // other card shows "N days", a two-line title and a two-line
    // description. The pill's label and the arrows take the card's colour.
    final personal = forYouLabel != null;
    final listings =
        ref.watch(programListingsProvider).valueOrNull ??
        const <ProgramListing>[];
    String? familyKey;
    for (final listing in listings) {
      if (listing.release.id == release.id) {
        familyKey = listing.familyKey;
        break;
      }
    }
    final gradient = personal
        ? AzmTokens.personalProgramGradient
        : AzmTokens.challengeCardGradientFor(release.id, familyKey: familyKey);
    final cardColor = programCardColor(gradient);
    final mapStyle = programMapStyleOf(
      ref.watch(programListingsProvider).valueOrNull ??
          const <ProgramListing>[],
      release.id,
    );
    final description = translation?.description?.trim();
    final badge = premiumBadge
        ? AzmPill(
            key: Key('program-premium-badge-${release.id}'),
            label: l10n.paywallPremiumBadge,
            tone: AzmPillTone.cream,
          )
        : forYouLabel != null
        ? _BadgePill(
            key: Key('program-for-you-${release.id}'),
            label: forYouLabel!,
            shown: shout(forYouLabel!),
          )
        : null;

    final fullTitle = largeText || (personal && expandPersonalTitle);
    final titleText = Text(
      shout(title),
      semanticsLabel: title,
      maxLines: fullTitle
          ? null
          : personal
          ? 1
          : 2,
      overflow: fullTitle ? TextOverflow.visible : TextOverflow.ellipsis,
      style: theme.textTheme.headlineSmall?.copyWith(
        color: AzmTokens.surface,
        height: 1.25,
      ),
    );
    final mapArrow = _RoundArrow(
      key: Key('$keyPrefix-map-${release.id}'),
      tooltip: l10n.rp2bChallengeOpenPlan(title),
      color: cardColor,
      onPressed: openMap,
    );
    final Widget titleRow = fullTitle
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              titleText,
              Align(alignment: AlignmentDirectional.centerEnd, child: mapArrow),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Flexible(child: titleText),
              mapArrow,
            ],
          );

    final Widget body = personal
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              titleRow,
              // The grid takes the room left above the pill and is clipped
              // there: Arabic lines are taller, and the card keeps the
              // reference's 266 dp (grown with the scale).
              Expanded(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: AlignmentDirectional.topStart,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.only(top: AzmTokens.spaceSm),
                      child: ProgramFactGrid(
                        key: Key('$keyPrefix-facts-${release.id}'),
                        release: release,
                        mapStyle: mapStyle,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.rp2bChallengeDays(programSpan(release, mapStyle)),
                key: Key('$keyPrefix-days-${release.id}'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AzmTokens.surface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              titleRow,
              if (description != null && description.isNotEmpty)
                Expanded(
                  child: ClipRect(
                    child: Padding(
                      padding: const EdgeInsets.only(top: AzmTokens.spaceXs),
                      child: Text(
                        description,
                        key: Key('$keyPrefix-description-${release.id}'),
                        maxLines: largeText ? 4 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AzmTokens.surface,
                        ),
                      ),
                    ),
                  ),
                )
              else
                const Spacer(),
            ],
          );

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(borderRadius: radius, gradient: gradient),
        child: InkWell(
          key: Key('$keyPrefix-${release.id}'),
          borderRadius: radius,
          onTap: openToday,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              // DR2 (p002, p016): the image layer at the end. A resolved
              // picture rises [breakOut] above the card's top edge, as the
              // reference's figure does; until the media arrive, AZM's
              // frameless figure stays inside the card in `ink` at 18 %: a
              // darker figure only raises white text's contrast where they
              // overlap (white at 14 % took green to 3.88:1) (a
              // translucent overhang would vanish on the light page). The
              // trophy stand-in is gone; the white text stays on the
              // programme colour and a resolved picture gets the ink scrim.
              PositionedDirectional(
                end: 8,
                top: 12,
                width: context.azmDp(150),
                height: context.azmDp(170),
                child: AzmMediaSlot(
                  tone: AzmMediaTone.layer,
                  figure: AzmMediaSlot.heroFigure,
                  figureColor: AzmTokens.ink.withValues(alpha: 0.18),
                  figureFraction: 1,
                  alignment: AlignmentDirectional.topCenter,
                ),
              ),
              PositionedDirectional(
                end: 8,
                top: -breakOut,
                width: context.azmDp(150),
                height: context.azmDp(190),
                child: AzmMediaSlot(
                  tone: AzmMediaTone.layer,
                  mediaKey: AzmMediaKey.program(release.id),
                  scrim: AzmMediaSlot.heroScrim,
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  15,
                  26 +
                      (personal && largeText
                          ? 48 * (MediaQuery.textScalerOf(context).scale(1) - 1)
                          : 0),
                  15,
                  17,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: body),
                    const SizedBox(height: 14),
                    // PF4: 15 dp from the card's sides (the reference's 28):
                    // the capitals and the arrow fit one line at 360 dp.
                    _ChallengePill(
                      key: Key('$keyPrefix-cta-${release.id}'),
                      label: shout(cta),
                      color: cardColor,
                      onPressed: busy
                          ? null
                          : () => showDetails
                                ? openMap()
                                : enrolledHere
                                ? openToday()
                                : _enrollAndStart(context, ref),
                    ),
                  ],
                ),
              ),
              // DR4 (`p002` «مخصصة لك»): a small peach pill on the card's
              // top edge at the logical start in either reading direction.
              if (badge != null)
                PositionedDirectional(
                  start: 14,
                  end: 14,
                  top: -11,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: badge,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openDay(BuildContext context, String dayId) {
    if (onOpenDay != null) {
      onOpenDay!(dayId);
    } else {
      context.go(workoutPreviewLocation(dayId));
    }
  }

  /// "Start day 1" with no programme: enrol, then open day 1 (a new
  /// enrolment starts today).
  Future<void> _enrollAndStart(BuildContext context, WidgetRef ref) async {
    final enrolled = await ref
        .read(enrollmentActionControllerProvider.notifier)
        .enroll(release.id);
    if (!context.mounted) return;
    if (!enrolled) {
      final failure = ref.read(enrollmentActionControllerProvider).failure;
      if (failure != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failure.localizedMessage(AppL10n.of(context))),
          ),
        );
      }
      return;
    }
    final days = sortedProgramDays(release);
    if (days.isEmpty) {
      context.go(programScheduleLocation(release.id));
    } else {
      _openDay(context, days.first.id);
    }
  }
}

/// The shortest and longest day of [release] in whole minutes (rounded up,
/// as the day rows show them), or null when no day carries a duration.
(int, int)? programDailyMinutes(ProgramReleaseView release) {
  int? low;
  int? high;
  for (final day in release.days) {
    final seconds = day.workout?.estimatedDurationSeconds;
    if (seconds == null || seconds <= 0) continue;
    final minutes = (seconds / 60).ceil();
    if (low == null || minutes < low) low = minutes;
    if (high == null || minutes > high) high = minutes;
  }
  return low == null ? null : (low, high!);
}

/// Above 130 % text the card's facts stack in one column and wrap, and the
/// personalised title wraps in full (the card grows with the measured title).
bool programFactsLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// PF4 (`p002`, `p016`): the challenge card's 2 × 2 fact grid, each tile a
/// white glyph beside the value (bold) over its caption: daily time (from
/// the days' durations; left out when the read has none), level, length in
/// days and training days a week. Each tile reads as one "caption: value"
/// to a screen reader.
class ProgramFactGrid extends StatelessWidget {
  const ProgramFactGrid({
    required this.release,
    super.key,
    this.mapStyle = ProgramMapStyle.weekGrid,
  });

  final ProgramReleaseView release;

  /// The listing's map style, which fixes the length (DR6).
  final ProgramMapStyle mapStyle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    // DR6 (RFC-0011 §E.2, PAR2's "one days-left rule"): the length is the
    // map's span, the number the map's "N days left" starts from.
    final span = programSpan(release, mapStyle);
    final minutes = programDailyMinutes(release);
    final facts = <(IconData, String, String)>[
      if (minutes != null)
        (
          Icons.schedule,
          l10n.pf4FactDailyTime,
          minutes.$1 == minutes.$2
              ? l10n.rp2HomeWorkoutMeta(minutes.$1)
              : l10n.pf4FactMinutesRange(minutes.$1, minutes.$2),
        ),
      (
        Icons.bolt,
        l10n.pf4FactLevel,
        difficultyLabel(l10n, programDifficulty(release.difficulty)),
      ),
      (
        Icons.calendar_month_outlined,
        l10n.pf4FactLength,
        l10n.rp2bChallengeDays(span),
      ),
      (
        Icons.event_repeat,
        l10n.pf4FactPerWeek,
        l10n.rp2bChallengeDays(release.sessionsPerWeek),
      ),
    ];
    final largeText = programFactsLargeText(context);
    final columns = largeText ? 1 : 2;
    final rows = <List<(IconData, String, String)>>[
      for (var i = 0; i < facts.length; i += columns)
        facts.sublist(
          i,
          i + columns > facts.length ? facts.length : i + columns,
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (index, row) in rows.indexed) ...<Widget>[
          if (index > 0) const SizedBox(height: AzmTokens.spaceSm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final fact in row)
                Expanded(
                  child: _FactTile(fact: fact, wrap: largeText),
                ),
              if (row.length < columns) const Spacer(),
            ],
          ),
        ],
      ],
    );
  }
}

class _FactTile extends StatelessWidget {
  const _FactTile({required this.fact, this.wrap = false});

  final (IconData, String, String) fact;

  /// One column at large text: the value and caption wrap, never clip.
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, caption, value) = fact;
    return Semantics(
      container: true,
      label: '$caption: $value',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: AzmTokens.surface),
          const SizedBox(width: AzmTokens.spaceXs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  value,
                  maxLines: wrap ? null : 1,
                  overflow: wrap ? null : TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AzmTokens.surface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  caption,
                  maxLines: wrap ? null : 1,
                  overflow: wrap ? null : TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AzmTokens.surface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The round arrow beside a card title (`p016` "›" in a white circle,
/// 24 dp) in a 48 dp target; mirrored in RTL.
class _RoundArrow extends StatelessWidget {
  const _RoundArrow({
    required this.tooltip,
    required this.onPressed,
    required this.color,
    super.key,
  });

  final String tooltip;
  final VoidCallback onPressed;

  /// DR4: the chevron in the card's colour (`p016`).
  final Color color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AzmTokens.surface.withValues(alpha: 0.85),
      ),
      child: Icon(Icons.chevron_right, size: 20, color: color),
    ),
  );
}

/// DR4: the solid colour a challenge card's pill label and arrows take:
/// the action blue for the primary gradient, else the gradient's darker
/// end (each holds WCAG AA as text on white,
/// `test/features/home/dr4_home_search_test.dart`).
Color programCardColor(LinearGradient gradient) =>
    (identical(gradient, AzmTokens.primaryGradient) ||
        identical(gradient, AzmTokens.personalProgramGradient))
    ? AzmTokens.action
    : gradient.colors.last;

/// DR4 (`p002`, `p016`): the card's white 48 dp pill with the label in the
/// card's colour and the arrow in a 24 dp disc of that colour at the end.
class _ChallengePill extends StatelessWidget {
  const _ChallengePill({
    required this.label,
    required this.color,
    required this.onPressed,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(AzmTokens.minTapTarget, 48),
          backgroundColor: AzmTokens.surface,
          foregroundColor: color,
          disabledBackgroundColor: AzmTokens.onPrimaryWash,
          disabledForegroundColor: AzmTokens.surface.withValues(alpha: 0.6),
          textStyle: Theme.of(context).textTheme.pillLabel
              ?.copyWith(fontSize: AzmTokens.textSizeLabel + 2),
          padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(label, maxLines: 2, textAlign: TextAlign.center),
            ),
            const SizedBox(width: AzmTokens.spaceSm),
            ExcludeSemantics(
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: enabled
                      ? color
                      : AzmTokens.surface.withValues(alpha: 0.6),
                ),
                child: Icon(
                  Icons.arrow_forward,
                  size: 16,
                  color: enabled ? AzmTokens.surface : color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// DR4 (`p002` «مخصصة لك»): the small peach badge pill (radius 8, 13 sp
/// bold navy; the cream tone's 12:1 pair).
class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.label, required this.shown, super.key});

  /// What a screen reader hears (the normal case).
  final String label;

  /// What is drawn (capitals in English).
  final String shown;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AzmTokens.programBadgePeach,
      borderRadius: BorderRadius.circular(AzmTokens.radiusControl),
    ),
    child: Text(
      shown,
      semanticsLabel: label,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: AzmTokens.ink, fontWeight: FontWeight.w700),
    ),
  );
}
