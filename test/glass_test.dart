import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite/sqflite.dart';
import 'package:felt_ledger/device_services.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/glass.dart';
import 'package:felt_ledger/main.dart';
import 'package:felt_ledger/repository.dart';
import 'package:felt_ledger/settings.dart';

class _UnusedDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Same in-memory repository pattern as settings_test: saved preferences are
/// kept so the glass toggle's persistence can be asserted.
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
  Future<List<Json>> definitions(String category) async =>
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

Future<void> _pumpSettings(WidgetTester tester, _FakeRepo repo) async {
  // Very tall viewport: the settings list is long enough that the glass
  // toggle would otherwise need scrolling before it can be tapped.
  tester.view.physicalSize = const Size(800, 4600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: SettingsScreen(repo: repo, onChanged: () async {}),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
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

  testWidgets('Glass toggle persists like other settings', (tester) async {
    final repo = _FakeRepo();
    await _pumpSettings(tester, repo);
    final toggle = find.widgetWithText(SwitchListTile, 'Liquid-Glass-Design');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen speichern'));
    await tester.pumpAndSettle();
    expect(repo.stored['glass'], isTrue);
  });

  testWidgets('Glass preference makes app-bar and card surfaces glassy', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(repo: _FakeRepo(prefs: {'glass': true})),
    );
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    // The glass theme keeps the dark palette but makes surfaces translucent.
    expect(app.theme!.brightness, Brightness.dark);
    expect(app.theme!.cardTheme.color!.a, lessThan(1));
    expect(app.theme!.appBarTheme.backgroundColor!.a, lessThan(1));
    expect(find.byType(GlassCard), findsWidgets);
    expect(find.byType(GlassAppBarSheen), findsOneWidget);
    // Tiefsee Glass tokens drive the trenches, the static glow field and the
    // tabular-figure rule (CONVERGED §3–§5).
    expect(app.theme!.extension<GlassTokens>(), isNotNull);
    expect(find.byType(GlassGlow), findsOneWidget);
    expect(find.byType(GlassWell), findsWidgets);
    expect(
      app.theme!.textTheme.bodyMedium!.fontFeatures,
      contains(FontFeature.tabularFigures()),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduceEffects flattens the glass surfaces (no blur)', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(
        repo: _FakeRepo(prefs: {'glass': true, 'reduceEffects': true}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(GlassCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Light glass keeps the inverted palette (Seichtes Wasser)', (
    tester,
  ) async {
    await tester.pumpWidget(
      LedgerApp(
        repo: _FakeRepo(prefs: {'glass': true, 'theme': 'Hell'}),
      ),
    );
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.brightness, Brightness.light);
    final t = app.theme!.extension<GlassTokens>()!;
    expect(t.canvasTop, const Color(0xffeaf3f6));
    expect(t.canvasBottom, const Color(0xfff5f9fb));
    expect(t.positive, const Color(0xff1e9e5a));
    expect(t.negative, const Color(0xffc94553));
    expect(t.reduceEffects, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Without the preference the previous surfaces remain', (
    tester,
  ) async {
    await tester.pumpWidget(LedgerApp(repo: _FakeRepo()));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.cardTheme.color, const Color(0xff0c2732));
    expect(app.theme!.appBarTheme.backgroundColor, const Color(0xff0d2833));
    expect(app.theme!.extension<GlassTokens>(), isNull);
    expect(find.byType(GlassCard), findsNothing);
    expect(find.byType(GlassWell), findsNothing);
    expect(find.byType(Card), findsWidgets);
  });
}
