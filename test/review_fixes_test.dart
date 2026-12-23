import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/device_services.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/main.dart';
import 'package:felt_ledger/repository.dart';
import 'package:felt_ledger/session_chart.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// In-memory repository so LedgerHome can be pumped without a database.
class _Repo extends LedgerRepository {
  _Repo() : super(_UnusedDatabase());
  List<Entry> entries_ = [];
  List<Json> bankrolls = [
    {'id': 'bank', 'currency': 'EUR'},
  ];
  List<Json> locationDefs = [];
  List<Json> gameDefs = [];
  Json? liveState;
  bool cleared = false, reset = false;
  final finished = <Entry>[];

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
  Future<dynamic> state(String key) async => key == 'live' ? liveState : null;
  @override
  Future<void> clearLocal() async => cleared = true;
  @override
  Future<void> resetAll() async => reset = true;
  @override
  Future<void> finishLive(Entry e) async {
    finished.add(e);
    liveState = null;
  }
}

/// A live session keeps the 1 s refresh timer alive, so pumpAndSettle would
/// never settle; pump a fixed span of frames instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _pumpHome(
  WidgetTester tester,
  _Repo repo, {
  Json prefs = const {},
  Size size = const Size(1400, 2200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: LedgerHome(repo: repo, prefs: prefs, onPreferences: () async {}),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _drawerTo(WidgetTester tester, String label) async {
  await tester.tap(find.byIcon(Icons.menu));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('de'));
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(DeviceServices.channel, (call) async => null);
  });

  testWidgets(
    'Home 3-month trend excludes future entries and shows the SPEC §5 metrics',
    (tester) async {
      final now = DateTime.now();
      final inStart = now.subtract(const Duration(days: 30));
      final futStart = now.add(const Duration(days: 1));
      final repo = _Repo()
        ..entries_ = [
          // 'fut' first so the Home "letzte Session" card shows it and no
          // assertion below collides with its metric grid.
          Entry({
            'id': 'fut',
            'bankroll': 'bank',
            'kind': 'Cash Game',
            'currency': 'EUR',
            'buyIn': 1000000,
            'cashOut': 2000000,
            'start': futStart.toUtc().toIso8601String(),
            'end': futStart.add(const Duration(hours: 5)).toUtc().toIso8601String(),
            'events': [],
          }),
          Entry({
            'id': 'in',
            'bankroll': 'bank',
            'kind': 'Cash Game',
            'currency': 'EUR',
            'buyIn': 1000000,
            'cashOut': 1500000,
            'start': inStart.toUtc().toIso8601String(),
            'end': inStart.add(const Duration(hours: 2)).toUtc().toIso8601String(),
            'events': [],
          }),
        ];
      await _pumpHome(tester, repo);
      // Trend metrics for the in-window entry only (2 h, €50 profit).
      expect(find.text('€50'), findsOneWidget);
      expect(find.text('€25'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      // Values the future entry would contribute if it were not bounded.
      expect(find.text('€150'), findsNothing);
      expect(find.text('€21,43'), findsNothing);
      // SPEC §5 help affordance.
      expect(find.byIcon(Icons.help_outline), findsOneWidget);
    },
  );

  testWidgets('Overview renders a zero balance neutrally', (tester) async {
    final repo = _Repo()
      ..entries_ = [
        Entry({
          'id': 'z',
          'bankroll': 'bank',
          'kind': 'Cash Game',
          'currency': 'EUR',
          'buyIn': 1000000,
          'cashOut': 1000000,
          'start': DateTime.now()
              .subtract(const Duration(days: 1))
              .toUtc()
              .toIso8601String(),
          'end': DateTime.now().toUtc().toIso8601String(),
          'events': [],
        }),
      ];
    await _pumpHome(tester, repo, size: const Size(1400, 5000));
    await _drawerTo(tester, 'Bankroll');
    final balance = tester.widget<Text>(
      find.byKey(const ValueKey('overview-balance')),
    );
    expect(balance.style!.color, isNull);
  });

  testWidgets(
    'the win share stays neutral instead of a 50 % threshold color',
    (tester) async {
      final repo = _Repo()
        ..entries_ = [
          Entry({
            'id': 'w',
            'bankroll': 'bank',
            'kind': 'Cash Game',
            'currency': 'EUR',
            'buyIn': 1000000,
            'cashOut': 2000000,
            'start': DateTime.now()
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
            'end': DateTime.now().toUtc().toIso8601String(),
            'events': [],
          }),
        ];
      await _pumpHome(tester, repo, size: const Size(1400, 5000));
      await _drawerTo(tester, 'Bankroll');
      // ROI cells (green) and Gewonnen cells (neutral) both read "100 %".
      final colors = tester
          .widgetList<Text>(find.text('100 %'))
          .map((t) => t.style?.color)
          .toList();
      expect(colors.where((c) => c == null).length, 2);
      expect(
        colors.every((c) => c == null || c == const Color(0xff21da16)),
        isTrue,
      );
      // Positive balances keep the green color.
      expect(
        tester.widget<Text>(
          find.byKey(const ValueKey('overview-balance')),
        ).style!.color,
        const Color(0xff21da16),
      );
    },
  );

  testWidgets(
    'delete-all keeps its success report when the reminder cancel fails',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(DeviceServices.channel, (call) async {
        if (call.method == 'cancelReminder') {
          throw PlatformException(code: 'reminder', message: 'cancel failed');
        }
        return null;
      });
      final repo = _Repo();
      await _pumpHome(tester, repo);
      await _drawerTo(tester, 'Account');
      await tester.tap(find.text('Alle lokalen Einträge löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bestätigen'));
      await tester.pumpAndSettle();
      expect(repo.cleared, isTrue);
      expect(find.textContaining('Nicht gespeichert'), findsNothing);
    },
  );

  testWidgets(
    'full reset still tolerates a failing reminder cancel',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(DeviceServices.channel, (call) async {
        if (call.method == 'cancelReminder') {
          throw PlatformException(code: 'reminder', message: 'cancel failed');
        }
        return null;
      });
      final repo = _Repo();
      await _pumpHome(tester, repo);
      await _drawerTo(tester, 'Account');
      await tester.tap(find.text('Alle lokalen Daten zurücksetzen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bestätigen'));
      await tester.pumpAndSettle();
      expect(repo.reset, isTrue);
      expect(find.textContaining('Nicht gespeichert'), findsNothing);
    },
  );

  testWidgets(
    'session finish writes UTC timestamps like every other event',
    (tester) async {
      final start = DateTime.now().subtract(const Duration(hours: 2));
      final repo = _Repo()
        ..locationDefs = [
          {'id': 'loc', 'name': 'Test', 'room': 'Home Game', 'currency': 'EUR'},
        ]
        ..gameDefs = [
          {
            'id': 'game',
            'name': 'Test',
            'gameType': 'cash_game',
            'bigBlind': 200,
            'smallBlind': 100,
            'limit': 'NL',
            'currency': 'EUR',
            'hidden': false,
          },
        ]
        ..liveState = {
          'id': 'live1',
          'bankroll': 'bank',
          'kind': 'Cash Game',
          'currency': 'EUR',
          'location': 'loc',
          'game': 'game',
          'buyIn': 1000000,
          'cashOut': 0,
          'rebuyCost': 0,
          'rebuys': 0,
          'bigBlind': 200,
          'smallBlind': 100,
          'start': start.toUtc().toIso8601String(),
          'end': start.add(const Duration(hours: 2)).toUtc().toIso8601String(),
          'breakSeconds': 0,
          'pausedAt': start
              .add(const Duration(hours: 1))
              .toUtc()
              .toIso8601String(),
          'events': <Json>[],
        };
      await _pumpHome(tester, repo);
      await tester.tap(find.byIcon(Icons.menu));
      await _settle(tester);
      await tester.tap(find.text('Live Session'));
      await _settle(tester);
      await tester.tap(find.text('Session beenden'));
      await _settle(tester);
      await tester.tap(find.text('Speichern'));
      await _settle(tester);
      final e = repo.finished.single;
      // The machine runs on CET, so a local-time ISO string has no "Z".
      expect(e.data['end'], endsWith('Z'));
      expect(e.events.single['at'], endsWith('Z'));
      expect(e.events.single['end'], endsWith('Z'));
      expect(e.events.single['end'], e.data['end']);
    },
  );

  testWidgets(
    'floating buttons off: an alternate add-entry action stays reachable',
    (tester) async {
      final repo = _Repo()
        ..entries_ = [
          Entry({
            'id': 's1',
            'bankroll': 'bank',
            'kind': 'Cash Game',
            'currency': 'EUR',
            'buyIn': 1000000,
            'cashOut': 0,
            'start': DateTime.now()
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
            'end': DateTime.now().toUtc().toIso8601String(),
            'events': [],
          }),
        ];
      await _pumpHome(tester, repo, prefs: {'floatingButtons': false});
      // With one session stored, nothing else offers an add path.
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.byKey(const ValueKey('appbar-add')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Manuell'), findsOneWidget);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();
      expect(find.text('Hallo!'), findsOneWidget);
    },
  );

  testWidgets('Back from floating add restores the selected Bankroll tab', (
    tester,
  ) async {
    await _pumpHome(tester, _Repo());
    await _drawerTo(tester, 'Bankroll');
    await tester.tap(find.widgetWithText(Tab, 'SESSION'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
    await tester.tap(find.text('Manuell'));
    await tester.pumpAndSettle();
    expect(find.text('Speichern'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.text('Players'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Players'), findsNothing);
    expect(find.text('Speichern'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final context = tester.element(find.widgetWithText(Tab, 'SESSION'));
    expect(DefaultTabController.of(context).index, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'session chart legend follows the gradient profit direction',
    (tester) async {
      Entry chartEntry(int cashOut) => Entry({
        'id': 'c',
        'bankroll': 'bank',
        'kind': 'Cash Game',
        'currency': 'EUR',
        'buyIn': 1000000,
        'cashOut': cashOut,
        'start': '2026-01-01T10:00:00Z',
        'end': '2026-01-01T12:00:00Z',
        'events': [],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SessionChart(entry: chartEntry(1500000))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('━ PROFIT')).style!.color,
        const Color(0xff21da16),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SessionChart(entry: chartEntry(500000))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('━ PROFIT')).style!.color,
        const Color(0xfff15d6b),
      );
    },
  );

  testWidgets(
    'locations show €/h and the detail adds gain distribution and best sessions',
    (tester) async {
      final now = DateTime.now();
      final start = now.subtract(const Duration(days: 2));
      final repo = _Repo()
        ..locationDefs = [
          {'id': 'loc', 'name': 'Test', 'room': 'Home Game', 'currency': 'EUR'},
        ]
        ..entries_ = [
          Entry({
            'id': 'l1',
            'bankroll': 'bank',
            'kind': 'Cash Game',
            'currency': 'EUR',
            'location': 'loc',
            'buyIn': 1000000,
            'cashOut': 2000000,
            'start': start.toUtc().toIso8601String(),
            'end': start.add(const Duration(hours: 2)).toUtc().toIso8601String(),
            'events': [],
          }),
        ];
      await _pumpHome(tester, repo);
      await _drawerTo(tester, 'Bankroll');
      await tester.tap(find.text('LOCATIONS'));
      await tester.pumpAndSettle();
      // SPEC §6.4: the list card carries the hourly rate.
      expect(find.textContaining('€50/h'), findsOneWidget);
      await tester.tap(find.text('Test'));
      await tester.pumpAndSettle();
      expect(find.text('Verteilung der Gewinne'), findsOneWidget);
      expect(find.textContaining('Gewonnene Sessions'), findsOneWidget);
      expect(find.text('Beste Sessions'), findsOneWidget);
    },
  );

  testWidgets('bell copy acknowledges the local pause reminders', (tester) async {
    await _pumpHome(tester, _Repo());
    await tester.tap(find.byTooltip('Mitteilungen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pausen-Erinnerungen'), findsOneWidget);
    await tester.tap(find.text('Schließen'));
    await tester.pumpAndSettle();
  });
}
