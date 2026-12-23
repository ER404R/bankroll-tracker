import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/device_services.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/entry_form.dart';
import 'package:felt_ledger/glass.dart';
import 'package:felt_ledger/main.dart';
import 'package:felt_ledger/repository.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Same in-memory repository pattern as settings_test: saved preferences are
/// kept so the glass toggle's persistence can be asserted.
class _FakeRepo extends LedgerRepository {
  _FakeRepo({Json prefs = const {}, this.records = const []})
    : super(_UnusedDatabase()) {
    _prefs.addAll(prefs);
  }

  final Map<String, dynamic> _prefs = {};
  final List<Entry> records;
  Json? live;
  int writes = 0;

  Json get stored => Map<String, dynamic>.from(_prefs);

  @override
  Future<dynamic> state(String key) async => switch (key) {
    'preferences' => Map<String, dynamic>.from(_prefs),
    'live' => live,
    _ => null,
  };

  @override
  Future<void> setState(String key, dynamic value) async {
    if (key == 'live') {
      live = value;
    } else {
      _prefs.addAll(Map<String, dynamic>.from(value as Map));
    }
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
  Future<List<Entry>> entries() async => records;

  final List<Entry> saved = [];

  @override
  Future<void> saveEntry(Entry e) async {
    e.validate();
    saved.add(e);
    writes++;
  }
}

class _LiveRepo extends _FakeRepo {
  _LiveRepo() : super(prefs: {'glass': true, 'fontSize': 1.3});

  @override
  Future<List<Json>> definitions(String category, {List<Entry>? sessions, Json? live}) async {
    if (category == 'location') {
      return [
        {'id': 'room', 'name': 'Test room', 'currency': 'EUR'},
      ];
    }
    if (category == 'game') {
      return [
        {
          'id': 'game',
          'name': 'Holdem',
          'gameType': 'cash_game',
          'limit': 'NL',
          'bigBlind': 1000,
          'smallBlind': 500,
          'currency': 'EUR',
        },
      ];
    }
    return super.definitions(category);
  }

  @override
  Future<void> startLive(Entry entry) async {
    entry.validate();
    await setState('live', entry.data);
  }
}

Future<void> _pumpSettings(WidgetTester tester, _FakeRepo repo) async {
  // Very tall viewport: the settings list is long enough that the glass
  // toggle would otherwise need scrolling before it can be tapped.
  tester.view.physicalSize = const Size(800, 4600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(LedgerApp(repo: repo));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.menu));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('All Bankroll tabs fit a compact light screen', (tester) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeRepo(
      prefs: {'theme': 'Hell', 'fontSize': 1.3, 'startup': 'Bankroll'},
      records: [
        for (final profit in [-21, 37]) _session(DateTime.now().month, profit),
      ],
    );
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('overview-balance')), findsOneWidget);
    for (final name in [
      'SESSION',
      'LOCATIONS',
      'DIAGRAMME',
      'TREND',
      'STAKING',
      'WARTUNG',
    ]) {
      final tab = find.widgetWithText(Tab, name);
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
    }
  });
  setUpAll(() => initializeDateFormatting('de'));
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

  testWidgets('Tiefsee starts enabled and saves both design choices', (
    tester,
  ) async {
    final repo = _FakeRepo();
    await _pumpSettings(tester, repo);
    final toggle = find.widgetWithText(SwitchListTile, 'Tiefsee-Design');
    final floating = find.widgetWithText(
      SwitchListTile,
      'Schwebende Plus-Taste',
    );
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(tester.widget<SwitchListTile>(floating).value, isFalse);
    for (final enabled in [false, true]) {
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(floating).value, !enabled);
      await tester.tap(find.text('Einstellungen speichern'));
      await tester.pumpAndSettle();
      expect(repo.stored['glass'], enabled);
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme!.extension<GlassTokens>() != null, enabled);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Unknown startup pages fall back to Home without overwriting settings',
    (tester) async {
      final repo = _FakeRepo(prefs: {'startup': 'Legacy'});
      await tester.pumpWidget(LedgerApp(repo: repo));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      await _pumpSettings(tester, repo);
      expect(find.text('Startseite'), findsOneWidget);
      expect(repo.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Glass uses flat cards, solid navigation and no glow', (
    tester,
  ) async {
    await tester.pumpWidget(LedgerApp(repo: _FakeRepo()));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.brightness, Brightness.dark);
    expect(app.theme!.cardTheme.color!.a, lessThan(1));
    expect(app.theme!.appBarTheme.backgroundColor!.a, 1);
    expect(app.theme!.floatingActionButtonTheme.elevation, 0);
    expect(app.theme!.extension<GlassTokens>()!.drawerFill.a, 1);
    // Text from the dashboard must not bleed through modal actions.
    expect(app.theme!.bottomSheetTheme.backgroundColor!.a, 1);
    expect(app.theme!.dialogTheme.backgroundColor!.a, 1);
    expect(app.theme!.datePickerTheme.shape, app.theme!.dialogTheme.shape);
    expect(app.theme!.timePickerTheme.shape, app.theme!.dialogTheme.shape);
    expect(find.byKey(const ValueKey('appbar-add')), findsOneWidget);
    expect(find.byType(GlassFab), findsNothing);
    expect(find.byType(GlassCard), findsWidgets);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(GlassWell), findsWidgets);
    expect(
      app.theme!.textTheme.bodyMedium!.fontFeatures,
      contains(FontFeature.tabularFigures()),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduceEffects makes the flat glass cards opaque', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(repo: _FakeRepo(prefs: {'glass': true, 'reduceEffects': true})),
    );
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.cardTheme.color!.a, 1);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(GlassCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Light glass keeps the inverted palette (Seichtes Wasser)', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(repo: _FakeRepo(prefs: {'glass': true, 'theme': 'Hell'})),
    );
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.brightness, Brightness.light);
    final t = app.theme!.extension<GlassTokens>()!;
    expect(t.canvasTop, const Color(0xffeaf3f6));
    expect(t.drawerFill.a, 1);
    expect(t.positive, const Color(0xff08713f));
    expect(t.negative, const Color(0xffb02539));
    expect(t.reduceEffects, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Explicit Classic keeps the original cards and floating add', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(repo: _FakeRepo(prefs: {'glass': false})),
    );
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.cardTheme.color, const Color(0xff0c2732));
    expect(app.theme!.appBarTheme.backgroundColor, const Color(0xff0d2833));
    expect(app.theme!.extension<GlassTokens>(), isNull);
    expect(find.byType(GlassCard), findsNothing);
    expect(find.byType(GlassWell), findsNothing);
    expect(find.byType(Card), findsWidgets);
    expect(find.byType(GlassFab), findsOneWidget);
    expect(find.text('Hallo!'), findsOneWidget);
  });

  testWidgets('Glass drawer keeps destinations reachable on a short screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeRepo(
      prefs: {'glass': true, 'fontSize': 1.3, 'theme': 'Hell'},
    );
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    final drawer = find.byType(GlassDrawerPanel);
    final surfaces = tester.widgetList<DecoratedBox>(
      find.descendant(of: drawer, matching: find.byType(DecoratedBox)),
    );
    for (final surface in surfaces) {
      final decoration = surface.decoration;
      if (decoration is BoxDecoration) {
        expect(decoration.gradient, isNull);
        expect(decoration.boxShadow, isNull);
      }
    }
    for (final label in [
      'Home',
      'Bankroll',
      'Live Session',
      'Players',
      'Spiele verwalten',
      'Settings',
      'Account',
      'Bug Report',
    ]) {
      final item = find.descendant(of: drawer, matching: find.text(label));
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      expect(item.hitTestable(), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Bug Report'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(drawer, findsNothing);
    expect(tester.takeException(), isNull);
    expect(repo.writes, 0);
  });

  testWidgets(
    'Plus opens the Live/Manuell page; idle setup validates before starting',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _LiveRepo();
      await tester.pumpWidget(LedgerApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eintrag hinzufügen'));
      await tester.pumpAndSettle();
      // No add menu any more: the page carries the Live and Manuell tabs.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.widgetWithText(Tab, 'Live'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Manuell'), findsOneWidget);
      expect(find.text('Aktive Session'), findsNothing);
      expect(find.text('Neue Session starten'), findsNothing);
      // Idle opens directly on the live setup.
      expect(find.byType(GlassCard), findsWidgets);
      expect(find.byType(GlassFab), findsNothing);
      final start = find.byKey(const ValueKey('inline-start'));
      expect(start, findsOneWidget);
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.textContaining('Bitte Location'), findsOneWidget);
      expect(repo.writes, 0);
      for (final (label, selection) in [
        ('Location wählen', 'Test room'),
        ('Spiel wählen', 'Holdem'),
      ]) {
        final field = find.widgetWithText(
          DropdownButtonFormField<String>,
          label,
        );
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining(selection).last);
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byKey(const ValueKey('buyIn')), '12,50');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(repo.writes, 1);
      expect(repo.live!['buyIn'], 125000);
      // The running dashboard replaces the setup; the tab stays named 'Live'.
      expect(find.text('Session läuft'), findsOneWidget);
      expect(find.text('Stack aktualisieren'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Live'), findsOneWidget);
      expect(find.text('Aktive Session'), findsNothing);
      expect(find.byType(EntryForm), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Glass game management and filters fit a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeRepo(
      prefs: {'glass': true, 'theme': 'Hell', 'fontSize': 1.3},
    );
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spiele verwalten'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spiel erstellen'));
    await tester.pumpAndSettle();
    expect(find.text('Small Blind'), findsOneWidget);
    expect(find.text('Big Blind'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bankroll'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bankroll Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Zurücksetzen'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Abbrechen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(repo.writes, 0);
    expect(tester.takeException(), isNull);
  });

  for (final light in [false, true]) {
    testWidgets('Live dashboard actions and pause recovery, light: $light', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final start = DateTime.now().toUtc().subtract(const Duration(hours: 1));
      final repo =
          _FakeRepo(
              prefs: {
                'glass': true,
                'startup': 'Live Session',
                'fontSize': 1.3,
                'theme': light ? 'Hell' : 'Dunkel',
              },
            )
            ..live = {
              'id': 'live',
              'bankroll': 'bank',
              'kind': 'Cash Game',
              'start': start.toIso8601String(),
              'buyIn': 25 * unit,
              'events': [
                if (light)
                  {
                    'kind': 'stack',
                    'value': 35 * unit,
                    'at': start
                        .add(const Duration(minutes: 10))
                        .toIso8601String(),
                  },
              ],
            };
      await tester.pumpWidget(LedgerApp(repo: repo));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(Tab, 'Live'), findsOneWidget);
      expect(find.text('Aktive Session'), findsNothing);
      expect(find.text('Session läuft'), findsOneWidget);
      expect(find.text(light ? '€35' : '€25'), findsNWidgets(2));
      expect(find.byType(GlassWell), findsWidgets);
      expect(
        find.text('Verlauf ab dem ersten Stack-Update'),
        light ? findsNothing : findsOneWidget,
      );
      for (final (label, dialog) in [
        ('Stack aktualisieren', 'Stack aktualisieren'),
        ('Rebuy', 'Rebuy erfassen'),
        ('Add-on', 'Add-on erfassen'),
        ('Notiz', 'Notiz erfassen'),
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(AlertDialog, dialog), findsOneWidget);
        await tester.tap(find.text('Abbrechen'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 450));
      }
      expect(repo.writes, 0);
      await tester.tap(find.text('Pause starten'));
      await tester.pumpAndSettle();
      expect(repo.live!['pausedAt'], isNotNull);
      expect(find.text('Session pausiert'), findsOneWidget);
      expect(find.text('Pausen-Timer setzen'), findsOneWidget);
      await tester.tap(find.text('Fortsetzen'));
      await tester.pumpAndSettle();
      expect(repo.live!['pausedAt'], isNull);
      expect(Entry(repo.live!).events.last['kind'], 'break');
      await tester.tap(find.text('Session beenden'));
      await tester.pumpAndSettle();
      expect(find.text('Session abschließen'), findsOneWidget);
      await tester.tap(find.byTooltip('Abbrechen'));
      await tester.pumpAndSettle();
      expect(find.text('Session läuft'), findsOneWidget);
      expect(repo.writes, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Selecting Players changes the glass plus action', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(
        repo: _FakeRepo(
          prefs: {'floatingButtons': true, 'reduceEffects': true},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.tap(find.text('Players'));
    await tester.pumpAndSettle();
    expect(find.byType(GlassFab), findsOneWidget);
    await tester.tap(find.byTooltip('Spieler erstellen'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Plus during a running session opens the live dashboard with no writes',
    (tester) async {
      final repo = _FakeRepo(prefs: {'startup': 'Bankroll'})
        ..live = {
          'id': 'existing',
          'bankroll': 'bank',
          'kind': 'Cash Game',
          'start': DateTime.now().toIso8601String(),
          'buyIn': 25 * unit,
          'events': [],
        };
      await tester.pumpWidget(LedgerApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SESSION'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eintrag hinzufügen'));
      await tester.pumpAndSettle();
      // The running session is preserved directly on the Live tab; the old
      // "Zur Session zurückkehren" menu choice is gone.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Zur Session zurückkehren'), findsNothing);
      expect(find.widgetWithText(Tab, 'Live'), findsOneWidget);
      expect(find.text('Session läuft'), findsOneWidget);
      expect(find.text('Stack aktualisieren'), findsOneWidget);
      expect(find.byType(EntryForm), findsNothing);
      expect(repo.writes, 0);
      expect(repo.live!['buyIn'], 25 * unit);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Bankroll retains its add action when the glass plus is off', (
    tester,
  ) async {
    final repo = _FakeRepo(prefs: {'glass': true, 'floatingButtons': false});
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bankroll'));
    await tester.pumpAndSettle();
    expect(find.text('ÜBERBLICK'), findsOneWidget);
    expect(find.byType(GlassFab), findsNothing);
    await tester.tap(find.byKey(const ValueKey('appbar-add')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Manuell'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryForm), findsOneWidget);
    expect(find.text('Speichern'), findsOneWidget);
    expect(find.text('Abbrechen'), findsOneWidget);
    // Abbrechen resets the manual draft and selects the Live tab.
    await tester.enterText(find.byKey(const ValueKey('buyIn')), '42');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(find.text('Speichern'), findsNothing);
    expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Manuell'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('buyIn')))
          .controller!
          .text,
      isEmpty,
    );
    expect(repo.writes, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Switching tabs preserves the manual draft', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eintrag hinzufügen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('buyIn')), '12');
    await tester.tap(find.widgetWithText(Tab, 'Manuell'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('buyIn')), '37');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Live'));
    await tester.pumpAndSettle();
    expect(find.text('START'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Manuell'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('buyIn')))
          .controller!
          .text,
      '37',
    );
    expect(repo.writes, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Manual deposit saves without touching the live session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final running = <String, dynamic>{
      'id': 'active-session',
      'bankroll': 'bank',
      'kind': 'Cash Game',
      'start': DateTime.now().toIso8601String(),
      'buyIn': 25 * unit,
      'events': [],
    };
    final repo = _FakeRepo()..live = running;
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eintrag hinzufügen'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Manuell'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einzahlung').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('transfer')), '50');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(repo.saved.single.kind, 'Einzahlung');
    expect(repo.saved.single.transfer, 50 * unit);
    expect(repo.live, running);
    expect(repo.writes, 1);
    // Saving refreshes and returns to the originating Home page.
    expect(find.text('Monatsvergleich'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Manuell'), findsNothing);
    await tester.tap(find.byTooltip('Eintrag hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.text('Session läuft'), findsOneWidget);
    expect(find.text('€25'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Drawer Live Session save stays on the Live tab', (tester) async {
    final repo = _LiveRepo();
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Live Session'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tab, 'Live'), findsOneWidget);
    expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Manuell'));
    await tester.pumpAndSettle();
    for (final (label, selection) in [
      ('Location wählen', 'Test room'),
      ('Spiel wählen', 'Holdem'),
    ]) {
      final field = find.widgetWithText(DropdownButtonFormField<String>, label);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(selection).last);
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const ValueKey('buyIn')), '25');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(repo.saved.single.n('buyIn'), 25 * unit);
    expect(repo.live, isNull);
    expect(repo.writes, 1);
    // Entered through the drawer: the save returns to the Live tab, not Home.
    expect(find.text('Speichern'), findsNothing);
    expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
    expect(find.text('Monatsvergleich'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final classic in [false, true]) {
    testWidgets('Floating plus opens the tab page (classic: $classic)', (
      tester,
    ) async {
      final repo = _FakeRepo(
        prefs: {'floatingButtons': true, if (classic) 'glass': false},
      );
      await tester.pumpWidget(LedgerApp(repo: repo));
      await tester.pumpAndSettle();
      expect(find.byType(GlassFab), findsOneWidget);
      await tester.tap(find.byType(GlassFab));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.widgetWithText(Tab, 'Live'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Manuell'), findsOneWidget);
      // The drawer stays reachable and the close icon returns to the origin.
      expect(find.byIcon(Icons.menu), findsOneWidget);
      expect(find.byTooltip('Zurück'), findsOneWidget);
      expect(find.byKey(const ValueKey('inline-start')), findsOneWidget);
      await tester.tap(find.widgetWithText(Tab, 'Manuell'));
      await tester.pumpAndSettle();
      expect(find.text('Speichern'), findsOneWidget);
      expect(find.text('Abbrechen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final wheel in [true, false]) {
    testWidgets(
      'Manual tab pickers (wheel: $wheel) and save fit a compact phone',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final repo = _FakeRepo(prefs: {'fontSize': 1.3, 'wheelPicker': wheel});
        await tester.pumpWidget(LedgerApp(repo: repo));
        await tester.pumpAndSettle();
        // The empty-Home button opens the same tab page, directly on Manuell.
        await tester.tap(find.text('Session eintragen'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(Tab, 'Manuell'), findsOneWidget);
        final date = find
            .textContaining(RegExp(r'\d\d\.\d\d\.\d\d \d\d:\d\d'))
            .first;
        await tester.tap(date);
        await tester.pumpAndSettle();
        if (wheel) {
          await tester.tap(find.text('Übernehmen'));
        } else {
          expect(find.byType(DatePickerDialog), findsOneWidget);
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.byType(TimePickerDialog), findsOneWidget);
          await tester.tap(find.text('OK'));
        }
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        // The fixed save bar stays reachable above the keyboard.
        expect(tester.getBottomLeft(find.text('Speichern')).dy, lessThan(420));
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(repo.writes, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Glass Home compares signed monthly results on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final repo = _FakeRepo(
      prefs: {'glass': true, 'fontSize': 1.3},
      records: [_session(now.month, 37), _session(now.month - 1, -21)],
    );
    await tester.pumpWidget(LedgerApp(repo: repo));
    await tester.pumpAndSettle();
    expect(find.text('Buy-in'), findsOneWidget);
    expect(find.text('Dauer'), findsOneWidget);
    expect(find.text('Monatsvergleich'), findsOneWidget);
    final tokens = appTheme(repo.stored).extension<GlassTokens>()!;
    Color? tableColor(String value) => tester
        .widget<Text>(
          find.descendant(of: find.byType(Table), matching: find.text(value)),
        )
        .style
        ?.color;
    expect(tableColor('€37'), tokens.positive);
    expect(tableColor('-€21'), tokens.negative);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });
}

Entry _session(int month, int profit) {
  final start = DateTime(DateTime.now().year, month, 1, 10);
  return Entry({
    'id': 'session-$month-$profit',
    'bankroll': 'bank',
    'kind': 'Cash Game',
    'currency': 'EUR',
    'buyIn': 100 * unit,
    'cashOut': (100 + profit) * unit,
    'start': start.toIso8601String(),
    'end': start.add(const Duration(hours: 2)).toIso8601String(),
    'events': [],
  });
}
