// How far the par bot gets through a tour when it plays with the perks it
// picks (the first one offered). Used to tune tourParScale.
//   dart run tool/tour_sim.dart [n]
// ignore_for_file: avoid_print
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/perks.dart';
import 'package:fifty_two/engine/tour.dart';

void main(List<String> args) {
  final n = args.isEmpty ? 100 : int.parse(args.first);
  final reached = List<int>.filled(tourLength + 1, 0);
  final perkGain = <Perk, List<int>>{for (final p in Perk.values) p: []};
  for (var t = 0; t < n; t++) {
    final tour = Tour(seed: 5000 + t);
    while (!tour.isOver) {
      if (tour.status == TourStatus.choosing) {
        tour.pick(tour.offer().first);
        continue;
      }
      final deal = tour.currentDeal;
      // The bot plays its own seed-driven line, which differs from par's
      // because perks change what it sees.
      final score = parFor(deal.seed, deal.rule, loadout: deal.loadout);
      tour.finishDeal(score, deal.par);
    }
    reached[tour.cleared]++;
    if (t < 40) {
      // Per-perk gain on one deal, for the perk table.
      final s = tour.dealSeed(0), r = tour.ruleFor(0);
      final base = parFor(s, r);
      for (final p in Perk.values) {
        perkGain[p]!.add(parFor(s, r, loadout: Loadout({p})) - base);
      }
    }
  }
  print('deals cleared by the bot: ${[for (var i = 0; i <= tourLength; i++) '$i:${reached[i]}'].join(' ')}');
  for (final e in perkGain.entries) {
    final g = e.value;
    print('${e.key.name}: +${(g.reduce((a, b) => a + b) / g.length).toStringAsFixed(1)} per deal');
  }
}
