import 'package:flutter/material.dart';

import 'domain.dart';
import 'glass.dart';

/// Keep cash blue and tournaments gold, with darker ink on pale surfaces.
Color gameTypeColor(BuildContext context, {required bool tournament}) {
  final t = tokensOf(context);
  if (t == null) {
    return tournament ? const Color(0xffffcc32) : const Color(0xff49afd0);
  }
  if (!tournament) return t.accentBright;
  return Theme.of(context).brightness == Brightness.light
      ? const Color(0xff886000)
      : const Color(0xffffd260);
}

String sessionGameLabel(Entry entry, Json? game) {
  if (!entry.session) {
    if (isTransfer(entry.kind)) {
      return entry.transfer < 0 ? 'Auszahlung' : 'Einzahlung';
    }
    return entryKindLabel(entry.kind);
  }
  final rawName = (game?['name'] as String?) ?? 'Spiel';
  final name = rawName
      .replaceFirst(RegExp(r'^(NL|PL|FL)\s+', caseSensitive: false), '')
      .replaceFirst(RegExp(r'\s+\d+[,.]?\d*\s*/\s*\d+[,.]?\d*\s*$'), '')
      .trim();
  final rawLimit = '${game?['limit'] ?? 'NL'}';
  final limit = switch (rawLimit) {
    'No Limit' => 'NL',
    'Pot Limit' => 'PL',
    'Fixed Limit' => 'FL',
    _ => rawLimit,
  };
  final symbol =
      {'EUR': '€', 'USD': r'$', 'GBP': '£', 'CHF': 'CHF '}[entry.currency] ??
      '${entry.currency} ';
  String compact(int n) => moneyInput(n).replaceFirst(RegExp(r',00$'), '');
  if (entry.kind == kinds[0]) {
    final bb = entry.data.containsKey('bigBlind')
        ? entry.n('bigBlind')
        : (game?['bigBlind'] as num?)?.toInt() ?? 0;
    final sb = entry.data.containsKey('smallBlind')
        ? entry.n('smallBlind')
        : (game?['smallBlind'] as num?)?.toInt() ?? defaultSmallBlind(bb);
    return '$symbol${compact(sb)}/${compact(bb)} $limit $name';
  }
  if (entry.poker) return '$symbol${compact(entry.n('buyIn'))} $limit $name';
  return '$name · ${entry.kind}';
}

/// The same compact two-line header is used in history and expanded Home
/// cards. Scale long dates and results before they crowd out the stakes.
class SessionSummary extends StatelessWidget {
  final String title, location, date, result;
  final String kind;
  final int outcome;
  const SessionSummary({
    super.key,
    required this.title,
    required this.location,
    required this.date,
    required this.result,
    required this.kind,
    required this.outcome,
  });

  @override
  Widget build(BuildContext context) {
    final tournament = kind == kinds[1] || kind == kinds[2];
    final transfer = isTransfer(kind);
    final t = tokensOf(context);
    final iconColor = kind == 'Staking' || transfer
        ? t?.textSecondary ?? const Color(0xff8a77d6)
        : gameTypeColor(context, tournament: tournament);
    final icon = Icon(
      kind == 'Staking'
          ? Icons.handshake_outlined
          : transfer
          ? Icons.swap_vert_circle_outlined
          : Icons.monetization_on_outlined,
      color: iconColor,
      size: 15,
    );
    final outcomeColor = outcome < 0
        ? t?.negative ?? const Color(0xfff15d6b)
        : outcome > 0
        ? t?.positive ?? const Color(0xff21da16)
        : t?.textSecondary;
    final amount = Text(
      result,
      maxLines: 1,
      style: TextStyle(
        fontSize: t == null ? 13 : 17,
        height: 1.25,
        letterSpacing: t == null ? null : -.2,
        fontWeight: t == null ? null : FontWeight.w700,
        color: outcomeColor,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget trailing(Widget child, double fraction) => t == null
            ? child
            : ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * fraction,
                ),
                child: FittedBox(fit: BoxFit.scaleDown, child: child),
              );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                icon,
                SizedBox(width: t == null ? 4 : 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: t == null ? 13 : 15,
                      height: 1.25,
                      fontWeight: t == null ? null : FontWeight.w600,
                      letterSpacing: t == null ? null : -.1,
                      color: t?.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                trailing(amount, .46),
              ],
            ),
            SizedBox(height: t == null ? 2 : 3),
            Row(
              children: [
                // Indented past the icon so the second line aligns with the title.
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: t == null ? 0 : 21),
                    child: Text(
                      location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        color: t?.textSecondary,
                        letterSpacing: t == null ? null : 0,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                trailing(
                  Text(
                    date,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.25,
                      color: t?.textSecondary,
                      letterSpacing: t == null ? null : 0,
                    ),
                  ),
                  .62,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
