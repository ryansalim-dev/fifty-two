import 'game_state.dart';
import 'perks.dart';
import 'scoring.dart';

/// A curated deal: seed, rule card and par.
class Deal {
  const Deal({
    required this.seed,
    required this.rule,
    required this.parHands,
    required this.label,
    this.loadout = Loadout.none,
    this.parScale = 1.0,
  });
  final int seed;
  final RuleCard rule;

  /// The par bot's points per hand, playing with no perks.
  final List<int> parHands;
  final String label;

  /// Tour perks in play. The daily and practice deals have none.
  final Loadout loadout;

  /// Tour par rises deal by deal: par is the bot's score times this.
  final double parScale;

  int get par => pace(parHands.length);

  /// Where par stands after [hands] hands.
  int pace(int hands) => (parHands.take(hands).fold(0, (a, b) => a + b) * parScale).round();
}

/// Par bands (par bot with burns and bounties, 400 deals each, from
/// `dart run tool/bands.dart 400`): roughly the 30th to 90th percentile. Deals outside the band are skipped so the daily
/// never lands on a brutal or a free deal.
const Map<RuleCard, (int, int)> parBand = {
  RuleCard.flushDouble: (132, 220),
  RuleCard.pairsZero: (115, 180),
};

int dateKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

/// Today's deal, the same for everyone on the same local date.
/// The rule card alternates by day; the seed is the first candidate whose
/// par falls inside the rule's band.
Deal dailyDeal(DateTime date) {
  final key = dateKey(date);
  final dayIndex = DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ 86400000;
  final rule = RuleCard.classic[dayIndex % RuleCard.classic.length];
  final (lo, hi) = parBand[rule]!;
  for (var k = 0; k < 64; k++) {
    final seed = key * 100 + k;
    final run = parRun(seed, rule);
    final par = run.fold(0, (a, b) => a + b);
    if (par >= lo && par <= hi) {
      return Deal(seed: seed, rule: rule, parHands: run, label: 'Daily ${_fmt(date)}');
    }
  }
  final seed = key * 100;
  return Deal(seed: seed, rule: rule, parHands: parRun(seed, rule), label: 'Daily ${_fmt(date)}');
}

/// A practice deal from any seed, uncurated.
Deal practiceDeal(int seed, RuleCard rule) =>
    Deal(seed: seed, rule: rule, parHands: parRun(seed, rule), label: 'Practice #$seed');

String shortDate(DateTime d) => _fmt(d);

String _fmt(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${m[d.month - 1]} ${d.day}';
}
