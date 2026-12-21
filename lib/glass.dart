import 'package:flutter/material.dart';

/// Liquid-Glass POC — reversible, purely visual glass surfaces.
///
/// Apple's "Liquid Glass" look is approximated here with a bounded backdrop
/// blur (no colour bleed at the edges), a translucent palette-tinted fill,
/// a hairline border and a specular top-edge highlight. Everything is opt-in
/// via the "Liquid-Glass-Design" preference; disabling it restores the
/// previous navy/teal theme exactly.

/// Frosted-glass surface: bounded [BackdropFilter] blur underneath a
/// translucent gradient fill with a thin specular highlight along the top
/// edge, plus a 1 px border.
///
/// Set [grouped] for repeated cards inside a [BackdropGroup] so the engine
/// performs the backdrop capture once for the whole list instead of per card.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final double radius;
  final bool grouped;
  const GlassCard({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 14),
    this.radius = 10,
    this.grouped = false,
  });

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: Colors.white.withValues(alpha: light ? .5 : .16),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: grouped
            ? BackdropFilter.grouped(
                filterConfig: _frost,
                child: _glassFill(light),
              )
            : BackdropFilter(filterConfig: _frost, child: _glassFill(light)),
      ),
    );
  }

  /// Bounded blur: samples are replaced by transparent black outside the
  /// widget's own bounds, which prevents colour bleeding from neighbouring
  /// content into the frosted area (iOS-style frosted glass).
  static const ImageFilterConfig _frost = ImageFilterConfig.blur(
    sigmaX: 16,
    sigmaY: 16,
    bounded: true,
  );

  /// Translucent fill with the specular top-edge highlight: a thin light
  /// gradient along the top edge fading quickly into the tinted body.
  Widget _glassFill(bool light) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: light ? .6 : .22),
          Colors.white.withValues(alpha: light ? .55 : .07),
          Colors.white.withValues(alpha: light ? .55 : .04),
        ],
        stops: const [0, .16, 1],
      ),
    ),
    child: child,
  );
}

/// Subtle glass treatment for the app bar: specular top sheen and a hairline
/// bottom edge. Intended for `AppBar.flexibleSpace` (the bar stretches it to
/// the full bar size). The bar background itself is made translucent in the
/// glass theme so the scaffold shows through.
class GlassAppBarSheen extends StatelessWidget {
  const GlassAppBarSheen({super.key});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: .14),
          Colors.white.withValues(alpha: 0),
        ],
        stops: const [0, .4],
      ),
      border: Border(
        bottom: BorderSide(color: Colors.white.withValues(alpha: .12)),
      ),
    ),
  );
}

/// Soft colour glows behind the page content so the frosted cards have
/// something coloured to bend. Pure decoration for the POC; static and cheap
/// (wrapped in a [RepaintBoundary]).
class GlassGlow extends StatelessWidget {
  const GlassGlow({super.key});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      children: [
        Positioned(left: -60, top: 40, child: _glow(const Color(0xff49afd0), 220)),
        Positioned(right: -80, top: 300, child: _glow(const Color(0xffffcc32), 260)),
        Positioned(left: 30, bottom: 40, child: _glow(const Color(0xff2e7d9b), 240)),
      ],
    ),
  );

  Widget _glow(Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [color.withValues(alpha: .30), color.withValues(alpha: 0)],
      ),
    ),
  );
}
