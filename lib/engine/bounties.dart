import 'cards.dart';
import 'rng.dart';
import 'scoring.dart';

/// Bounty kinds, as in playtest/sim2.py (make_bounties / bounty_hit).
enum BountyKind { suitFlush, straightThru, setOf, noFace, fullHouse }

/// One goal for the whole deck. Pays [reward] once, on the first hand that
/// hits it.
class Bounty {
  const Bounty(this.kind, this.param, this.reward);
  final BountyKind kind;

  /// Suit for [BountyKind.suitFlush], rank for [BountyKind.straightThru] and
  /// [BountyKind.setOf], unused otherwise.
  final int param;
  final int reward;

  String get title => switch (kind) {
        BountyKind.suitFlush => 'Flush in ${suitNames[param].toLowerCase()}',
        BountyKind.straightThru => 'Straight through a ${rankLabel(param)}',
        BountyKind.setOf => 'Three ${rankLabel(param)}s or better',
        BountyKind.noFace => 'Straight or better, no J/Q/K',
        BountyKind.fullHouse => 'Any full house',
      };

  /// A short label for the bounty strip.
  String get short => switch (kind) {
        BountyKind.suitFlush => '${suitNames[param].toUpperCase()} FLUSH',
        BountyKind.straightThru => 'STRAIGHT W/ ${rankLabel(param)}',
        BountyKind.setOf => 'THREE ${rankLabel(param)}s+',
        BountyKind.noFace => 'NO-FACE STRAIGHT+',
        BountyKind.fullHouse => 'FULL HOUSE',
      };

  bool hit(List<CardId> cards, HandCat cat) {
    switch (kind) {
      case BountyKind.suitFlush:
        return (cat == HandCat.flush || cat == HandCat.straightFlush || cat == HandCat.royal) &&
            suitOf(cards[0]) == param;
      case BountyKind.straightThru:
        return (cat == HandCat.straight || cat == HandCat.straightFlush || cat == HandCat.royal) &&
            cards.any((c) => rankOf(c) == param);
      case BountyKind.setOf:
        return cat.index >= HandCat.trips.index && cards.where((c) => rankOf(c) == param).length >= 3;
      case BountyKind.noFace:
        return cat.index >= HandCat.straight.index && !cards.any((c) => rankOf(c) >= 11 && rankOf(c) <= 13);
      case BountyKind.fullHouse:
        return cat.index >= HandCat.fullHouse.index;
    }
  }

  /// Whether this bounty can still be hit with [cards] (the hand plus every
  /// card still in the deck). False means the tracker has ruled it out.
  bool possible(Iterable<CardId> cards) {
    final byRank = List<int>.filled(15, 0);
    final bySuit = List<int>.filled(4, 0);
    final rankSuit = List<int>.filled(4 * 15, 0);
    for (final c in cards) {
      byRank[rankOf(c)]++;
      bySuit[suitOf(c)]++;
      rankSuit[suitOf(c) * 15 + rankOf(c)]++;
    }
    bool has(int r) => byRank[r == 1 ? 14 : r] > 0;
    bool window(int start) => [for (var i = 0; i < 5; i++) start + i].every(has);
    switch (kind) {
      case BountyKind.suitFlush:
        return bySuit[param] >= 5;
      case BountyKind.straightThru:
        for (var s = 1; s <= 10; s++) {
          final hi = s + 4;
          final covers = (param >= s && param <= hi) || (param == 14 && s == 1);
          if (covers && window(s)) return true;
        }
        return false;
      case BountyKind.setOf:
        return byRank[param] >= 3;
      case BountyKind.noFace:
        // Straights with no J/Q/K: A-5 up to 6-10.
        for (var s = 1; s <= 6; s++) {
          if (window(s)) return true;
        }
        // Or a flush, full house or quads made of non-face cards.
        for (var su = 0; su < 4; su++) {
          var n = 0;
          for (var r = 2; r <= 14; r++) {
            if (r < 11 || r > 13) n += rankSuit[su * 15 + r];
          }
          if (n >= 5) return true;
        }
        final ranks = [for (var r = 2; r <= 14; r++) if (r < 11 || r > 13) byRank[r]];
        return _fullHousePossible(ranks);
      case BountyKind.fullHouse:
        return _fullHousePossible(byRank);
    }
  }

  static bool _fullHousePossible(List<int> counts) {
    final threes = counts.where((n) => n >= 3).length;
    final twos = counts.where((n) => n >= 2).length;
    return threes >= 1 && twos >= 2 || counts.any((n) => n >= 4);
  }
}

/// [n] bounties of different kinds for a deal, from the seed only.
/// [mult] scales rewards (the "bounties pay x1.5" perk).
List<Bounty> makeBounties(int seed, {int n = 3, double mult = 1.0}) {
  final rng = Rng(seed * 31 + 17);
  final kinds = rng.sample(BountyKind.values, n);
  final out = <Bounty>[];
  for (final k in kinds) {
    final (param, reward) = switch (k) {
      BountyKind.suitFlush => (rng.nextInt(4), 25),
      BountyKind.straightThru => (5 + rng.nextInt(6), 20),
      BountyKind.setOf => (2 + rng.nextInt(13), 30),
      BountyKind.noFace => (0, 25),
      BountyKind.fullHouse => (0, 30),
    };
    out.add(Bounty(k, param, (reward * mult).round()));
  }
  return out;
}
