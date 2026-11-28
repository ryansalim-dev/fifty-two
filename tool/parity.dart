// Prints a digest of deals, RNG output and pars. Run it on the VM and as JS;
// the two outputs must match, or web players would get a different daily.
//   dart run tool/parity.dart
//   dart compile js -o /tmp/parity.js tool/parity.dart && node /tmp/parity.js
// ignore_for_file: avoid_print
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/rng.dart';
import 'package:fifty_two/engine/scoring.dart';

void main() {
  final r = Rng(42);
  print('rng ${[r.nextU32(), r.nextU32(), r.nextU32()]}');
  print('deal ${dealFor(20261128).take(10).toList()}');
  for (final s in [1, 2026112800]) {
    print('par $s ${parRun(s, RuleCard.flushDouble)} greedy ${greedyFor(s, RuleCard.flushDouble)}');
  }
  for (var d = 28; d <= 30; d++) {
    final deal = dailyDeal(DateTime(2026, 11, d));
    print('daily $d ${deal.seed} ${deal.rule.name} ${deal.par}');
  }
}
