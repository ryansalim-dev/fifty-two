import 'dart:convert';
import 'dart:io';

import 'package:fifty_two/engine/bounties.dart';
import 'package:fifty_two/engine/cards.dart';
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/perks.dart';
import 'package:fifty_two/engine/planner.dart';
import 'package:fifty_two/engine/rng.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/engine/tour.dart';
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
    test('par bot is in line with sim2.py\'s expert (burn + bounties: ~129, greedy ~63-77)', () {
      var par = 0, greedy = 0;
      const n = 60;
      for (var s = 0; s < n; s++) {
        par += parFor(s, null);
        greedy += greedyFor(s, null);
      }
      final parMean = par / n, greedyMean = greedy / n;
      // ignore: avoid_print
      print('par bot mean $parMean, greedy mean $greedyMean');
      expect(parMean, inInclusiveRange(115, 155));
      expect(greedyMean, inInclusiveRange(45, 80));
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

  group('burn', () {
    test('the top deck card replaces the burned card, once per hand', () {
      final g = GameState(seed: 11, rule: null);
      final top = g.peek.first, out = g.hand[3];
      final deckBefore = g.deckLeft;
      expect(g.canBurn, isTrue);
      g.burn(out);
      expect(g.hand, contains(top));
      expect(g.hand, isNot(contains(out)));
      expect(g.hand.length, 7);
      expect(g.deckLeft, deckBefore - 1);
      expect(g.canBurn, isFalse, reason: 'once per hand');
      expect(g.burned, [out]);
      g.play(g.hand.take(5).toList());
      expect(g.canBurn, isTrue);
    });

    test('two burns are free, a third makes the last hand 4 cards', () {
      final g = GameState(seed: 5, rule: RuleCard.flushDouble);
      while (!g.isOver) {
        if (g.burnsUsed < 3 && g.canBurn) {
          expect(g.nextBurnCosts, g.burnsUsed >= 2);
          g.burn(g.hand.first);
        }
        if (g.turn == handsPerDeck - 1) {
          expect(g.hand.length, 4);
          expect(g.playCount, 4);
        } else {
          expect(g.hand.length, 7);
        }
        g.play(g.hand.take(g.playCount).toList());
      }
      expect(g.burnsUsed, burnCap);
      expect(g.history.last.cards.length, 4);
      expect(g.hand, isEmpty);
    });

    test('burn cap is 3 and the last hand cannot burn', () {
      final g = GameState(seed: 2, rule: null);
      for (var i = 0; i < 9; i++) {
        if (g.canBurn) g.burn(g.hand.last);
        g.play(g.hand.take(g.playCount).toList());
      }
      expect(g.burnsUsed, 3);
      expect(g.canBurn, isFalse);
    });

    test('with Clean Burn the third burn keeps the last hand full', () {
      final g = GameState(seed: 5, rule: null, loadout: const Loadout({Perk.freeBurn}));
      while (!g.isOver) {
        if (g.canBurn) g.burn(g.hand.first);
        if (g.turn == handsPerDeck - 1) expect(g.hand.length, 5);
        g.play(g.hand.take(g.playCount).toList());
      }
      expect(g.burnsUsed, 3);
    });
  });

  group('short last hand', () {
    test('4 cards score rank hands only', () {
      final four = [cardOf(9, 0), cardOf(9, 1), cardOf(9, 2), cardOf(9, 3)];
      expect(category(four), HandCat.quads);
      expect(category([cardOf(9, 0), cardOf(9, 1), cardOf(4, 2), cardOf(4, 3)]), HandCat.twoPair);
      expect(category([cardOf(9, 0), cardOf(9, 1), cardOf(9, 2), cardOf(4, 3)]), HandCat.trips);
      // Four hearts in a row: no flush, no straight.
      expect(category([cardOf(5, 1), cardOf(6, 1), cardOf(7, 1), cardOf(8, 1)]), HandCat.high);
    });
  });

  group('bounties', () {
    test('three of different kinds, the same from the same seed', () {
      final a = makeBounties(20261130), b = makeBounties(20261130);
      expect(a.length, 3);
      expect(a.map((x) => x.kind).toSet().length, 3);
      expect([for (final x in a) '${x.kind}${x.param}${x.reward}'], [for (final x in b) '${x.kind}${x.param}${x.reward}']);
      expect(makeBounties(9, n: 4).map((x) => x.kind).toSet().length, 4);
    });

    test('rewards match sim2.py and scale x1.5', () {
      for (var s = 0; s < 40; s++) {
        for (final x in makeBounties(s, mult: 1.5)) {
          final base = switch (x.kind) {
            BountyKind.straightThru => 20,
            BountyKind.setOf || BountyKind.fullHouse => 30,
            _ => 25,
          };
          expect(x.reward, (base * 1.5).round());
          if (x.kind == BountyKind.straightThru) expect(x.param, inInclusiveRange(5, 10));
        }
      }
    });

    test('hit rules', () {
      final heartsFlush = [cardOf(2, 1), cardOf(5, 1), cardOf(9, 1), cardOf(11, 1), cardOf(13, 1)];
      expect(const Bounty(BountyKind.suitFlush, 1, 25).hit(heartsFlush, category(heartsFlush)), isTrue);
      expect(const Bounty(BountyKind.suitFlush, 0, 25).hit(heartsFlush, category(heartsFlush)), isFalse);
      final straight = [cardOf(5, 0), cardOf(6, 1), cardOf(7, 2), cardOf(8, 3), cardOf(9, 0)];
      expect(const Bounty(BountyKind.straightThru, 7, 20).hit(straight, HandCat.straight), isTrue);
      expect(const Bounty(BountyKind.straightThru, 10, 20).hit(straight, HandCat.straight), isFalse);
      expect(const Bounty(BountyKind.noFace, 0, 25).hit(straight, HandCat.straight), isTrue);
      expect(const Bounty(BountyKind.noFace, 0, 25).hit(heartsFlush, HandCat.flush), isFalse);
      final boat = [cardOf(9, 0), cardOf(9, 1), cardOf(9, 2), cardOf(4, 3), cardOf(4, 0)];
      expect(const Bounty(BountyKind.setOf, 9, 30).hit(boat, category(boat)), isTrue);
      expect(const Bounty(BountyKind.setOf, 4, 30).hit(boat, category(boat)), isFalse);
      expect(const Bounty(BountyKind.fullHouse, 0, 30).hit(boat, category(boat)), isTrue);
    });

    test('a bounty dies when the cards for it are gone', () {
      final nines = [cardOf(9, 0), cardOf(9, 1), cardOf(2, 2), cardOf(3, 3)];
      expect(const Bounty(BountyKind.setOf, 9, 30).possible(nines), isFalse);
      expect(const Bounty(BountyKind.setOf, 9, 30).possible([...nines, cardOf(9, 3)]), isTrue);
      final fourClubs = [for (var r = 2; r <= 5; r++) cardOf(r, 3)];
      expect(const Bounty(BountyKind.suitFlush, 3, 25).possible(fourClubs), isFalse);
      expect(const Bounty(BountyKind.straightThru, 7, 20).possible(newDeck().where((c) => rankOf(c) != 7)), isFalse);
      expect(const Bounty(BountyKind.fullHouse, 0, 30).possible(newDeck()), isTrue);
    });

    test('a hit pays once, on top of the hand points', () {
      for (var seed = 0; seed < 200; seed++) {
        final g = GameState(seed: seed, rule: null);
        final rng = Rng(seed);
        while (!g.isOver) {
          final m = g.botMove(rng, samples: 4);
          if (m.burn != null) g.burn(m.burn!);
          final before = g.openMask;
          final h = g.play(m.odds.option.play);
          for (final i in h.hits) {
            expect(before & (1 << i), isNot(0));
            expect(g.bountyOpen(i), isFalse);
          }
          expect(h.bonus, h.hits.fold(0, (a, i) => a + g.bounties[i].reward));
          expect(h.base, points(h.cat, null));
        }
        if (g.bountiesHit > 0) return;
      }
      fail('no bounty hit in 200 deals');
    });
  });

  group('par bot', () {
    test('burns when it pays and plays legal moves', () {
      var burns = 0;
      for (var s = 0; s < 10; s++) {
        final g = parGame(s, RuleCard.pairsZero);
        expect(g.isOver, isTrue);
        expect(g.burnsUsed, lessThanOrEqualTo(burnCap));
        burns += g.burnsUsed;
      }
      expect(burns, greaterThan(10));
    });

    test('a burn line never looks at the card it would reveal', () {
      final g = GameState(seed: 4, rule: null);
      final m1 = g.botMove(Rng(1));
      // Swap the first unseen card (the one a burn reveals): the decision
      // must not change, since the bot can't see it.
      final v = g.view;
      final unseen = [...v.unseen];
      final t = unseen[0];
      unseen[0] = unseen[5];
      unseen[5] = t;
      final m2 = bestMove(
          view: TableView(hand: v.hand, peek: v.peek, unseen: unseen, deckLeft: v.deckLeft, mask: v.mask),
          sc: g.scorer,
          rng: Rng(1),
          canBurn: true);
      expect(m2.burn, m1.burn);
      expect(m2.odds.option.play.toSet(), m1.odds.option.play.toSet());
    });
  });

  group('tour', () {
    test('beat par to go on and pick a perk; miss it and the tour ends', () {
      final t = Tour(seed: 77);
      final d0 = t.currentDeal;
      expect(d0.loadout.perks, isEmpty);
      t.finishDeal(d0.par, d0.par);
      expect(t.status, TourStatus.choosing);
      final offer = t.offer();
      expect(offer.length, 2);
      expect(offer.toSet().length, 2);
      t.pick(offer.first);
      expect(t.status, TourStatus.playing);
      expect(t.dealIndex, 1);
      final d1 = t.currentDeal;
      expect(d1.loadout.has(offer.first), isTrue);
      expect(t.offer(), isNot(contains(offer.first)));
      t.finishDeal(d1.par - 1, d1.par);
      expect(t.status, TourStatus.failed);
      expect(t.cleared, 1);
    });

    test('par rises each deal and the daily has no perks', () {
      for (var i = 1; i < tourLength; i++) {
        expect(tourParScale(i), greaterThan(tourParScale(i - 1)));
      }
      expect(dailyDeal(DateTime(2026, 11, 30)).loadout.perks, isEmpty);
      expect(Perk.values.map((p) => p.name), isNot(contains('peekPlus2')));
    });

    test('eight deals beaten wins the tour', () {
      final t = Tour(seed: 3);
      while (!t.isOver) {
        if (t.status == TourStatus.choosing) {
          t.pick(t.offer().last);
          continue;
        }
        t.finishDeal(1000, 10);
      }
      expect(t.status, TourStatus.won);
      expect(t.cleared, tourLength);
      expect(t.perks.length, Perk.starter.length);
    });

    test('saves and loads', () {
      final t = Tour(seed: 9)..finishDeal(200, 100);
      t.pick(t.offer().first);
      final u = Tour.fromJson(t.toJson());
      expect(u.toJson(), t.toJson());
      expect(u.dealSeed(1), t.dealSeed(1));
    });

    test('perks change the game', () {
      final s = Tour(seed: 1).dealSeed(0);
      expect(GameState(seed: s, rule: null, loadout: const Loadout({Perk.extraPeek})).peek.length, 4);
      expect(GameState(seed: s, rule: null, loadout: const Loadout({Perk.fourthBounty})).bounties.length, 4);
      expect(points(HandCat.flush, RuleCard.flushDouble, flushFever: true), 60);
      expect(points(HandCat.flush, null, flushFever: true), 40);
    });
  });
}

const _rng42 = <int>[3411182454, 4240298984, 2665406856];
