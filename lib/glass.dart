import 'package:flutter/material.dart';

/// Only registered when the glass preference is on. A null result keeps the
/// classic appearance.
GlassTokens? tokensOf(BuildContext context) =>
    Theme.of(context).extension<GlassTokens>();

class GlassTokens extends ThemeExtension<GlassTokens> {
  /// Flat canvas colour (dark "Tiefsee" / light "Seichtes Wasser").
  final Color canvasTop;

  /// Fine muted hairline for card borders and recessed inputs.
  final Color border;

  /// Flat card tint; translucent by default, fully opaque with
  /// `reduceEffects` (theme card fill and [GlassCard] share it).
  final Color cardSurface;

  /// FAB lens: flat deep petrol fill, pale glyph tint, 1 px light-slate-teal
  /// border ring.
  final Color fabTop, fabIcon, fabBorder;

  /// App bar, drawer, dialog/sheet fills (all solid).
  final Color appBarFill, drawerFill, drawerEdge, dialogFill, sheetFill;

  /// Recessed wells: trench (metrics/tables), chart plot area, input fields.
  final Color trench, chartWell, inputWell, inputBorder;

  /// Accents and financial outcome colours.
  final Color accentBright;
  final Color positive, negative;

  /// Text hierarchy.
  final Color textPrimary, textSecondary, textTertiary;

  /// Table rules and the totals shelf.
  final Color rowRule, headerRule, shelfFill, shelfRule;

  /// Chart painting tokens (line, area, zero baseline, stack trace, grid, axes).
  final Color chartLine,
      chartArea,
      zeroBaseline,
      stackTrace,
      gridLine,
      axisLabel;

  /// Modal scrim (dialogs/sheets).
  final Color scrim;

  /// `Transparenz reduzieren`: fully opaque surfaces.
  final bool reduceEffects;

  const GlassTokens({
    required this.canvasTop,
    required this.border,
    required this.cardSurface,
    required this.fabTop,
    required this.fabIcon,
    required this.fabBorder,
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

  /// Dark "Tiefsee" — the default palette. Card tint composites over the
  /// canvas to a dark slate-teal (~#122a37) at .9 alpha.
  factory GlassTokens.dark({bool reduceEffects = false}) => GlassTokens(
    canvasTop: const Color(0xff081722),
    border: const Color(0xff2a4856),
    cardSurface: const Color(0xff132c39)
        .withValues(alpha: reduceEffects ? 1 : .9),
    fabTop: const Color(0xff155365),
    fabIcon: const Color(0xffdcf5ec),
    fabBorder: const Color(0xff4a7887),
    appBarFill: const Color(0xff081722),
    drawerFill: const Color(0xff0e222e),
    drawerEdge: const Color(0xff24404c),
    dialogFill: const Color(0xff113c4a),
    sheetFill: const Color(0xff113c4a),
    trench: const Color(0xff05131c),
    chartWell: const Color(0xff04101a),
    inputWell: const Color(0xff05131c),
    inputBorder: const Color(0xff26424e),
    accentBright: const Color(0xff8fd8ee),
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
    zeroBaseline: const Color(0xff8fd8ee).withValues(alpha: .60),
    stackTrace: const Color(0xff8fd8ee),
    gridLine: const Color(0xffe8f6fb).withValues(alpha: .10),
    axisLabel: const Color(0xff8faebc),
    scrim: const Color(0xff020a0f).withValues(alpha: .55),
    reduceEffects: reduceEffects,
  );

  /// Light "Seichtes Wasser" — the same grammar on a near-white canvas.
  factory GlassTokens.light({bool reduceEffects = false}) => GlassTokens(
    canvasTop: const Color(0xffeaf3f6),
    border: const Color(0xffd0dfe5),
    cardSurface: Colors.white.withValues(alpha: reduceEffects ? 1 : .9),
    fabTop: const Color(0xff155365),
    fabIcon: const Color(0xffeefaf5),
    fabBorder: const Color(0xff7fa3b0),
    appBarFill: const Color(0xffeaf3f6),
    drawerFill: const Color(0xfff4f9fb),
    drawerEdge: const Color(0xffc9d8de),
    dialogFill: const Color(0xfff7fbfd),
    sheetFill: const Color(0xfff7fbfd),
    trench: const Color(0xffe2ecf0),
    chartWell: const Color(0xffdce7ec),
    inputWell: const Color(0xffe2ecf0),
    inputBorder: const Color(0xffc3d4da),
    accentBright: const Color(0xff2e7fa0),
    positive: const Color(0xff08713f),
    negative: const Color(0xffb02539),
    textPrimary: const Color(0xff0f2530),
    textSecondary: const Color(0xff4a6673),
    textTertiary: const Color(0xff5f7684),
    rowRule: const Color(0xff0a1219).withValues(alpha: .08),
    headerRule: const Color(0xff0a1219).withValues(alpha: .14),
    shelfFill: const Color(0xff0a1219).withValues(alpha: .05),
    shelfRule: const Color(0xff2e7fa0).withValues(alpha: .35),
    chartLine: const Color(0xff1d5e78),
    chartArea: const Color(0xff2e7fa0).withValues(alpha: .18),
    zeroBaseline: const Color(0xff2e7fa0).withValues(alpha: .62),
    stackTrace: const Color(0xff2e7fa0),
    gridLine: const Color(0xff0a1219).withValues(alpha: .10),
    axisLabel: const Color(0xff4a6673),
    scrim: const Color(0xff123b4a).withValues(alpha: .30),
    reduceEffects: reduceEffects,
  );

  @override
  GlassTokens copyWith({
    Color? canvasTop,
    Color? border,
    Color? cardSurface,
    Color? fabTop,
    Color? fabIcon,
    Color? fabBorder,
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
    border: border ?? this.border,
    cardSurface: cardSurface ?? this.cardSurface,
    fabTop: fabTop ?? this.fabTop,
    fabIcon: fabIcon ?? this.fabIcon,
    fabBorder: fabBorder ?? this.fabBorder,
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
      border: Color.lerp(border, other.border, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      fabTop: Color.lerp(fabTop, other.fabTop, t)!,
      fabIcon: Color.lerp(fabIcon, other.fabIcon, t)!,
      fabBorder: Color.lerp(fabBorder, other.fabBorder, t)!,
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

/// Flat card: solid slate-teal tint, one fine muted hairline, 9 px radius, no
/// shadow. The tint is translucent over the canvas by default and fully
/// opaque with `reduceEffects` (token-level, no widget branching).
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final double radius;
  const GlassCard({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 12),
    this.radius = 9,
  });

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context)!;
    return Padding(
      padding: margin,
      child: Material(
        color: t.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: t.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// Recessed well: a subtly darker neutral panel that separates stored data
/// (metric grids, tables, chart plots) from the chrome around it.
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
        borderRadius: BorderRadius.circular(5),
      ),
      child: child,
    );
  }
}

/// Solid drawer panel ("below the waterline") with the right-edge hairline.
/// The transparent [Material] above the fill keeps ListTile ink splashes on
/// top of it, so press feedback stays visible.
class GlassDrawerPanel extends StatelessWidget {
  final Widget child;
  const GlassDrawerPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.drawerFill,
        border: Border(right: BorderSide(color: t.drawerEdge)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// The primary action: a flat 54 px rounded-square FAB — solid deep petrol
/// fill, one understated 1 px light-slate-teal border ring, pale glyph at 28.
/// Standard [FloatingActionButton] ink, semantics and press handling;
/// [tooltip] is exposed to screen readers. Without the glass design this is
/// the plain theme [FloatingActionButton], pixel-identical to today.
class GlassFab extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final String? tooltip;
  const GlassFab({
    super.key,
    required this.onPressed,
    required this.child,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (t == null) {
      return FloatingActionButton(
        onPressed: onPressed,
        tooltip: tooltip,
        child: child,
      );
    }
    return SizedBox.square(
      dimension: 54,
      child: FloatingActionButton(
        onPressed: onPressed,
        tooltip: tooltip,
        highlightElevation: 0,
        hoverElevation: 0,
        focusElevation: 0,
        disabledElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: t.fabBorder),
        ),
        child: IconTheme(
          data: IconThemeData(size: 28, color: t.fabIcon),
          child: child,
        ),
      ),
    );
  }
}

/// [GlassCard] when the glass design is active, otherwise the previous opaque
/// [Card] with the same margin — for screens outside `main.dart` (settings,
/// import history, player stats) that build plain cards.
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
