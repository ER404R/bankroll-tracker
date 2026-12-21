import 'package:flutter/material.dart';

import 'domain.dart';
import 'repository.dart';

/// Minimal player reference used across the staking UI. The real Players store
/// (B0 foundation) is wired at integration — see [loadPlayers] below.
class PlayerRef {
  final String id;
  final String name;
  const PlayerRef({required this.id, required this.name});

  factory PlayerRef.fromJson(Json j) =>
      PlayerRef(id: j['id'].toString(), name: (j['name'] ?? '').toString());

  Json toJson() => {'id': id, 'name': name};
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
List<PlayerDealStat> playerDealStats(
  List<PlayerRef> players,
  List<Entry> entries,
) {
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
      final id = e.s('playerId');
      if (id.isEmpty) continue;
      final s = stat(id);
      final cost = e.n('cost');
      final ret = e.n('return');
      s.given += cost;
      s.received += ret;
      s.deals++;
      if (e.data['open'] == true) s.open++;
      final net = ret - cost;
      if (net > 0) {
        s.wins++;
      } else if (net < 0) {
        s.losses++;
      }
    } else {
      final backers = (e.data['stakingBackers'] as List? ?? const []);
      if (backers.isEmpty) continue;
      for (final b in backers) {
        if (b is! Map) continue;
        final id = b['playerId']?.toString();
        if (id == null || id.isEmpty) continue;
        final s = stat(id);
        s.backerStake += (b['amount'] as num?)?.toInt() ?? 0;
        s.backerDeals++;
        s.backerMyResult += e.profit();
      }
    }
  }
  final list = result.values.toList()
    ..sort((a, b) => a.player.name.compareTo(b.player.name));
  return list;
}

/// INTEGRATION POINT (B0 foundation): replace the body with the real Players
/// store. Until then it reads the (currently empty) `player` definition
/// category so every UI surface degrades gracefully instead of crashing.
Future<List<PlayerRef>> loadPlayers(LedgerRepository repo) async {
  final defs = await repo.definitions('player');
  return defs.map(PlayerRef.fromJson).toList();
}

const _positive = Color(0xff21da16), _negative = Color(0xfff15d6b);

/// Renders per-player staking statistics. Used by the Players page in main.dart
/// and directly by widget tests. [money] formats exact 1/10000 amounts.
class PlayersStatsView extends StatelessWidget {
  final List<PlayerDealStat> stats;
  final String Function(int) money;
  const PlayersStatsView({super.key, required this.stats, required this.money});

  Widget _line(String label, Widget value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        value,
      ],
    ),
  );

  Widget _money(int n, {bool colored = false}) => Text(
    money(n),
    style: TextStyle(
      color: colored
          ? (n < 0
                ? _negative
                : n > 0
                ? _positive
                : null)
          : null,
      fontWeight: colored ? FontWeight.w600 : FontWeight.normal,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Noch keine Staking-Beziehungen. Spieler erscheinen hier, sobald sie in Staking-Einträgen vorkommen.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.blueGrey),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in stats)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.player.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _line('Gegeben (ich backinge)', _money(s.given)),
                  _line('Erhalten', _money(s.received)),
                  _line('Netto', _money(s.net, colored: true)),
                  _line(
                    'Deals',
                    Text(
                      '${s.deals} · ${s.wins}W / ${s.losses}L'
                      '${s.open > 0 ? ' · ${s.open} offen' : ''}',
                    ),
                  ),
                  if (s.backerDeals > 0) ...[
                    const Divider(),
                    _line(
                      'Backet mich',
                      Text('${s.backerDeals}× · ${money(s.backerStake)}'),
                    ),
                    _line(
                      'Mein Ergebnis dort',
                      _money(s.backerMyResult, colored: true),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
