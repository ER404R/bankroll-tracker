import 'package:flutter/material.dart';

import 'domain.dart';
import 'glass.dart';
import 'repository.dart';
import 'staking.dart';

/// Minimal player reference used across the staking UI. Mirrors the real
/// Players store (B0 foundation) loaded via [loadPlayers].
class PlayerRef {
  final String id;
  final String name;
  final bool archived;
  const PlayerRef({
    required this.id,
    required this.name,
    this.archived = false,
  });

  factory PlayerRef.fromJson(Json j) => PlayerRef(
    id: j['id'].toString(),
    name: (j['name'] ?? '').toString(),
    archived: j['archived'] == true,
  );

  Json toJson() => {'id': id, 'name': name, 'archived': archived};
}

/// Resolve a display name for a player id, degrading gracefully when the store
/// is not wired yet or the id is unknown.
String playerName(List<PlayerRef> players, String? id) {
  if (id == null || id.isEmpty) return '—';
  for (final p in players) {
    if (p.id == id) return p.name;
  }
  return 'Unbekannt';
}

/// Aggregated staking statistics for one player, from both directions:
/// - deals I backed (standalone `Staking` entries referencing the player)
/// - deals where the player backs me (tournament `stakingBackers`)
class PlayerDealStat {
  final PlayerRef player;
  PlayerDealStat({required this.player});
  int given = 0; // total I gave (cost)
  int received = 0; // total I received (return)
  int deals = 0; // number of standalone deals
  int wins = 0; // deals with net > 0
  int losses = 0; // deals with net < 0
  int open = 0; // still pending
  int backerStake = 0; // total the player staked into my sessions
  int backerDeals = 0; // tournaments they backed
  int backerMyResult = 0; // my net result across those tournaments
  int get net => received - given;
}

/// Pure aggregation over the current entries, keyed by player id. Exposed so
/// the Players page and its widget tests share one source of truth.
/// [truePerformance] mirrors the app preference: off shows gross backer
/// results instead of the staked share. (Stats deliberately mix currencies;
/// the money formatter decides the display currency.)
List<PlayerDealStat> playerDealStats(
  List<PlayerRef> players,
  List<Entry> entries, {
  bool truePerformance = true,
}) {
  final byId = <String, PlayerRef>{for (final p in players) p.id: p};
  final result = <String, PlayerDealStat>{};
  PlayerDealStat stat(String id) => result.putIfAbsent(
    id,
    () => PlayerDealStat(
      player: byId[id] ?? PlayerRef(id: id, name: 'Unbekannt'),
    ),
  );
  for (final e in entries) {
    if (e.kind == 'Staking') {
      final id = e.s('stakingPlayerId');
      if (id.isEmpty) continue;
      final s = stat(id);
      s.deals++;
      // Open deals stay visible but are excluded from the settled totals
      // (contract §1): only the open count grows until they finalize.
      if (isStakingOpen(e)) {
        s.open++;
        continue;
      }
      final cost = stakingCost(e);
      final ret = stakingReturn(e);
      s.given += cost;
      s.received += ret;
      final net = stakingNet(e);
      if (net > 0) {
        s.wins++;
      } else if (net < 0) {
        s.losses++;
      }
    } else {
      final backers = (e.data['stakingBackers'] as List? ?? const []);
      if (backers.isEmpty) continue;
      // One session counts once per player: duplicate rows for the same
      // backer sum their investments but must not double-count the session
      // or my result. Active and archived players resolve identically
      // through the [players] list.
      final counted = <String>{};
      for (final b in backers) {
        if (b is! Map) continue;
        final id = b['playerId']?.toString();
        if (id == null || id.isEmpty) continue;
        final s = stat(id);
        s.backerStake += (b['amount'] as num?)?.toInt() ?? 0;
        if (counted.add(id)) {
          s.backerDeals++;
          s.backerMyResult += e.profit(truePerformance: truePerformance);
        }
      }
    }
  }
  final list = result.values.toList()
    ..sort((a, b) => a.player.name.compareTo(b.player.name));
  return list;
}

/// Loads the real Players store (B0 foundation) into UI references.
Future<List<PlayerRef>> loadPlayers(LedgerRepository repo) async {
  final ps = await repo.players();
  return ps
      .map((p) => PlayerRef(id: p.id, name: p.name, archived: p.archived))
      .toList();
}

const _positive = Color(0xff21da16), _negative = Color(0xfff15d6b);

/// Renders per-player staking statistics. Used by the Players page in main.dart
/// and directly by widget tests. [money] formats exact 1/10000 amounts.
class PlayersStatsView extends StatelessWidget {
  final List<PlayerDealStat> stats;
  final String Function(int) money;
  const PlayersStatsView({super.key, required this.stats, required this.money});

  Widget _line(String label, Widget value, GlassTokens? t) => Padding(
    padding: EdgeInsets.symmetric(vertical: t == null ? 3 : 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: t == null
                ? null
                : TextStyle(
                    color: t.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
          ),
        ),
        // End-aligned and flexible: short values sit as before, long ones
        // wrap instead of overflowing on narrow screens.
        Flexible(
          child: Align(alignment: Alignment.centerRight, child: value),
        ),
      ],
    ),
  );

  Widget _money(int n, {required bool colored, GlassTokens? t}) => Text(
    money(n),
    style: TextStyle(
      color: colored
          ? (n < 0
                ? t?.negative ?? _negative
                : n > 0
                ? t?.positive ?? _positive
                : t?.textPrimary)
          : t?.textPrimary,
      fontWeight: colored ? FontWeight.w600 : FontWeight.normal,
    ),
  );

  /// One player block. Glass renders inside the surrounding card as a plain
  /// block separated by hairlines (no nested cards); classic keeps its Card.
  Widget _player(PlayerDealStat s, GlassTokens? t) {
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.player.name,
          style: TextStyle(
            fontSize: t == null ? 16 : 15,
            fontWeight: FontWeight.w600,
            letterSpacing: t == null ? null : -.1,
            color: t?.textPrimary,
          ),
        ),
        SizedBox(height: t == null ? 6 : 8),
        _line(
          'Gegeben (ich backinge)',
          _money(s.given, colored: false, t: t),
          t,
        ),
        _line('Erhalten', _money(s.received, colored: false, t: t), t),
        _line('Netto', _money(s.net, colored: true, t: t), t),
        _line(
          'Deals',
          Text(
            '${s.deals} · ${s.wins}W / ${s.losses}L'
            '${s.open > 0 ? ' · ${s.open} offen' : ''}',
            style: t == null ? null : TextStyle(color: t.textPrimary),
          ),
          t,
        ),
        if (s.backerDeals > 0) ...[
          t == null
              ? const Divider()
              : Divider(height: 20, thickness: 1, color: t.rowRule),
          _line(
            'Backet mich',
            Text(
              '${s.backerDeals}× · ${money(s.backerStake)}',
              style: t == null ? null : TextStyle(color: t.textPrimary),
            ),
            t,
          ),
          _line(
            'Mein Ergebnis dort',
            _money(s.backerMyResult, colored: true, t: t),
            t,
          ),
        ],
      ],
    );
    if (t == null) {
      return Card(
        child: Padding(padding: const EdgeInsets.all(12), child: rows),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: rows,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    if (stats.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Noch keine Staking-Beziehungen. Spieler erscheinen hier, sobald sie in Staking-Einträgen vorkommen.',
          textAlign: TextAlign.center,
          style: TextStyle(color: t?.textSecondary ?? Colors.blueGrey),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < stats.length; i++) ...[
          // Glass: one hairline between players; classic keeps card spacing.
          if (i > 0)
            t == null
                ? const SizedBox(height: 12)
                : Container(height: 1, color: t.rowRule),
          _player(stats[i], t),
        ],
      ],
    );
  }
}
