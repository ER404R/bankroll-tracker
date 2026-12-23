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

/// Captures saved/finished entries in memory so widget tests can assert
/// persistence without a database.
class _CaptureRepo extends LedgerRepository {
  _CaptureRepo() : super(_UnusedDatabase());
  final saved = <Entry>[];
  Json? finished;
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

  @override
  Future<void> finishLive(Entry e) async {
    e.validate();
    finished = e.data;
  }

  @override
  Future<dynamic> state(String key) async => null;
  @override
  Future<List<Entry>> entries() async => saved;
}

const _anna = PlayerRef(id: 'p1', name: 'Anna');
const _ben = PlayerRef(id: 'p2', name: 'Ben');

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

/// 10,00 EUR buy-in with one backer at 1,2345 EUR (4-decimal precision):
/// share 1235 bp. The rounded 2-decimal seed text ("1,23") must not erase
/// the stored amount on an untouched edit.
Entry _precisionTournament() => Entry({
  'id': 't1',
  'kind': 'Turnier',
  'bankroll': 'bank',
  'currency': 'EUR',
  'location': 'loc',
  'game': 'game',
  'buyIn': 100000,
  'cashOut': 200000,
  'soldBp': 1235,
  'stakingBackers': [
    {
      'playerId': 'p1',
      'shareBp': 1235,
      'amount': 12345,
      // Unknown per-row field: must survive an untouched edit.
      'note': 'keep me',
    },
  ],
  'start': '2026-01-03T10:00:00',
  'end': '2026-01-03T12:00:00',
});

Future<void> _pumpForm(
  WidgetTester tester,
  _CaptureRepo repo, {
  Entry? entry,
  bool finishing = false,
  List<PlayerRef> players = const [_anna, _ben],
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: EntryForm(
          repo: repo,
          bankrolls: await repo.definitions('bankroll'),
          locations: [_loc],
          games: [_game],
          prefs: {},
          players: players,
          embedded: true,
          finishing: finishing,
          entry: entry,
        ),
      ),
    ),
  );
}

/// Opens the being-staked panel of an existing tournament entry.
Future<void> _expandStaking(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Staking-Anteile / Abrechnung vorhanden'));
  await tester.tap(find.text('Staking-Anteile / Abrechnung vorhanden'));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('inline-start')));
  await tester.tap(find.byKey(const ValueKey('inline-start')));
  await tester.pumpAndSettle();
}

List<Json> _rows(Entry e) => (e.data['stakingBackers'] as List).cast<Json>();

void main() {
  testWidgets(
    'being-staked: an untouched edit keeps the stored amount, share and row fields',
    (tester) async {
      final repo = _CaptureRepo();
      await _pumpForm(tester, repo, entry: _precisionTournament());
      await tester.pumpAndSettle();
      await _expandStaking(tester);
      await _save(tester);
      expect(repo.saved, hasLength(1));
      final e = repo.saved.single;
      // The old flow re-parsed the rounded "1,23" seed: amount 12300,
      // share 1230. Untouched rows must keep the stored 12345 / 1235.
      expect(e.n('soldBp'), 1235);
      final row = _rows(e).single;
      expect(row['playerId'], 'p1');
      expect(row['amount'], 12345);
      expect(row['shareBp'], 1235);
      expect(row['note'], 'keep me');
    },
  );

  testWidgets(
    'being-staked: a buy-in change re-derives the share from the original amount',
    (tester) async {
      final repo = _CaptureRepo();
      await _pumpForm(tester, repo, entry: _precisionTournament());
      await tester.pumpAndSettle();
      await _expandStaking(tester);
      await tester.enterText(find.byKey(const ValueKey('buyIn')), '20');
      await tester.pumpAndSettle();
      await _save(tester);
      final e = repo.saved.single;
      expect(e.n('buyIn'), 200000);
      final row = _rows(e).single;
      // Amount untouched keeps 12345; share re-derives at original
      // precision: 12345 / 200000 = 617.75 bp -> 617.
      expect(row['amount'], 12345);
      expect(row['shareBp'], 617);
      expect(e.n('soldBp'), 617);
    },
  );

  testWidgets(
    'being-staked: a touched amount re-parses and re-derives its share',
    (tester) async {
      final repo = _CaptureRepo();
      await _pumpForm(tester, repo, entry: _precisionTournament());
      await tester.pumpAndSettle();
      await _expandStaking(tester);
      await tester.enterText(
        find.byKey(const ValueKey('backer-amount-0')),
        '1,25',
      );
      await tester.pumpAndSettle();
      await _save(tester);
      final row = _rows(repo.saved.single).single;
      expect(row['amount'], 12500);
      expect(row['shareBp'], 1250);
      expect(repo.saved.single.n('soldBp'), 1250);
    },
  );

  testWidgets(
    'being-staked: row removal and addition stay distinct from untouched rows',
    (tester) async {
      final repo = _CaptureRepo();
      final two = Entry({
        'id': 'two',
        'kind': 'Turnier',
        'bankroll': 'bank',
        'currency': 'EUR',
        'location': 'loc',
        'game': 'game',
        'buyIn': 100000,
        'cashOut': 200000,
        'soldBp': 3235,
        'stakingBackers': [
          {'playerId': 'p1', 'shareBp': 1235, 'amount': 12345},
          {'playerId': 'p2', 'shareBp': 2000, 'amount': 20000},
        ],
        'start': '2026-01-03T10:00:00',
        'end': '2026-01-03T12:00:00',
      });
      await _pumpForm(tester, repo, entry: two);
      await tester.pumpAndSettle();
      await _expandStaking(tester);
      // Remove the first row; the second must keep its stored row verbatim.
      await tester.ensureVisible(find.byKey(const ValueKey('backer-remove-0')));
      await tester.tap(find.byKey(const ValueKey('backer-remove-0')));
      await tester.pumpAndSettle();
      // Add a fresh row: it derives entirely from the typed text.
      await tester.ensureVisible(find.byKey(const ValueKey('backer-add')));
      await tester.tap(find.byKey(const ValueKey('backer-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('backer-player-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anna').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('backer-amount-1')),
        '1,25',
      );
      await tester.pumpAndSettle();
      await _save(tester);
      final rows = _rows(repo.saved.single);
      expect(rows, hasLength(2));
      // Removed row is gone; the untouched stored row survives as-is.
      expect(rows[0]['playerId'], 'p2');
      expect(rows[0]['amount'], 20000);
      expect(rows[0]['shareBp'], 2000);
      // Added row derives from the typed text.
      expect(rows[1]['playerId'], 'p1');
      expect(rows[1]['amount'], 12500);
      expect(rows[1]['shareBp'], 1250);
      expect(repo.saved.single.n('soldBp'), 3250);
    },
  );

  testWidgets(
    'being-staked: a legacy row without amount keeps its derived amount verbatim',
    (tester) async {
      final repo = _CaptureRepo();
      final legacy = Entry({
        'id': 'legacy-share',
        'kind': 'Turnier',
        'bankroll': 'bank',
        'currency': 'EUR',
        'location': 'loc',
        'game': 'game',
        'buyIn': 100000,
        'cashOut': 200000,
        'soldBp': 1235,
        // No amount key: the stored share derives 12350 on init.
        'stakingBackers': [
          {'playerId': 'p1', 'shareBp': 1235},
        ],
        'start': '2026-01-03T10:00:00',
        'end': '2026-01-03T12:00:00',
      });
      await _pumpForm(tester, repo, entry: legacy);
      await tester.pumpAndSettle();
      await _expandStaking(tester);
      await _save(tester);
      final row = _rows(repo.saved.single).single;
      expect(row['playerId'], 'p1');
      expect(row['amount'], 12350);
      expect(row['shareBp'], 1235);
    },
  );

  testWidgets(
    'being-staked: finishing a live session keeps the stored backer precision',
    (tester) async {
      final repo = _CaptureRepo();
      await _pumpForm(tester, repo, entry: _precisionTournament(), finishing: true);
      await tester.pumpAndSettle();
      await _expandStaking(tester);
      await _save(tester);
      expect(repo.finished, isNotNull);
      final e = Entry(repo.finished!);
      expect(e.n('soldBp'), 1235);
      final row = _rows(e).single;
      expect(row['amount'], 12345);
      expect(row['shareBp'], 1235);
      expect(row['note'], 'keep me');
    },
  );
}