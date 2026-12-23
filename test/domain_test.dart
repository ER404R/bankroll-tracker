import 'package:flutter_test/flutter_test.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/session_chart.dart';

Entry fixture({
  String kind = 'Cash Game',
  int buy = 200000,
  int cash = 110000,
  int rebuy = 200000,
  int breaks = 0,
  String start = '2026-01-01T10:00:00',
  String end = '2026-01-01T12:00:00',
}) => Entry({
  'id': newId(),
  'bankroll': 'bank',
  'currency': 'EUR',
  'kind': kind,
  'start': start,
  'end': end,
  'buyIn': buy,
  'cashOut': cash,
  'rebuyCost': rebuy,
  'breakSeconds': breaks,
  'handsPerHour': 25,
});
void main() {
  test('exact localized money and invalid values', () {
    expect(amount('1.234,5678'), 12345678);
    expect(amount('-0,01'), -100);
    expect(amount('12.34'), 123400);
    expect(() => amount('NaN'), throwsFormatException);
    expect(() => amount('1,00001'), throwsFormatException);
  });
  test(
    'dot is a German thousands separator only for exactly-three-digit groups',
    () {
      // Owner-approved decision: no comma + dot followed by exactly 3 digits is
      // a thousands separator (1.234 -> 1234); every other dot stays decimal.
      expect(amount('1.234'), 1234 * unit);
      expect(amount('12.345'), 12345 * unit);
      expect(amount('1.234.567'), 1234567 * unit);
      expect(amount('-1.234'), -1234 * unit);
      // Dot-as-decimal preserved for non-three-digit groups.
      expect(amount('1.5'), 15000);
      expect(amount('12.34'), 123400);
      expect(amount('0.1234'), 1234);
      expect(amount('1.2345'), 12345);
      // Comma decimal still treats dots as thousands separators.
      expect(amount('1.234,5678'), 12345678);
    },
  );
  test('rebuy loss and independent aggregates', () {
    final a = fixture();
    expect(a.invested, 400000);
    expect(a.profit(), -290000);
    expect(Totals([a]).roi, -72.5);
    final b = fixture(buy: 100000, cash: 600000, rebuy: 0);
    final t = Totals([a, b]);
    expect(t.profit, 210000);
    expect(t.hourly, 52500);
    expect(t.roi, 42);
    expect(t.hands, 100);
    expect(t.per100, 210000);
  });
  test('transfers bonuses costs affect balance only', () {
    final transfer = fixture(kind: kinds[6])..data['transfer'] = 1000000;
    final cost = fixture(kind: kinds[5])..data['expenses'] = 20000;
    final bonus = fixture(kind: kinds[4], cash: 70000);
    final t = Totals([transfer, cost, bonus]);
    expect(t.sessions, isEmpty);
    expect(t.balanceEffect, 1050000);
    expect(t.roi, 0);
    expect(t.hourly, 0);
  });
  test(
    'overnight and zero cash-out valid, invalid time and breaks rejected',
    () {
      final e = fixture(
        cash: 0,
        breaks: 1800,
        start: '2026-01-01T23:00:00',
        end: '2026-01-02T01:00:00',
      );
      e.validate();
      expect(e.hours, 1.5);
      expect(e.profit(), -400000);
      expect(() => fixture(breaks: 7201).validate(), throwsFormatException);
      expect(
        () => fixture(end: '2026-01-01T09:00:00').validate(),
        throwsFormatException,
      );
    },
  );
  test('overlap interval union and event breaks', () {
    final a = fixture(start: '2026-01-01T10:00:00', end: '2026-01-01T12:00:00');
    final b = fixture(start: '2026-01-01T11:00:00', end: '2026-01-01T13:00:00');
    expect(Totals([a, b]).hours, 4);
    expect(Totals([a, b], unionTime: true).hours, 3);
    a.data['events'] = [
      {
        'kind': 'break',
        'at': '2026-01-01T10:00:00',
        'end': '2026-01-01T11:00:00',
      },
    ];
    a.data['breakSeconds'] = 3600;
    expect(Totals([a, b], unionTime: true).hours, 2);
  });
  test('play intervals sort breaks by instant and total matches non-union', () {
    // Two breaks whose lexicographic order differs from chronological order:
    // "11:00:00+02:00" (09:00Z) must sort before "10:00:00Z" (10:00Z).
    final e = fixture(
      start: '2026-01-01T10:00:00+02:00', // 08:00Z
      end: '2026-01-01T13:00:00+02:00', // 11:00Z
      breaks: 2700, // 45 min == sum of the timed breaks below
    );
    e.data['events'] = [
      {
        'kind': 'break',
        'at': '2026-01-01T11:00:00+02:00', // 09:00Z
        'end': '2026-01-01T11:30:00+02:00', // 09:30Z
      },
      {
        'kind': 'break',
        'at': '2026-01-01T10:00:00Z', // 10:00Z
        'end': '2026-01-01T10:15:00Z', // 10:15Z
      },
    ];
    final intervals = playIntervals(e);
    expect(intervals.length, 3);
    expect(intervals[0][0].toUtc().hour, 8);
    expect(intervals[0][1].toUtc().hour, 9);
    expect(intervals[1][0].toUtc().hour, 9);
    expect(intervals[1][0].toUtc().minute, 30);
    expect(intervals[1][1].toUtc().hour, 10);
    expect(intervals[2][0].toUtc().hour, 10);
    expect(intervals[2][0].toUtc().minute, 15);
    expect(intervals[2][1].toUtc().hour, 11);
    // Total play equals the authoritative duration, so union and non-union agree.
    final total = intervals.fold(
      0,
      (s, i) => s + i[1].difference(i[0]).inSeconds,
    );
    expect(total, e.seconds);
    expect(Totals([e]).hours, e.seconds / 3600);
    expect(Totals([e], unionTime: true).hours, e.seconds / 3600);
  });
  test('stale break events outside the session bounds cannot inflate play', () {
    // Leftover 11:30-11:40 and 09:00-09:10 breaks from an earlier edit of a
    // 10-11 session: clipped away entirely, play stays at the budget.
    final e = fixture(
      start: '2026-01-01T10:00:00',
      end: '2026-01-01T11:00:00',
      breaks: 600,
    );
    e.data['events'] = [
      {'kind': 'break', 'at': '2026-01-01T11:30:00', 'end': '2026-01-01T11:40:00'},
      {'kind': 'break', 'at': '2026-01-01T09:00:00', 'end': '2026-01-01T09:10:00'},
    ];
    final intervals = playIntervals(e);
    expect(intervals.length, 1);
    expect(intervals.single[0].isAtSameMomentAs(e.start), isTrue);
    expect(intervals.single[1].difference(e.start).inSeconds, e.seconds);
    expect(Totals([e]).hours, e.seconds / 3600);
    expect(Totals([e], unionTime: true).hours, e.seconds / 3600);
  });
  test('overlapping and out-of-order breaks merge into one capped carve-out', () {
    final e = fixture(
      start: '2026-01-01T10:00:00',
      end: '2026-01-01T12:00:00',
      breaks: 1800,
    );
    e.data['events'] = [
      {'kind': 'break', 'at': '2026-01-01T10:35:00', 'end': '2026-01-01T10:45:00'},
      {'kind': 'break', 'at': '2026-01-01T10:20:00', 'end': '2026-01-01T10:30:00'},
      {'kind': 'break', 'at': '2026-01-01T10:25:00', 'end': '2026-01-01T10:40:00'},
    ];
    final intervals = playIntervals(e);
    // Merged break 10:20-10:45 (1500s) removed, 300s surplus trimmed from tail.
    expect(intervals.length, 2);
    expect(intervals[0][0].isAtSameMomentAs(e.start), isTrue);
    expect(intervals[0][1].difference(e.start).inSeconds, 1200);
    expect(intervals[1][0].difference(e.start).inSeconds, 2700);
    expect(intervals[1][1].difference(e.start).inSeconds, 6900);
    final total = intervals.fold(
      0,
      (s, i) => s + i[1].difference(i[0]).inSeconds,
    );
    expect(total, e.seconds);
    expect(Totals([e]).hours, e.seconds / 3600);
    expect(Totals([e], unionTime: true).hours, e.seconds / 3600);
  });
  test('reportedDurationSeconds is the authoritative budget in both totals', () {
    final e = fixture(
      start: '2026-01-01T10:00:00',
      end: '2026-01-01T12:00:00',
    );
    e.data['reportedDurationSeconds'] = 5400;
    e.data['events'] = [
      {'kind': 'break', 'at': '2026-01-01T10:30:00', 'end': '2026-01-01T10:40:00'},
      // Stale: starts after the session end.
      {'kind': 'break', 'at': '2026-01-01T12:10:00', 'end': '2026-01-01T12:20:00'},
    ];
    final total = playIntervals(e).fold(
      0,
      (s, i) => s + i[1].difference(i[0]).inSeconds,
    );
    expect(e.seconds, 5400);
    expect(total, e.seconds);
    expect(Totals([e]).hours, e.seconds / 3600);
    expect(Totals([e], unionTime: true).hours, e.seconds / 3600);
  });
  test('fractional-second live break times stay whole-second consistent', () {
    final e = fixture(
      start: '2026-01-01T10:00:00',
      end: '2026-01-01T10:10:00',
      breaks: 30,
    );
    e.data['events'] = [
      {
        'kind': 'break',
        'at': '2026-01-01T10:02:00.500',
        'end': '2026-01-01T10:02:30.750',
      },
    ];
    final total = playIntervals(e).fold(
      0,
      (s, i) => s + i[1].difference(i[0]).inSeconds,
    );
    expect(total, e.seconds);
    expect(Totals([e]).hours, e.seconds / 3600);
    expect(Totals([e], unionTime: true).hours, e.seconds / 3600);
  });
  test('date filter to spans the whole to-day across DST transitions', () {
    // Needs a real DST zone: 2026-03-29 (Berlin) is 23h, 2026-10-25 is 25h.
    final dstDays =
        DateTime(2026, 3, 30).difference(DateTime(2026, 3, 29)).inHours == 23 &&
        DateTime(2026, 10, 26).difference(DateTime(2026, 10, 25)).inHours == 25;
    if (!dstDays) return;
    final fallBack = EntryFilter()..to = DateTime(2026, 10, 25);
    expect(
      fallBack.matches(
        fixture(start: '2026-10-25T23:30:00', end: '2026-10-25T23:45:00'),
      ),
      isTrue,
    );
    expect(
      fallBack.matches(
        fixture(start: '2026-10-26T00:30:00', end: '2026-10-26T00:45:00'),
      ),
      isFalse,
    );
    final springForward = EntryFilter()..to = DateTime(2026, 3, 29);
    expect(
      springForward.matches(
        fixture(start: '2026-03-29T23:30:00', end: '2026-03-29T23:45:00'),
      ),
      isTrue,
    );
    expect(
      springForward.matches(
        fixture(start: '2026-03-30T00:30:00', end: '2026-03-30T00:45:00'),
      ),
      isFalse,
    );
  });
  test('stackPoints order events by instant, not ISO string, ties stable', () {
    // 12:00+02:00 is 10:00Z, chronologically before 11:00Z even though its
    // ISO string sorts later lexicographically.
    final e = fixture(start: '2026-01-01T09:00:00Z', end: '2026-01-01T13:00:00Z');
    e.data['events'] = [
      {'kind': 'stack', 'at': '2026-01-01T11:00:00Z', 'value': 300000},
      {'kind': 'stack', 'at': '2026-01-01T12:00:00+02:00', 'value': 500000},
    ];
    final points = stackPoints(e);
    expect(points.length, 4);
    expect(points[1].stack, 500000);
    expect(points[2].stack, 300000);
    expect(points[1].at.isBefore(points[2].at), isTrue);
    // Same instant via different offsets: keep original index order.
    final t = fixture();
    t.data['events'] = [
      {'kind': 'stack', 'at': '2026-01-01T12:00:00+02:00', 'value': 400000},
      {'kind': 'stack', 'at': '2026-01-01T10:00:00Z', 'value': 600000},
    ];
    final tied = stackPoints(t);
    expect(tied[1].stack, 400000);
    expect(tied[2].stack, 600000);
  });
  test('stake normalization per session, sold shares, expenses', () {
    final a = fixture(buy: 100000, cash: 200000, rebuy: 0)
      ..data['bigBlind'] = 1000;
    final b = fixture(buy: 100000, cash: 300000, rebuy: 0)
      ..data['bigBlind'] = 2000;
    expect(Totals([a, b]).bb, 200);
    a.data['soldBp'] = 5000;
    a.data['expenses'] = 10000;
    a.data['chipExpenses'] = 10000;
    a.data['stakingSettlement'] = 20000;
    expect(a.profit(), 60000);
    expect(a.profit(truePerformance: false), 90000);
  });
  test('filter date inclusive and cancel copy isolated', () {
    final f = EntryFilter()
      ..kind = kinds[0]
      ..from = DateTime(2026, 1, 1)
      ..to = DateTime(2026, 1, 1);
    expect(f.matches(fixture()), true);
    final draft = f.copy()..kind = kinds[1];
    expect(f.kind, kinds[0]);
    expect(draft.matches(fixture()), false);
  });
  test('purchased stakes are separate from own result and timezone instants are retained', () {
    final e = fixture(
      buy: 100000,
      cash: 200000,
      rebuy: 0,
      start: '2026-01-01T23:00:00+01:00',
      end: '2026-01-02T01:00:00+01:00',
    );
    e.data['stakingBoughtCost'] = 50000;
    e.data['stakingBoughtReturn'] = 90000;
    expect(e.profit(), 140000);
    expect(Totals([e]).invested, 150000);
    expect(Totals([e]).roi, closeTo(93.3333333333, .000001));
    expect(e.profit(truePerformance: false), 100000);
    expect(e.hours, 2);
    expect(e.start.toUtc().hour, 22);
  });
  test('stake percentages reject silent precision loss', () {
    expect(shareBasisPoints('12,34'), 1234);
    expect(shareBasisPoints('100'), 10000);
    for (final input in ['12,345', '100,01', '-1']) {
      expect(() => shareBasisPoints(input), throwsFormatException);
    }
  });
  test('stack/profit trace derives rebuys without inventing observations', () {
    final e = fixture();
    e.data['events'] = [
      {'kind': 'rebuy', 'at': '2026-01-01T10:30:00', 'value': 200000},
      {'kind': 'note', 'at': '2026-01-01T10:45:00', 'note': 'Test'},
      {'kind': 'stack', 'at': '2026-01-01T11:00:00', 'value': 500000},
    ];
    final points = stackPoints(e);
    expect(points.length, 3);
    expect(points.first.stack, 200000);
    expect(points[1].profit, 100000);
    expect(points.last.profit, -290000);
    expect(stackPoints(e, active: true).length, 2);
    expect(e.events.length, 3);
  });
}
