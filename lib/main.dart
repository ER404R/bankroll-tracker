import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'domain.dart';
import 'glass.dart';
import 'glass_live.dart';
import 'glass_navigation.dart';
import 'reports.dart';
import 'repository.dart';
import 'entry_form.dart';
import 'settings.dart';
import 'session_chart.dart';
import 'session_summary.dart';
import 'device_services.dart';
import 'import_screen.dart';
import 'source_record_view.dart';
import 'game_label.dart';
import 'players_ref.dart';
import 'staking.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = await LedgerRepository.open();
  runApp(LedgerApp(repo: repo));
}

const accent = Color(0xff49afd0),
    positive = Color(0xff21da16),
    negative = Color(0xfff15d6b),
    tournamentColor = Color(0xffffcc32);

class LedgerApp extends StatefulWidget {
  final LedgerRepository repo;
  const LedgerApp({super.key, required this.repo});
  @override
  State<LedgerApp> createState() => _LedgerAppState();
}

class _LedgerAppState extends State<LedgerApp> with WidgetsBindingObserver {
  bool locked = false;
  bool authenticated = false;
  String? lockError;
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && prefs['biometric'] == true) {
      setState(() => locked = true);
    }
  }

  Future<void> unlock() async {
    try {
      if (await DeviceServices.authenticate()) {
        setState(() {
          locked = false;
          authenticated = true;
          lockError = null;
        });
      }
    } catch (e) {
      setState(() => lockError = e.toString());
    }
  }

  Json prefs = {};
  bool ready = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    prefs = Map<String, dynamic>.from(
      await widget.repo.state('preferences') ?? {},
    );
    setState(() {
      ready = true;
      locked = prefs['biometric'] == true && !authenticated;
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Bankroll Tracker',
    locale: const Locale('de'),
    supportedLocales: const [Locale('de')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: appTheme(prefs),
    // Switch the theme and layout together when the design changes.
    themeAnimationStyle: AnimationStyle.noAnimation,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(
          (prefs['fontSize'] as num? ?? 1).toDouble(),
        ),
      ),
      child: Stack(
        children: [
          child!,
          if (locked)
            Positioned.fill(
              child: Material(
                child: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline, size: 54),
                          const SizedBox(height: 20),
                          const Text('Bankroll Tracker ist gesperrt'),
                          if (lockError != null) Text(lockError!),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: unlock,
                            child: const Text('Entsperren'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    home: ready
        ? LedgerHome(repo: widget.repo, prefs: prefs, onPreferences: load)
        : const Scaffold(body: Center(child: CircularProgressIndicator())),
  );
}

/// Keep the original preference key so an explicit Classic choice survives
/// upgrades. New and unset installations use the flat design.
ThemeData appTheme(Json prefs) {
  final light = prefs['theme'] == 'Hell';
  final brightness = light ? Brightness.light : Brightness.dark;
  final theme = ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
        .copyWith(
          primary: accent,
          secondary: tournamentColor,
          surface: light ? Colors.white : const Color(0xff0c2732),
        ),
    scaffoldBackgroundColor: light
        ? const Color(0xffeef6f5)
        : const Color(0xff174758),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      color: light ? Colors.white : const Color(0xff0c2732),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(
        borderSide: BorderSide(color: Color(0xff395563)),
        borderRadius: BorderRadius.all(Radius.circular(5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: Color(0xff395563)),
        borderRadius: BorderRadius.all(Radius.circular(5)),
      ),
      labelStyle: TextStyle(color: accent, fontSize: 12),
      floatingLabelStyle: TextStyle(color: accent, fontSize: 12),
      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      isDense: true,
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      backgroundColor: Color(0xff0d2833),
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      iconTheme: IconThemeData(color: accent),
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: accent,
      unselectedLabelColor: Color(0xff9baeb8),
      indicatorColor: accent,
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      shape: CircleBorder(),
      backgroundColor: accent,
      foregroundColor: Colors.white,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
    ),
    useMaterial3: true,
  );
  if (prefs['glass'] == false) return theme;
  final t = light
      ? GlassTokens.light(reduceEffects: prefs['reduceEffects'] == true)
      : GlassTokens.dark(reduceEffects: prefs['reduceEffects'] == true);
  final mint = light ? const Color(0xff126f60) : const Color(0xff8fe3cd);
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(7),
  );
  final dialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  return theme.copyWith(
    extensions: {t},
    colorScheme: theme.colorScheme.copyWith(
      primary: mint,
      surface: t.dialogFill,
      onSurface: t.textPrimary,
      onSurfaceVariant: t.textSecondary,
      outline: t.fabBorder,
      outlineVariant: t.border,
    ),
    dividerTheme: DividerThemeData(color: t.headerRule, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.dialogFill,
      contentTextStyle: TextStyle(color: t.textPrimary, fontSize: 14),
      actionTextColor: mint,
      elevation: 0,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: t.textSecondary,
      titleTextStyle: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: t.textPrimary,
      ),
      subtitleTextStyle: TextStyle(fontSize: 13, color: t.textSecondary),
    ),
    scaffoldBackgroundColor: t.canvasTop,
    cardTheme: theme.cardTheme.copyWith(
      color: t.cardSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    ),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: t.inputWell,
      labelStyle: TextStyle(color: t.textSecondary, fontSize: 12),
      floatingLabelStyle: TextStyle(color: mint, fontSize: 12),
      border: OutlineInputBorder(
        borderSide: BorderSide(color: t.inputBorder),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: t.inputBorder),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: mint.withValues(alpha: .7)),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.dialogFill,
      barrierColor: t.scrim,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: t.textPrimary,
      ),
      shape: dialogShape,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: t.dialogFill,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: dialogShape,
      dividerColor: t.headerRule,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: t.dialogFill,
      dialBackgroundColor: t.trench,
      dialHandColor: mint,
      elevation: 0,
      shape: dialogShape,
      hourMinuteShape: buttonShape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.sheetFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
    ),
    drawerTheme: DrawerThemeData(
      scrimColor: t.scrim,
      shape: const RoundedRectangleBorder(),
      elevation: 0,
    ),
    floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
      backgroundColor: t.fabTop,
      foregroundColor: t.fabIcon,
      shape: buttonShape,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.fabTop,
        foregroundColor: t.fabIcon,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        side: BorderSide(color: t.fabBorder),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: buttonShape),
    ),
    tabBarTheme: theme.tabBarTheme.copyWith(
      labelColor: mint,
      indicatorColor: mint,
      unselectedLabelColor: t.textSecondary,
      labelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: .3,
      ),
    ),
    appBarTheme: theme.appBarTheme.copyWith(
      backgroundColor: t.appBarFill,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: t.headerRule)),
      foregroundColor: t.textPrimary,
      iconTheme: IconThemeData(color: t.textPrimary),
      titleTextStyle: TextStyle(
        color: t.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    textTheme: _tabular(
      theme.textTheme.apply(
        bodyColor: t.textPrimary,
        displayColor: t.textPrimary,
      ),
    ),
  );
}

/// CONVERGED §4: tabular figures on every monetary/numeric figure. Material's
/// default text style comes from `textTheme.bodyMedium`, and explicit
/// `TextStyle`s merge into it (inherit defaults to true), so adding the
/// feature to the theme styles propagates tabular figures app-wide.
TextTheme _tabular(TextTheme base) {
  const features = <FontFeature>[FontFeature.tabularFigures()];
  TextStyle? f(TextStyle? s) => s?.copyWith(fontFeatures: features);
  return base.merge(
    TextTheme(
      displayLarge: f(base.displayLarge),
      displayMedium: f(base.displayMedium),
      displaySmall: f(base.displaySmall),
      headlineLarge: f(base.headlineLarge),
      headlineMedium: f(base.headlineMedium),
      headlineSmall: f(base.headlineSmall),
      titleLarge: f(base.titleLarge),
      titleMedium: f(base.titleMedium),
      titleSmall: f(base.titleSmall),
      bodyLarge: f(base.bodyLarge),
      bodyMedium: f(base.bodyMedium),
      bodySmall: f(base.bodySmall),
      labelLarge: f(base.labelLarge),
      labelMedium: f(base.labelMedium),
      labelSmall: f(base.labelSmall),
    ),
  );
}

class LedgerHome extends StatefulWidget {
  final LedgerRepository repo;
  final Json prefs;
  final Future<void> Function() onPreferences;
  const LedgerHome({
    super.key,
    required this.repo,
    required this.prefs,
    required this.onPreferences,
  });
  @override
  State<LedgerHome> createState() => _LedgerHomeState();
}

class _LedgerHomeState extends State<LedgerHome> {
  List<Entry> all = [];
  List<Json> bankrolls = [], locations = [], games = [];
  List<PlayerRef> players = [];
  Json? live;
  int page = 0;
  int initialTab = 0;
  int manualRevision = 0;
  ({int page, int tab})? sessionOrigin;
  EntryFilter filter = EntryFilter();
  String reportCurrency = 'EUR';
  String trendMetric = 'Gesamtergebnis', period = 'MAX', trendKind = 'Alle';
  bool fill = false;
  int reportMonths = 12;
  Timer? timer;
  final tabs = [
    'Überblick',
    'Session',
    'Locations',
    'Diagramme',
    'Trend',
    'Staking',
    'Wartung',
  ];
  LedgerRepository get repo => widget.repo;
  bool get glass => tokensOf(context) != null;
  bool get floatingAdd => widget.prefs['floatingButtons'] ?? !glass;

  Widget surface({
    Key? key,
    bool semanticContainer = true,
    required Widget child,
  }) => glass
      ? GlassCard(key: key, child: child)
      : Card(key: key, semanticContainer: semanticContainer, child: child);
  @override
  void initState() {
    super.initState();
    page = switch (widget.prefs['startup']) {
      'Bankroll' => 1,
      'Live Session' => 2,
      'Players' => 3,
      _ => 0,
    };
    refresh();
    // Only the live page shows a running timer's elapsed clock; rebuilding
    // the whole app every second on other pages is wasted work.
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && page == 2 && live != null) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    // Load history once and reuse it for the game definitions; re-reading
    // the whole table inside definitions('game') doubled every refresh.
    all = await repo.entries();
    live = await repo.state('live');
    bankrolls = await repo.definitions('bankroll');
    locations = await repo.definitions('location');
    games = await repo.definitions('game', sessions: all, live: live);
    players = await loadPlayers(repo);
    if (!bankrolls.any((b) => b['currency'] == reportCurrency) &&
        bankrolls.isNotEmpty) {
      reportCurrency = bankrolls.first['currency'];
    }
    if (mounted) setState(() {});
  }

  List<Entry> get included => all
      .where((e) => e.currency == reportCurrency && filter.matches(e))
      .toList();
  int investment(Entry e) =>
      e.capital(truePerformance: widget.prefs['truePerformance'] != false);
  int result(Entry e) =>
      e.profit(truePerformance: widget.prefs['truePerformance'] != false);
  Totals totals(List<Entry> entries) => Totals(
    entries,
    truePerformance: widget.prefs['truePerformance'] != false,
    unionTime: widget.prefs['multiTime'] == true,
  );
  String name(List<Json> defs, String id) =>
      defs
          .where((d) => d['id'] == id)
          .map((e) => e['name'].toString())
          .firstOrNull ??
      '—';
  String money(num n, {bool fixed = false}) {
    final locale = widget.prefs['numberFormat'] == '1,234.56'
        ? 'en_US'
        : 'de_DE';
    final symbol =
        {'EUR': '€', 'USD': r'$', 'GBP': '£', 'CHF': 'CHF'}[reportCurrency] ??
        reportCurrency;
    final sign = n < 0 ? '-' : '';
    if (!fixed &&
        widget.prefs['abbreviate'] == true &&
        n.abs() >= 1000 * unit) {
      return '$sign$symbol${NumberFormat('0.##', locale).format(n.abs() / (1000 * unit))}k';
    }
    final digits =
        !fixed &&
            (n % unit == 0 ||
                widget.prefs['roundNumbers'] == true && n.abs() >= 1000 * unit)
        ? 0
        : 2;
    return '$sign$symbol${NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: digits).format(n.abs() / unit)}';
  }

  String number(num n) => NumberFormat('0.##', 'de_DE').format(n);
  String date(DateTime d) =>
      DateFormat(widget.prefs['dateFormat'] ?? 'dd.MM.yyyy', 'de').format(d);

  Color? outcomeColor(num? n) {
    if (n == null || n == 0) return null;
    final t = tokensOf(context);
    return n < 0 ? (t?.negative ?? negative) : (t?.positive ?? positive);
  }

  Widget value(num n, {bool cash = true}) => Text(
    cash ? money(n) : number(n),
    style: TextStyle(color: outcomeColor(n), fontWeight: FontWeight.w600),
  );
  Future<void> guarded(Future<void> Function() action) async {
    try {
      await action();
      await refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Nicht gespeichert: $e')));
      }
    }
  }

  Future<void> info(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Schließen'),
          ),
        ],
      ),
    );
  }

  Future<bool> confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Bestätigen'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> editEntry(Entry entry) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => EntryForm(
          repo: repo,
          bankrolls: bankrolls,
          locations: locations,
          games: games,
          entry: entry,
          onManageGames: gameManagement,
          prefs: widget.prefs,
          players: players,
        ),
      ),
    );
    await refresh();
  }

  // Use the same session page as the drawer. Back from a shortcut restores
  // the originating Bankroll tab, not just the first tab of that page.
  void openSessions({int fromTab = 0, bool manual = false}) {
    if (page == 2) return;
    setState(() {
      sessionOrigin = (page: page, tab: fromTab);
      page = 2;
      initialTab = manual ? 1 : 0;
    });
  }

  void closeSessions() {
    final origin = sessionOrigin;
    if (origin == null) return;
    setState(() {
      page = origin.page;
      initialTab = origin.tab;
      sessionOrigin = null;
    });
  }

  Widget card(String title, List<Widget> children, {Widget? trailing}) =>
      surface(
        semanticContainer: false,
        child: Padding(
          // Card padding 16 with glass (CONVERGED §4), 10 as today without.
          padding: EdgeInsets.all(glass ? 16 : 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title.isNotEmpty)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: glass ? 15 : 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              if (title.isNotEmpty) const SizedBox(height: 9),
              ...children,
            ],
          ),
        ),
      );
  Widget line(String label, Widget v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: glass
                ? TextStyle(color: tokensOf(context)?.textSecondary)
                : null,
          ),
        ),
        if (glass) const SizedBox(width: 8),
        v,
      ],
    ),
  );
  Widget empty(String text) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: tokensOf(context)?.textSecondary ?? Colors.blueGrey,
      ),
    ),
  );
  EdgeInsets get _listPadding => glass
      ? EdgeInsets.fromLTRB(
          12,
          16,
          12,
          floatingAdd && page != 2 ? 96 : 12 + MediaQuery.paddingOf(context).bottom,
        )
      : const EdgeInsets.fromLTRB(10, 16, 10, 90);

  Widget _listShell(Widget content) {
    if (glass) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: widget.prefs['theme'] == 'Hell'
              ? [const Color(0xffe4f1f4), const Color(0xfff5f8fa)]
              : [const Color(0xff153f50), const Color(0xff1c5367)],
        ),
      ),
      child: content,
    );
  }

  Widget list(List<Widget> children) =>
      _listShell(ListView(padding: _listPadding, children: children));

  /// Lazy variant for long lists: only visible items are built.
  Widget listBuilder(
    int itemCount,
    Widget Function(BuildContext context, int index) builder,
  ) => _listShell(
    ListView.builder(padding: _listPadding, itemCount: itemCount, itemBuilder: builder),
  );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    key: ValueKey(page),
    initialIndex: initialTab,
    length: page == 1
        ? tabs.length
        : page == 2
        ? 2
        : 1,
    child: Builder(builder: pageScaffold),
  );

  Widget pageScaffold(BuildContext context) {
    final controller = DefaultTabController.of(context);
    final t = tokensOf(context);
    final addLabel = page == 3 ? 'Spieler erstellen' : 'Eintrag hinzufügen';
    final VoidCallback add = page == 3
        ? () => playerDialog()
        : () => openSessions(fromTab: controller.index);
    final currencies = bankrolls
        .map((b) => b['currency'].toString())
        .toSet()
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: page == 2
            ? AnimatedBuilder(
                animation: controller,
                builder: (_, _) => Text(
                  controller.index == 1
                      ? 'Eintrag hinzufügen'
                      : live == null
                      ? 'Neue Session'
                      : 'Live Session',
                ),
              )
            : Text(
                page == 0
                    ? (glass ? 'Home' : 'Hallo!')
                    : page == 1
                    ? 'Bankroll'
                    : 'Players',
              ),
        actions: [
          if (sessionOrigin != null)
            IconButton(
              tooltip: 'Zurück',
              onPressed: closeSessions,
              icon: const Icon(Icons.close),
            ),
          if (page == 1)
            IconButton(
              tooltip: 'Bankroll Filter',
              onPressed: filters,
              icon: Icon(
                Icons.tune,
                color: filter.active
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
            ),
          if (page == 0)
            IconButton(
              tooltip: 'Mitteilungen',
              onPressed: () => info(
                'Mitteilungen',
                'Es gibt keinen Mitteilungs-Feed. Lokale Pausen-Erinnerungen für laufende Sessions können in Settings unter „Benachrichtigungen“ aktiviert und im Live-Modus während einer Pause gesetzt werden.',
              ),
              icon: const Icon(Icons.notifications_none),
            ),
          if (!floatingAdd && page != 2)
            Padding(
              padding: EdgeInsets.only(right: glass ? 6 : 0),
              child: IconButton(
                key: const ValueKey('appbar-add'),
                tooltip: addLabel,
                onPressed: add,
                icon: t == null
                    ? const Icon(Icons.add)
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          color: t.fabTop,
                          border: Border.all(color: t.fabBorder),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.add, color: t.fabIcon),
                        ),
                      ),
              ),
            ),
        ],
        bottom: page == 1
            ? TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: tabs.map((t) => Tab(text: t.toUpperCase())).toList(),
              )
            : page == 2
            ? const TabBar(
                tabs: [
                  Tab(text: 'Live'),
                  Tab(text: 'Manuell'),
                ],
              )
            : null,
      ),
      drawer: Builder(
        builder: (drawerContext) {
          final t = tokensOf(drawerContext);
          final items = SafeArea(child: _drawerItems(drawerContext));
          final width = MediaQuery.sizeOf(drawerContext).width;
          return Drawer(
            width: t == null ? width * .65 : (width * .82).clamp(0, 310.0),
            clipBehavior: t == null ? null : Clip.antiAlias,
            backgroundColor: t == null
                ? const Color(0xff0c2732)
                : Colors.transparent,
            child: t == null ? items : GlassDrawerPanel(child: items),
          );
        },
      ),
      body: page == 0
          ? home()
          : page == 1
          ? Column(
              children: [
                if (currencies.length > 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: DropdownButton<String>(
                      value: reportCurrency,
                      items: currencies
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text('Währung: $c'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => reportCurrency = v!),
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    children: [
                      overview(),
                      sessions(),
                      locationList(),
                      diagrams(),
                      trend(),
                      staking(),
                      maintenance(),
                    ],
                  ),
                ),
              ],
            )
          : page == 2
          ? Builder(
              builder: (bodyContext) => PopScope<void>(
                canPop: sessionOrigin == null,
                onPopInvokedWithResult: (didPop, _) {
                  if (didPop || sessionOrigin == null) return;
                  final scaffold = Scaffold.of(bodyContext);
                  if (scaffold.isDrawerOpen) {
                    scaffold.closeDrawer();
                  } else {
                    closeSessions();
                  }
                },
                child: TabBarView(
                  children: [liveScreen(), manualScreen(context)],
                ),
              ),
            )
          : playersScreen(),
      floatingActionButton: !floatingAdd || page == 2
          ? null
          : AnimatedBuilder(
              animation: controller,
              builder: (context, child) => page == 1 && controller.index == 4
                  ? const SizedBox.shrink()
                  : GlassFab(
                      tooltip: addLabel,
                      onPressed: add,
                      child: const Icon(Icons.add),
                    ),
            ),
    );
  }

  Widget _drawerItems(BuildContext context) {
    void selectPage(int index) {
      Navigator.pop(context);
      if (index == page) {
        if (index == 2) DefaultTabController.of(context).animateTo(0);
        return;
      }
      setState(() {
        page = index;
        initialTab = 0;
        sessionOrigin = null;
      });
    }

    void manageGames() {
      Navigator.pop(context);
      gameManagement();
    }

    Future<void> settings() async {
      Navigator.pop(context);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              SettingsScreen(repo: repo, onChanged: widget.onPreferences),
        ),
      );
      await refresh();
    }

    void openAccount() {
      Navigator.pop(context);
      account();
    }

    void bugReport() {
      Navigator.pop(context);
      info(
        'Bug Report',
        'Beschreibe den Fehler, die Schritte und deine App-Version (Bankroll Tracker $appVersion). Es werden keine Daten oder Logs automatisch versendet. Projektkontakt: Besitzer dieses lokalen Projekts.',
      );
    }

    if (tokensOf(context) != null) {
      return GlassNavigation(
        page: page,
        onPage: selectPage,
        onManageGames: manageGames,
        onSettings: settings,
        onAccount: openAccount,
        onBugReport: bugReport,
      );
    }
    return Column(
      children: [
        const ListTile(
          title: Text(
            'Bankroll Tracker',
            style: TextStyle(letterSpacing: 1, fontWeight: FontWeight.bold),
          ),
          subtitle: Text('Dein Bankroll-Tracker. Deine Übersicht.'),
        ),
        const Divider(),
        ...['Home', 'Bankroll', 'Live Session', 'Players'].asMap().entries.map((
          e,
        ) {
          return ListTile(
            selected: page == e.key,
            leading: Icon(
              [
                Icons.home_outlined,
                Icons.account_balance_wallet_outlined,
                Icons.play_circle_outline,
                Icons.people_outline,
              ][e.key],
            ),
            title: Text(e.value),
            onTap: () => selectPage(e.key),
          );
        }),
        ListTile(
          leading: const Icon(Icons.tune),
          title: const Text('Spiele verwalten'),
          onTap: manageGames,
        ),
        const Spacer(),
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: const Text('Settings'),
          onTap: settings,
        ),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: const Text('Account'),
          onTap: openAccount,
        ),
        ListTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('Bug Report'),
          onTap: bugReport,
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  /// Classic dashboard's compact current/previous pair.
  Widget monthMetric(
    String current,
    String previous,
    String label, {
    (num, num)? outcomes,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: current,
                      style: TextStyle(color: outcomeColor(outcomes?.$1)),
                    ),
                    const TextSpan(text: '/'),
                    TextSpan(
                      text: previous,
                      style: TextStyle(color: outcomeColor(outcomes?.$2)),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(color: Color(0xff78a5b7), fontSize: 9),
            ),
          ],
        ),
      ),
    );
  }

  /// Month and year disambiguate the December/January boundary.
  Widget monthComparisonTable(DateTime now, Totals a, Totals b) {
    final t = tokensOf(context)!;
    final month = DateFormat('MMM yyyy', 'de');
    Widget head(DateTime date) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 2, 6),
      child: Align(
        alignment: Alignment.centerRight,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            month.format(date),
            style: TextStyle(
              color: t.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
    Widget labelCell(String label) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Text(
        label,
        style: TextStyle(
          color: t.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
    Widget valueCell(String text, num outcome) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Align(
        alignment: Alignment.centerRight,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: outcomeColor(outcome),
            ),
          ),
        ),
      ),
    );
    TableRow row(
      String label,
      String current,
      String previous,
      num outcomeCurrent,
      num outcomePrevious, {
      bool last = false,
    }) => TableRow(
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: t.rowRule)),
            ),
      children: [
        labelCell(label),
        valueCell(current, outcomeCurrent),
        valueCell(previous, outcomePrevious),
      ],
    );
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.1)},
      defaultColumnWidth: const FlexColumnWidth(),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.headerRule)),
          ),
          children: [
            const SizedBox.shrink(),
            head(now),
            head(DateTime(now.year, now.month - 1)),
          ],
        ),
        row('Sessions', '${a.sessions.length}', '${b.sessions.length}', 0, 0),
        row('Stunden', number(a.hours), number(b.hours), 0, 0),
        row(
          'Netto Profit',
          money(a.profit),
          money(b.profit),
          a.profit,
          b.profit,
        ),
        row('Hourly', money(a.hourly), money(b.hourly), a.hourly, b.hourly),
        row(
          'ROI',
          '${number(a.roi)}%',
          '${number(b.roi)}%',
          a.roi,
          b.roi,
          last: true,
        ),
      ],
    );
  }

  /// Same four trend metrics in both themes. Give glass labels room in a
  /// two-column grid instead of wrapping within a quarter-width cell.
  Widget trendMetrics(Totals total) {
    final t = tokensOf(context);
    Widget cell(String value, String label, [num? outcome]) => Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: t == null ? 7 : 6,
          horizontal: 2,
        ),
        child: Column(
          crossAxisAlignment: t == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: t == null ? 13 : 14,
                  fontWeight: t == null ? null : FontWeight.w600,
                  color: outcomeColor(outcome) ?? t?.textPrimary,
                ),
              ),
            ),
            SizedBox(height: t == null ? 3 : 2),
            Text(
              t == null ? label.toUpperCase() : label,
              style: TextStyle(
                color: t?.textTertiary ?? const Color(0xff78a5b7),
                fontSize: t == null ? 9 : 10,
                letterSpacing: t == null ? null : .8,
                fontWeight: t == null ? null : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
    final cells = [
      cell(number(total.hours), 'Stunden'),
      cell(money(total.hourly), 'Hourly', total.hourly),
      cell('${number(total.roi)}%', 'ROI', total.roi),
      cell(money(total.profit), 'Netto Profit', total.profit),
    ];
    if (t == null) return Row(children: cells);
    return GlassWell(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Column(
        children: [
          Row(children: cells.sublist(0, 2)),
          Row(children: cells.sublist(2)),
        ],
      ),
    );
  }

  Widget home() {
    final now = DateTime.now();
    // One grouping pass serves both month comparisons instead of rescanning
    // the full history per month; the current month also excludes future
    // starts, matching the trend and reports (the prev month is always past).
    final byMonth = <String, List<Entry>>{};
    for (final e in all) {
      if (e.currency != reportCurrency) continue;
      (byMonth['${e.start.year}-${e.start.month}'] ??= <Entry>[]).add(e);
    }
    final current =
        (byMonth['${now.year}-${now.month}'] ?? const <Entry>[])
            .where((e) => !e.start.isAfter(now))
            .toList();
    final prevDate = DateTime(now.year, now.month - 1);
    final prev = byMonth['${prevDate.year}-${prevDate.month}'] ?? const <Entry>[];
    final a = totals(current), b = totals(prev);
    // The 3-month trend excludes future entries, matching reports.dart.
    final trend = all
        .where(
          (e) =>
              e.start.isAfter(DateTime(now.year, now.month - 2)) &&
              !e.start.isAfter(now) &&
              e.currency == reportCurrency,
        )
        .toList();
    final trendChart = LedgerChart(
      values: trend.reversed.map((e) => result(e).toDouble()).toList(),
      cumulative: true,
    );
    final heading = glass
        ? Text(
            'Deine letzte Session',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              letterSpacing: .1,
              color: tokensOf(context)?.textPrimary,
            ),
          )
        : const Text(
            'Deine letzte Session',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          );
    final latest = all.where((e) => e.session).firstOrNull;
    return list([
      if (latest != null || !glass) ...[
        heading,
        SizedBox(height: glass ? 12 : 14),
      ],
      if (latest == null)
        card('Bereit für deine erste Session?', [
          const Text(
            'Erfasse ein Spiel oder starte den Live-Timer. Deine Bankroll beginnt ohne Beispieldaten.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => openSessions(manual: true),
            icon: const Icon(Icons.add),
            label: const Text('Session eintragen'),
          ),
        ])
      else
        sessionCard(latest, expanded: true, actions: false),
      card(glass ? 'Monatsvergleich' : 'Aktueller Monat / Letzter Monat', [
        if (glass)
          GlassWell(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: monthComparisonTable(now, a, b),
          )
        else ...[
          Row(
            children: [
              monthMetric(
                '${a.sessions.length}',
                '${b.sessions.length}',
                'SESSIONS',
              ),
              monthMetric(number(a.hours), number(b.hours), 'STUNDEN'),
              monthMetric(
                money(a.profit),
                money(b.profit),
                'NETTO PROFIT',
                outcomes: (a.profit, b.profit),
              ),
              monthMetric(
                money(a.hourly),
                money(b.hourly),
                'HOURLY',
                outcomes: (a.hourly, b.hourly),
              ),
            ],
          ),
          Row(
            children: [
              monthMetric(
                '${number(a.roi)}%',
                '${number(b.roi)}%',
                'ROI',
                outcomes: (a.roi, b.roi),
              ),
            ],
          ),
        ],
      ]),
      card(
        '3-Monats-Trend',
        [
          if (glass) GlassWell(chart: true, child: trendChart) else trendChart,
          trendMetrics(totals(trend)),
          Padding(
            // Same grammar as line(): label left, value right; the value is
            // flex-constrained so long date ranges never overflow narrow
            // screens.
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                const Text('Zeitraum'),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${date(DateTime(now.year, now.month - 2))} – ${date(now)}',
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        ],
        trailing: IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Hilfe zum 3-Monats-Trend',
          icon: const Icon(Icons.help_outline, size: 18),
          onPressed: () => info(
            '3-Monats-Trend',
            'Zeigt die kumulativen Ergebnisse seit ${date(DateTime(now.year, now.month - 2))}. Stunden, Stundensatz, ROI und Netto-Profit rechnen denselben Zeitraum; Einträge in der Zukunft bleiben unberücksichtigt.',
          ),
        ),
      ),
    ]);
  }

  Color? resultColor(String text, String metric) {
    final financial = [
      'profit',
      'roi',
      '€/h',
      '€/100',
      'einzahl',
      'auszahl',
      'gesamtergebnis',
      'gewonn',
      'bb/h',
      'bb/100',
      'gewinne',
      'verluste',
    ].any((k) => metric.toLowerCase().contains(k));
    if (!financial || text.isEmpty || !RegExp(r'[1-9]').hasMatch(text)) {
      return null;
    }
    if (metric.toLowerCase().contains('gewonn')) {
      // Win share has no sign semantics; keep it neutral instead of colouring
      // by an arbitrary 50 % threshold.
      return null;
    }
    return outcomeColor(text.contains('−') || text.contains('-') ? -1 : 1);
  }

  /// Overview table. Glass: hairline row rules replace the heavy zebra band,
  /// header row 11 caps secondary, financial values right-aligned w600 tabular
  /// and outcome-coloured; [shelf] gives the totals row the shelf treatment
  /// (fill + accent top rule, CONVERGED §5/§8).
  Widget table(
    List<String> headings,
    List<List<String>> rows, {
    bool shelf = false,
  }) => LayoutBuilder(
    builder: (c, bounds) {
      final t = tokensOf(c);
      Widget cell(
        String text,
        int col, {
        bool heading = false,
        String metric = '',
      }) {
        final isCash = text == 'CG',
            isTournament = text == 'Turnier' && heading;
        final color = heading ? t?.textSecondary : resultColor(text, metric);
        final content = isCash || isTournament
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.monetization_on_outlined,
                    size: 18,
                    color: gameTypeColor(c, tournament: isTournament),
                  ),
                  Text(
                    isCash ? 'CG' : 'TURNIER',
                    style: TextStyle(
                      fontSize: 8,
                      color: gameTypeColor(c, tournament: isTournament),
                    ),
                  ),
                ],
              )
            : Text(
                heading && t != null ? text.toUpperCase() : text,
                softWrap: true,
                textAlign: col == 0 ? TextAlign.left : TextAlign.right,
                style: TextStyle(
                  fontSize: heading
                      ? t != null
                            ? 11
                            : 13
                      : bounds.maxWidth < 340
                      ? 11.5
                      : 13,
                  fontWeight: heading
                      ? FontWeight.w500
                      : t != null && color != null
                      ? FontWeight.w600
                      : FontWeight.normal,
                  letterSpacing: heading && t != null ? 1.0 : null,
                  color: color,
                ),
              );
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 3,
            vertical: t != null ? 5 : 4,
          ),
          child: Align(
            alignment: col == 0 ? Alignment.centerLeft : Alignment.centerRight,
            // Headers and money should never break mid-word or detach a sign.
            child: t != null && (heading || col > 0)
                ? FittedBox(fit: BoxFit.scaleDown, child: content)
                : content,
          ),
        );
      }

      final widths = <int, TableColumnWidth>{
        0: FlexColumnWidth(headings.length == 4 ? 1.8 : 1.4),
      };
      return Table(
        columnWidths: widths,
        defaultColumnWidth: const FlexColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: t?.headerRule ?? const Color(0xff35505d),
                ),
              ),
            ),
            children: [
              for (var i = 0; i < headings.length; i++)
                cell(headings[i], i, heading: true),
            ],
          ),
          for (var row = 0; row < rows.length; row++)
            TableRow(
              decoration: t == null
                  ? BoxDecoration(
                      color: row.isEven
                          ? Colors.black.withValues(alpha: .06)
                          : Colors.transparent,
                    )
                  : BoxDecoration(
                      color: shelf && row == rows.length - 1
                          ? t.shelfFill
                          : null,
                      border: Border(
                        top: shelf && row == rows.length - 1
                            ? BorderSide(color: t.shelfRule)
                            : BorderSide.none,
                        bottom: row == rows.length - 1
                            ? BorderSide.none
                            : BorderSide(color: t.rowRule),
                      ),
                    ),
              children: [
                for (var col = 0; col < headings.length; col++)
                  cell(
                    rows[row][col],
                    col,
                    metric: col > 0 ? rows[row][0] : '',
                  ),
              ],
            ),
        ],
      );
    },
  );
  Widget overview() {
    final t = totals(included),
        cg = totals(included.where((e) => e.kind == kinds[0]).toList()),
        tr = totals(
          included.where((e) => kinds.sublist(1, 3).contains(e.kind)).toList(),
        );
    final opening = bankrolls
        .where((b) => b['currency'] == reportCurrency)
        .fold<int>(0, (n, b) => n + (b['opening'] as int? ?? 0));
    final balance = opening + t.balanceEffect;
    final columns = [cg, tr, t];
    return list([
      surface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Gesamt',
                      style: TextStyle(
                        fontSize: glass ? 21 : 26,
                        fontWeight: glass ? FontWeight.w500 : FontWeight.w300,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          money(balance, fixed: true),
                          key: const ValueKey('overview-balance'),
                          style: TextStyle(
                            fontSize: glass ? 25 : 29,
                            fontWeight: glass
                                ? FontWeight.w600
                                : FontWeight.w300,
                            color: outcomeColor(balance),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              table(
                ['Bilanz', 'CG', 'Turnier', 'Gesamt'],
                [
                  for (final field in ['Buy-in', 'Cash-out', 'Netto Profit'])
                    [
                      field,
                      ...columns.map(
                        (x) => money(
                          field == 'Buy-in'
                              ? x.invested
                              : field == 'Cash-out'
                              ? x.cashOut
                              : x.profit,
                        ),
                      ),
                    ],
                  [
                    'Einzahlungen',
                    '',
                    '',
                    money(
                      included
                          .where((e) => isTransfer(e.kind) && e.transfer > 0)
                          .fold<int>(0, (n, e) => n + e.transfer),
                    ),
                  ],
                  [
                    'Auszahlungen',
                    '',
                    '',
                    money(
                      included
                          .where((e) => isTransfer(e.kind) && e.transfer < 0)
                          .fold<int>(0, (n, e) => n + e.transfer),
                    ),
                  ],
                  [
                    'Staking',
                    '',
                    '',
                    money(
                      included
                          .where((e) => e.kind == 'Staking')
                          .fold<int>(0, (n, e) => n + e.rawProfit),
                    ),
                  ],
                  if (included.any(
                    (e) =>
                        !e.session &&
                        !isTransfer(e.kind) &&
                        e.kind != 'Staking',
                  ))
                    [
                      'Weitere Buchungen',
                      '',
                      '',
                      money(
                        included
                            .where(
                              (e) =>
                                  !e.session &&
                                  !isTransfer(e.kind) &&
                                  e.kind != 'Staking',
                            )
                            .fold<int>(0, (n, e) => n + result(e)),
                      ),
                    ],
                  if (opening != 0) ['Startkapital', '', '', money(opening)],
                  [
                    'Gesamtergebnis',
                    money(cg.profit),
                    money(tr.profit),
                    money(opening + t.balanceEffect),
                  ],
                ],
                shelf: true,
              ),
            ],
          ),
        ),
      ),
      card('', [
        table(
          ['Sessions', 'CG', 'Turnier', 'Gesamt'],
          [
            for (final metric in [
              'Sessions',
              'Stunden',
              'Hände',
              '€/h',
              '€/100',
              'ROI',
              'Gewonnen',
              'Ø Buy-in',
              'Ø Profit',
              'Ø Rebuys',
            ])
              [
                metric,
                ...columns.map((x) {
                  final count = x.sessions.length;
                  return switch (metric) {
                    'Sessions' => '$count',
                    'Stunden' => number(x.hours),
                    'Hände' => number(x.hands),
                    '€/h' => money(x.hourly),
                    '€/100' => money(x.per100),
                    'ROI' => '${number(x.roi)} %',
                    'Gewonnen' => '${number(x.win)} %',
                    'Ø Buy-in' => money(count == 0 ? 0 : x.invested / count),
                    'Ø Profit' => money(count == 0 ? 0 : x.profit / count),
                    _ => number(
                      count == 0
                          ? 0
                          : x.sessions.fold<int>(
                                  0,
                                  (n, e) => n + e.n('rebuys'),
                                ) /
                                count,
                    ),
                  };
                }),
              ],
          ],
        ),
      ]),
      card('Spiele', [
        ...games.map((g) {
          final s = totals(
            included.where((e) => e.s('game') == g['id']).toList(),
          );
          return line(
            g['name'],
            Text(
              '${number(s.hours)} h   ${money(s.hourly)}/h   ${money(s.profit)}',
            ),
          );
        }),
      ]),
      ...['Cash Game', 'Turnier'].map((kind) {
        final rows = <List<String>>[];
        for (final group
            in kind == 'Cash Game'
                ? ['Heads-Up', 'Short-Handed', 'Full-Ring']
                : ['Turnier', 'Mehrtages Turnier']) {
          final stats = totals(
            included
                .where(
                  (e) => kind == 'Cash Game'
                      ? e.kind == kind && e.s('tableSize') == group
                      : e.kind == group,
                )
                .toList(),
          );
          rows.add([
            group,
            '${stats.sessions.length}',
            number(stats.hours),
            money(stats.profit),
          ]);
        }
        final stats = kind == 'Cash Game' ? cg : tr;
        final wins = stats.sessions.where((e) => result(e) > 0).toList(),
            losses = stats.sessions.where((e) => result(e) < 0).toList();
        return surface(
          child: ExpansionTile(
            title: Text(kind),
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    table(['Gruppe', 'Sessions', 'Stunden', 'Profit'], rows),
                    if (kind == 'Cash Game')
                      table(
                        ['Stakes (Big Blind)', 'Stunden', '€/h', 'Profit'],
                        [
                          for (final blind
                              in stats.sessions
                                  .map((e) => e.n('bigBlind'))
                                  .toSet()
                                  .toList()
                                ..sort())
                            ...() {
                              final tier = totals(
                                stats.sessions
                                    .where((e) => e.n('bigBlind') == blind)
                                    .toList(),
                              );
                              return [
                                [
                                  money(blind),
                                  number(tier.hours),
                                  money(tier.hourly),
                                  money(tier.profit),
                                ],
                              ];
                            }(),
                        ],
                      ),
                    line(
                      'Rebuys',
                      Text(
                        '${stats.sessions.fold<int>(0, (n, e) => n + e.n('rebuys'))}',
                      ),
                    ),
                    if (kind == 'Cash Game') ...[
                      line(
                        'BB/h',
                        Text(
                          number(stats.hours == 0 ? 0 : stats.bb / stats.hours),
                        ),
                      ),
                      line(
                        'BB/100 Hände',
                        Text(
                          number(
                            stats.hands == 0 ? 0 : stats.bb / stats.hands * 100,
                          ),
                        ),
                      ),
                    ],
                    line(
                      'Ø Gewinn',
                      value(
                        wins.isEmpty
                            ? 0
                            : wins.fold<int>(0, (n, e) => n + result(e)) /
                                  wins.length,
                      ),
                    ),
                    line(
                      'Ø Verlust',
                      value(
                        losses.isEmpty
                            ? 0
                            : losses.fold<int>(0, (n, e) => n + result(e)) /
                                  losses.length,
                      ),
                    ),
                    if (kind == 'Turnier') ...[
                      line(
                        'Bounty Gewinne',
                        value(
                          stats.sessions.fold<int>(
                            0,
                            (n, e) => n + e.n('bounty'),
                          ),
                        ),
                      ),
                      line(
                        'In den Geldrängen / ausbezahlt',
                        Text(
                          '${stats.sessions.where((e) => e.n('cashOut') + e.n('bounty') > 0).length}',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    ]);
  }

  Widget sessionMetrics(Entry e) {
    if (!e.session) {
      return Column(
        children: [
          if (e.kind == 'Staking') ...[
            line(
              'Spieler',
              Flexible(child: Text(playerName(players, stakingPlayerId(e)))),
            ),
            line('Einsatz', Text(money(e.n('stakingBoughtCost')))),
            line('Auszahlung', Text(money(e.n('stakingBoughtReturn')))),
            line(
              'Netto',
              glass ? value(stakingNet(e)) : Text(money(stakingNet(e))),
            ),
            if (isStakingOpen(e)) line('Status', const Text('Offen')),
          ],
          line(isTransfer(e.kind) ? 'Betrag' : 'Ergebnis', value(result(e))),
        ],
      );
    }

    final t = tokensOf(context);
    Widget metric(String v, String label, {num? outcome, bool detail = false}) {
      final caption = Text(
        t == null ? label.toUpperCase() : label,
        style: TextStyle(
          color: t?.textSecondary ?? const Color(0xff78a5b7),
          fontSize: t == null ? 10 : 12,
          letterSpacing: t == null ? null : 0,
        ),
      );
      final figure = Text(
        v,
        style: TextStyle(
          fontSize: t == null ? 14 : (detail ? 13 : 15),
          fontWeight: t == null
              ? null
              : (detail ? FontWeight.w500 : FontWeight.w600),
          color: outcomeColor(outcome) ?? t?.textPrimary,
        ),
      );
      return Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: t == null ? 8 : 6,
            horizontal: 4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: t == null
                ? [figure, const SizedBox(height: 2), caption]
                : [
                    FittedBox(fit: BoxFit.scaleDown, child: caption),
                    const SizedBox(height: 2),
                    if (detail)
                      figure
                    else
                      FittedBox(fit: BoxFit.scaleDown, child: figure),
                  ],
          ),
        ),
      );
    }

    final roi = investment(e) == 0 ? 0 : 100 * result(e) / investment(e);
    final hourly = e.hours == 0 ? 0 : result(e) / e.hours;
    return Column(
      children: [
        Row(
          children: [
            metric(money(e.n('buyIn')), 'Buy-in'),
            metric(money(e.n('cashOut')), 'Cash-out'),
            metric(money(hourly), 'Hourly', outcome: hourly),
          ],
        ),
        Row(
          children: [
            metric('${e.n('rebuys')}', 'Rebuys'),
            metric(
              money(e.n('rebuyCost')),
              t == null ? 'Rebuy Kosten' : 'Rebuy-Kosten',
            ),
            metric('${number(roi)}%', 'ROI', outcome: roi),
          ],
        ),
        if (t != null) Divider(height: 12, thickness: 1, color: t.rowRule),
        Row(
          children: [
            metric(DateFormat.Hm().format(e.start), 'Start', detail: true),
            metric(DateFormat.Hm().format(e.end), 'Ende', detail: true),
            metric(
              '${e.seconds ~/ 3600}:${((e.seconds % 3600) ~/ 60).toString().padLeft(2, '0')}',
              'Dauer',
              detail: true,
            ),
          ],
        ),
        Row(
          crossAxisAlignment: t == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            metric(e.s('tableSize'), 'Tischgröße', detail: true),
            metric(
              locations
                      .where((l) => l['id'] == e.s('location'))
                      .map((l) => (l['room'] ?? '').toString())
                      .where((r) => r.trim().isNotEmpty)
                      .firstOrNull ??
                  '—',
              'Art',
              detail: true,
            ),
            metric(e.currency, 'Währung', detail: true),
          ],
        ),
      ],
    );
  }

  Widget sessionCard(Entry e, {bool expanded = false, bool actions = true}) =>
      surface(
        key: ValueKey(e.id),
        child: ExpansionTile(
          key: PageStorageKey('session-${e.id}'),
          initiallyExpanded: expanded,
          showTrailingIcon: false,
          dense: true,
          visualDensity: VisualDensity.compact,
          minTileHeight: 0,
          tilePadding: EdgeInsets.symmetric(
            horizontal: glass ? 14 : 10,
            vertical: 8,
          ),
          shape: const Border(),
          collapsedShape: const Border(),
          title: SessionSummary(
            key: ValueKey('summary-${e.id}'),
            title: sessionGameLabel(
              e,
              games.where((g) => g['id'] == e.s('game')).firstOrNull,
            ),
            location: e.session ? name(locations, e.s('location')) : '',
            date:
                widget.prefs['dateFormat'] == null ||
                    widget.prefs['dateFormat'] == 'dd.MM.yyyy'
                ? DateFormat('EEE, d. MMM yyyy', 'de').format(e.start)
                : date(e.start),
            result: money(result(e)),
            kind: e.kind,
            outcome: result(e),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  // Recessed trench well: stored data sits apart from the
                  // card chrome (CONVERGED §8 item 1).
                  glass
                      ? GlassWell(
                          padding: const EdgeInsets.all(4),
                          child: sessionMetrics(e),
                        )
                      : sessionMetrics(e),
                  if (e.s('note').isNotEmpty)
                    line('Notiz', Flexible(child: Text(e.s('note')))),
                  if (e.data['sourceRecord'] != null)
                    TextButton.icon(
                      icon: const Icon(Icons.source_outlined),
                      label: const Text('Importierter Quellbeleg / Verlauf'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SourceRecordView(
                            record: Map<String, dynamic>.from(
                              e.data['sourceRecord'],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (glass && e.session) const SizedBox(height: 8),
                  if (e.session)
                    SessionChart(
                      entry: e,
                      active: false,
                      truePerformance: widget.prefs['truePerformance'] != false,
                    ),
                  if (actions)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () => editEntry(e),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Bearbeiten'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            if (await confirm(
                              'Eintrag löschen?',
                              'Dieser Eintrag wird dauerhaft von diesem Gerät gelöscht.',
                            )) {
                              await guarded(() => repo.deleteEntry(e.id));
                            }
                          },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Löschen'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      );
  Widget sessions() {
    if (included.isEmpty) return empty('Keine Einträge für diese Auswahl.');
    // Lazy: build only the year headers and cards that are visible, not
    // every card in the history. The plan keeps the original grouping order.
    final items = <Object>[];
    for (final year in included.map((e) => e.start.year).toSet()) {
      items.add(year);
      items.addAll(included.where((e) => e.start.year == year));
    }
    final hasBest = included.any((e) => e.session);
    return listBuilder(items.length + (hasBest ? 1 : 0), (context, index) {
      if (index == items.length) {
        return card('Beste Sessions', [
          ...(included.where((e) => e.session).toList()
                ..sort((a, b) => result(b).compareTo(result(a))))
              .take(5)
              .map(
                (e) => line(
                  '${date(e.start)} · ${name(locations, e.s('location'))}',
                  value(result(e)),
                ),
              ),
        ]);
      }
      final item = items[index];
      if (item is int) {
        final year = item;
        return Builder(
          builder: (c) {
            final t = tokensOf(c);
            return Center(
              child: Container(
                margin: const EdgeInsets.only(bottom: 18, top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: t?.cardSurface ?? const Color(0xff0c2732),
                  borderRadius: BorderRadius.circular(t == null ? 16 : 4),
                  border: t == null ? null : Border.all(color: t.border),
                ),
                child: Text(
                  '$year',
                  style: TextStyle(
                    color: t?.textTertiary ?? const Color(0xff88a5b2),
                    fontSize: 13,
                  ),
                ),
              ),
            );
          },
        );
      }
      return sessionCard(item as Entry);
    });
  }
  Widget locationList() => list([
    if (locations.isEmpty)
      card('Locations', [
        const Text('Lege eine Location an, um deine Spielorte zu vergleichen.'),
        TextButton(
          onPressed: () => definition('location'),
          child: const Text('Location hinzufügen'),
        ),
      ]),
    ...locations.map((location) {
      final stats = totals(
        included.where((e) => e.s('location') == location['id']).toList(),
      );
      return surface(
        child: ListTile(
          title: Text(location['name']),
          subtitle: Text(
            '${location['room'] ?? 'Home Game'} · ${location['currency'] ?? 'EUR'}\n${stats.entries.length} Einträge · ${number(stats.hours)} h · ${money(stats.hourly)}/h · ${number(stats.win)} % gewonnen',
          ),
          isThreeLine: true,
          trailing: value(stats.profit),
          onTap: () => locationDetail(location, stats),
        ),
      );
    }),
  ]);
  void locationDetail(Json location, Totals stats) {
    // SPEC §6.4: gain distribution and best sessions belong to the detail.
    final wins = stats.sessions.where((e) => result(e) > 0).toList(),
        losses = stats.sessions.where((e) => result(e) < 0).toList(),
        evens =
            stats.sessions.length -
            stats.sessions.where((e) => result(e) != 0).length;
    final winSum = wins.fold<int>(0, (n, e) => n + result(e)),
        lossSum = losses.fold<int>(0, (n, e) => n + result(e));
    final best =
        (stats.sessions.toList()
              ..sort((a, b) => result(b).compareTo(result(a))))
            .take(5);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Location Info')),
          body: list([
            card(location['name'], [
              if (glass)
                GlassWell(
                  chart: true,
                  child: LedgerChart(
                    values: stats.entries.reversed
                        .map((e) => result(e).toDouble())
                        .toList(),
                    cumulative: true,
                  ),
                )
              else
                LedgerChart(
                  values: stats.entries.reversed
                      .map((e) => result(e).toDouble())
                      .toList(),
                  cumulative: true,
                ),
              line('Netto Profit', value(stats.profit)),
              line(
                'ROI',
                Text(
                  '${number(stats.roi)} %',
                  style: glass
                      ? TextStyle(color: outcomeColor(stats.roi))
                      : null,
                ),
              ),
              line(
                'Stunden / €/h',
                Text('${number(stats.hours)} / ${money(stats.hourly)}'),
              ),
              ...entryKinds.map(
                (k) => line(
                  k,
                  Text(
                    '${stats.entries.where((e) => matchesKind(e, k)).length}',
                  ),
                ),
              ),
            ]),
            card('Verteilung der Gewinne', [
              line(
                'Gewonnene Sessions',
                Text('${wins.length} · ${money(winSum)}'),
              ),
              line(
                'Verlorene Sessions',
                Text('${losses.length} · ${money(lossSum)}'),
              ),
              line('Unentschiedene Sessions', Text('$evens')),
              if (winSum - lossSum > 0)
                line(
                  'Gewinnanteil',
                  Text('${number(100 * winSum / (winSum - lossSum))} %'),
                ),
            ]),
            if (best.isNotEmpty)
              card('Beste Sessions', [
                ...best.map(
                  (e) => line(
                    '${date(e.start)} · ${sessionGameLabel(e, games.where((g) => g['id'] == e.s('game')).firstOrNull)}',
                    value(result(e)),
                  ),
                ),
              ]),
            ...stats.entries.map((e) => sessionCard(e)),
          ]),
        ),
      ),
    );
  }

  Widget diagrams() {
    final now = DateTime.now();
    final performance = widget.prefs['truePerformance'] != false;
    final months = monthlyReport(
      included,
      now,
      reportMonths,
      truePerformance: performance,
    );
    final years = yearlyReport(included, now, truePerformance: performance);
    return list([
      card('Monatsübersicht', [
        DropdownButtonFormField<int>(
          key: const ValueKey('report-months'),
          isExpanded: glass,
          initialValue: reportMonths,
          decoration: const InputDecoration(labelText: 'ZEITRAUM'),
          items: [3, 6, 12, 24, 36]
              .map(
                (n) =>
                    DropdownMenuItem(value: n, child: Text('Letzte $n Monate')),
              )
              .toList(),
          onChanged: (v) => setState(() => reportMonths = v!),
        ),
        const SizedBox(height: 16),
        if (glass)
          GlassWell(
            chart: true,
            child: PeriodProfitChart(
              buckets: months,
              monthly: true,
              money: (n) => money(n),
            ),
          )
        else
          PeriodProfitChart(
            buckets: months,
            monthly: true,
            money: (n) => money(n),
          ),
      ]),
      card('Jahresübersicht', [
        if (glass)
          GlassWell(
            chart: true,
            child: PeriodProfitChart(
              buckets: years,
              monthly: false,
              money: (n) => money(n),
            ),
          )
        else
          PeriodProfitChart(
            buckets: years,
            monthly: false,
            money: (n) => money(n),
          ),
      ]),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          'Ergebnisse inklusive Staking, ohne Ein- und Auszahlungen. Monate und Jahre werden getrennt ausgewertet; leere Zeiträume bleiben sichtbar.',
          style: TextStyle(
            color: tokensOf(context)?.textSecondary ?? Colors.blueGrey,
            fontSize: 12,
          ),
        ),
      ),
    ]);
  }

  Widget trend() {
    final data = trendEntries(
      included,
      now: DateTime.now(),
      period: period,
      category: trendKind,
      metric: trendMetric,
    );
    Widget chart(double height) {
      final c = TrendChart(
        entries: data,
        money: (n) => money(n),
        fill: fill,
        sessionAxis: trendMetric == 'Netto Profit/Sessions',
        truePerformance: widget.prefs['truePerformance'] != false,
        height: height,
      );
      // Plot in a recessed well (CONVERGED §8 item 4).
      return glass ? GlassWell(chart: true, child: c) : c;
    }

    Widget control(String label, bool selected, VoidCallback onTap) {
      final t = tokensOf(context);
      return Expanded(
        child: TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 14),
            minimumSize: const Size(0, 44),
            backgroundColor: selected ? t?.fabTop : null,
            foregroundColor: t != null
                ? selected
                      ? t.fabIcon
                      : t.textSecondary
                : selected
                ? accent
                : const Color(0xff7895a1),
          ),
          onPressed: onTap,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ),
      );
    }

    return list([
      surface(
        semanticContainer: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('trend-metric'),
                isExpanded: glass,
                initialValue: trendMetric,
                decoration: const InputDecoration(labelText: 'ART'),
                items:
                    [
                          'Gesamtergebnis',
                          'Netto Profit/Datum',
                          'Netto Profit/Sessions',
                        ]
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                onChanged: (v) => setState(() => trendMetric = v!),
              ),
              const SizedBox(height: 12),
              chart(
                (MediaQuery.sizeOf(context).height * .55)
                    .clamp(300, 570)
                    .toDouble(),
              ),
            ],
          ),
        ),
      ),
      surface(
        child: Column(
          children: [
            Row(
              children: [
                for (final p in ['1W', '1M', '3M', 'YTD', '1J', '3J', 'MAX'])
                  control(p, period == p, () => setState(() => period = p)),
              ],
            ),
            const Divider(height: 1),
            Row(
              children: [
                control(
                  'CASH GAME',
                  trendKind == 'Cash Game',
                  () => setState(() => trendKind = 'Cash Game'),
                ),
                control(
                  'TURNIER',
                  trendKind == 'Turnier',
                  () => setState(() => trendKind = 'Turnier'),
                ),
                control(
                  'GESAMT',
                  trendKind == 'Alle',
                  () => setState(() => trendKind = 'Alle'),
                ),
                control('FÜLLUNG', fill, () => setState(() => fill = !fill)),
              ],
            ),
          ],
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: IconButton.filledTonal(
          tooltip: 'Trend vergrößern',
          icon: const Icon(Icons.open_in_full),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (c) => Scaffold(
                appBar: AppBar(title: Text(trendMetric)),
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: LayoutBuilder(builder: (c, b) => chart(b.maxHeight)),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget staking() {
    final rows = included
        .where(
          (e) =>
              e.kind == 'Staking' ||
              e.n('soldBp') > 0 ||
              e.n('stakingSettlement') != 0 ||
              e.n('stakingBoughtCost') > 0 ||
              e.n('stakingBoughtReturn') > 0 ||
              (e.data['stakingBackers'] as List? ?? const []).isNotEmpty,
        )
        .toList();
    return list([
      card('Staking', [
        if (rows.isEmpty)
          const Text(
            'Noch keine Staking-Einträge. Staking kann separat oder als Anteil einer eigenen Session erfasst werden.',
          ),
        ...rows.map((e) {
          if (e.kind == 'Staking') {
            final id = stakingPlayerId(e);
            // Legacy rows without a player reference still get a sensible
            // label instead of an empty "· —" line.
            final label = id.isEmpty
                ? 'Staking-Geschäft'
                : playerName(players, id);
            return line(
              '${date(e.start)} · $label${isStakingOpen(e) ? ' · offen' : ''}',
              value(result(e)),
            );
          }
          return line(
            '${date(e.start)} · ${number(effectiveSoldBp(e) / 100)} % verkauft',
            value(result(e)),
          );
        }),
        const SizedBox(height: 12),
        Text(
          'Berechnung: (Cash-out + Bounty − Buy-in − Rebuys − Chipausgaben − Ausgaben) × eigener Anteil + vereinbarte Abrechnung + gekaufte Auszahlung − gekaufter Einsatz. „True Performance“ steuert die Auswertung.',
          style: glass
              ? TextStyle(color: tokensOf(context)?.textSecondary, fontSize: 12)
              : null,
        ),
      ]),
    ]);
  }

  Widget maintenance() => list([
    card('Bankroll', [
      line('Einträge', Text('${all.length}')),
      line(
        'Startkapital',
        Text(
          money(
            bankrolls
                .where((b) => b['currency'] == reportCurrency)
                .fold<int>(
                  0,
                  (n, b) => n + ((b['opening'] as num?)?.toInt() ?? 0),
                ),
          ),
        ),
      ),
      if (bankrolls.isNotEmpty)
        TextButton.icon(
          onPressed: () => definition('bankroll', existing: bankrolls.first),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Startkapital / Währung bearbeiten'),
        ),
    ]),
    for (final cat in ['location', 'game'])
      card(cat == 'location' ? 'Locations verwalten' : 'Spiele verwalten', [
        ...(cat == 'location' ? locations : games).map(
          (d) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(cat == 'game' ? gameDefinitionLabel(d) : d['name']),
            subtitle: Text(
              d['hidden'] == true
                  ? 'In Eingabe ausgeblendet'
                  : 'In Eingabe sichtbar',
            ),
            onTap: () => definition(cat, existing: d),
            trailing: IconButton(
              tooltip: 'Zusammenführen',
              icon: const Icon(Icons.merge),
              onPressed: () => merge(cat, d),
            ),
          ),
        ),
        TextButton.icon(
          onPressed: () => definition(cat),
          icon: const Icon(Icons.add),
          label: Text(
            cat == 'location' ? 'Location erstellen' : 'Spiel erstellen',
          ),
        ),
      ]),
    card('Wartung', [
      ListTile(
        title: const Text('Duplikate suchen'),
        subtitle: const Text('Nur prüfen; keine automatische Löschung'),
        onTap: duplicates,
      ),
      const ListTile(
        title: Text('Bulk Tags · Papierkorb'),
        subtitle: Text('Für spätere Versionen vorgesehen'),
        enabled: false,
      ),
    ]),
  ]);

  // --- Players (B0): master data for the staking feature. ---
  Widget playersScreen() {
    final active = players.where((p) => !p.archived).toList();
    final archived = players.where((p) => p.archived).toList();
    return list([
      if (players.isEmpty)
        card('Spieler', [
          const Text(
            'Lege Spieler an, um Staking-Geschäfte und Beteiligungen zu verwalten.',
          ),
          TextButton.icon(
            onPressed: () => playerDialog(),
            icon: const Icon(Icons.add),
            label: const Text('Spieler erstellen'),
          ),
        ])
      else ...[
        surface(
          child: ListTile(
            title: Text('Spieler (${active.length})'),
            subtitle: Text(
              archived.isEmpty
                  ? 'Keine archivierten Spieler'
                  : '${archived.length} archiviert',
            ),
          ),
        ),
        ...active.map(
          (p) => surface(
            child: ListTile(
              title: Text(p.name),
              onTap: () => playerDialog(existing: p),
              trailing: IconButton(
                tooltip: 'Archivieren',
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => archivePlayer(p),
              ),
            ),
          ),
        ),
        if (archived.isNotEmpty)
          card('Archiv (${archived.length})', [
            ...archived.map(
              (p) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                onTap: () => playerDialog(existing: p),
                trailing: TextButton(
                  onPressed: () =>
                      guarded(() => repo.setPlayerArchived(p.id, false)),
                  child: const Text('Aktivieren'),
                ),
              ),
            ),
          ]),
      ],
      card('Staking-Statistik', [
        PlayersStatsView(
          stats: playerDealStats(
            players,
            all,
            truePerformance: widget.prefs['truePerformance'] != false,
          ),
          money: (n) => money(n),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          'Gegeben/Erhalten stammen aus Einzel-Staking; „Backet mich" aus Turnieren, in denen eine Person anteilt. Offene Deals zählen erst nach Abschluss zu den Wertungen.',
          style: TextStyle(
            color: tokensOf(context)?.textSecondary ?? Colors.blueGrey,
            fontSize: 12,
          ),
        ),
      ),
    ]);
  }

  Future<void> archivePlayer(PlayerRef p) async {
    if (await confirm(
      'Spieler archivieren?',
      '„${p.name}“ wird archiviert und nicht mehr in der Auswahl angeboten. Historische Daten bleiben erhalten.',
    )) {
      await guarded(() => repo.setPlayerArchived(p.id, true));
    }
  }

  Future<void> playerDialog({PlayerRef? existing}) async {
    final n = TextEditingController(text: existing?.name ?? '');
    String? error;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(
            existing == null ? 'Spieler erstellen' : 'Spieler bearbeiten',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: n,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: TextStyle(color: tokensOf(c)?.negative ?? negative),
                  ),
                ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  if (await confirm(
                    existing.archived ? 'Wieder aktivieren?' : 'Archivieren?',
                    existing.archived
                        ? '„${existing.name}“ wird wieder für neue Auswahl angeboten.'
                        : '„${existing.name}“ wird archiviert und nicht mehr in der Auswahl angeboten. Historische Daten bleiben erhalten.',
                  )) {
                    await guarded(
                      () => repo.setPlayerArchived(
                        existing.id,
                        !existing.archived,
                      ),
                    );
                    if (c.mounted) Navigator.pop(c);
                  }
                },
                child: Text(
                  existing.archived ? 'Aktivieren' : 'Archivieren',
                  style: TextStyle(
                    color: existing.archived
                        ? Theme.of(c).colorScheme.primary
                        : tokensOf(c)?.negative ?? negative,
                  ),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (existing == null) {
                    await repo.createPlayer(n.text);
                  } else {
                    await repo.renamePlayer(existing.id, n.text);
                  }
                  if (c.mounted) Navigator.pop(c);
                } catch (e) {
                  update(() => error = e.toString());
                }
              },
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );
    n.dispose();
    await refresh();
  }

  Future<void> gameManagement() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (c, update) => Scaffold(
            appBar: AppBar(title: const Text('Spiele verwalten')),
            body: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: glass ? 12 : 16,
                vertical: 16,
              ),
              children: [
                Text(
                  'Name, Limit und Standard-Blinds gelten für neue Sessions. Gespeicherte Blinds, Beträge und laufende Sessions bleiben bei Änderungen erhalten.',
                  style: glass
                      ? TextStyle(
                          color: tokensOf(c)?.textSecondary,
                          fontSize: 13,
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                for (final game in games)
                  glassSurface(
                    c,
                    child: ListTile(
                      title: Text(gameDefinitionLabel(game)),
                      subtitle: Text(
                        '${game['hidden'] == true ? 'Archiviert · nicht für neue Sessions' : 'Für neue Sessions verfügbar'}\n${all.where((e) => e.s('game') == game['id']).length} gespeicherte Einträge',
                      ),
                      isThreeLine: true,
                      onTap: () async {
                        await definition('game', existing: game);
                        if (c.mounted) update(() {});
                      },
                      trailing: IconButton(
                        tooltip: 'Zusammenführen',
                        icon: const Icon(Icons.merge),
                        onPressed: () async {
                          await merge('game', game);
                          await refresh();
                          if (c.mounted) update(() {});
                        },
                      ),
                    ),
                  ),
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Spiel erstellen'),
                  onPressed: () async {
                    await definition('game');
                    if (c.mounted) update(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await refresh();
  }

  Future<void> definition(String cat, {Json? existing}) async {
    final d = Map<String, dynamic>.from(
      existing ??
          {
            'id': newId(),
            'name': '',
            'currency': widget.prefs['currency'] ?? reportCurrency,
            'opening': 0,
            'included': true,
            'room': 'Home Game',
            'limit': 'NL',
            'hidden': false,
            'bigBlind': 0,
            'smallBlind': 0,
            'thirdBlind': 0,
            'ante': 0,
          },
    );
    if (cat == 'game') d.putIfAbsent('gameType', () => 'cash_game');
    final title = cat == 'bankroll'
        ? 'Bankroll'
        : cat == 'location'
        ? 'Location'
        : 'Spiel';
    final n = TextEditingController(text: d['name']);
    final opening = TextEditingController(
      text: existing == null ? '' : moneyInput(d['opening'] ?? 0),
    );
    final bb = TextEditingController(
      text: existing == null ? '' : moneyInput(d['bigBlind'] ?? 0),
    );
    final sb = TextEditingController(
      text: existing == null ? '' : moneyInput(d['smallBlind'] ?? 0),
    );
    final ante = TextEditingController(
      text: existing == null ? '' : moneyInput(d['ante'] ?? 0),
    );
    final third = TextEditingController(
      text: existing == null ? '' : moneyInput(d['thirdBlind'] ?? 0),
    );
    final originalAmounts = {
      for (final key in [
        'opening',
        'bigBlind',
        'smallBlind',
        'thirdBlind',
        'ante',
      ])
        key: d[key] ?? 0,
    };
    String? error;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(
            '$title ${existing == null ? 'erstellen' : 'bearbeiten'}',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('def-name'),
                  controller: n,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 14),
                if (cat != 'game')
                  DropdownButtonFormField<String>(
                    isExpanded: glass,
                    initialValue: d['currency'],
                    decoration: const InputDecoration(labelText: 'Währung'),
                    items: ['EUR', 'USD', 'GBP', 'CHF']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (s) => d['currency'] = s,
                  ),
                if (cat == 'bankroll')
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: TextField(
                      controller: opening,
                      decoration: const InputDecoration(
                        labelText: 'Startkapital',
                      ),
                    ),
                  ),
                if (glass && cat == 'location') const SizedBox(height: 14),
                if (cat == 'location')
                  DropdownButtonFormField<String>(
                    isExpanded: glass,
                    initialValue: d['room'],
                    decoration: const InputDecoration(labelText: 'Raumtyp'),
                    items: ['Home Game', 'Casino', 'Online', 'Sonstige']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (s) => d['room'] = s,
                  ),
                if (cat == 'game') ...[
                  DropdownButtonFormField<String>(
                    isExpanded: glass,
                    initialValue: d['gameType'],
                    decoration: const InputDecoration(labelText: 'Spielart'),
                    items: const [
                      DropdownMenuItem(
                        value: 'cash_game',
                        child: Text('Cash Game'),
                      ),
                      DropdownMenuItem(
                        value: 'tournament',
                        child: Text('Turnier'),
                      ),
                    ],
                    onChanged: existing == null
                        ? (v) => update(() => d['gameType'] = v)
                        : null,
                  ),
                  if (d['gameType'] == 'tournament')
                    const Text(
                      'Blinds optional: Startlevel in Chips, keine Geldeinsätze.',
                    ),
                  if (glass) const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    isExpanded: glass,
                    initialValue: d['limit'],
                    decoration: InputDecoration(
                      labelText: glass ? 'Limit' : null,
                    ),
                    items: ['NL', 'PL', 'FL', 'Sonstige']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (s) => d['limit'] = s,
                  ),
                  for (final pair in [
                    ('Small Blind', sb, 'def-small-blind'),
                    ('Big Blind', bb, 'def-big-blind'),
                    ('Third Blind', third, 'def-third-blind'),
                    ('Ante', ante, 'def-ante'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: TextField(
                        key: ValueKey(pair.$3),
                        controller: pair.$2,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => update(() {}),
                        decoration: InputDecoration(
                          labelText: pair.$1,
                          hintText:
                              pair.$1 == 'Small Blind' &&
                                  bb.text.trim().isNotEmpty
                              ? defaultSmallBlindHint(bb.text)
                              : '0,00',
                        ),
                      ),
                    ),
                ],
                if (cat != 'bankroll')
                  SwitchListTile(
                    title: Text(
                      cat == 'game'
                          ? 'Für neue Sessions archivieren'
                          : 'In Eingabe ausblenden',
                    ),
                    value: d['hidden'] == true,
                    onChanged: (v) => update(() => d['hidden'] = v),
                  ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: tokensOf(c)?.negative ?? negative),
                  ),
              ],
            ),
          ),
          actions: [
            if (existing != null && cat != 'bankroll')
              TextButton(
                onPressed: () async {
                  final count = all
                      .where(
                        (e) =>
                            e.s(cat == 'location' ? 'location' : 'game') ==
                            d['id'],
                      )
                      .length;
                  if (await confirm(
                    cat == 'game'
                        ? 'Spiel archivieren?'
                        : '$title und Einträge löschen?',
                    cat == 'game'
                        ? '$count zugeordnete Einträge und laufende Sessions bleiben erhalten. Das Spiel wird nur für neue Sessions ausgeblendet und kann später wieder aktiviert werden.'
                        : '$count zugeordnete Einträge in allen Bankrolls werden dauerhaft gelöscht. Zum Erhalten der Einträge stattdessen ausblenden oder zusammenführen.',
                  )) {
                    try {
                      await repo.deleteDefinitionAndEntries(cat, d['id']);
                      if (c.mounted) Navigator.pop(c);
                    } catch (e) {
                      update(() => error = e.toString());
                    }
                  }
                },
                child: Text(
                  cat == 'game' ? 'Archivieren' : 'Löschen',
                  style: TextStyle(color: tokensOf(c)?.negative ?? negative),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (n.text.trim().isEmpty) {
                    throw const FormatException('Name fehlt');
                  }
                  d['name'] = n.text.trim();
                  if (cat == 'bankroll') {
                    d['opening'] =
                        existing != null &&
                            opening.text ==
                                moneyInput(originalAmounts['opening'])
                        ? originalAmounts['opening']
                        : amount(opening.text);
                    if (existing != null &&
                        d['currency'] != existing['currency'] &&
                        all.any((e) => e.bankroll == d['id'])) {
                      throw const FormatException(
                        'Währung einer befüllten Bankroll ist nicht änderbar',
                      );
                    }
                  }
                  if (cat == 'location' &&
                      existing != null &&
                      d['currency'] != existing['currency'] &&
                      all.any((e) => e.s('location') == d['id'])) {
                    throw const FormatException(
                      'Bestehende Einträge behalten ihre Währung; bitte neue Location erstellen',
                    );
                  }
                  if (cat == 'game') {
                    d['bigBlind'] =
                        existing != null &&
                            bb.text == moneyInput(originalAmounts['bigBlind'])
                        ? originalAmounts['bigBlind']
                        : amount(bb.text);
                    d['smallBlind'] = sb.text.trim().isEmpty
                        ? defaultSmallBlind(d['bigBlind'])
                        : existing != null &&
                              sb.text ==
                                  moneyInput(originalAmounts['smallBlind'])
                        ? originalAmounts['smallBlind']
                        : amount(sb.text);
                    d['smallBlindOverride'] = sb.text.trim().isNotEmpty;
                    d['thirdBlind'] =
                        existing != null &&
                            third.text ==
                                moneyInput(originalAmounts['thirdBlind'])
                        ? originalAmounts['thirdBlind']
                        : amount(third.text);
                    d['ante'] =
                        existing != null &&
                            ante.text == moneyInput(originalAmounts['ante'])
                        ? originalAmounts['ante']
                        : amount(ante.text);
                    if ([
                      d['bigBlind'],
                      d['smallBlind'],
                      d['thirdBlind'],
                      d['ante'],
                    ].any((v) => v < 0)) {
                      // Zero blinds are valid (e.g. tournament start levels).
                      throw const FormatException(
                        'Blinds dürfen nicht negativ sein',
                      );
                    }
                  }
                  if (existing != null &&
                      cat != 'bankroll' &&
                      !await confirm(
                        'Definition ändern?',
                        cat == 'game'
                            ? 'Name und Standard-Blinds für neue Sessions ändern. Historische Blinds und Beträge sowie die laufende Session bleiben erhalten.'
                            : '${all.where((e) => e.s('location') == d['id']).length} zugeordnete Einträge in allen Bankrolls werden unter dieser Definition angezeigt.',
                      )) {
                    return;
                  }
                  if (existing != null && cat != 'bankroll') {
                    await repo.replaceDefinition(cat, d);
                  } else {
                    await repo.saveDefinition(cat, d);
                  }
                  if (c.mounted) Navigator.pop(c);
                } catch (e) {
                  update(() => error = e.toString());
                }
              },
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );
    await refresh();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    for (final t in [n, opening, bb, sb, third, ante]) {
      t.dispose();
    }
  }

  Future<void> merge(String cat, Json source) async {
    final defs = (cat == 'location' ? locations : games)
        .where(
          (e) =>
              e['id'] != source['id'] &&
              (cat != 'location' || e['currency'] == source['currency']) &&
              (cat != 'game' || e['gameType'] == source['gameType']),
        )
        .toList();
    if (defs.isEmpty) {
      await info(
        'Zusammenführen',
        'Keine passende zweite Definition vorhanden.',
      );
      return;
    }
    String target = defs.first['id'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Zusammenführen'),
        content: DropdownButtonFormField<String>(
          isExpanded: glass,
          initialValue: target,
          items: defs
              .map(
                (d) => DropdownMenuItem<String>(
                  value: d['id'],
                  child: Text(
                    cat == 'game' ? gameDefinitionLabel(d) : d['name'],
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => target = v!,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Weiter'),
          ),
        ],
      ),
    );
    if (ok == true &&
        await confirm(
          'Zusammenführen bestätigen',
          '${all.where((e) => e.s(cat == 'location' ? 'location' : 'game') == source['id']).length} Einträge in allen Bankrolls werden zugeordnet. Gespeicherte Blinds und Beträge bleiben erhalten. „${source['name']}“ wird entfernt.',
        )) {
      await guarded(
        () => repo.replaceDefinition(cat, source, mergeInto: target),
      );
    }
  }

  Future<void> duplicates() async {
    final seen = <String, Entry>{};
    final matches = <Entry>[];
    for (final e in all) {
      final key =
          '${e.start.toIso8601String()}|${e.kind}|${e.invested}|${e.n('cashOut')}|${e.s('location')}|${e.s('game')}|${e.currency}';
      if (seen.containsKey(key)) {
        matches.add(e);
      } else {
        seen[key] = e;
      }
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Mögliche Duplikate')),
          body: list([
            const Text(
              'Gleicher Start, Typ, Buy-in, Cash-out, Location, Spiel und Währung. Gleich aussehende legitime Sessions bitte behalten.',
            ),
            const SizedBox(height: 16),
            if (matches.isEmpty) empty('Keine möglichen Duplikate gefunden.'),
            ...matches.map((e) => sessionCard(e)),
          ]),
        ),
      ),
    );
    await refresh();
  }

  Future<void> filters() async {
    final draft = filter.copy();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.viewInsetsOf(c).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Bankroll Filter',
                    style: glass
                        ? Theme.of(c).dialogTheme.titleTextStyle
                        : const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    isExpanded: glass,
                    initialValue: draft.kind,
                    decoration: const InputDecoration(labelText: 'Art'),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('Alle'),
                      ),
                      ...entryKinds.map(
                        (s) => DropdownMenuItem(value: s, child: Text(s)),
                      ),
                    ],
                    onChanged: (v) => draft.kind = v,
                  ),
                  const SizedBox(height: 14),
                  for (final pair in [
                    ('Location', locations),
                    ('Spiel', games),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: DropdownButtonFormField<String>(
                        isExpanded: glass,
                        initialValue: pair.$1 == 'Location'
                            ? draft.location
                            : draft.game,
                        decoration: InputDecoration(labelText: pair.$1),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('Alle'),
                          ),
                          ...pair.$2.map(
                            (d) => DropdownMenuItem<String>(
                              value: d['id'],
                              child: Text(d['name']),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          if (pair.$1 == 'Location') {
                            draft.location = v;
                          } else {
                            draft.game = v;
                          }
                        },
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: c,
                              initialDate: draft.from ?? DateTime.now(),
                              firstDate: DateTime(1980),
                              lastDate: DateTime(2100),
                            );
                            if (d != null) update(() => draft.from = d);
                          },
                          child: Text(
                            draft.from == null
                                ? 'Von Datum'
                                : date(draft.from!),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: c,
                              initialDate: draft.to ?? DateTime.now(),
                              firstDate: DateTime(1980),
                              lastDate: DateTime(2100),
                            );
                            if (d != null) update(() => draft.to = d);
                          },
                          child: Text(
                            draft.to == null ? 'Bis Datum' : date(draft.to!),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Erweiterte Filter: Blinds, Chipausgaben, Platzierung, Spieler, Bounty, Kalender, Dauer und Geldbereiche folgen später.',
                    style: TextStyle(
                      color: tokensOf(c)?.textSecondary ?? Colors.blueGrey,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () {
                          setState(() => filter = EntryFilter());
                          Navigator.pop(c);
                        },
                        child: const Text('Zurücksetzen'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Abbrechen'),
                      ),
                      FilledButton(
                        onPressed: () {
                          if (draft.from != null &&
                              draft.to != null &&
                              draft.to!.isBefore(draft.from!)) {
                            return;
                          }
                          setState(() => filter = draft);
                          Navigator.pop(c);
                        },
                        child: const Text('Filter'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> account() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Account')),
          body: list([
            card('Lokal · Ohne Server', [
              const Text(
                'Bankroll Tracker funktioniert offline und ohne Konto. Login, Registrierung, Cloud-Synchronisierung und Cloud-Wiederherstellung sind für diese lokale Version nicht verfügbar.',
              ),
              for (final title in [
                'Login',
                'Registrierung',
                'Synchronisieren',
                'Cloud-Wiederherstellung',
              ])
                ListTile(
                  leading: const Icon(Icons.cloud_off),
                  title: Text(title),
                  onTap: () => info(
                    title,
                    'Diese Funktion benötigt einen eigenen Dienst und gehört nicht zur lokalen Version. Deine lokalen Daten bleiben nutzbar.',
                  ),
                ),
            ]),
            card('Daten verwalten', [
              ListTile(
                leading: const Icon(Icons.file_open),
                title: const Text('JSON importieren / Importverlauf'),
                subtitle: const Text('Vorschau, Abgleich und Rücknahme'),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ImportScreen(repo: repo)),
                  );
                  await widget.onPreferences();
                  await refresh();
                },
              ),
              for (final title in [
                'CSV importieren',
                'CSV exportieren',
                'Vollständiges Backup / Wiederherstellen',
              ])
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(title),
                  subtitle: const Text('Geplant: finaler 1.0-Meilenstein'),
                  onTap: () => info(
                    title,
                    'JSON-Import ist über den eigenen Menüpunkt verfügbar. CSV, vollständige Backups und weitere Quellformate folgen im finalen 1.0-Meilenstein.',
                  ),
                ),
              ListTile(
                leading: Icon(
                  Icons.delete_forever,
                  color: tokensOf(context)?.negative ?? negative,
                ),
                title: const Text('Alle lokalen Einträge löschen'),
                subtitle: const Text(
                  'Bankroll-Definitionen und Einstellungen bleiben erhalten. Kein Cloud-Konto vorhanden.',
                ),
                onTap: () async {
                  if (await confirm(
                    'Alle Einträge löschen?',
                    'Alle Sessions, Finanzbewegungen, die laufende Session und Migrationsarchive auf diesem Gerät werden dauerhaft gelöscht.',
                  )) {
                    await guarded(repo.clearLocal);
                    // The data deletion must not be reported as failed when
                    // only the reminder cancellation fails.
                    try {
                      await DeviceServices.cancelReminder();
                    } catch (_) {}
                    if (mounted) Navigator.pop(context);
                  }
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_forever,
                  color: tokensOf(context)?.negative ?? negative,
                ),
                title: const Text('Alle lokalen Daten zurücksetzen'),
                subtitle: const Text(
                  'Auch Bankrolls, Startkapital, Locations, Spiele, Spieler und Einstellungen.',
                ),
                onTap: () async {
                  if (await confirm(
                    'Gesamte lokale App zurücksetzen?',
                    'Alle Einträge, Bankrolls mit Startkapital, Definitionen, Spieler, Einstellungen und laufenden Sessions werden dauerhaft gelöscht. Es gibt keine Cloud-Kopie.',
                  )) {
                    try {
                      await DeviceServices.cancelReminder();
                    } catch (_) {}
                    await guarded(repo.resetAll);
                    await widget.onPreferences();
                    if (mounted) Navigator.pop(context);
                  }
                },
              ),
            ]),
            card('Version / Status', [
              Text(
                'Bankroll Tracker $appVersion · Lokaler Entwicklungsstand\nKeine Abos oder Käufe. Keine Übernahme fremder Lizenzen.\nVollständige Version 1.0: Migration noch ausstehend.',
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget manualScreen(BuildContext tabContext) {
    void reset() {
      DefaultTabController.of(tabContext).animateTo(0);
      setState(() => manualRevision++);
    }

    return EntryForm(
      key: ValueKey('manual-$manualRevision'),
      repo: repo,
      bankrolls: bankrolls,
      locations: locations,
      games: games,
      prefs: widget.prefs,
      players: players,
      embedded: true,
      onCancel: reset,
      onSaved: () async {
        await refresh();
        if (!tabContext.mounted || page != 2) return;
        if (sessionOrigin != null) {
          closeSessions();
        } else {
          reset();
        }
      },
      onManageGames: gameManagement,
      onDefinitionsChanged: refresh,
    );
  }

  Widget liveScreen() {
    if (live == null) {
      if (bankrolls.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      return EntryForm(
        key: const ValueKey('inline-live-setup'),
        repo: repo,
        bankrolls: bankrolls,
        locations: locations,
        games: games,
        prefs: widget.prefs,
        players: players,
        live: true,
        embedded: true,
        onSaved: refresh,
        onDefinitionsChanged: refresh,
        onManageGames: gameManagement,
      );
    }
    final e = Entry(live!);
    final paused = live!['pausedAt'] != null;
    final now = DateTime.now();
    final breakNow = paused
        ? now.difference(DateTime.parse(live!['pausedAt'])).inSeconds
        : 0;
    final elapsed =
        now.difference(e.start).inSeconds - e.n('breakSeconds') - breakNow;
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final clock =
        '${twoDigits(elapsed ~/ 3600)}:${twoDigits(elapsed % 3600 ~/ 60)}:${twoDigits(elapsed % 60)}';
    final pauseDuration =
        '${number((e.n('breakSeconds') + breakNow) / 60)} min';
    final location = name(locations, e.s('location'));
    final stack =
        e.events
            .where((v) => v['kind'] == 'stack')
            .map((v) => (v['value'] as num).toInt())
            .lastOrNull ??
        e.n('buyIn');

    Future<void> togglePause() => guarded(() async {
      final l = Map<String, dynamic>.from(live!);
      final events = Entry(l).events;
      if (paused) {
        await DeviceServices.cancelReminder();
        final at = l.remove('pausedAt');
        final seconds = DateTime.now().difference(DateTime.parse(at)).inSeconds;
        l['breakSeconds'] = (l['breakSeconds'] as int? ?? 0) + seconds;
        events.add({
          'kind': 'break',
          'at': at,
          'end': DateTime.now().toUtc().toIso8601String(),
        });
      } else {
        l['pausedAt'] = DateTime.now().toUtc().toIso8601String();
      }
      l['events'] = events;
      await repo.setState('live', l);
    });

    Future<void> discard() async {
      if (await confirm(
        'Laufende Session verwerfen?',
        'Es wird kein fertiger Eintrag gespeichert.',
      )) {
        await guarded(() async {
          await repo.setState('live', null);
        });
        try {
          await DeviceServices.cancelReminder();
        } catch (_) {}
      }
    }

    if (glass) {
      final t = tokensOf(context)!;
      final events = e.events.reversed;
      return list([
        GlassLiveDashboard(
          elapsed: clock,
          stack: stack,
          location: location,
          entry: e,
          pauseDuration: pauseDuration,
          paused: paused,
          money: money,
          truePerformance: widget.prefs['truePerformance'] != false,
          onPause: togglePause,
          onReminder: pauseReminder,
          onFinish: finish,
          onDiscard: discard,
          onEvent: liveEvent,
        ),
        card('Session-Ereignisse', [
          if (events.isEmpty)
            Text(
              'Noch keine Ereignisse erfasst.',
              style: TextStyle(color: t.textSecondary, fontSize: 13),
            ),
          for (final (i, event) in events.indexed) ...[
            if (i > 0) const Divider(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat.Hm().format(DateTime.parse(event['at']).toLocal()),
                  style: TextStyle(color: t.textSecondary),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(eventName(event['kind']))),
                if (event['value'] != null && event['kind'] != 'note')
                  Flexible(
                    child: Text(
                      money(event['value']),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            if (event['note']?.toString().isNotEmpty == true)
              Text(
                '${event['note']}',
                style: TextStyle(color: t.textSecondary),
              ),
          ],
        ]),
      ]);
    }
    return list([
      card(paused ? 'Session pausiert' : 'Session läuft', [
        Text(clock, style: const TextStyle(fontSize: 48, color: accent)),
        Text('${e.kind} · $location'),
        line('Investiert', value(e.invested)),
        line('Rebuys / Add-ons', Text('${e.n('rebuys')} / ${e.n('addOns')}')),
        line('Aktueller Stack', value(stack)),
        line('Pause', Text(pauseDuration)),
        FilledButton.icon(
          onPressed: togglePause,
          icon: Icon(paused ? Icons.play_arrow : Icons.pause),
          label: Text(paused ? 'Fortsetzen' : 'Pause starten'),
        ),
        if (paused)
          TextButton.icon(
            onPressed: pauseReminder,
            icon: const Icon(Icons.alarm),
            label: const Text('Pausen-Timer setzen'),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => liveEvent('rebuy'),
              child: const Text('Rebuy'),
            ),
            OutlinedButton(
              onPressed: () => liveEvent('addon'),
              child: const Text('Add-on'),
            ),
            OutlinedButton(
              onPressed: () => liveEvent('stack'),
              child: const Text('Stack aktualisieren'),
            ),
            OutlinedButton(
              onPressed: () => liveEvent('note'),
              child: const Text('Notiz'),
            ),
          ],
        ),
        SessionChart(
          entry: e,
          active: true,
          truePerformance: widget.prefs['truePerformance'] != false,
        ),
        FilledButton(onPressed: finish, child: const Text('Session beenden')),
        TextButton(onPressed: discard, child: const Text('Verwerfen')),
      ]),
      card('Session-Ereignisse', [
        for (final v in e.events.reversed)
          line(
            DateFormat.Hm().format(DateTime.parse(v['at']).toLocal()),
            Flexible(
              child: Text(
                '${eventName(v['kind'])} · ${(v['note']?.toString().isNotEmpty == true ? v['note'] : (v['value'] == null ? '' : money(v['value'])))}',
              ),
            ),
          ),
      ]),
    ]);
  }

  Future<void> pauseReminder() async {
    if (live == null || live!['pausedAt'] == null) return;
    if (widget.prefs['notifications'] != true) {
      await info(
        'Pausenerinnerung',
        'Aktiviere Benachrichtigungen in Settings und erlaube sie ausdrücklich in Android.',
      );
      return;
    }
    final controller = TextEditingController();
    final minutes = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Restpause planen'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Minuten ab jetzt (mindestens 3)',
            hintText: '15',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(controller.text);
              if (n != null && n >= 3) Navigator.pop(c, n);
            },
            child: const Text('Erinnerung setzen'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    controller.dispose();
    if (minutes == null) return;
    final at = DateTime.now().add(Duration(minutes: minutes - 2));
    try {
      await DeviceServices.remindAt(at);
      await info(
        'Erinnerung gesetzt',
        'Android benachrichtigt ungefähr zwei Minuten vor dem geplanten Pausenende. Energiesparregeln können Alarme verzögern.',
      );
    } catch (e) {
      await info('Erinnerung nicht gesetzt', e.toString());
    }
  }

  Future<void> liveEvent(String kind) async {
    if (live == null) return;
    final id = live!['id'] as String;
    final text = TextEditingController(), stack = TextEditingController();
    final purchase = kind == 'rebuy' || kind == 'addon';
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(
            purchase
                ? kind == 'rebuy'
                      ? 'Rebuy erfassen'
                      : 'Add-on erfassen'
                : kind == 'stack'
                ? 'Stack aktualisieren'
                : 'Notiz erfassen',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('eventValue'),
                  controller: text,
                  autofocus: true,
                  keyboardType: kind == 'note'
                      ? TextInputType.multiline
                      : const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: kind == 'note'
                        ? 'Notiz'
                        : purchase
                        ? 'Kaufbetrag'
                        : 'Aktueller Stack',
                    hintText: kind == 'note' ? null : '0,00',
                  ),
                ),
                if (purchase) ...[
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('resultingStack'),
                    controller: stack,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Stack nach dem Kauf',
                      hintText: '0,00',
                    ),
                  ),
                ],
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: tokensOf(c)?.negative ?? negative),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(c),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (busy) return;
                      update(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        if (kind != 'note' && text.text.trim().isEmpty) {
                          throw const FormatException('Betrag erforderlich');
                        }
                        final value = kind == 'note' ? 0 : amount(text.text);
                        if (value < 0 || purchase && value == 0) {
                          throw const FormatException(
                            'Kaufbetrag muss positiv sein',
                          );
                        }
                        if (purchase) {
                          if (stack.text.trim().isEmpty) {
                            throw const FormatException(
                              'Stack nach dem Kauf erforderlich',
                            );
                          }
                          await repo.recordPurchase(
                            id,
                            kind,
                            value,
                            amount(stack.text),
                          );
                        } else {
                          await repo.recordObservation(
                            id,
                            kind,
                            value,
                            text.text,
                          );
                        }
                        if (c.mounted) Navigator.pop(c);
                        await refresh();
                      } catch (e) {
                        if (c.mounted) {
                          update(() {
                            error = e.toString();
                            busy = false;
                          });
                        }
                      }
                    },
              child: const Text('Speichern'),
            ),
          ],
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    text.dispose();
    stack.dispose();
  }

  Future<void> finish() async {
    final l = Map<String, dynamic>.from(live!);
    final now = DateTime.now();
    if (l['pausedAt'] != null) {
      final at = l.remove('pausedAt');
      l['breakSeconds'] =
          (l['breakSeconds'] as int? ?? 0) +
          now.difference(DateTime.parse(at)).inSeconds;
      l['events'] = [
        ...Entry(l).events,
        // UTC like every other event timestamp; local ISO would mix zones.
        {'kind': 'break', 'at': at, 'end': now.toUtc().toIso8601String()},
      ];
    }
    l['end'] = now.toUtc().toIso8601String();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EntryForm(
          repo: repo,
          bankrolls: bankrolls,
          locations: locations,
          games: games,
          entry: Entry(l),
          finishing: true,
          onManageGames: gameManagement,
          prefs: widget.prefs,
          players: players,
        ),
      ),
    );
    await refresh();
    if (live == null) await DeviceServices.cancelReminder();
  }
}

class LedgerChart extends StatefulWidget {
  final List<double> values;
  final bool cumulative, fill;
  final List<DateTime>? dates;
  const LedgerChart({
    super.key,
    required this.values,
    this.cumulative = false,
    this.fill = true,
    this.dates,
  });
  @override
  State<LedgerChart> createState() => _LedgerChartState();
}

class _LedgerChartState extends State<LedgerChart> {
  // Reuse the painter while the data is unchanged so parent rebuilds do not
  // force a repaint of an identical chart.
  _Chart? _painter;
  List<double>? _values;
  List<DateTime>? _dates;
  bool? _cumulative, _fill;
  GlassTokens? _tokens;

  @override
  Widget build(BuildContext context) {
    final values = widget.values;
    final tokens = tokensOf(context);
    if (_painter == null ||
        !_sameList(_values, values) ||
        !_sameList(_dates, widget.dates) ||
        _cumulative != widget.cumulative ||
        _fill != widget.fill ||
        !identical(_tokens, tokens)) {
      _values = values;
      _dates = widget.dates;
      _cumulative = widget.cumulative;
      _fill = widget.fill;
      _tokens = tokens;
      _painter = _Chart(values, widget.cumulative, widget.fill, widget.dates, tokens);
    }
    return SizedBox(
      height: 180,
      child: values.isEmpty
          ? Center(
              child: Text(
                'Noch keine Daten',
                style: TextStyle(
                  color: tokens?.textSecondary ?? Colors.blueGrey,
                ),
              ),
            )
          : CustomPaint(painter: _painter, size: Size.infinite),
    );
  }
}

bool _sameList<T>(List<T>? a, List<T>? b) {
  if (a == null || b == null) return a == null && b == null;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class _Chart extends CustomPainter {
  final List<double> data;
  final bool cumulative, fill;
  final List<DateTime>? dates;
  final GlassTokens? t;
  _Chart(this.data, this.cumulative, this.fill, this.dates, [this.t]);
  @override
  void paint(Canvas canvas, Size size) {
    final tk = t;
    final values = <double>[0];
    double total = 0;
    for (final v in data) {
      total = cumulative ? total + v : v;
      values.add(total);
    }
    final low = values.reduce((a, b) => a < b ? a : b),
        high = values.reduce((a, b) => a > b ? a : b);
    final span = high == low ? 1 : high - low;
    final w = size.width, h = size.height - 30;
    final grid = Paint()
      ..color = tk?.gridLine ?? Colors.blueGrey.withValues(alpha: .25)
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      canvas.drawLine(Offset(0, i * h / 3), Offset(w, i * h / 3), grid);
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      var x = i * w / (values.length - 1);
      if (dates != null && dates!.length == data.length && dates!.length > 1) {
        final duration = dates!.last.difference(dates!.first).inMicroseconds;
        if (duration > 0) {
          x = i == 0
              ? 0
              : dates![i - 1].difference(dates!.first).inMicroseconds /
                    duration *
                    w;
        }
      }
      final y = h - (values[i] - low) / span * h;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (fill) {
      final area = Path.from(path)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        area,
        Paint()..color = tk?.chartArea ?? accent.withValues(alpha: .12),
      );
    }
    // Keep the zero reference distinct from the cumulative line.
    if (tk != null) {
      final zeroY = h - (0 - low) / span * h;
      final zero = Paint()
        ..color = tk.zeroBaseline
        ..strokeWidth = 1;
      for (double x = 0; x < w; x += 9) {
        canvas.drawLine(
          Offset(x, zeroY),
          Offset(x + 5 > w ? w : x + 5, zeroY),
          zero,
        );
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = tk?.chartLine ?? accent
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
    for (final tuple in [(low, h), (high, 0.0)]) {
      final p = TextPainter(
        text: TextSpan(
          text: (tuple.$1 / unit).toStringAsFixed(2),
          style: TextStyle(
            color: tk?.axisLabel ?? Colors.blueGrey,
            fontSize: 10,
            fontFeatures: tk == null
                ? null
                : const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, Offset(4, tuple.$2));
    }
  }

  @override
  bool shouldRepaint(covariant _Chart oldDelegate) => true;
}
