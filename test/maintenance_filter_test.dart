import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/main.dart';
import 'package:felt_ledger/repository.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// In-memory repository recording definition saves and merges.
class _Repo extends LedgerRepository {
  _Repo() : super(_UnusedDatabase());
  List<Entry> entries_ = [];
  List<Json> bankrolls = [
    {'id': 'bank', 'currency': 'EUR'},
  ];
  List<Json> locationDefs = [];
  List<Json> gameDefs = [];
  final savedDefs = <String, List<Json>>{};
  final merges = <String>[];

  @override
  Future<List<Json>> definitions(String category, {List<Entry>? sessions, Json? live}) async => switch (category) {
    'bankroll' => bankrolls,
    'location' => locationDefs,
    'game' => gameDefs,
    _ => [],
  };
  @override
  Future<List<Player>> players({bool activeOnly = false}) async => [];
  @override
  Future<List<Entry>> entries() async => entries_;
  @override
  Future<dynamic> state(String key) async => null;
  @override
  Future<void> saveDefinition(String category, Json d) async {
    (savedDefs[category] ??= []).add(Map<String, dynamic>.from(d));
  }

  @override
  Future<void> replaceDefinition(
    String category,
    Json d, {
    String? mergeInto,
  }) async {
    merges.add('$category|${d['id']}|$mergeInto');
  }
}

Future<void> _pumpHome(WidgetTester tester, _Repo repo) async {
  tester.view.physicalSize = const Size(1400, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: LedgerHome(repo: repo, prefs: {}, onPreferences: () async {}),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _toWartung(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.menu));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Bankroll').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('WARTUNG'));
  await tester.pumpAndSettle();
}

Entry entry(String id, {String kind = 'Cash Game'}) => Entry({
  'id': id,
  'bankroll': 'bank',
  'kind': kind,
  'currency': 'EUR',
  'buyIn': 1000000,
  'cashOut': 1500000,
  'start': '2026-06-01T10:00:00Z',
  'end': '2026-06-01T12:00:00Z',
  'events': [],
});

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  testWidgets('Wartung creates a location definition through the dialog', (
    tester,
  ) async {
    final repo = _Repo();
    await _pumpHome(tester, repo);
    await _toWartung(tester);
    await tester.tap(find.text('Location erstellen'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Location erstellen'),
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const ValueKey('def-name')), 'Casino Berlin');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(repo.savedDefs['location']!.single['name'], 'Casino Berlin');
  });

  testWidgets(
    'game dialog allows zero blinds and only refuses negative ones',
    (tester) async {
      final repo = _Repo();
      await _pumpHome(tester, repo);
      await _toWartung(tester);
      await tester.tap(find.text('Spiel erstellen'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('def-name')), 'Test');
      await tester.enterText(
        find.byKey(const ValueKey('def-big-blind')),
        '-1',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Blinds dürfen nicht negativ sein'),
        findsOneWidget,
      );
      expect(find.textContaining('müssen positiv'), findsNothing);
      expect(repo.savedDefs['game'], isNull);
      // Zero big blind is accepted.
      await tester.enterText(find.byKey(const ValueKey('def-big-blind')), '0');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(repo.savedDefs['game']!.single['bigBlind'], 0);
    },
  );

  testWidgets('Wartung merges a location into the selected target', (
    tester,
  ) async {
    final repo = _Repo()
      ..locationDefs = [
        {'id': 'l1', 'name': 'Alpha', 'room': 'Home Game', 'currency': 'EUR'},
        {'id': 'l2', 'name': 'Beta', 'room': 'Home Game', 'currency': 'EUR'},
      ];
    await _pumpHome(tester, repo);
    await _toWartung(tester);
    await tester.tap(find.byTooltip('Zusammenführen').first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Zusammenführen'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bestätigen'));
    await tester.pumpAndSettle();
    expect(repo.merges.single, 'location|l1|l2');
  });

  testWidgets('duplicate search lists identical entries', (tester) async {
    final repo = _Repo()
      ..entries_ = [entry('e1'), entry('e2')];
    await _pumpHome(tester, repo);
    await _toWartung(tester);
    await tester.tap(find.text('Duplikate suchen'));
    await tester.pumpAndSettle();
    expect(find.text('Mögliche Duplikate'), findsOneWidget);
    expect(find.text('Keine möglichen Duplikate gefunden.'), findsNothing);
    expect(find.byKey(const ValueKey('e2')), findsOneWidget);
  });

  testWidgets('an applied kind filter narrows the session reports', (
    tester,
  ) async {
    final repo = _Repo()
      ..entries_ = [entry('cg1'), entry('tr1', kind: 'Turnier')];
    await _pumpHome(tester, repo);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bankroll').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bankroll Filter'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byType(DropdownButtonFormField<String>).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turnier').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SESSION'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tr1')), findsOneWidget);
    expect(find.byKey(const ValueKey('cg1')), findsNothing);
  });
}