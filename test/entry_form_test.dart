import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/entry_form.dart';
import 'package:felt_ledger/repository.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Captures whatever the form saves; nothing else is touched.
class _CaptureRepo extends LedgerRepository {
  _CaptureRepo() : super(_UnusedDatabase());
  final saved = <Entry>[];

  @override
  Future<void> saveEntry(Entry e) async => saved.add(e);

  @override
  Future<void> startLive(Entry e) async => saved.add(e);

  @override
  Future<void> finishLive(Entry e) async => saved.add(e);

  @override
  Future<dynamic> state(String key) async => null;

  @override
  Future<List<Json>> definitions(String category, {List<Entry>? sessions, Json? live}) async => [];

  @override
  Future<List<Player>> players({bool activeOnly = false}) async => [];

  @override
  Future<List<Entry>> entries() async => [];
}

const bankrolls = [
  {'id': 'bank', 'currency': 'EUR'},
];
const locations = [
  {'id': 'loc', 'name': 'Home Game', 'room': 'Home Game', 'currency': 'EUR'},
];
const games = [
  {
    'id': 'game',
    'name': 'NL 50/100',
    'gameType': 'cash_game',
    'limit': 'NL',
    'bigBlind': 1000000,
    'smallBlind': 500000,
    'hidden': false,
  },
];

Future<void> _pumpForm(
  WidgetTester tester,
  _CaptureRepo repo, {
  List<Json> loaded = bankrolls,
  Entry? entry,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: EntryForm(
        repo: repo,
        bankrolls: loaded,
        locations: locations,
        games: games,
        entry: entry,
        prefs: {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Form stays usable while the bankroll list is still loading', (
    tester,
  ) async {
    final repo = _CaptureRepo();
    // First frame with no bankrolls loaded must not throw a StateError.
    await _pumpForm(tester, repo, loaded: []);
    expect(find.text('Bankroll wird geladen …'), findsOneWidget);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );

    // The list arrives: the form is seeded with the first bankroll.
    await _pumpForm(tester, repo);
    expect(find.text('Eintrag hinzufügen'), findsOneWidget);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Cash Game'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einzahlung'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('transfer')), '10,00');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.bankroll, 'bank');
    expect(repo.saved.single.currency, 'EUR');
    expect(repo.saved.single.transfer, 100000);
  });

  testWidgets(
    'Imported duration that is not a whole minute survives an unchanged edit',
    (tester) async {
      final repo = _CaptureRepo();
      final imported = Entry({
        'id': 'imported',
        'bankroll': 'bank',
        'currency': 'EUR',
        'kind': 'Cash Game',
        'start': '2026-03-01T10:00:00',
        'end': '2026-03-01T12:00:00',
        'buyIn': 1000000,
        'cashOut': 1200000,
        'rebuyCost': 0,
        'breakSeconds': 0,
        'location': 'loc',
        'game': 'game',
        'tableSize': 'Short-Handed',
        'handsPerHour': 25,
        // 1 h 4 m 5 s: the control cannot express this in whole minutes.
        'reportedDurationSeconds': 3845,
      });
      await _pumpForm(tester, repo, entry: imported);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(repo.saved, hasLength(1));
      expect(repo.saved.single.n('reportedDurationSeconds'), 3845);
      expect(find.byKey(const ValueKey('formError')), findsNothing);
    },
  );

  testWidgets('A changed duration must be whole minutes', (tester) async {
    final repo = _CaptureRepo();
    final imported = Entry({
      'id': 'imported',
      'bankroll': 'bank',
      'currency': 'EUR',
      'kind': 'Cash Game',
      'start': '2026-03-01T10:00:00',
      'end': '2026-03-01T12:00:00',
      'buyIn': 1000000,
      'cashOut': 1200000,
      'rebuyCost': 0,
      'breakSeconds': 0,
      'location': 'loc',
      'game': 'game',
      'tableSize': 'Short-Handed',
      'handsPerHour': 25,
      'reportedDurationSeconds': 3845,
    });
    await _pumpForm(tester, repo, entry: imported);
    await tester.enterText(
      find.byKey(const ValueKey('reportedMinutes')),
      '1,01',
    );
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(repo.saved, isEmpty);
    expect(find.textContaining('ganzen Minuten'), findsOneWidget);

    // Whole minutes are accepted and converted to seconds.
    await tester.enterText(find.byKey(const ValueKey('reportedMinutes')), '91');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(repo.saved, hasLength(1));
    expect(repo.saved.single.n('reportedDurationSeconds'), 5460);
  });
}
