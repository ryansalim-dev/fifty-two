// ignore_for_file: avoid_print
// Finds a seed for the guided first deal (lib/engine/tutorial.dart).
// dart run tool/tutorial_seed.dart
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/planner.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/engine/cards.dart';

void main() {
  var found = 0;
  for (var seed = 1; seed < 20000 && found < 12; seed++) {
    final g = GameState(seed: seed, rule: RuleCard.flushDouble);
    final o0 = g.odds();
    o0.sort((a, b) => b.total.compareTo(a.total));
    final p0 = o0.first.option;
    if (p0.hitMask != 0 || p0.now < 8) continue;
    g.play(p0.play);
    final plain = optionsFor(g.hand, g.scorer, g.openMask);
    if (plain.any((o) => o.hitMask != 0)) continue;
    final top = g.peek.first;
    for (final b in g.hand) {
      final h = [...g.hand]..[g.hand.indexOf(b)] = top;
      final opts = optionsFor(h, g.scorer, g.openMask).where((o) => o.hitMask != 0).toList();
      if (opts.isEmpty) continue;
      opts.sort((a, b) => b.now.compareTo(a.now));
      final p1 = opts.first;
      if (p1.cat != HandCat.flush && p1.cat != HandCat.straight) continue;
      final bi = [for (var i = 0; i < g.bounties.length; i++) if (p1.hitMask & (1 << i) != 0) i];
      final par = parFor(seed, RuleCard.flushDouble);
      print('seed $seed p0 ${p0.cat.label} ${p0.now} burn ${cardLabel(b)} take ${cardLabel(top)} '
          'p1 ${p1.cat.label} ${p1.now} bounty ${bi.map((i) => g.bounties[i].title)} par $par');
      found++;
      break;
    }
  }
}
