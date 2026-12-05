import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../workout/application/active_workout_controller.dart';
import '../application/home_curation.dart';
import '../data/launch_promo_store.dart';
import 'curated_list_screen.dart';

/// Whether this app run already offered the promo (one offer per run even
/// when the device store cannot be written).
final launchPromoOfferedProvider = StateProvider<bool>((ref) => false);

/// PI2a (1.8.0 `p001`): offers Discover's featured workout once, in a
/// bottom sheet over Home. PI2-D03 (REA3 has not captured the trigger): the
/// sheet shows when Home opens and the featured workout differs from the
/// one it last showed (a device key), never while a workout runs or waits
/// to sync, and at most once per app run. It is marked shown before it
/// opens, so a crash cannot repeat it.
class LaunchPromoTrigger extends ConsumerStatefulWidget {
  const LaunchPromoTrigger({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LaunchPromoTrigger> createState() => _LaunchPromoTriggerState();
}

class _LaunchPromoTriggerState extends ConsumerState<LaunchPromoTrigger> {
  ProviderSubscription<AsyncValue<CuratedEntry?>>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = ref.listenManual<AsyncValue<CuratedEntry?>>(
      launchPromoEntryProvider,
      (_, next) {
        final entry = next.valueOrNull;
        if (entry != null) _offer(entry);
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _subscription?.close();
    super.dispose();
  }

  Future<void> _offer(CuratedEntry entry) async {
    final workoutId = entry.workout?.workoutId;
    if (workoutId == null || ref.read(launchPromoOfferedProvider)) return;
    if (ref.read(activeWorkoutControllerProvider) != null) return;
    ref.read(launchPromoOfferedProvider.notifier).state = true;
    final store = ref.read(launchPromoStoreProvider);
    try {
      if (await store.lastShownWorkoutId() == workoutId) return;
      await store.markShown(workoutId);
    } on Object {
      // An unreadable device store: no promo rather than one on every run.
      return;
    }
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await showLaunchPromoSheet(context, entry);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The `p001` sheet: AZM's own avatar slot (the reference's coach photo is a
/// brand asset, D-043) above the start, the X at the end (48 dp), the
/// title and line, the workout card ("N min · level") and the full-width
/// "Let's start!" button, which opens the workout's preview.
Future<void> showLaunchPromoSheet(BuildContext context, CuratedEntry entry) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final l10n = AppL10n.of(sheetContext);
      final theme = Theme.of(sheetContext);
      final surfaces = sheetContext.azmSurfaces;
      final title = curatedEntryTitle(l10n, entry);
      final meta = curatedEntryLevelMeta(l10n, entry);
      // B63 p001: lossless white/CTA/card bounds, not the XML container
      // (which also includes avatar breakout). SafeArea handles system bars;
      // these are only the promo's own outer gap and inner padding.
      final side = sheetContext.azmDp(19.2);
      final bottomGap = sheetContext.azmDp(20);
      final bottomPadding = sheetContext.azmDp(26.5);
      // Scrolls when large text makes the sheet taller than the screen.
      return SafeArea(
        child: SingleChildScrollView(
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Container(
                key: const Key('home-promo'),
                margin: EdgeInsets.fromLTRB(side, 40, side, bottomGap),
                padding: EdgeInsets.fromLTRB(side, 48, side, bottomPadding),
                decoration: BoxDecoration(
                  color: surfaces.card,
                  // p001's own contour (~109 physical px at capture DPR),
                  // not a change to the shared dialog radius.
                  borderRadius: BorderRadius.circular(sheetContext.azmDp(36.6)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.pi2PromoTitle,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: AzmTokens.spaceSm),
                    Text(
                      l10n.pi2PromoBody,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: surfaces.mutedText,
                      ),
                    ),
                    const SizedBox(height: AzmTokens.spaceMd),
                    Semantics(
                      container: true,
                      label: '$title, $meta',
                      excludeSemantics: true,
                      // DR4 (DR2-F05, `p001`): the reference's dark image
                      // card: the image layer under its scrim on `ink`,
                      // white text, instead of the programme gradient and
                      // its glyph. AZM's figure stands in for the photo.
                      child: Padding(
                        // The reference card is narrower than its CTA;
                        // authored title/meta keep their intrinsic wrapping.
                        padding: EdgeInsets.symmetric(
                          horizontal: sheetContext.azmDp(15),
                        ),
                        child: Container(
                          key: const Key('home-promo-workout'),
                          constraints: BoxConstraints(
                            minHeight: sheetContext.azmDp(123.7),
                          ),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: AzmTokens.ink,
                            borderRadius: BorderRadius.circular(
                              AzmTokens.radiusCardLarge,
                            ),
                          ),
                          child: Stack(
                            children: <Widget>[
                              Positioned.fill(
                                child: AzmMediaSlot(
                                  tone: AzmMediaTone.layer,
                                  mediaKey: entry.workout == null
                                      ? null
                                      : AzmMediaKey.workout(
                                          entry.workout!.workoutReleaseId,
                                          role: AzmMediaRole.banner,
                                        ),
                                  figure: AzmMediaSlot.heroFigure,
                                  figureColor: AzmMediaSlot.figureOnInk,
                                  alignment: AlignmentDirectional.centerEnd,
                                  scrim: AzmMediaSlot.heroScrim,
                                ),
                              ),
                              Padding(
                                // XML card-title box begins ~12 dp below
                                // the measured card top. No artificial
                                // 40 dp blank band above authored text.
                                padding: EdgeInsets.fromLTRB(
                                  AzmTokens.spaceMd,
                                  sheetContext.azmDp(12),
                                  AzmTokens.spaceMd,
                                  AzmTokens.spaceMd,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(color: AzmTokens.surface),
                                    ),
                                    const SizedBox(height: AzmTokens.spaceSm),
                                    Text(
                                      meta,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: AzmTokens.surface),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: sheetContext.azmDp(21.2)),
                    AzmPrimaryButton(
                      key: const Key('home-promo-go'),
                      label: l10n.pi2PromoGo,
                      minHeight: sheetContext.azmDp(57.5, floor: 48),
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        openCuratedEntry(context, entry);
                      },
                    ),
                  ],
                ),
              ),
              PositionedDirectional(
                start: AzmTokens.spaceLg,
                top: 0,
                child: ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: surfaces.card,
                    child: CircleAvatar(
                      radius: 36,
                      backgroundColor: AzmTokens.primaryTint,
                      child: Icon(
                        Icons.sports_gymnastics,
                        size: 40,
                        color: surfaces.accent,
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                end: AzmTokens.spaceLg,
                top: 44,
                child: IconButton(
                  key: const Key('home-promo-close'),
                  tooltip: l10n.pi2PromoClose,
                  constraints: const BoxConstraints(
                    minWidth: AzmTokens.minTapTarget,
                    minHeight: AzmTokens.minTapTarget,
                  ),
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
