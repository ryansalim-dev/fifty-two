// Prints a digest of deals, RNG output, bounties, tours and pars. Run it on
// the VM and as JS; the two outputs must match, or web players would get a
// different daily.
//   dart run tool/parity.dart
//   dart compile js -o /tmp/parity.js tool/parity.dart && node /tmp/parity.js
// ignore_for_file: avoid_print
import 'package:fifty_two/engine/bounties.dart';
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/perks.dart';
import 'package:fifty_two/engine/rng.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/engine/tour.dart';

void main() {
  final r = Rng(42);
  print('rng ${[r.nextU32(), r.nextU32(), r.nextU32()]}');
  print('deal ${dealFor(20261128).take(10).toList()}');
  for (final s in [1, 2026112800, 4000000000]) {
    print('bounties $s ${[for (final b in makeBounties(s, n: 4, mult: 1.5)) '${b.kind.name}:${b.param}:${b.reward}']}');
    final g = parGame(s, RuleCard.flushDouble);
    print('par $s ${[for (final h in g.history) h.points]} burns ${g.burnsUsed} hit ${g.bountiesHit} '
        'greedy ${greedyFor(s, RuleCard.flushDouble)}');
  }
  print('perks ${parRun(7, RuleCard.pairsZero, loadout: Loadout(Perk.values.toSet()))}');
  for (final rule in [RuleCard.faceValue, RuleCard.climber, RuleCard.openBook, RuleCard.kindling]) {
    final g = parGame(2026121000, rule);
    print('rule ${rule.name} ${[for (final h in g.history) h.points]} burns ${g.burnsUsed} greedy ${greedyFor(2026121000, rule)}');
  }
  final t = Tour(seed: 123456);
  print('tour ${[for (var i = 0; i < tourLength; i++) '${t.dealSeed(i)}/${t.ruleFor(i).name}']} offer ${t.offer()}');
  for (var d = 28; d <= 30; d++) {
    final deal = dailyDeal(DateTime(2026, 11, d));
    print('daily $d ${deal.seed} ${deal.rule.name} ${deal.par}');
  }
}
