import 'dart:convert';
import 'dart:io';

import 'package:fifty_two/engine/cards.dart';
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/rng.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('scoring matches playtest/sim.py', () {
    final fixture = (jsonDecode(File('test/fixtures/sim_hands.json').readAsStringSync()) as List)
        .cast<Map<String, dynamic>>();

    test('category and rule points for ${fixture.length} hands', () {
      for (final h in fixture) {
        final cards = (h['cards'] as List).cast<int>();
        final cat = category(cards);
        expect(cat.name, h['cat'], reason: cards.map(cardLabel).join(' '));
        expect(points(cat, RuleCard.flushDouble), h['fd']);
        expect(points(cat, RuleCard.pairsZero), h['pz']);
      }
    });

    test('quads', () {
      final q = [cardOf(9, 0), cardOf(9, 1), cardOf(9, 2), cardOf(9, 3), cardOf(4, 0)];
      expect(category(q), HandCat.quads);
    });
  });

  group('rng', () {
    test('same seed, same deal', () {
      expect(dealFor(20261128), dealFor(20261128));
      expect(dealFor(1), isNot(dealFor(2)));
      expect(dealFor(7).toSet().length, 52);
    });

    test('known first values (guards web/VM parity)', () {
      final r = Rng(42);
      // Recorded on the Dart VM; the web build must produce the same.
      expect([r.nextU32(), r.nextU32(), r.nextU32()], _rng42);
    });

    test('imul matches 32-bit wraparound', () {
      expect(Rng.imul(0xFFFFFFFF, 0xFFFFFFFF), 1);
      expect(Rng.imul(0x85EBCA6B, 3), (0x85EBCA6B * 3) % 4294967296);
    });
  });

  group('game loop', () {
    test('10 hands use 52 cards and leave 2', () {
      final g = GameState(seed: 3, rule: RuleCard.flushDouble);
      final seen = <int>{...g.hand};
      while (!g.isOver) {
        expect(g.hand.length, 7);
        g.play(g.hand.take(5).toList());
        seen.addAll(g.hand);
      }
      expect(g.history.length, 10);
      expect(g.hand.length, 2);
      expect(seen.length, 52);
    });

    test('peek shows the next cards drawn', () {
      final g = GameState(seed: 9, rule: null);
      final peek = g.peek;
      g.play(g.hand.sublist(0, 5));
      expect(g.hand.sublist(2, 5), peek);
    });
  });

  group('par', () {
    test('planner par is in line with the playtest (mean ~86, greedy ~47)', () {
      var par = 0, greedy = 0;
      const n = 60;
      for (var s = 0; s < n; s++) {
        par += parFor(s, null);
        greedy += greedyFor(s, null);
      }
      final parMean = par / n, greedyMean = greedy / n;
      // ignore: avoid_print
      print('planner mean $parMean, greedy mean $greedyMean');
      expect(parMean, inInclusiveRange(72, 100));
      expect(greedyMean, inInclusiveRange(38, 58));
    });

    test('daily deal is deterministic and inside its par band', () {
      final a = dailyDeal(DateTime(2026, 11, 28));
      final b = dailyDeal(DateTime(2026, 11, 28));
      expect(a.seed, b.seed);
      expect(a.par, b.par);
      final (lo, hi) = parBand[a.rule]!;
      expect(a.par, inInclusiveRange(lo, hi));
      expect(dailyDeal(DateTime(2026, 11, 29)).rule, isNot(a.rule));
    });
  });
}

const _rng42 = <int>[3411182454, 4240298984, 2665406856];
