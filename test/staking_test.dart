import 'package:flutter_test/flutter_test.dart';
import 'package:felt_ledger/domain.dart';
import 'package:felt_ledger/staking.dart';

Entry stakingEntry({
  int cost = 0,
  int payout = 0,
  int settlement = 0,
  bool open = false,
}) => Entry({
  'id': newId(),
  'bankroll': 'bank',
  'kind': 'Staking',
  'start': '2026-01-01T10:00:00',
  'end': '2026-01-01T10:00:00',
  'stakingPlayerId': 'p1',
  'stakingBoughtCost': cost,
  'stakingBoughtReturn': payout,
  if (settlement != 0) 'stakingSettlement': settlement,
  if (open) 'stakingOpen': true,
});

Entry tournament({
  int buy = 1000000,
  int cash = 3000000,
  int rebuy = 500000,
}) => Entry({
  'id': newId(),
  'bankroll': 'bank',
  'kind': 'Turnier',
  'start': '2026-01-01T10:00:00',
  'end': '2026-01-01T14:00:00',
  'buyIn': buy,
  'cashOut': cash,
  'rebuyCost': rebuy,
});

void main() {
  group('staking others (§1)', () {
    test('net = return − cost, no markup', () {
      final e = stakingEntry(cost: amount('30'), payout: amount('50'));
      expect(stakingNet(e), amount('20'));
      expect(stakingBalanceEffect(e), amount('20'));
      expect(e.profit(), amount('20'));
      expect(e.profit(truePerformance: false), amount('20'));
    });
    test('open entry: cost counted immediately, excluded from settled totals', () {
      final e = stakingEntry(cost: amount('30'), open: true);
      e.validate();
      expect(isStakingOpen(e), isTrue);
      expect(stakingBalanceEffect(e), amount('-30'));
      expect(settledStakingNet(e), 0);
      expect(Totals([e]).balanceEffect, amount('-30'));
      expect(Totals([e]).settledStakingNet, 0);
      // Finalize by editing in the final numbers.
      e.data['stakingOpen'] = false;
      e.data['stakingBoughtReturn'] = amount('50');
      expect(settledStakingNet(e), amount('20'));
      expect(Totals([e]).settledStakingNet, amount('20'));
    });
    test('loss (return 0) deducts the cost', () {
      final e = stakingEntry(cost: amount('40'));
      expect(stakingNet(e), amount('-40'));
      expect(Totals([e]).balanceEffect, amount('-40'));
    });
    test('recover on win adds the return', () {
      expect(stakingNet(stakingEntry(cost: amount('40'), payout: amount('90'))),
          amount('50'));
    });
    test('legacy settlement and balance-only stats stay intact', () {
      final e = stakingEntry(
        cost: amount('30'),
        payout: amount('50'),
        settlement: amount('-5'),
      );
      e.validate();
      expect(stakingNet(e), amount('15'));
      expect(e.profit(), amount('15'));
      final totals = Totals([e]);
      expect(totals.sessions, isEmpty);
      expect(totals.hours, 0);
      expect(totals.roi, 0);
      expect(totals.balanceEffect, amount('15'));
    });
    test('staking-others are excluded from hourly/ROI session stats', () {
      final e = stakingEntry(cost: amount('30'), payout: amount('80'));
      final totals = Totals([e]);
      expect(totals.profit, 0);
      expect(totals.hourly, 0);
      expect(totals.invested, 0);
    });
  });

  group('being staked (§2)', () {
    test('share derivation: amount / buyIn * 10000, rounded, clamped', () {
      expect(deriveShareBp(amount('50'), amount('100')), 5000);
      expect(deriveShareBp(amount('33,33'), amount('100')), 3333);
      expect(deriveShareBp(amount('1,5'), amount('9')), 1667);
      expect(deriveShareBp(amount('500'), amount('100')), 10000);
    });
    test('zero/absent buy-in guard: my share is 100 %, no divide-by-zero', () {
      expect(deriveShareBp(amount('50'), 0), 10000);
      final e = tournament(buy: 0)
        ..data['stakingBackers'] = [
          {'playerId': 'p1', 'shareBp': 5000},
        ];
      e.validate();
      expect(effectiveSoldBp(e), 0);
      expect(myShareBp(e), 10000);
    });
    test('cap: combined shares cannot exceed the buy-in', () {
      expect(validateShareTotal([5000, 5000]), 10000);
      expect(validateShareTotal([10000]), 10000);
      expect(() => validateShareTotal([6000, 5000]), throwsFormatException);
      expect(() => validateShareTotal([-1, 5000]), throwsFormatException);
      final e = tournament()
        ..data['stakingBackers'] = [
          {'playerId': 'p1', 'shareBp': 6000},
          {'playerId': 'p2', 'shareBp': 5000},
        ];
      expect(() => e.validate(), throwsFormatException);
    });
    test('backers map onto the existing soldBp mechanism', () {
      final e = tournament()
        ..data['stakingBackers'] = [
          {'playerId': 'p1', 'shareBp': 5000},
        ];
      e.validate();
      expect(effectiveSoldBp(e), 5000);
      expect(myShareBp(e), 5000);
      // gross = 300 − 100 buy-in − 50 rebuy = 150; my share = 75.
      expect(e.profit(), amount('75'));
      expect(e.capital(), (1000000 + 500000) * 5000 ~/ 10000);
      // An explicit stored soldBp wins and stays readable (legacy).
      e.data['soldBp'] = 4000;
      expect(effectiveSoldBp(e), 4000);
      expect(e.profit(), amount('90'));
    });
    test('rebuy keeps the share (50 % staking + 50 rebuy → 25 staked)', () {
      final e = tournament()..data['soldBp'] = 5000;
      expect(stakingRebuyShare(e), isTrue);
      // Backer funded 50 of the buy-in and 25 of the 50 rebuy = 75 of 150.
      expect(e.profit(), amount('75'));
      expect(e.capital(), amount('75'));
    });
    test('rebuy share off: the rebuy is entirely mine', () {
      final e = tournament()
        ..data['soldBp'] = 5000
        ..data['stakingRebuyShare'] = false;
      // My share of (cash-out − buy-in) minus my own rebuy: 0,5 × 200 − 50.
      expect(e.profit(), amount('50'));
      expect(stakedProfit(base: amount('150'), soldBp: 5000, rebuyShare: false,
          rebuys: amount('50')), amount('50'));
    });
    test('truePerformance switches between gross and staked', () {
      final e = tournament()..data['soldBp'] = 5000;
      expect(e.profit(truePerformance: true), amount('75'));
      expect(e.profit(truePerformance: false), amount('150'));
      final totals = Totals([e], truePerformance: false);
      expect(totals.profit, amount('150'));
      expect(Totals([e]).profit, amount('75'));
    });
  });
}