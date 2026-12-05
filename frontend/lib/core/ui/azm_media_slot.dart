import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme/azm_tokens.dart';
import '../media/media_resolver.dart';

/// What a media slot stands for, so a later resolver can find its picture
/// (RFC-0011 §C.5). DR2 builds only the key and the seam: MEDIA1 provides
/// the resolver through [AzmMediaResolverScope].
enum AzmMediaSubject { exercise, workout, program, section }

/// The picture's role in its slot (RFC-0011 §C.3 `content_media_role`, plus
/// the exercise roles of RFC-0009 §F). MEDIA1 added [loop]: the exercise's
/// `primary_video`, asked for only by the slots that may autoplay (the
/// player and the info sheet's well, RFC-0011 §C.5); it falls back to the
/// poster with reduce motion, offline or when no decoder ships.
enum AzmMediaRole {
  hero,
  cardFigure,
  rowImage,
  banner,
  thumbnail,
  poster,
  loop,
}

/// The key a slot hands to the resolver: the subject's kind, the identifier
/// the screen holds for it (a release id, a slug or a section key; the
/// resolver maps it to its `content_media_slots` row) and the role.
@immutable
class AzmMediaKey {
  const AzmMediaKey(this.subject, this.id, this.role);

  const AzmMediaKey.exercise(
    String id, {
    AzmMediaRole role = AzmMediaRole.thumbnail,
  }) : this(AzmMediaSubject.exercise, id, role);

  const AzmMediaKey.workout(
    String id, {
    AzmMediaRole role = AzmMediaRole.rowImage,
  }) : this(AzmMediaSubject.workout, id, role);

  const AzmMediaKey.program(
    String id, {
    AzmMediaRole role = AzmMediaRole.cardFigure,
  }) : this(AzmMediaSubject.program, id, role);

  const AzmMediaKey.section(
    String id, {
    AzmMediaRole role = AzmMediaRole.banner,
  }) : this(AzmMediaSubject.section, id, role);

  final AzmMediaSubject subject;
  final String id;
  final AzmMediaRole role;

  @override
  bool operator ==(Object other) =>
      other is AzmMediaKey &&
      other.subject == subject &&
      other.id == id &&
      other.role == role;

  @override
  int get hashCode => Object.hash(subject, id, role);

  @override
  String toString() => 'AzmMediaKey(${subject.name}/$id/${role.name})';
}

/// Returns the picture for [key] laid out in [size], or null while there is
/// none (not bound, not cached, offline, failed): the slot then shows its
/// placeholder. The returned widget fills the slot; it is drawn over the
/// well, so a transparent picture keeps the well behind it.
typedef AzmMediaResolver = Widget? Function(
  BuildContext context,
  AzmMediaKey key,
  Size size,
);

/// Provides the [AzmMediaResolver] to every [AzmMediaSlot] below it. With no
/// scope, or a resolver that answers null, a slot shows its placeholder; a
/// missing picture never blocks a screen (RFC-0011 §C.5).
class AzmMediaResolverScope extends InheritedWidget {
  const AzmMediaResolverScope({
    required this.resolver,
    required super.child,
    super.key,
  });

  final AzmMediaResolver resolver;

  static AzmMediaResolver? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AzmMediaResolverScope>()
      ?.resolver;

  @override
  bool updateShouldNotify(AzmMediaResolverScope oldWidget) =>
      oldWidget.resolver != resolver;
}

/// How a slot sits on its surface.
enum AzmMediaTone {
  /// The light well (`mediaWell` `#FAFAFA`, D-060 Q1, D-061) with a tinted
  /// figure: rows, tiles, banners, the player, the info sheet, the preview
  /// hero. Nothing is written on it.
  light,

  /// No well: a figure layer on a coloured card or a dark hero that carries
  /// white text (challenge cards, the result and programme-map heroes).
  /// The surface under it keeps the text's contrast; a resolved picture is
  /// drawn under [AzmMediaSlot.scrim].
  layer,
}

/// The placeholder figure: one of AZM's own area figures (an SVG from
/// `assets/exercise_media/`) or a glyph.
@immutable
class AzmMediaFigure {
  const AzmMediaFigure.asset(String this.asset) : icon = null;

  const AzmMediaFigure.icon(IconData this.icon) : asset = null;

  final String? asset;
  final IconData? icon;
}

/// DR2 (PARITY-AUDIT-2 X1, X4; D-060 Q1): the one media slot. Until the 3D
/// media arrive it is a light, uniform surface with an area or type figure
/// and no inner frame; it replaces the four earlier stand-ins (dark squares,
/// saturated gradient art, navy figure tiles, framed grey figures).
///
/// Give it a [mediaKey] and, once MEDIA1 provides an [AzmMediaResolverScope],
/// the picture appears in the same slot with no change at the call site.
/// [child] is a picture the caller already resolved (an exercise image from
/// Storage); it wins over the resolver.
///
/// Media are decorative: the slot is excluded from semantics unless
/// [semanticLabel] is given. Media never mirror in RTL (MEDIA_SPEC §3.1):
/// the figure is drawn as is; only [alignment] follows the direction.
class AzmMediaSlot extends StatelessWidget {
  const AzmMediaSlot({
    super.key,
    this.mediaKey,
    this.figure,
    this.child,
    this.fallback,
    this.tone = AzmMediaTone.light,
    this.borderRadius = BorderRadius.zero,
    this.figureFraction = 0.9,
    this.figureColor,
    this.alignment = AlignmentDirectional.center,
    this.scrim,
    this.semanticLabel,
  });

  /// The media this slot will show (RFC-0011 §C.5); null for a slot with no
  /// content identity.
  final AzmMediaKey? mediaKey;

  /// The placeholder figure; null draws the well alone.
  final AzmMediaFigure? figure;

  /// A picture resolved by the caller, drawn instead of the placeholder.
  final Widget? child;

  /// MEDIA1 (RFC-0011 §C.5 order): a picture the caller holds as a lower
  /// rung (the release's own `exercise_media` image), drawn only when the
  /// resolver has no approved slot file; [child] wins over both.
  final Widget? fallback;

  final AzmMediaTone tone;
  final BorderRadiusGeometry borderRadius;

  /// The figure's size as a share of the slot's shorter side. The figures
  /// keep their own margin inside the square (limbs span about 20–106 of
  /// 120), so 0.9 fills a thumbnail the way the reference's figures do.
  final double figureFraction;

  /// Overrides the figure's colour (a white figure on a coloured card).
  final Color? figureColor;

  /// Where the figure sits; a hero puts it at the end.
  final AlignmentGeometry alignment;

  /// Drawn over a resolved picture only (not over the placeholder), so text
  /// on a [AzmMediaTone.layer] hero keeps AA once real photos arrive.
  final Gradient? scrim;

  final String? semanticLabel;

  /// The neutral person figure of heroes and banners with no area.
  static const AzmMediaFigure heroFigure = AzmMediaFigure.asset(
    'assets/exercise_media/placeholder_jumping_jack.svg',
  );

  /// The placeholder figure on an `ink` hero: white at 28 % (decorative).
  static final Color figureOnInk = AzmTokens.surface.withValues(alpha: 0.28);

  /// Over a resolved hero photo under white text: `ink` at 60 % over the
  /// whole picture, so white text keeps 4.5:1 even over a white photo
  /// (`#FFFFFF` × 0.4 over `ink` reads about `#6E6E6E`, white on it 5.0:1).
  static final Gradient heroScrim = LinearGradient(
    colors: <Color>[
      AzmTokens.ink.withValues(alpha: 0.6),
      AzmTokens.ink.withValues(alpha: 0.6),
    ],
  );

  /// DR2-F04 (MEDIA1): over a resolved photo on a **light** banner that
  /// carries dark text at its start. White at 95 % behind the text, fading
  /// out across the banner, so even the muted subtitle (`#6E6E6E`) keeps
  /// 4.5:1 on a black photo (white 95 % over black ≈ `#F2F2F2`: 4.56:1;
  /// `ink` 17:1; 85 % gave the subtitle only 3.8:1), while the figure at the
  /// end side stays visible. Drawn only over a
  /// resolved picture; the light placeholder needs none.
  static const Gradient lightBannerScrim = LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: <Color>[Color(0xF2FFFFFF), Color(0xF2FFFFFF), Color(0x00FFFFFF)],
    stops: <double>[0, 0.55, 0.9],
  );

  /// DR2-F04 (MEDIA1): as [lightBannerScrim] for a light card whose dark
  /// text runs across its foot (the With-equipment banner, the stretch
  /// cards): white at 95 % under the bottom 45 %, gone by 80 %.
  static const Gradient lightFootScrim = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: <Color>[Color(0xF2FFFFFF), Color(0xF2FFFFFF), Color(0x00FFFFFF)],
    stops: <double>[0, 0.45, 0.8],
  );

  /// The well colour: `mediaWell` (light) or the elevated ink (dark theme).
  static Color wellColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AzmTokens.inkElevated
      : AzmTokens.mediaWell;

  /// The placeholder figure's colour on the well: the gradient's bright
  /// blue (`AzmTokens.brandOrange`, the `graphic` role `#3A97F7`), so the figure reads at a glance as
  /// the reference's thumbnails do. Decorative (excluded from semantics).
  static Color figureColorOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AzmTokens.mutedOnDark
      : AzmTokens.brandOrange;

  @override
  Widget build(BuildContext context) {
    final scoped = AzmMediaResolverScope.maybeOf(context);
    if (scoped == null && mediaKey != null && child == null) {
      // MEDIA1: no explicit scope, so the app's resolver (RFC-0011 §C.5)
      // through Riverpod; the slot rebuilds when a file lands.
      final app = appMediaResolverOf(context);
      if (app != null) {
        return ListenableBuilder(
          listenable: app.$1,
          builder: (context, _) => _build(context, app.$2),
        );
      }
    }
    return _build(context, scoped);
  }

  Widget _build(BuildContext context, AzmMediaResolver? resolver) {
    final well = tone == AzmMediaTone.light ? wellColor(context) : null;
    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final resolved =
            child ??
            (mediaKey == null || resolver == null || !size.isFinite
                ? null
                : resolver(context, mediaKey!, size)) ??
            fallback;
        if (resolved != null) {
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              resolved,
              if (scrim != null)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: scrim),
                  ),
                ),
            ],
          );
        }
        final shape = figure;
        if (shape == null) return const SizedBox.expand();
        final shortest = size.isFinite
            ? size.shortestSide
            : (size.width.isFinite ? size.width : size.height);
        final extent = (shortest.isFinite ? shortest : 48) * figureFraction;
        final color = figureColor ?? figureColorOf(context);
        return Align(
          alignment: alignment,
          child: SizedBox.square(
            dimension: extent,
            child: shape.asset != null
                ? _FrameFreeFigure(asset: shape.asset!, color: color)
                : FittedBox(child: Icon(shape.icon, color: color)),
          ),
        );
      },
    );
    content = semanticLabel == null
        ? ExcludeSemantics(child: content)
        : Semantics(image: true, label: semanticLabel, child: content);
    return ClipRRect(
      borderRadius: borderRadius,
      child: well == null ? content : ColoredBox(color: well, child: content),
    );
  }
}

/// AZM's development figures (`tool/generate_placeholder_media.dart`) carry
/// a rounded frame (`<rect … rx="18" … stroke-opacity="0.25">`); PAR2 X1
/// reads it as "a box inside a box". The slot draws the figure from the
/// same asset with that frame removed; the assets themselves are unchanged.
class _FrameFreeFigure extends StatelessWidget {
  const _FrameFreeFigure({required this.asset, required this.color});

  final String asset;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture(
      FramelessSvgAssetLoader(asset),
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Loads an SVG asset and drops its `<rect>` frames before parsing (the
/// development figures' only rects are their frames). Cached apart from the
/// plain asset.
@visibleForTesting
class FramelessSvgAssetLoader extends SvgAssetLoader {
  const FramelessSvgAssetLoader(super.assetName);

  static final RegExp _rect = RegExp(r'<rect\b[^>]*/>');

  /// [svg] without its `<rect … />` elements.
  static String strip(String svg) => svg.replaceAll(_rect, '');

  @override
  String provideSvg(ByteData? message) => strip(super.provideSvg(message));

  @override
  SvgCacheKey cacheKey(BuildContext? context) => SvgCacheKey(
    theme: getTheme(context),
    colorMapper: colorMapper,
    keyData: ('azm-frameless', assetName),
  );

  @override
  bool operator ==(Object other) =>
      other is FramelessSvgAssetLoader && other.assetName == assetName;

  @override
  int get hashCode => Object.hash('azm-frameless', assetName);
}
