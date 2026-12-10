import 'package:fifty_two/engine/cards.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/planner.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:flutter_test/flutter_test.dart';

CardId c(int rank, int suit) => cardOf(rank, suit);

void main() {
  group('decision rule cards', () {
    test('Face Value adds 2 for each J, Q and K played', () {
      final sc = Scorer(RuleCard.faceValue);
      // Pair of jacks with a K and a Q kicker: 2 + 4 faces * 2.
      final hand = [c(11, 0), c(11, 1), c(13, 2), c(12, 3), c(4, 0)];
      expect(sc.score(hand), 2 + 4 * facePoints);
      // Aces are not faces.
      expect(sc.score([c(14, 0), c(14, 1), c(2, 2), c(3, 3), c(5, 0)]), 2);
      // High card with faces still scores.
      expect(sc.score([c(13, 0), c(9, 1), c(7, 2), c(4, 3), c(2, 0)]), facePoints);
    });

    test('Climber doubles a hand that outranks the last one', () {
      final sc = Scorer(RuleCard.climber);
      final pair = [c(9, 0), c(9, 1), c(2, 2), c(5, 3), c(7, 0)];
      final trips = [c(8, 0), c(8, 1), c(8, 2), c(5, 3), c(3, 0)];
      expect(sc.score(pair), 4, reason: 'first hand beats high card');
      expect(sc.score(trips, sc.nextLast(HandCat.pair)), 20);
      expect(sc.score(pair, sc.nextLast(HandCat.pair)), 2, reason: 'a tie does not climb');
      expect(sc.score(pair, sc.nextLast(HandCat.trips)), 2);
      expect(Scorer(RuleCard.flushDouble).nextLast(HandCat.trips), 0);
    });

    test('Climber follows the last hand through a deal', () {
      final g = GameState(seed: 21, rule: RuleCard.climber);
      while (!g.isOver) {
        final last = g.history.isEmpty ? HandCat.high : g.history.last.cat;
        final play = g.hand.take(g.playCount).toList();
        final cat = g.scorer.cat(play);
        final h = g.play(play);
        final base = g.scorer.pointsOf(cat);
        expect(h.base, cat.index > last.index ? base * 2 : base);
      }
    });

    test('Open Book shows 5 cards and allows 1 burn', () {
      final g = GameState(seed: 9, rule: RuleCard.openBook);
      expect(g.peek.length, 5);
      expect(g.burnLimit, 1);
      g.burn(g.hand.first);
      g.play(g.hand.take(5).toList());
      expect(g.canBurn, isFalse);
      expect(g.burnsLeft, 0);
      expect(g.lastHandShort, isFalse);
    });

    test('Kindling pays 4 with the hand after a burn', () {
      final g = GameState(seed: 9, rule: RuleCard.kindling);
      g.burn(g.hand.first);
      final h = g.play(g.hand.take(5).toList());
      expect(h.kindle, kindlePoints);
      expect(h.points, h.base + h.bonus + kindlePoints);
      final h2 = g.play(g.hand.take(5).toList());
      expect(h2.kindle, 0);
      expect(g.total, h.points + h2.points);
    });

    test('option points match the played hand under every new rule', () {
      for (final rule in [RuleCard.faceValue, RuleCard.climber, RuleCard.openBook, RuleCard.kindling]) {
        final g = GameState(seed: 33, rule: rule);
        while (!g.isOver) {
          final opts = optionsFor(g.hand, g.scorer, g.openMask, g.last);
          final o = opts[opts.length ~/ 2];
          final h = g.play(o.play);
          expect(h.base + h.bonus, o.now, reason: rule.name);
        }
      }
    });

    test('the par bot beats greedy on average under the new rules', () {
      for (final rule in [RuleCard.faceValue, RuleCard.climber, RuleCard.openBook, RuleCard.kindling]) {
        var par = 0, greedy = 0;
        for (var s = 0; s < 20; s++) {
          par += parFor(s + 500, rule);
          greedy += greedyFor(s + 500, rule);
        }
        expect(par, greaterThan(greedy * 1.5), reason: rule.name);
      }
    });
  });
}
