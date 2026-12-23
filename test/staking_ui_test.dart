import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/entry_form.dart';
import 'package:felt_ledger/players_ref.dart';
import 'package:felt_ledger/repository.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Captures saved entries in memory so widget tests can assert persistence.
class _CaptureRepo extends LedgerRepository {
  _CaptureRepo() : super(_UnusedDatabase());
  final saved = <Entry>[];
  final Map<String, List<Json>> defs = {
    'bankroll': [
      {'id': 'bank', 'currency': 'EUR'},
    ],
  };
  @override
  Future<List<Json>> definitions(String category, {List<Entry>? sessions, Json? live}) async =>
      defs[category] ?? [];
  @override
  Future<void> saveEntry(Entry e) async {
    e.validate();
    saved.add(e);
  }

  Json? live;
  @override
  Future<void> startLive(Entry e) async {
    e.validate();
    live = e.data;
  }

  List<Player> playerStore = [];
  @override
  Future<List<Player>> players({bool activeOnly = false}) async => playerStore;

  @override
  Future<dynamic> state(String key) async => key == 'live' ? live : null;
  @override
  Future<List<Entry>> entries() async => saved;
}

const _anna = PlayerRef(id: 'p1', name: 'Anna');
const _ben = PlayerRef(id: 'p2', name: 'Ben');

Future<void> _selectDropdown(
  WidgetTester tester,
  Key key,
  String itemText,
) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.text(itemText).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'staking-others: open deal shows live net, finalize persists contract fields',
    (tester) async {
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [],
              games: [],
              prefs: {},
              players: const [_anna, _ben],
              embedded: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Staking');
      await _selectDropdown(tester, const ValueKey('staking-player'), 'Anna');
      await tester.enterText(find.byKey(const ValueKey('cost')), '30');
      await tester.pumpAndSettle();
      // Open with only a cost: net = 0 - 30 = -30,00.
      await tester.ensureVisible(find.byKey(const ValueKey('staking-open')));
      await tester.tap(find.byKey(const ValueKey('staking-open')));
      await tester.pumpAndSettle();
      expect(find.textContaining('-30,00'), findsWidgets);
      // Finalize: close the open flag and add the return.
      await tester.tap(find.byKey(const ValueKey('staking-open')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('return')), '50');
      await tester.pumpAndSettle();
      expect(find.textContaining('20,00'), findsWidgets);
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.saved.single.kind, 'Staking');
      expect(repo.saved.single.n('stakingBoughtCost'), 300000);
      expect(repo.saved.single.n('stakingBoughtReturn'), 500000);
      expect(repo.saved.single.data['stakingOpen'], false);
      expect(repo.saved.single.s('stakingPlayerId'), 'p1');
      // No generic cost/return/open pollution left behind.
      expect(repo.saved.single.data.containsKey('cost'), isFalse);
      expect(repo.saved.single.data.containsKey('return'), isFalse);
      expect(repo.saved.single.data.containsKey('open'), isFalse);
    },
  );

  testWidgets('being-staked: shares above 100% of the buy-in are rejected', (
    tester,
  ) async {
    final repo = _CaptureRepo();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EntryForm(
            repo: repo,
            bankrolls: await repo.definitions('bankroll'),
            locations: [],
            games: [],
            prefs: {},
            players: const [_anna, _ben],
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectDropdown(tester, const ValueKey('kind'), 'Turnier');
    await tester.enterText(find.byKey(const ValueKey('buyIn')), '100');
    await tester.ensureVisible(find.text('Niemand hat mich gebacket'));
    await tester.tap(find.text('Niemand hat mich gebacket'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      final name = i == 0 ? 'Anna' : 'Ben';
      await tester.ensureVisible(find.byKey(const ValueKey('backer-add')));
      await tester.tap(find.byKey(const ValueKey('backer-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('backer-player-$i')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(ValueKey('backer-amount-$i')), '60');
      await tester.pumpAndSettle();
    }
    // Combined 120% must be refused with a clear message and nothing saved.
    await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
    await tester.tap(find.byKey(const ValueKey('inline-start')));
    await tester.pumpAndSettle();
    expect(find.textContaining('100 % des Buy-ins'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });

  testWidgets('being-staked: rebuy-share flag defaults on and toggles off', (
    tester,
  ) async {
    final repo = _CaptureRepo();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EntryForm(
            repo: repo,
            bankrolls: await repo.definitions('bankroll'),
            locations: [],
            games: [],
            prefs: {},
            players: const [_anna],
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectDropdown(tester, const ValueKey('kind'), 'Turnier');
    await tester.ensureVisible(find.text('Niemand hat mich gebacket'));
    await tester.tap(find.text('Niemand hat mich gebacket'));
    await tester.pumpAndSettle();
    bool flagValue() => tester
        .widget<SwitchListTile>(find.byKey(const ValueKey('rebuy-share')))
        .value;
    expect(flagValue(), isTrue);
    await tester.ensureVisible(find.byKey(const ValueKey('rebuy-share')));
    await tester.tap(find.byKey(const ValueKey('rebuy-share')));
    await tester.pumpAndSettle();
    expect(flagValue(), isFalse);
  });

  testWidgets(
    'players page renders given/received/net/deals and backer totals',
    (tester) async {
      final entries = [
        Entry({
          'id': 'e1',
          'kind': 'Staking',
          'stakingPlayerId': 'p1',
          'stakingBoughtCost': 300000,
          'stakingBoughtReturn': 500000,
          'start': '2026-01-01T10:00:00',
          'end': '2026-01-01T11:00:00',
        }),
        Entry({
          'id': 'e2',
          'kind': 'Staking',
          'stakingPlayerId': 'p1',
          'stakingBoughtCost': 100000,
          'stakingBoughtReturn': 0,
          'start': '2026-01-02T10:00:00',
          'end': '2026-01-02T11:00:00',
        }),
        Entry({
          'id': 'e3',
          'kind': 'Turnier',
          'buyIn': 1000000,
          'cashOut': 2000000,
          'soldBp': 5000,
          'stakingBackers': [
            {'playerId': 'p2', 'shareBp': 5000, 'amount': 500000},
          ],
          'start': '2026-01-03T10:00:00',
          'end': '2026-01-03T12:00:00',
        }),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlayersStatsView(
              stats: playerDealStats(const [_anna, _ben], entries),
              money: moneyInput,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('Ben'), findsOneWidget);
      // Anna: given 40,00 / received 50,00 / net 10,00 / 2 deals 1W 1L.
      expect(find.textContaining('40,00'), findsWidgets);
      expect(find.textContaining('50,00'), findsWidgets);
      expect(find.text('2 · 1W / 1L'), findsOneWidget);
      // Ben backs a tournament: 1x stake 50,00.
      expect(find.textContaining('1× · 50,00'), findsWidgets);
    },
  );

  testWidgets(
    'being-staked: live tournament start persists backers, share and rebuy flag',
    (tester) async {
      final repo = _CaptureRepo();
      const location = {
        'id': 'loc',
        'name': 'Test',
        'room': 'Home Game',
        'currency': 'EUR',
      };
      const game = {
        'id': 'game',
        'name': 'Main Event',
        'gameType': 'tournament',
        'bigBlind': 1000,
        'smallBlind': 500,
        'limit': 'NL',
        'currency': 'EUR',
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [location],
              games: [game],
              prefs: {},
              players: const [_anna],
              embedded: true,
              live: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Turnier');
      await tester.ensureVisible(find.text('Location wählen'));
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w is DropdownButtonFormField<String> &&
              w.key.toString().contains('location-'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Test (Home Game').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Spiel wählen'));
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w is DropdownButtonFormField<String> &&
              w.key.toString().contains('game-'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Main Event').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('buyIn')));
      await tester.enterText(find.byKey(const ValueKey('buyIn')), '100');
      // Being-staked panel is shown directly for a live tournament.
      await tester.ensureVisible(find.byKey(const ValueKey('backer-add')));
      await tester.tap(find.byKey(const ValueKey('backer-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('backer-player-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anna').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('backer-amount-0')),
        '40',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.live, isNotNull);
      expect(repo.live!['kind'], 'Turnier');
      expect((repo.live!['stakingBackers'] as List).single['shareBp'], 4000);
      expect(repo.live!['soldBp'], 4000);
      expect(repo.live!['stakingRebuyShare'], true);
    },
  );

  test('loadPlayers maps the real Players store into PlayerRefs', () async {
    final repo = _CaptureRepo()
      ..playerStore = [
        const Player(id: 'p1', name: 'Anna'),
        const Player(id: 'p2', name: 'Ben', archived: true),
      ];
    final ps = await loadPlayers(repo);
    expect(ps.map((p) => p.id).toList(), ['p1', 'p2']);
    expect(ps.map((p) => p.name).toList(), ['Anna', 'Ben']);
    expect(ps[0].archived, isFalse);
    expect(ps[1].archived, isTrue);
  });

  test('playerDealStats excludes open deals from the settled totals', () {
    final entries = [
      Entry({
        'id': 'o1',
        'kind': 'Staking',
        'stakingPlayerId': 'p1',
        'stakingBoughtCost': 300000,
        'stakingOpen': true,
        'start': '2026-01-01T10:00:00',
        'end': '2026-01-01T11:00:00',
      }),
      Entry({
        'id': 's1',
        'kind': 'Staking',
        'stakingPlayerId': 'p1',
        'stakingBoughtCost': 100000,
        'stakingBoughtReturn': 250000,
        'start': '2026-01-02T10:00:00',
        'end': '2026-01-02T11:00:00',
      }),
    ];
    final s = playerDealStats(const [_anna], entries).single;
    // Settled side only: 10,00 given / 25,00 received, 1 win, 0 losses.
    expect(s.given, 100000);
    expect(s.received, 250000);
    expect(s.net, 150000);
    expect(s.wins, 1);
    expect(s.losses, 0);
    // The open deal stays visible as a count.
    expect(s.open, 1);
  });

  test('playerDealStats counts a duplicate backer row once, summing investments', () {
    const archivedBen = PlayerRef(id: 'p2', name: 'Ben', archived: true);
    final entries = [
      Entry({
        'id': 'dup',
        'kind': 'Turnier',
        'buyIn': 1000000,
        'cashOut': 2000000,
        'soldBp': 5000,
        'stakingBackers': [
          {'playerId': 'p1', 'shareBp': 5000, 'amount': 500000},
          // Duplicate row for the same player: investments sum, the session
          // and my result count once.
          {'playerId': 'p1', 'shareBp': 0, 'amount': 250000},
          {'playerId': 'p2', 'shareBp': 0, 'amount': 0},
        ],
        'start': '2026-01-03T10:00:00',
        'end': '2026-01-03T12:00:00',
      }),
    ];
    final byId = {
      for (final s in playerDealStats(const [_anna, archivedBen], entries))
        s.player.id: s,
    };
    // One session backs Anna: not two. The 50,00 + 25,00 investments still
    // sum, and my 50,00 result (base 100,00 at 50 % sold) counts once.
    expect(byId['p1']!.backerDeals, 1);
    expect(byId['p1']!.backerStake, 750000);
    expect(byId['p1']!.backerMyResult, 500000);
    // Archived players resolve and count identically.
    expect(byId['p2']!.backerDeals, 1);
    expect(byId['p2']!.backerMyResult, 500000);
    expect(byId['p2']!.player.archived, isTrue);
  });

  Entry importedSizeEntry() => Entry({
    'id': 'imported-size',
    'kind': 'Cash Game',
    'bankroll': 'bank',
    'currency': 'EUR',
    'location': 'loc',
    'game': 'game',
    'buyIn': 100000,
    'cashOut': 120000,
    'tableSize': '6-Max',
    'start': '2026-03-01T10:00:00',
    'end': '2026-03-01T12:00:00',
  });

  testWidgets(
    'a non-canonical imported tableSize renders and saves unchanged',
    (tester) async {
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              embedded: true,
              entry: importedSizeEntry(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The stored choice renders instead of tripping the dropdown's
      // exactly-one-item assertion.
      expect(find.text('6-Max'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.saved.single.s('tableSize'), '6-Max');
    },
  );

  testWidgets(
    'a non-canonical tableSize dropdown still offers the canonical choices',
    (tester) async {
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              embedded: true,
              entry: importedSizeEntry(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('tableSize'), 'Full-Ring');
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.saved.single.s('tableSize'), 'Full-Ring');
    },
  );

  testWidgets(
    'staking-others: a player selection is required when players exist',
    (tester) async {
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [],
              games: [],
              prefs: {},
              players: const [_anna, _ben],
              embedded: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Staking');
      await tester.enterText(find.byKey(const ValueKey('cost')), '30');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bitte einen Spieler wählen'), findsOneWidget);
      expect(repo.saved, isEmpty);
    },
  );

  testWidgets(
    'being-staked: zero buy-in hides the share readout and blocks the save',
    (tester) async {
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              players: const [_anna],
              embedded: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Turnier');
      await _pickLocationGame(tester);
      // No buy-in entered: no share can be derived, so no "0,0 %" readout.
      await tester.ensureVisible(find.text('Niemand hat mich gebacket'));
      await tester.tap(find.text('Niemand hat mich gebacket'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('backer-add')));
      await tester.tap(find.byKey(const ValueKey('backer-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('backer-player-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anna').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('backer-amount-0')),
        '40',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Verkaufter Anteil'), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Buy-in erforderlich'), findsOneWidget);
      expect(repo.saved, isEmpty);
    },
  );

  testWidgets(
    'being-staked: a manual tournament save persists backers and a false rebuy flag',
    (tester) async {
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              players: const [_anna],
              embedded: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Turnier');
      await _pickLocationGame(tester);
      await tester.enterText(find.byKey(const ValueKey('buyIn')), '100');
      await tester.ensureVisible(find.text('Niemand hat mich gebacket'));
      await tester.tap(find.text('Niemand hat mich gebacket'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('backer-add')));
      await tester.tap(find.byKey(const ValueKey('backer-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('backer-player-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anna').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('backer-amount-0')),
        '40',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Verkaufter Anteil: 40.0 %'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('rebuy-share')));
      await tester.tap(find.byKey(const ValueKey('rebuy-share')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.saved.single.kind, 'Turnier');
      expect(repo.saved.single.n('soldBp'), 4000);
      expect(
        (repo.saved.single.data['stakingBackers'] as List).single['shareBp'],
        4000,
      );
      expect(repo.saved.single.data['stakingRebuyShare'], false);
    },
  );

  testWidgets(
    'being-staked: editing a legacy entry preserves the stored soldBp',
    (tester) async {
      final repo = _CaptureRepo();
      final legacy = Entry({
        'id': 'legacy',
        'kind': 'Turnier',
        'bankroll': 'bank',
        'currency': 'EUR',
        'location': 'loc',
        'game': 'game',
        'buyIn': 1000000,
        'cashOut': 2000000,
        'soldBp': 4000,
        'start': '2026-01-03T10:00:00',
        'end': '2026-01-03T12:00:00',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              players: const [_anna],
              embedded: true,
              entry: legacy,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.saved.single.n('soldBp'), 4000);
      expect(repo.saved.single.data.containsKey('stakingBackers'), isFalse);
    },
  );

  testWidgets(
    'being-staked: removing all backer rows zeroes the derived share',
    (tester) async {
      final repo = _CaptureRepo();
      final withBackers = Entry({
        'id': 'wb',
        'kind': 'Turnier',
        'bankroll': 'bank',
        'currency': 'EUR',
        'location': 'loc',
        'game': 'game',
        'buyIn': 1000000,
        'cashOut': 2000000,
        'soldBp': 4000,
        'stakingBackers': [
          {'playerId': 'p1', 'shareBp': 4000, 'amount': 400000},
        ],
        'start': '2026-01-03T10:00:00',
        'end': '2026-01-03T12:00:00',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              players: const [_anna],
              embedded: true,
              entry: withBackers,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('Staking-Anteile / Abrechnung vorhanden'),
      );
      await tester.tap(find.text('Staking-Anteile / Abrechnung vorhanden'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('backer-remove-0')));
      await tester.tap(find.byKey(const ValueKey('backer-remove-0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      expect(repo.saved.single.n('soldBp'), 0);
      expect(repo.saved.single.data.containsKey('stakingBackers'), isFalse);
    },
  );

  testWidgets(
    'staking-others: archived players are not offered for selection',
    (tester) async {
      const archived = PlayerRef(id: 'p3', name: 'Carla', archived: true);
      final repo = _CaptureRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [],
              games: [],
              prefs: {},
              players: const [_anna, archived],
              embedded: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Staking');
      await tester.ensureVisible(find.byKey(const ValueKey('staking-player')));
      await tester.tap(find.byKey(const ValueKey('staking-player')));
      await tester.pumpAndSettle();
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('Carla'), findsNothing);
    },
  );

  testWidgets(
    'staking-others: an untouched edit keeps 4-decimal cost precision',
    (tester) async {
      final repo = _CaptureRepo();
      final legacy = Entry({
        'id': 'legacy-cost',
        'kind': 'Staking',
        'bankroll': 'bank',
        'currency': 'EUR',
        'stakingPlayerId': 'p1',
        'stakingBoughtCost': 123456,
        'start': '2026-01-01T10:00:00',
        'end': '2026-01-01T11:00:00',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [],
              games: [],
              prefs: {},
              players: const [_anna],
              embedded: true,
              entry: legacy,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      // The 2-decimal seed shows "12,35"; the stored 12,3456 must survive.
      expect(repo.saved.single.n('stakingBoughtCost'), 123456);
    },
  );

  testWidgets(
    'kind switch away from Staking strips the legacy seed keys',
    (tester) async {
      final repo = _CaptureRepo();
      final legacy = Entry({
        'id': 'legacy-staking',
        'kind': 'Staking',
        'bankroll': 'bank',
        'currency': 'EUR',
        'location': 'loc',
        'game': 'game',
        'playerId': 'p1',
        'cost': 123456,
        'return': 0,
        'open': true,
        'start': '2026-01-01T10:00:00',
        'end': '2026-01-01T11:00:00',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryForm(
              repo: repo,
              bankrolls: await repo.definitions('bankroll'),
              locations: [_loc],
              games: [_game],
              prefs: {},
              players: const [_anna],
              embedded: true,
              entry: legacy,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectDropdown(tester, const ValueKey('kind'), 'Turnier');
      // Switching the kind drops the game selection; pick it again.
      await _pickGame(tester, 'Main Event');
      await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
      await tester.tap(find.byKey(const ValueKey('inline-start')));
      await tester.pumpAndSettle();
      final e = repo.saved.single;
      expect(e.kind, 'Turnier');
      for (final k in ['playerId', 'cost', 'return', 'open']) {
        expect(e.data.containsKey(k), isFalse, reason: 'stale key: $k');
      }
      expect(e.data.containsKey('stakingBackers'), isFalse);
    },
  );
}

const _loc = {
  'id': 'loc',
  'name': 'Test',
  'room': 'Home Game',
  'currency': 'EUR',
};
const _game = {
  'id': 'game',
  'name': 'Main Event',
  'gameType': 'tournament',
  'bigBlind': 1000,
  'smallBlind': 500,
  'limit': 'NL',
  'currency': 'EUR',
};

Future<void> _pickLocationGame(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Location wählen'));
  await tester.tap(
    find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.key.toString().contains('location-'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('Test (Home Game').last);
  await tester.pumpAndSettle();
  await _pickGame(tester, 'Main Event');
}

Future<void> _pickGame(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text('Spiel wählen'));
  await tester.tap(
    find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<String> &&
          w.key.toString().contains('game-'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(name).last);
  await tester.pumpAndSettle();
}
