import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/device_services.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/main.dart';
import 'package:felt_ledger/repository.dart';
import 'package:felt_ledger/settings.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// In-memory repository. Only the reads/writes these screens perform exist;
/// saved preferences are kept so persistence can be asserted.
class _FakeRepo extends LedgerRepository {
  _FakeRepo({Json prefs = const {}, List<Entry> items = const []})
    : super(_UnusedDatabase()) {
    _prefs.addAll(prefs);
    _entries.addAll(items);
  }

  final Map<String, dynamic> _prefs = {};
  final List<Entry> _entries = [];

  int writes = 0;
  int notifications = 0;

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
  Future<List<Entry>> entries() async => _entries;
}

/// Answers the Android platform channel used by the settings screen.
void mockDevice({bool authenticate = false}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(DeviceServices.channel, (call) async {
        switch (call.method) {
          case 'authenticate':
            return authenticate;
          case 'appInfo':
            return <Object?, Object?>{};
          default:
            return null;
        }
      });
}

Finder biometricSwitch() =>
    find.widgetWithText(SwitchListTile, 'Gesicht / Fingerabdruck');

Future<void> _pumpSettings(WidgetTester tester, _FakeRepo repo) async {
  // Tall viewport: the settings list is long enough that individual controls
  // would otherwise need scrolling before they can be tapped.
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: SettingsScreen(
        repo: repo,
        onChanged: () async => repo.notifications++,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('de'));
  setUp(() => mockDevice());
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(DeviceServices.channel, null);
  });

  testWidgets(
    'Dropdown selection updates its display immediately (setState fix)',
    (tester) async {
      final repo = _FakeRepo();
      await _pumpSettings(tester, repo);
      await tester.tap(find.text('EUR'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD'));
      await tester.pumpAndSettle();
      // Without setState the field keeps showing the previous selection.
      expect(find.text('USD'), findsOneWidget);
      expect(find.text('EUR'), findsNothing);
      // The rebuilt field must carry the new preference, not the stale one.
      final currencyField = find.ancestor(
        of: find.text('Standardwährung'),
        matching: find.byType(DropdownButtonFormField<String>),
      );
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(currencyField)
            .initialValue,
        'USD',
      );
      // The change is still unsaved until the save button is pressed.
      expect(repo.writes, 0);
    },
  );

  testWidgets('Save writes every changed setting and confirms in German', (
    tester,
  ) async {
    final repo = _FakeRepo(prefs: {'theme': 'Dunkel'});
    await _pumpSettings(tester, repo);
    await tester.tap(find.text('Dunkel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hell'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Stadt'), 'Hamburg');
    await tester.tap(find.text('Einstellungen speichern'));
    await tester.pumpAndSettle();
    expect(repo.writes, 1);
    expect(repo.stored['theme'], 'Hell');
    expect(repo.stored['city'], 'Hamburg');
    expect(repo.notifications, 1);
    expect(find.text('Einstellungen gespeichert'), findsOneWidget);
  });

  testWidgets('Biometric lock switches off without any authentication', (
    tester,
  ) async {
    final repo = _FakeRepo(prefs: {'biometric': true});
    await _pumpSettings(tester, repo);
    final toggle = biometricSwitch();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(find.text('Einstellungen speichern'));
    await tester.pumpAndSettle();
    expect(repo.stored['biometric'], isFalse);
  });

  testWidgets('Biometric lock only turns on after a successful confirmation', (
    tester,
  ) async {
    final repo = _FakeRepo();
    await _pumpSettings(tester, repo);
    final toggle = biometricSwitch();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(find.text('Gesicht / Fingerabdruck'), findsOneWidget);

    mockDevice(authenticate: true);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(find.text('Einstellungen speichern'));
    await tester.pumpAndSettle();
    expect(repo.stored['biometric'], isTrue);
  });

  testWidgets('Tutorial steps are numbered contiguously', (tester) async {
    await _pumpSettings(tester, _FakeRepo());
    await tester.tap(find.text('Über Bankroll Tracker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutorials'));
    await tester.pumpAndSettle();
    final text = tester
        .widget<Text>(find.textContaining('Location und Spiel erstellen'))
        .data!;
    expect(RegExp(r'1\. .*2\. .*3\. ').hasMatch(text), isTrue);
    expect(text.contains('4.'), isFalse);
  });

  testWidgets('Saved theme and font size drive the app theme', (tester) async {
    await tester.pumpWidget(
      LedgerApp(repo: _FakeRepo(prefs: {'theme': 'Hell', 'fontSize': 1.3})),
    );
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.brightness, Brightness.light);
    final context = tester.element(find.text('Home'));
    expect(MediaQuery.textScalerOf(context).scale(1), closeTo(1.3, 0.0001));
  });

  testWidgets('Default settings keep the dark navy theme', (tester) async {
    await tester.pumpWidget(LedgerApp(repo: _FakeRepo()));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.brightness, Brightness.dark);
    final context = tester.element(find.text('Home'));
    expect(MediaQuery.textScalerOf(context).scale(1), 1);
  });

  /// buy-in 80,00 / cash-out 1.234,56 / expenses 5,00.
  Entry moneyEntry() => Entry({
    'id': newId(),
    'bankroll': 'bank',
    'currency': 'EUR',
    'kind': 'Cash Game',
    'start': DateTime.now()
        .subtract(const Duration(hours: 1))
        .toIso8601String(),
    'end': DateTime.now().toIso8601String(),
    'buyIn': 800000,
    'cashOut': 12345600,
    'expenses': 50000,
    'handsPerHour': 25,
  });

  Future<void> pumpHome(WidgetTester tester, Json prefs) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LedgerHome(
          repo: _FakeRepo(items: [moneyEntry()]),
          prefs: prefs,
          onPreferences: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Number format setting changes money output', (tester) async {
    await pumpHome(tester, {'numberFormat': '1,234.56'});
    expect(find.text('€1,234.56'), findsWidgets);
    expect(find.text('€1.234,56'), findsNothing);

    await pumpHome(tester, {'numberFormat': '1.234,56'});
    expect(find.text('€1.234,56'), findsWidgets);
    expect(find.text('€1,234.56'), findsNothing);
  });

  testWidgets('True Performance setting changes reported profit', (
    tester,
  ) async {
    // buy-in 80,00 / cash-out 1.234,56 / expenses 5,00 => profit 1.149,56 with
    // True Performance and 1.154,56 without it.
    await pumpHome(tester, {'truePerformance': true});
    expect(find.text('€1.149,56'), findsWidgets);
    expect(find.text('€1.154,56'), findsNothing);

    await pumpHome(tester, {'truePerformance': false});
    expect(find.text('€1.154,56'), findsWidgets);
    expect(find.text('€1.149,56'), findsNothing);
  });
}
