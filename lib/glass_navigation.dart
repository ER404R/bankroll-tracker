import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'glass.dart';

/// Drawer navigation: flat, strict poker ledger. Selection is marked only by
/// a 3x22 mint bar flush at the far left, a filled mint icon and a bold label.
class GlassNavigation extends StatelessWidget {
  const GlassNavigation({
    super.key,
    required this.page,
    required this.onPage,
    required this.onManageGames,
    required this.onSettings,
    required this.onAccount,
    required this.onBugReport,
  });

  final int page;
  final ValueChanged<int> onPage;
  final VoidCallback onManageGames;
  final VoidCallback onSettings;
  final VoidCallback onAccount;
  final VoidCallback onBugReport;

  // One axis: bar(3) + indent(16) + icon(22) + gap(16) = text at x=57.
  static const double _indent = 16;
  static const double _icon = 22;
  static const double _gap = 16;

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context)!;
    final mint = Theme.of(context).colorScheme.primary;
    final muted = t.textSecondary;

    Widget row({
      required IconData icon,
      IconData? activeIcon,
      required String label,
      required VoidCallback onTap,
      bool selected = false,
      Color? labelColor,
    }) {
      final fg = selected ? mint : muted;
      return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                SizedBox(
                  width: 3,
                  height: 22,
                  child: ColoredBox(
                    color: selected ? mint : Colors.transparent,
                  ),
                ),
                const SizedBox(width: _indent),
                Icon(
                  selected ? activeIcon ?? icon : icon,
                  size: _icon,
                  color: fg,
                ),
                const SizedBox(width: _gap),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? t.textPrimary
                            : labelColor ?? t.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget divider() => Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: _indent),
      color: t.headerRule,
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Chip centered on the icon axis; wordmark on the text axis.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 20, 0, 14),
                    child: Row(
                      children: [
                        const SizedBox(width: 14),
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: CustomPaint(
                            size: const Size(32, 32),
                            painter: _ChipPainter(
                              ring: mint,
                              inner: muted,
                              center: mint,
                            ),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: Text(
                              'Bankroll Tracker',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: t.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        row(
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home,
                          label: 'Home',
                          selected: page == 0,
                          onTap: () => onPage(0),
                        ),
                        row(
                          icon: Icons.account_balance_wallet_outlined,
                          activeIcon: Icons.account_balance_wallet,
                          label: 'Bankroll',
                          selected: page == 1,
                          onTap: () => onPage(1),
                        ),
                        row(
                          icon: Icons.play_circle_outline,
                          activeIcon: Icons.play_circle_filled,
                          label: 'Live Session',
                          selected: page == 2,
                          onTap: () => onPage(2),
                        ),
                        row(
                          icon: Icons.people_outline,
                          activeIcon: Icons.people,
                          label: 'Players',
                          selected: page == 3,
                          onTap: () => onPage(3),
                        ),
                        row(
                          icon: Icons.tune_outlined,
                          label: 'Spiele verwalten',
                          onTap: onManageGames,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        row(
                          icon: Icons.settings_outlined,
                          label: 'Settings',
                          labelColor: muted,
                          onTap: onSettings,
                        ),
                        row(
                          icon: Icons.person_outline,
                          label: 'Account',
                          labelColor: muted,
                          onTap: onAccount,
                        ),
                        row(
                          icon: Icons.bug_report_outlined,
                          label: 'Bug Report',
                          labelColor: muted,
                          onTap: onBugReport,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Poker-chip emblem: segmented outer ring, hairline inner ring, diamond.
class _ChipPainter extends CustomPainter {
  const _ChipPainter({
    required this.ring,
    required this.inner,
    required this.center,
  });

  final Color ring;
  final Color inner;
  final Color center;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 3;
    final deg = math.pi / 180;

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = ring;
    for (var i = 0; i < 8; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        (i * 45 + 12.5) * deg,
        20 * deg,
        false,
        edge,
      );
    }

    canvas.drawCircle(
      c,
      r - 7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = inner,
    );

    const d = 5.0;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - d)
        ..lineTo(c.dx + d, c.dy)
        ..lineTo(c.dx, c.dy + d)
        ..lineTo(c.dx - d, c.dy)
        ..close(),
      Paint()
        ..style = PaintingStyle.fill
        ..color = center,
    );
  }

  @override
  bool shouldRepaint(_ChipPainter old) =>
      old.ring != ring || old.inner != inner || old.center != center;
}
