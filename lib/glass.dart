import 'package:flutter/material.dart';

/// Tiefsee Glass — reversible, purely visual glass surfaces.
///
/// STATIC variant per `docs/design/CONVERGED.md`: one cyan/teal ambient glow
/// field that never drifts, no parallax, no background animation. One grammar
/// for every surface: bounded backdrop blur ("frost"), a cool tint, exactly
/// three depth cues (tint, bright top edge + deep shadow, deep shadow) and
/// hairline borders. Buttons/FAB are the only solid surfaces.
///
/// Everything is opt-in via the "Liquid-Glass-Design" preference; disabling it
/// restores the previous theme exactly. `Schatten / Transparenz reduzieren`
/// gates the blur and glow per CONVERGED §7 (flat tinted surfaces, static).

/// The Tiefsee Glass token set, registered as a [ThemeExtension] only when the
/// glass design is enabled. Widgets read it via [tokensOf] and fall back to
/// the previous rendering when it is `null`, so the toggle is fully reversible.
GlassTokens? tokensOf(BuildContext context) =>
    Theme.of(context).extension<GlassTokens>();

/// Brand cyan (CONVERGED §3: unchanged `#49AFD0` — primary actions, FAB).
const Color glassAccent = Color(0xff49afd0);

class GlassTokens extends ThemeExtension<GlassTokens> {
  /// Canvas gradient (dark "Tiefsee" / light "Seichtes Wasser").
  final Color canvasTop, canvasBottom;

  /// The single ambient glow field — one cyan/teal hue family, static.
  final Color glowTeal, glowDeep, glowCyan;

  /// Card fill gradient stops (cool tint) and the three depth cues.
  final Color tintTop, tintMid, tintBottom;
  final Color border, specular, bottomShade;
  final Color shadowDeep, shadowTight;

  /// Flat tint for plain `Card`s (no backdrop blur available there).
  final Color cardSurface;

  /// App bar, drawer, dialog/sheet fills.
  final Color appBarFill, drawerFill, drawerEdge, dialogFill, sheetFill;

  /// Recessed wells: trench (metrics/tables), chart plot area, input fields.
  final Color trench, chartWell, inputWell, inputBorder;

  /// Accents and financial outcome colours.
  final Color accentBright, accentTint;
  final Color positive, negative;

  /// Text hierarchy.
  final Color textPrimary, textSecondary, textTertiary;

  /// Table rules and the totals shelf.
  final Color rowRule, headerRule, shelfFill, shelfRule;

  /// Chart painting tokens (line, area, zero baseline, stack trace, grid, axes).
  final Color chartLine, chartArea, zeroBaseline, stackTrace, gridLine,
      axisLabel;

  /// Modal scrim (dialogs/sheets).
  final Color scrim;

  /// `Schatten / Transparenz reduzieren`: blur off, flat surfaces, static.
  final bool reduceEffects;

  const GlassTokens({
    required this.canvasTop,
    required this.canvasBottom,
    required this.glowTeal,
    required this.glowDeep,
    required this.glowCyan,
    required this.tintTop,
    required this.tintMid,
    required this.tintBottom,
    required this.border,
    required this.specular,
    required this.bottomShade,
    required this.shadowDeep,
    required this.shadowTight,
    required this.cardSurface,
    required this.appBarFill,
    required this.drawerFill,
    required this.drawerEdge,
    required this.dialogFill,
    required this.sheetFill,
    required this.trench,
    required this.chartWell,
    required this.inputWell,
    required this.inputBorder,
    required this.accentBright,
    required this.accentTint,
    required this.positive,
    required this.negative,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.rowRule,
    required this.headerRule,
    required this.shelfFill,
    required this.shelfRule,
    required this.chartLine,
    required this.chartArea,
    required this.zeroBaseline,
    required this.stackTrace,
    required this.gridLine,
    required this.axisLabel,
    required this.scrim,
    required this.reduceEffects,
  });

  /// Dark "Tiefsee" — the default glass palette (CONVERGED §3).
  factory GlassTokens.dark({bool reduceEffects = false}) => GlassTokens(
    canvasTop: const Color(0xff081722),
    canvasBottom: const Color(0xff0c2836),
    glowTeal: const Color(0xff0e5a6e).withValues(alpha: .20),
    glowDeep: const Color(0xff123b4a).withValues(alpha: .16),
    glowCyan: const Color(0xff1e6e86).withValues(alpha: .10),
    tintTop: const Color(0xffcfe9f2).withValues(alpha: .13),
    tintMid: const Color(0xffcfe9f2).withValues(alpha: .06),
    tintBottom: const Color(0xffcfe9f2).withValues(alpha: .04),
    border: const Color(0xffe8f6fb).withValues(alpha: .14),
    specular: Colors.white.withValues(alpha: .30),
    bottomShade: const Color(0xff00090e).withValues(alpha: .30),
    shadowDeep: const Color(0xff00090e).withValues(alpha: .45),
    shadowTight: const Color(0xff00090e).withValues(alpha: .30),
    cardSurface: const Color(0xffcfe9f2).withValues(alpha: .10),
    appBarFill: const Color(0xff081722)
        .withValues(alpha: reduceEffects ? .85 : .78),
    drawerFill: const Color(0xff081722)
        .withValues(alpha: reduceEffects ? .95 : .92),
    drawerEdge: const Color(0xffe8f6fb).withValues(alpha: .10),
    dialogFill: const Color(0xffcfe9f2).withValues(alpha: .16),
    sheetFill: const Color(0xffcfe9f2).withValues(alpha: .16),
    trench: const Color(0xff04101a).withValues(alpha: .35),
    chartWell: const Color(0xff04101a).withValues(alpha: .45),
    inputWell: const Color(0xff04101a).withValues(alpha: .35),
    inputBorder: const Color(0xffe8f6fb).withValues(alpha: .12),
    accentBright: const Color(0xff8fd8ee),
    accentTint: const Color(0xff49afd0).withValues(alpha: .16),
    positive: const Color(0xff2ed573),
    negative: const Color(0xffef5f6b),
    textPrimary: const Color(0xffeaf6fa),
    textSecondary: const Color(0xff9fc2ce),
    textTertiary: const Color(0xff6e93a2),
    rowRule: const Color(0xffe8f6fb).withValues(alpha: .07),
    headerRule: const Color(0xffe8f6fb).withValues(alpha: .12),
    shelfFill: const Color(0xffeaf6fa).withValues(alpha: .07),
    shelfRule: const Color(0xff49afd0).withValues(alpha: .30),
    chartLine: const Color(0xffeaf6fa),
    chartArea: const Color(0xff49afd0).withValues(alpha: .22),
    zeroBaseline: const Color(0xff8fd8ee).withValues(alpha: .50),
    stackTrace: const Color(0xff8fd8ee),
    gridLine: const Color(0xffe8f6fb).withValues(alpha: .06),
    axisLabel: const Color(0xff6e93a2),
    scrim: const Color(0xff020a0f).withValues(alpha: .55),
    reduceEffects: reduceEffects,
  );

  /// Light "Seichtes Wasser" — the same grammar inverted (CONVERGED §3).
  factory GlassTokens.light({bool reduceEffects = false}) => GlassTokens(
    canvasTop: const Color(0xffeaf3f6),
    canvasBottom: const Color(0xfff5f9fb),
    glowTeal: const Color(0xff0e5a6e).withValues(alpha: .08),
    glowDeep: const Color(0xff123b4a).withValues(alpha: .08),
    glowCyan: const Color(0xff1e6e86).withValues(alpha: .08),
    tintTop: Colors.white.withValues(alpha: .55),
    tintMid: Colors.white.withValues(alpha: .48),
    tintBottom: Colors.white.withValues(alpha: .42),
    border: Colors.white.withValues(alpha: .65),
    specular: Colors.white.withValues(alpha: .40),
    bottomShade: const Color(0xff123b4a).withValues(alpha: .12),
    shadowDeep: const Color(0xff123b4a).withValues(alpha: .06),
    shadowTight: const Color(0xff123b4a).withValues(alpha: .10),
    cardSurface: Colors.white.withValues(alpha: .55),
    appBarFill: const Color(0xffeaf3f6)
        .withValues(alpha: reduceEffects ? .90 : .80),
    drawerFill: Colors.white.withValues(alpha: reduceEffects ? .95 : .90),
    drawerEdge: const Color(0xff9fc2ce).withValues(alpha: .25),
    dialogFill: Colors.white.withValues(alpha: .55),
    sheetFill: Colors.white.withValues(alpha: .55),
    trench: Colors.white.withValues(alpha: .50),
    chartWell: Colors.white.withValues(alpha: .50),
    inputWell: Colors.white.withValues(alpha: .50),
    inputBorder: const Color(0xff9fc2ce).withValues(alpha: .35),
    accentBright: const Color(0xff2e7fa0),
    accentTint: const Color(0xff2e7fa0).withValues(alpha: .12),
    positive: const Color(0xff1e9e5a),
    negative: const Color(0xffc94553),
    textPrimary: const Color(0xff0f2530),
    textSecondary: const Color(0xff4a6673),
    textTertiary: const Color(0xff5f7684),
    rowRule: const Color(0xff0a1219).withValues(alpha: .08),
    headerRule: const Color(0xff0a1219).withValues(alpha: .14),
    shelfFill: const Color(0xff0a1219).withValues(alpha: .05),
    shelfRule: const Color(0xff2e7fa0).withValues(alpha: .35),
    chartLine: const Color(0xff1d5e78),
    chartArea: const Color(0xff2e7fa0).withValues(alpha: .18),
    zeroBaseline: const Color(0xff2e7fa0).withValues(alpha: .55),
    stackTrace: const Color(0xff2e7fa0),
    gridLine: const Color(0xff0a1219).withValues(alpha: .06),
    axisLabel: const Color(0xff5f7684),
    scrim: const Color(0xff123b4a).withValues(alpha: .30),
    reduceEffects: reduceEffects,
  );

  @override
  GlassTokens copyWith({
    Color? canvasTop,
    Color? canvasBottom,
    Color? glowTeal,
    Color? glowDeep,
    Color? glowCyan,
    Color? tintTop,
    Color? tintMid,
    Color? tintBottom,
    Color? border,
    Color? specular,
    Color? bottomShade,
    Color? shadowDeep,
    Color? shadowTight,
    Color? cardSurface,
    Color? appBarFill,
    Color? drawerFill,
    Color? drawerEdge,
    Color? dialogFill,
    Color? sheetFill,
    Color? trench,
    Color? chartWell,
    Color? inputWell,
    Color? inputBorder,
    Color? accentBright,
    Color? accentTint,
    Color? positive,
    Color? negative,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? rowRule,
    Color? headerRule,
    Color? shelfFill,
    Color? shelfRule,
    Color? chartLine,
    Color? chartArea,
    Color? zeroBaseline,
    Color? stackTrace,
    Color? gridLine,
    Color? axisLabel,
    Color? scrim,
    bool? reduceEffects,
  }) => GlassTokens(
    canvasTop: canvasTop ?? this.canvasTop,
    canvasBottom: canvasBottom ?? this.canvasBottom,
    glowTeal: glowTeal ?? this.glowTeal,
    glowDeep: glowDeep ?? this.glowDeep,
    glowCyan: glowCyan ?? this.glowCyan,
    tintTop: tintTop ?? this.tintTop,
    tintMid: tintMid ?? this.tintMid,
    tintBottom: tintBottom ?? this.tintBottom,
    border: border ?? this.border,
    specular: specular ?? this.specular,
    bottomShade: bottomShade ?? this.bottomShade,
    shadowDeep: shadowDeep ?? this.shadowDeep,
    shadowTight: shadowTight ?? this.shadowTight,
    cardSurface: cardSurface ?? this.cardSurface,
    appBarFill: appBarFill ?? this.appBarFill,
    drawerFill: drawerFill ?? this.drawerFill,
    drawerEdge: drawerEdge ?? this.drawerEdge,
    dialogFill: dialogFill ?? this.dialogFill,
    sheetFill: sheetFill ?? this.sheetFill,
    trench: trench ?? this.trench,
    chartWell: chartWell ?? this.chartWell,
    inputWell: inputWell ?? this.inputWell,
    inputBorder: inputBorder ?? this.inputBorder,
    accentBright: accentBright ?? this.accentBright,
    accentTint: accentTint ?? this.accentTint,
    positive: positive ?? this.positive,
    negative: negative ?? this.negative,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textTertiary: textTertiary ?? this.textTertiary,
    rowRule: rowRule ?? this.rowRule,
    headerRule: headerRule ?? this.headerRule,
    shelfFill: shelfFill ?? this.shelfFill,
    shelfRule: shelfRule ?? this.shelfRule,
    chartLine: chartLine ?? this.chartLine,
    chartArea: chartArea ?? this.chartArea,
    zeroBaseline: zeroBaseline ?? this.zeroBaseline,
    stackTrace: stackTrace ?? this.stackTrace,
    gridLine: gridLine ?? this.gridLine,
    axisLabel: axisLabel ?? this.axisLabel,
    scrim: scrim ?? this.scrim,
    reduceEffects: reduceEffects ?? this.reduceEffects,
  );

  @override
  GlassTokens lerp(covariant GlassTokens? other, double t) {
    if (other == null) return this;
    return GlassTokens(
      canvasTop: Color.lerp(canvasTop, other.canvasTop, t)!,
      canvasBottom: Color.lerp(canvasBottom, other.canvasBottom, t)!,
      glowTeal: Color.lerp(glowTeal, other.glowTeal, t)!,
      glowDeep: Color.lerp(glowDeep, other.glowDeep, t)!,
      glowCyan: Color.lerp(glowCyan, other.glowCyan, t)!,
      tintTop: Color.lerp(tintTop, other.tintTop, t)!,
      tintMid: Color.lerp(tintMid, other.tintMid, t)!,
      tintBottom: Color.lerp(tintBottom, other.tintBottom, t)!,
      border: Color.lerp(border, other.border, t)!,
      specular: Color.lerp(specular, other.specular, t)!,
      bottomShade: Color.lerp(bottomShade, other.bottomShade, t)!,
      shadowDeep: Color.lerp(shadowDeep, other.shadowDeep, t)!,
      shadowTight: Color.lerp(shadowTight, other.shadowTight, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      appBarFill: Color.lerp(appBarFill, other.appBarFill, t)!,
      drawerFill: Color.lerp(drawerFill, other.drawerFill, t)!,
      drawerEdge: Color.lerp(drawerEdge, other.drawerEdge, t)!,
      dialogFill: Color.lerp(dialogFill, other.dialogFill, t)!,
      sheetFill: Color.lerp(sheetFill, other.sheetFill, t)!,
      trench: Color.lerp(trench, other.trench, t)!,
      chartWell: Color.lerp(chartWell, other.chartWell, t)!,
      inputWell: Color.lerp(inputWell, other.inputWell, t)!,
      inputBorder: Color.lerp(inputBorder, other.inputBorder, t)!,
      accentBright: Color.lerp(accentBright, other.accentBright, t)!,
      accentTint: Color.lerp(accentTint, other.accentTint, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      rowRule: Color.lerp(rowRule, other.rowRule, t)!,
      headerRule: Color.lerp(headerRule, other.headerRule, t)!,
      shelfFill: Color.lerp(shelfFill, other.shelfFill, t)!,
      shelfRule: Color.lerp(shelfRule, other.shelfRule, t)!,
      chartLine: Color.lerp(chartLine, other.chartLine, t)!,
      chartArea: Color.lerp(chartArea, other.chartArea, t)!,
      zeroBaseline: Color.lerp(zeroBaseline, other.zeroBaseline, t)!,
      stackTrace: Color.lerp(stackTrace, other.stackTrace, t)!,
      gridLine: Color.lerp(gridLine, other.gridLine, t)!,
      axisLabel: Color.lerp(axisLabel, other.axisLabel, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      reduceEffects: t < .5 ? reduceEffects : other.reduceEffects,
    );
  }
}

/// Frosted-glass surface: bounded [BackdropFilter] blur underneath a
/// translucent cool-tint fill, a 1 px hairline border, the bright top specular
/// edge + bottom inner shade and the signature deep/tight shadow pair.
///
/// With `Schatten / Transparenz reduzieren` the blur is replaced by a flat
/// tinted fill (CONVERGED §7); the layout stays identical.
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
    this.margin = const EdgeInsets.only(bottom: 12),
    this.radius = 10,
    this.grouped = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context)!;
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(color: t.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: t.shadowDeep,
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: t.shadowTight,
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: t.reduceEffects
            ? _fill(t, child)
            : (grouped
                  ? BackdropFilter.grouped(
                      filterConfig: _frost,
                      child: _fill(t, child),
                    )
                  : BackdropFilter(
                      filterConfig: _frost,
                      child: _fill(t, child),
                    )),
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

  /// Cool-tint fill with the two inset depth cues: a bright specular line
  /// along the top edge and a deep shade along the bottom edge.
  Widget _fill(GlassTokens t, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [t.tintTop, t.tintMid, t.tintBottom],
      ),
      border: Border(
        top: BorderSide(color: t.specular, width: 1),
        bottom: BorderSide(color: t.bottomShade, width: 1),
      ),
    ),
    child: child,
  );
}

/// Glass treatment for the app bar: flat near-opaque canvas tint, top sheen
/// and a hairline bottom edge. Intended for `AppBar.flexibleSpace` (the bar
/// stretches it to the full bar size). No backdrop blur: the device-review
/// pass measured a saturated seam along a bounded blur's bottom edge on every
/// page, and the near-opaque fill makes the frost invisible anyway. The bar
/// background itself carries the same flat tint in the glass theme so the
/// whole bar (including the tab row) stays tinted.
class GlassAppBarSheen extends StatelessWidget {
  const GlassAppBarSheen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) return const SizedBox.shrink();
    final panel = Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.headerRule)),
      ),
      child: t.reduceEffects
          ? const SizedBox.expand()
          : DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x1aFFFFFF), Color(0x00FFFFFF)],
                  stops: [0, .4],
                ),
              ),
              child: const SizedBox.expand(),
            ),
    );
    // No backdrop blur here on purpose: the device-review pass measured a
    // saturated seam along the blur region's bottom edge (app bar/body
    // boundary) on every page. The bar fill is near-opaque (0.78) anyway, so
    // the flat tint + hairline + sheen carry the treatment without the blur.
    return panel;
  }
}

/// The single ambient glow field behind the page content: one cyan/teal hue
/// family, STATIC (no drift), alpha capped at 0.20 (CONVERGED §3/§6). Wrapped
/// in a [RepaintBoundary] because it never repaints.
class GlassGlow extends StatelessWidget {
  const GlassGlow({super.key});

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) return const SizedBox.shrink();
    return RepaintBoundary(
      child: Stack(
        children: [
          Positioned(left: -70, top: 24, child: _glow(t.glowTeal, 280)),
          Positioned(right: -90, bottom: -60, child: _glow(t.glowDeep, 320)),
          Positioned(right: -40, top: 320, child: _glow(t.glowCyan, 240)),
        ],
      ),
    );
  }

  Widget _glow(Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
      ),
    ),
  );
}

/// Recessed "trench" well: a darker inset panel that separates stored data
/// (metric grids, tables, chart plots) from the chrome around it
/// (CONVERGED §5/§8). [chart] uses the deeper chart-well alpha.
class GlassWell extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool chart;
  const GlassWell({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(8),
    this.chart = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) return child;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: chart ? t.chartWell : t.trench,
        borderRadius: BorderRadius.circular(10),
      ),
      child: child,
    );
  }
}

/// Glass drawer panel: bounded frost, darker-than-cards fill ("below the
/// waterline") and a right-edge hairline. The scrim carries the depth.
class GlassDrawerPanel extends StatelessWidget {
  final Widget child;
  const GlassDrawerPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) return child;
    final panel = Container(
      decoration: BoxDecoration(
        color: t.drawerFill,
        border: Border(right: BorderSide(color: t.drawerEdge)),
      ),
      child: child,
    );
    if (t.reduceEffects) return panel;
    return BackdropFilter(
      filterConfig: ImageFilterConfig.blur(
        sigmaX: 28,
        sigmaY: 28,
        bounded: true,
      ),
      child: panel,
    );
  }
}

/// The only solid surface: a solid accent FAB with a white top sheen and a
/// muted cyan glow shadow (CONVERGED §5, toned down per owner review). Press
/// feedback scales to 0.94. Without the glass design this is the plain theme
/// [FloatingActionButton], pixel-identical to today.
class GlassFab extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  const GlassFab({super.key, required this.onPressed, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) {
      return FloatingActionButton(onPressed: onPressed, child: child);
    }
    return _GlassFabBody(tokens: t, onPressed: onPressed, child: child);
  }
}

class _GlassFabBody extends StatefulWidget {
  final GlassTokens tokens;
  final VoidCallback? onPressed;
  final Widget child;
  const _GlassFabBody({
    required this.tokens,
    required this.onPressed,
    required this.child,
  });

  @override
  State<_GlassFabBody> createState() => _GlassFabBodyState();
}

class _GlassFabBodyState extends State<_GlassFabBody> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? .94 : 1,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: glassAccent,
            boxShadow: [
              // Owner review: the FAB glow read too bright — halved alpha and
              // a tighter blur keep the "solid surface" cue without the halo.
              BoxShadow(
                color: glassAccent.withValues(alpha: _pressed ? .30 : .16),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
                  stops: [0, .45],
                ),
              ),
              child: IconTheme(
                data: const IconThemeData(color: Colors.white),
                child: Center(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted [GlassCard] when the glass design is active, otherwise the previous
/// opaque [Card] with the same margin — for screens outside `main.dart`
/// (settings, import history, player stats) that build plain cards.
Widget glassSurface(
  BuildContext context, {
  required Widget child,
  EdgeInsetsGeometry? margin,
}) {
  if (tokensOf(context) == null) {
    return Card(
      margin: margin ?? const EdgeInsets.only(bottom: 14),
      child: child,
    );
  }
  return GlassCard(
    margin: margin ?? const EdgeInsets.only(bottom: 12),
    child: child,
  );
}