// Par distribution per rule card, for picking the daily par bands.
//   dart run tool/bands.dart [n]
// ignore_for_file: avoid_print
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/scoring.dart';

void main(List<String> args) {
  final n = args.isEmpty ? 200 : int.parse(args.first);
  for (final rule in [null, ...RuleCard.values]) {
    final sw = Stopwatch()..start();
    final pars = <int>[];
    var burns = 0, hits = 0;
    for (var s = 0; s < n; s++) {
      final g = parGame(s * 7 + 1000, rule);
      pars.add(g.total);
      burns += g.burnsUsed;
      hits += g.bountiesHit;
    }
    pars.sort();
    int q(double p) => pars[(p * (n - 1)).round()];
    final mean = pars.reduce((a, b) => a + b) / n;
    print('${rule?.name ?? 'none'}: mean ${mean.toStringAsFixed(1)} p10 ${q(.1)} p30 ${q(.3)} p50 ${q(.5)} p90 ${q(.9)} '
        'burns ${(burns / n).toStringAsFixed(2)} bounties ${(hits / n).toStringAsFixed(2)} '
        '${(sw.elapsedMilliseconds / n).toStringAsFixed(0)} ms/deal');
  }
  var g = 0;
  for (var s = 0; s < n; s++) {
    g += greedyFor(s * 7 + 1000, null);
  }
  print('greedy none: mean ${(g / n).toStringAsFixed(1)}');
}
