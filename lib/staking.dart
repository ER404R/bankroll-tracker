import 'domain.dart';

// Pure staking calculations per docs/STAKING_CONTRACT.md.
// Money is exact signed integers in 1/10,000 units (see domain.dart).
// No UI, no storage access: every helper reads an Entry and returns ints.

// ---------------------------------------------------------------------------
// 1. Staking others (I back a player) — standalone 'Staking' entry, §1.
// Balance-only: not a played session, no hourly/ROI. No markup (face value).
// Storage keys: legacy stakingBoughtCost / stakingBoughtReturn /
// stakingSettlement stay authoritative; stakingPlayerId and stakingOpen are
// new. Absent cost/return count as 0.
// ---------------------------------------------------------------------------

String stakingPlayerId(Entry e) => e.s('stakingPlayerId');

int stakingCost(Entry e) => e.n('stakingBoughtCost');

int stakingReturn(Entry e) => e.n('stakingBoughtReturn');

/// Legacy ± adjustment ("Zusätzliche Abrechnung"); absent → 0.
int stakingSettlement(Entry e) => e.n('stakingSettlement');

/// True while the result is not final. Finalized by editing in the final
/// numbers (the UI clears this flag); math is unchanged either way.
bool isStakingOpen(Entry e) => e.data['stakingOpen'] == true;

/// net = return − cost (+ legacy settlement). Both default to 0 when absent.
int stakingNet(Entry e) =>
    stakingReturn(e) - stakingCost(e) + stakingSettlement(e);

/// Balance effect = −cost + return (+ legacy settlement). For an open entry
/// the present cost is deducted immediately ("lost"); the present return is
/// added when it arrives ("recover" on a win).
int stakingBalanceEffect(Entry e) => stakingNet(e);

/// Open entries stay visible/marked but count 0 in settled totals until
/// finalized.
int settledStakingNet(Entry e) => isStakingOpen(e) ? 0 : stakingNet(e);

// ---------------------------------------------------------------------------
// 2. Being staked (tournament only) — share model, §2.
// Backers are stored as stakingBackers: [{ playerId, shareBp }] with shareBp
// in basis points (0..10000), derived as amount / buyIn * 10000. The combined
// backer share maps onto the existing soldBp mechanism: soldBp = Σ shareBp,
// and domain profit() applies base * (10000 − soldBp) / 10000.
// ---------------------------------------------------------------------------

/// shareBp = amount / buyIn * 10000, rounded to the nearest basis point and
/// clamped to 0..10000. Zero/absent buy-in guard: my share is 100 %, so the
/// derived backer share is the full 10000 and no division happens.
int deriveShareBp(int amount, int buyIn) {
  if (buyIn <= 0) return 10000;
  final share = (amount * 20000 + buyIn) ~/ (2 * buyIn);
  return share.clamp(0, 10000);
}

List<Json> stakingBackers(Entry e) =>
    (e.data['stakingBackers'] as List? ?? [])
        .map((b) => Map<String, dynamic>.from(b))
        .toList();

/// Σ shareBp over all backers. Throws when a single share is negative or the
/// combined total exceeds the buy-in (Σ shareBp ≤ 10000).
int backerSharesBp(Entry e) {
  var total = 0;
  for (final b in stakingBackers(e)) {
    final share = (b['shareBp'] as num?)?.toInt() ?? 0;
    if (share < 0 || share > 10000) {
      throw const FormatException('Staking-Anteil muss zwischen 0 und 100 % liegen');
    }
    total += share;
  }
  if (total > 10000) {
    throw const FormatException('Staking-Anteile: Summe überschreitet 100 %');
  }
  return total;
}

/// Cap validation for a raw share list (UI input time): Σ shares ≤ 10000.
/// Returns the validated sum.
int validateShareTotal(List<int> shares) {
  for (final share in shares) {
    if (share < 0 || share > 10000) {
      throw const FormatException('Staking-Anteil muss zwischen 0 und 100 % liegen');
    }
  }
  final total = shares.fold(0, (n, s) => n + s);
  if (total > 10000) {
    throw const FormatException('Staking-Anteile: Summe überschreitet 100 %');
  }
  return total;
}

/// Rebays keep the backer share by default (share constant over buy-in +
/// rebuys). When false, the rebuy is entirely my own money.
bool stakingRebuyShare(Entry e) => e.data['stakingRebuyShare'] ?? true;

/// soldBp fed to the existing profit/capital math: an explicit stored soldBp
/// wins (legacy readable); otherwise the backer list derives it. Zero buy-in
/// means no backers derive anything — my share stays 100 %.
int effectiveSoldBp(Entry e) {
  if (e.data.containsKey('soldBp')) return e.n('soldBp');
  if (e.n('buyIn') <= 0) return 0;
  return backerSharesBp(e);
}

/// My retained share in basis points: 10000 − Σ shareBp.
int myShareBp(Entry e) => 10000 - effectiveSoldBp(e);

/// My staked profit from the existing session base:
/// base * (10000 − soldBp) / 10000 when the share covers buy-in + rebuys.
/// When rebuyShare is false the rebuy is mine, so the backer share is
/// subtracted from my rebuy cost: result drops by soldBp * rebuys / 10000.
int stakedProfit({
  required int base,
  required int soldBp,
  required bool rebuyShare,
  int rebuys = 0,
}) {
  final staked = base * (10000 - soldBp) ~/ 10000;
  return rebuyShare ? staked : staked - soldBp * rebuys ~/ 10000;
}