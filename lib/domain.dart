import 'dart:math';

import 'package:uuid/uuid.dart';

import 'staking.dart';

// Stored legacy values remain readable for migration and existing records.
const kinds = [
  'Cash Game',
  'Turnier',
  'Mehrtages Turnier',
  'Casino Games',
  'Jackpot/Bonus',
  'Kosten',
  'Einzahlung/Auszahlung',
];
const entryKinds = [
  'Cash Game',
  'Turnier',
  'Einzahlung',
  'Auszahlung',
  'Staking',
];
const liveKinds = ['Cash Game', 'Turnier'];
bool isTournament(String kind) => kind == kinds[1] || kind == kinds[2];
bool isTransfer(String kind) =>
    kind == kinds[6] || kind == 'Einzahlung' || kind == 'Auszahlung';
bool matchesKind(Entry entry, String kind) => switch (kind) {
  'Turnier' => isTournament(entry.kind),
  'Einzahlung' => isTransfer(entry.kind) && entry.transfer > 0,
  'Auszahlung' => isTransfer(entry.kind) && entry.transfer < 0,
  _ => entry.kind == kind,
};
String entryKindLabel(String kind) => isTournament(kind)
    ? 'Turnier'
    : entryKinds.contains(kind)
    ? kind
    : isTransfer(kind)
    ? 'Ein-/Auszahlung (Bestand)'
    : 'Archivierter Eintrag';
const unit = 10000;

/// Single source for the user-visible app version (mirrors pubspec `0.1.3+4`).
const String appVersion = '0.1.3';
String newId() => const Uuid().v4();
int amount(String input) {
  var s = input.trim().replaceAll(' ', '');
  if (s.isEmpty) return 0;
  if (s.contains(',')) {
    // Comma is the German decimal separator; dots are thousands separators.
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else {
    // No comma decimal: a dot followed by exactly three digits is a German
    // thousands separator (1.234 -> 1234). Any other dot stays decimal
    // (1.5, 0.1234), so four-decimal amounts and cents parse unchanged.
    s = s.replaceAllMapped(RegExp(r'\.(\d{3})(?!\d)'), (m) => m[1]!);
  }
  if (!RegExp(r'^-?\d+(\.\d{1,4})?$').hasMatch(s)) {
    throw const FormatException('Betrag: maximal 4 Nachkommastellen');
  }
  final negative = s.startsWith('-');
  s = s.replaceAll('-', '');
  final p = s.split('.');
  return (int.parse(p[0]) * unit +
          int.parse((p.length > 1 ? p[1] : '').padRight(4, '0'))) *
      (negative ? -1 : 1);
}

int shareBasisPoints(String input) {
  final scaled = amount(input);
  if (scaled < 0 || scaled > 100 * unit || scaled % 100 != 0) {
    throw const FormatException(
      'Anteile: 0–100 %, maximal zwei Nachkommastellen',
    );
  }
  return scaled ~/ 100;
}

String decimal(int n) =>
    '${n < 0 ? '-' : ''}${n.abs() ~/ unit},${(n.abs() % unit).toString().padLeft(4, '0')}';
// Two-decimal presentation; raw stored amounts retain four-decimal precision.
String moneyInput(int n) => (n / unit).toStringAsFixed(2).replaceAll('.', ',');
// Inputs use cents; an odd-cent big blind defaults to the nearest cent.
int defaultSmallBlind(int bigBlind) => ((bigBlind / 2) / 100).round() * 100;
String defaultSmallBlindHint(String input) {
  try {
    return moneyInput(defaultSmallBlind(amount(input)));
  } catch (_) {
    return '0,00';
  }
}

class ChartBounds {
  final double low, high;
  const ChartBounds(this.low, this.high);
  factory ChartBounds.of(Iterable<num> values) {
    var lo = 0.0, hi = 0.0;
    for (final v in values) {
      lo = min(lo, v.toDouble());
      hi = max(hi, v.toDouble());
    }
    final pad = hi == lo ? unit.toDouble() : (hi - lo) * .10;
    return ChartBounds(lo - pad, hi + pad);
  }
  double get span => high - low;
}

typedef Json = Map<String, dynamic>;

class Entry {
  final Json data;
  Entry(this.data);
  String get id => data['id'];
  String get kind => data['kind'] ?? kinds.first;
  String get bankroll => data['bankroll'];
  String get currency => data['currency'] ?? 'EUR';
  DateTime get start => DateTime.parse(data['start']).toLocal();
  DateTime get end => DateTime.parse(data['end'] ?? data['start']).toLocal();
  int n(String key) => (data[key] as num?)?.toInt() ?? 0;
  String s(String key) => data[key]?.toString() ?? '';
  bool get session => kinds.take(4).contains(kind);
  bool get poker => kinds.take(3).contains(kind);
  int get invested => n('buyIn') + n('rebuyCost');
  int capital({bool truePerformance = true}) => truePerformance
      ? invested * (10000 - effectiveSoldBp(this)) ~/ 10000 +
            n('stakingBoughtCost') +
            // When rebuy share is off the rebuy is entirely my money, so add
            // back the backer share of my own rebuy to my capital (keeps ROI
            // denominator consistent with profit()).
            (stakingRebuyShare(this)
                ? 0
                : effectiveSoldBp(this) * n('rebuyCost') ~/ 10000)
      : invested;
  int get transfer => kind == 'Auszahlung'
      ? -n('transfer').abs()
      : kind == 'Einzahlung'
      ? n('transfer').abs()
      : n('transfer');
  int get rawProfit => isTransfer(kind)
      ? transfer
      : kind == 'Staking'
      ? n('stakingBoughtReturn') -
            n('stakingBoughtCost') +
            n('stakingSettlement')
      : kind == kinds[5]
      ? -n('expenses')
      : kind == kinds[4]
      ? n('cashOut')
      : n('cashOut') + n('bounty') - invested - n('chipExpenses');
  int profit({bool truePerformance = true}) {
    if (!session) return rawProfit;
    final base = rawProfit - (truePerformance ? n('expenses') : 0);
    return truePerformance
        ? stakedProfit(
            base: base,
            soldBp: effectiveSoldBp(this),
            rebuyShare: stakingRebuyShare(this),
            rebuys: n('rebuyCost'),
          ) +
              n('stakingSettlement') +
              n('stakingBoughtReturn') -
              n('stakingBoughtCost')
        : base;
  }

  int get seconds => data.containsKey('reportedDurationSeconds')
      ? n('reportedDurationSeconds')
      : max(0, end.difference(start).inSeconds - n('breakSeconds'));
  double get hours => seconds / 3600;
  double get hands => hours * (n('handsPerHour') == 0 ? 25 : n('handsPerHour'));
  List<Json> get events => (data['events'] as List? ?? [])
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  void validate() {
    if (!kinds.contains(kind) && !entryKinds.contains(kind)) {
      throw const FormatException('Unbekannte Art');
    }
    if ((kind == 'Einzahlung' || kind == 'Auszahlung') && n('transfer') <= 0) {
      throw const FormatException('Betrag muss positiv sein');
    }
    if (end.isBefore(start)) {
      throw const FormatException('Ende liegt vor Start');
    }
    if (n('breakSeconds') < 0 ||
        n('breakSeconds') > end.difference(start).inSeconds) {
      throw const FormatException('Pause überschreitet Sessiondauer');
    }
    if (data.containsKey('reportedDurationSeconds') &&
        (n('reportedDurationSeconds') < 0 ||
            n('reportedDurationSeconds') > end.difference(start).inSeconds)) {
      throw const FormatException('Erfasste Spieldauer überschreitet Zeitraum');
    }
    for (final k in [
      'buyIn',
      'cashOut',
      'rebuyCost',
      'rebuys',
      'expenses',
      'chipExpenses',
      'bounty',
      'handsPerHour',
      'placement',
      'players',
      'stakingBoughtCost',
      'stakingBoughtReturn',
    ]) {
      if (n(k) < 0) throw FormatException('$k darf nicht negativ sein');
    }
    if (n('soldBp') < 0 || n('soldBp') > 10000) {
      throw const FormatException('Anteile müssen zwischen 0 und 100 % liegen');
    }
    backerSharesBp(this); // Σ shareBp ≤ 10000, per-share bounds.
    if (n('players') > 0 && n('placement') > n('players')) {
      throw const FormatException('Platzierung über Spieleranzahl');
    }
  }
}

/// Play intervals for one session: the session span minus break periods.
///
/// Timed break events carve out the breaks; they are parsed to instants first
/// so mixed UTC/local offsets sort chronologically rather than lexicographically.
/// Every event is clipped to whole seconds inside [start, end] and merged, so
/// stale events from an earlier edit — outside the bounds, overlapping or out
/// of order — can never push play past the span. The total play always equals
/// [Entry.seconds] (the authoritative break-adjusted duration, including
/// reportedDurationSeconds), so the union and non-union totals derive from the
/// same intervals and agree for a single session.
List<List<DateTime>> playIntervals(Entry e) {
  final budget = e.seconds;
  if (budget <= 0) return <List<DateTime>>[];
  final spanSeconds = e.end.difference(e.start).inSeconds;
  final clipped = <List<int>>[];
  for (final event in e.events) {
    if (event['kind'] != 'break' || event['at'] == null || event['end'] == null) {
      continue;
    }
    final at = DateTime.parse(event['at'] as String);
    final end = DateTime.parse(event['end'] as String);
    if (!end.isAfter(at)) continue;
    // Clip to the session span; stale events left entirely outside or
    // inverted by an edit drop out.
    final from = max(0, at.difference(e.start).inSeconds);
    final to = min(spanSeconds, end.difference(e.start).inSeconds);
    if (to > from) clipped.add([from, to]);
  }
  // Sort by start and merge overlapping spans so out-of-order or overlapping
  // break edits cannot double-count break time.
  clipped.sort((a, b) => a[0] != b[0] ? a[0] - b[0] : a[1] - b[1]);
  final merged = <List<int>>[];
  for (final c in clipped) {
    if (merged.isNotEmpty && c[0] <= merged.last[1]) {
      if (c[1] > merged.last[1]) merged.last[1] = c[1];
    } else {
      merged.add(c);
    }
  }
  // Remove recorded break time capped at the authoritative breakSeconds
  // (span - budget), then trim any surplus from the tail, so total play
  // always equals Entry.seconds and never exceeds the budget.
  final targetBreak = spanSeconds - budget;
  final intervals = <List<int>>[];
  var cursor = 0, removed = 0;
  for (final c in merged) {
    if (removed >= targetBreak) break;
    if (c[0] > cursor) intervals.add([cursor, c[0]]);
    final take = min(c[1] - c[0], targetBreak - removed);
    removed += take;
    cursor = c[0] + take;
  }
  if (cursor < spanSeconds) {
    var tailEnd = spanSeconds;
    final surplus = targetBreak - removed;
    if (surplus > 0) {
      tailEnd -= surplus;
      if (tailEnd < cursor) tailEnd = cursor;
    }
    if (tailEnd > cursor) intervals.add([cursor, tailEnd]);
  }
  return [
    for (final i in intervals)
      [
        e.start.add(Duration(seconds: i[0])),
        e.start.add(Duration(seconds: i[1])),
      ],
  ];
}

class Totals {
  final List<Entry> entries;
  final bool truePerformance, unionTime;
  Totals(this.entries, {this.truePerformance = true, this.unionTime = false});
  List<Entry> get sessions => entries.where((e) => e.session).toList();
  int get profit => sessions.fold(
    0,
    (n, e) => n + e.profit(truePerformance: truePerformance),
  );
  int get balanceEffect =>
      entries.fold(0, (n, e) => n + e.profit(truePerformance: truePerformance));
  /// Open staking entries stay visible but count 0 here until finalized.
  int get settledStakingNet => entries
      .where((e) => e.kind == 'Staking' && !isStakingOpen(e))
      .fold(0, (n, e) => n + stakingNet(e));
  int get invested => sessions.fold(
    0,
    (n, e) => n + e.capital(truePerformance: truePerformance),
  );
  int get cashOut =>
      sessions.fold(0, (n, e) => n + e.n('cashOut') + e.n('bounty'));
  double get hours {
    var seconds = 0;
    if (!unionTime) {
      // Non-union: each session contributes exactly its authoritative
      // duration (breakSeconds / reportedDurationSeconds adjusted).
      for (final e in sessions) {
        seconds += e.seconds;
      }
      return seconds / 3600;
    }
    final intervals = <List<DateTime>>[];
    for (final e in sessions) {
      intervals.addAll(playIntervals(e));
    }
    intervals.sort((a, b) => a[0].compareTo(b[0]));
    DateTime? from, to;
    for (final i in intervals) {
      if (to == null) {
        from = i[0];
        to = i[1];
      } else if (!i[0].isAfter(to)) {
        if (i[1].isAfter(to)) to = i[1];
      } else {
        seconds += to.difference(from!).inSeconds;
        from = i[0];
        to = i[1];
      }
    }
    if (to != null) seconds += to.difference(from!).inSeconds;
    return seconds / 3600;
  }

  double get hourly => hours == 0 ? 0 : profit / hours;
  double get roi => invested == 0 ? 0 : 100 * profit / invested;
  double get hands => sessions.fold(0.0, (n, e) => n + e.hands);
  double get per100 => hands == 0 ? 0 : profit / hands * 100;
  double get win => sessions.isEmpty
      ? 0
      : 100 *
            sessions
                .where((e) => e.profit(truePerformance: truePerformance) > 0)
                .length /
            sessions.length;
  double get bb => sessions.fold(
    0.0,
    (n, e) =>
        n +
        (e.n('bigBlind') == 0
            ? 0
            : e.profit(truePerformance: truePerformance) / e.n('bigBlind')),
  );
}

class EntryFilter {
  String? kind, location, game;
  DateTime? from, to;
  /// [to] is inclusive of the whole day: the bound is the next *local*
  /// calendar midnight, not +24h, so DST days (23h/25h) stay correct.
  bool matches(Entry e) =>
      (kind == null || matchesKind(e, kind!)) &&
      (location == null || e.s('location') == location) &&
      (game == null || e.s('game') == game) &&
      (from == null || !e.start.isBefore(from!)) &&
      (to == null || e.start.isBefore(DateTime(to!.year, to!.month, to!.day + 1)));
  EntryFilter copy() => EntryFilter()
    ..kind = kind
    ..location = location
    ..game = game
    ..from = from
    ..to = to;
  bool get active =>
      kind != null ||
      location != null ||
      game != null ||
      from != null ||
      to != null;
}
