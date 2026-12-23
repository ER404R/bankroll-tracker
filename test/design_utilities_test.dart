import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/device_services.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/glass.dart';
import 'package:felt_ledger/import_screen.dart';
import 'package:felt_ledger/main.dart';
import 'package:felt_ledger/players_ref.dart';
import 'package:felt_ledger/repository.dart';
import 'package:felt_ledger/settings.dart';
import 'package:felt_ledger/source_record_view.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Stub database for the import screen: only [ImportRepository.history] reads
/// it, so [query] answers the migration_archive rows and everything else is
/// unused. No real SQLite needed inside the fake-async widget test.
class _HistoryDb extends _UnusedDatabase {
  _HistoryDb(this.rows);

  final List<Map<String, Object?>> rows;

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async => table == 'migration_archive' ? rows : <Map<String, Object?>>[];
}

/// In-memory repository for the settings screen: only the reads/writes the
/// screen performs exist; saved preferences are kept so persistence can be
/// asserted (same pattern as settings_test).
class _FakeRepo extends LedgerRepository {
  _FakeRepo({Json prefs = const {}}) : super(_UnusedDatabase()) {
    _prefs.addAll(prefs);
  }

  final Map<String, dynamic> _prefs = {};
  int writes = 0;

  Json get stored => Map<String, dynamic>.from(_prefs);

  @override
  Future<dynamic> state(String key) async =>
      key == 'preferences' ? Map<String, dynamic>.from(_prefs) : null;

  @override
  Future<void> setState(String key, dynamic value) async {
    _prefs.addAll(Map<String, dynamic>.from(value as Map));
    writes++;
  }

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
}

const _anna = PlayerRef(id: 'p1', name: 'Anna');
const _ben = PlayerRef(id: 'p2', name: 'Ben');

/// Mirrors [LedgerApp]'s glass wiring: the glass tokens plus the optional
/// enlarged type scale, so screens outside main.dart are exercised the way
/// the app runs them.
Widget _glassApp({
  required Widget home,
  Json prefs = const {'glass': true},
  double fontSize = 1,
}) => MaterialApp(
  theme: appTheme(prefs),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(fontSize)),
    child: child!,
  ),
  home: home,
);

void _compactViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(DeviceServices.channel, (call) async {
          switch (call.method) {
            case 'appInfo':
              return <Object?, Object?>{};
            default:
              return null;
          }
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(DeviceServices.channel, null);
  });

  for (final light in [false, true]) {
    testWidgets('Settings glass groups render as glass, light: $light', (
      tester,
    ) async {
      _compactViewport(tester, const Size(320, 1200));
      final prefs = {'glass': true, if (light) 'theme': 'Hell'};
      final repo = _FakeRepo(prefs: prefs);
      await tester.pumpWidget(
        _glassApp(
          home: SettingsScreen(repo: repo, onChanged: () async {}),
          prefs: prefs,
          fontSize: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      // Every settings group is a glass surface; the classic Card is gone.
      expect(find.byType(GlassCard), findsWidgets);
      expect(find.byType(Card), findsNothing);
      expect(find.text('Allgemein'), findsOneWidget);
      // The glass-adjacent switch still works and persists after saving.
      // The group heading only builds once scrolled into view; the switch
      // label matcher stays valid across the naming update. The settings
      // screen hosts several right-axis scrollables (TabBar, PageView,
      // text fields), so target the single down-axis list Scrollable.
      final listScrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('Benutzeroberfläche'),
        300,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Benutzeroberfläche'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Transparenz reduzieren'),
        300,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(find.textContaining('Transparenz reduzieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Transparenz reduzieren'));
      await tester.tap(find.text('Einstellungen speichern'));
      await tester.pumpAndSettle();
      expect(repo.stored['reduceEffects'], isTrue);
      expect(repo.stored['glass'], isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'ImportScreen glass empty history renders chrome without any card',
    (tester) async {
      _compactViewport(tester, const Size(320, 900));
      await tester.pumpWidget(
        _glassApp(
          home: ImportScreen(repo: LedgerRepository(_HistoryDb([]))),
          fontSize: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Importverlauf'), findsOneWidget);
      expect(find.text('Datei auswählen'), findsOneWidget);
      // Empty history must not fabricate a glass surface.
      expect(find.byType(GlassCard), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ImportScreen glass history row wraps its actions and colours the effect',
    (tester) async {
      _compactViewport(tester, const Size(360, 900));
      final repo = LedgerRepository(
        _HistoryDb([
          {
            'id': 'h1',
            'metadata': jsonEncode({
              'sourceName': 'Fixture',
              'count': 2,
              'createdAt': '2026-01-01T10:00',
              'status': 'imported',
              'effect': -25 * unit,
              'currency': 'EUR',
            }),
          },
        ]),
      );
      final tokens = appTheme({'glass': true, 'theme': 'Hell'})
          .extension<GlassTokens>()!;
      await tester.pumpWidget(
        _glassApp(
          home: ImportScreen(repo: repo),
          prefs: {'glass': true, 'theme': 'Hell'},
          fontSize: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GlassCard), findsOneWidget);
      expect(find.text('Fixture · 2 Einträge'), findsOneWidget);
      expect(find.text('2026-01-01T10:00 · Importiert'), findsOneWidget);
      // The negative Abgleich figure keeps its outcome colour in glass.
      expect(
        tester.widget<Text>(find.text('-25,00 EUR')).style!.color,
        tokens.negative,
      );
      await tester.ensureVisible(find.text('Quelldatei speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Quelldatei speichern').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SourceRecordView glass maps arrows and wells the raw record', (
    tester,
  ) async {
    _compactViewport(tester, const Size(320, 2400));
    await tester.pumpWidget(
      _glassApp(
        home: SourceRecordView(
          record: {
            'date': '2025-03-04',
            'sourceId': 'src-1',
            'note': 'Alte Notiz',
            'sourceRecord': {
              'fields_display': {'Buy-in': '10,12'},
              'history_events_display': [
                {
                  'source_fragments': ['arrow_up', '22:00', 'arrow_down'],
                },
              ],
              'history_coverage': 'Vollständig übernommen',
              'known_limits': ['Stack nicht exakt'],
            },
          },
        ),
        fontSize: 1.3,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2025-03-04 · Quell-ID src-1'), findsOneWidget);
    expect(find.text('Erfasste Felder'), findsOneWidget);
    // The fragment arrows stay mapped in glass mode.
    expect(find.text('↑ 22:00 ↓'), findsOneWidget);
    expect(
      find.text('Kein Verlauf in diesem Quellbeleg enthalten.'),
      findsNothing,
    );
    expect(find.text('Stack nicht exakt'), findsOneWidget);
    // The record's SelectableText fields add their own scrollables; the
    // ListView's own Scrollable comes first in tree order.
    final listScrollable = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Vollständiger Quellbeleg'),
      300,
      scrollable: listScrollable,
    );
    await tester.ensureVisible(find.text('Vollständiger Quellbeleg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vollständiger Quellbeleg'));
    await tester.pumpAndSettle();
    // Glass wraps the raw JSON in a recessed well instead of a plain dump.
    await tester.scrollUntilVisible(
      find.byType(GlassWell),
      300,
      scrollable: listScrollable,
    );
    expect(find.byType(GlassWell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SourceRecordView glass without history keeps the notice', (
    tester,
  ) async {
    _compactViewport(tester, const Size(360, 900));
    final tokens = appTheme({'glass': true, 'theme': 'Hell'})
        .extension<GlassTokens>()!;
    await tester.pumpWidget(
      _glassApp(
        home: SourceRecordView(
          record: {'date': '2025-03-04', 'sourceId': 'src-2'},
        ),
        prefs: {'glass': true, 'theme': 'Hell'},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Erfasste Felder'), findsNothing);
    final notice = find.text('Kein Verlauf in diesem Quellbeleg enthalten.');
    expect(notice, findsOneWidget);
    expect(tester.widget<Text>(notice).style!.color, tokens.textSecondary);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PlayersStatsView glass separates players with a hairline', (
    tester,
  ) async {
    _compactViewport(tester, const Size(320, 1200));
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
    final tokens = appTheme({'glass': true}).extension<GlassTokens>()!;
    await tester.pumpWidget(
      _glassApp(
        home: Scaffold(
          body: PlayersStatsView(
            stats: playerDealStats(const [_anna, _ben], entries),
            money: moneyInput,
          ),
        ),
        fontSize: 1.3,
      ),
    );
    await tester.pumpAndSettle();
    // Glass drops the per-player Card; one hairline separates the players
    // (the backer block below adds its own Divider hairline).
    expect(find.byType(Card), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PlayersStatsView),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.color == tokens.rowRule &&
              w.decoration == null,
        ),
      ),
      findsNWidgets(1),
    );
    expect(find.byType(Divider), findsOneWidget);
    // Anna nets +10,00 across the two settled deals.
    expect(
      tester.widget<Text>(find.text('10,00')).style!.color,
      tokens.positive,
    );
    expect(find.text('2 · 1W / 1L'), findsOneWidget);
    expect(find.text('Backet mich'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PlayersStatsView glass empty state stays muted', (tester) async {
    _compactViewport(tester, const Size(360, 900));
    final tokens = appTheme({'glass': true, 'theme': 'Hell'})
        .extension<GlassTokens>()!;
    await tester.pumpWidget(
      _glassApp(
        home: Scaffold(
          body: PlayersStatsView(stats: const [], money: moneyInput),
        ),
        prefs: {'glass': true, 'theme': 'Hell'},
      ),
    );
    await tester.pumpAndSettle();
    final empty = find.textContaining('Noch keine Staking-Beziehungen');
    expect(empty, findsOneWidget);
    expect(tester.widget<Text>(empty).style!.color, tokens.textSecondary);
    expect(tester.takeException(), isNull);
  });
}
