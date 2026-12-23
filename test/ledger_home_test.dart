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

/// Minimal in-memory repository so LedgerHome can be pumped without a
/// database. Only the reads performed by LedgerHome.refresh are stubbed.
class _CaptureRepo extends LedgerRepository {
  _CaptureRepo() : super(_UnusedDatabase());
  @override
  Future<List<Json>> definitions(String category, {List<Entry>? sessions, Json? live}) async =>
      category == 'bankroll'
      ? [
          {'id': 'bank', 'currency': 'EUR'},
        ]
      : [];
  @override
  Future<List<Player>> players({bool activeOnly = false}) async => [];
  @override
  Future<List<Entry>> entries() async => [];
  @override
  Future<dynamic> state(String key) async => null;
}

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  testWidgets(
    'Bankroll page opens: DefaultTabController length matches the 7 tabs',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LedgerHome(
            repo: _CaptureRepo(),
            prefs: {},
            onPreferences: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Open the drawer and switch to the Bankroll page. A length mismatch
      // between the tab controller and the TabBarView children throws here.
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bankroll').last);
      await tester.pumpAndSettle();
      expect(find.text('ÜBERBLICK'), findsOneWidget);
      expect(find.text('SESSION'), findsOneWidget);
    },
  );
}
