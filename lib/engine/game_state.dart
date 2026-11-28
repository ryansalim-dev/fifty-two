import 'cards.dart';
import 'planner.dart';
import 'rng.dart';
import 'scoring.dart';

const int handSize = 7;
const int playSize = 5;
const int peekSize = 3;
const int handsPerDeck = 10;

class PlayedHand {
  PlayedHand(this.cards, this.cat, this.points);
  final List<CardId> cards;
  final HandCat cat;
  final int points;
}

/// Shuffle a deck from a seed. The deal depends only on the seed.
List<CardId> dealFor(int seed) {
  final deck = newDeck();
  Rng(seed).shuffle(deck);
  return deck;
}

/// One run through one deck. Pure Dart, no Flutter, so it is unit-testable.
class GameState {
  GameState({required this.seed, required this.rule}) {
    final deck = dealFor(seed);
    hand = deck.sublist(0, handSize);
    _deck = deck.sublist(handSize);
  }

  final int seed;
  final RuleCard? rule;
  late List<CardId> hand;
  late List<CardId> _deck;
  final List<PlayedHand> history = [];
  final Set<CardId> played = {};

  late final Scorer scorer = Scorer(rule);

  int get turn => history.length; // 0-based hands already played
  bool get isOver => history.length >= handsPerDeck;
  int get total => history.fold(0, (a, h) => a + h.points);
  int get deckLeft => _deck.length;
  List<CardId> get peek => _deck.take(peekSize).toList();

  /// Cards the player has not seen: still in the deck and not peeked.
  List<CardId> get unseen => _deck.skip(peekSize).toList();

  /// Every card not yet played or held: what the remaining-cards tracker shows.
  List<CardId> get remaining => _deck.toList();

  PlayedHand preview(List<CardId> five) {
    final cat = scorer.cat(five);
    return PlayedHand(five, cat, points(cat, rule));
  }

  /// Play 5 cards from the hand, keep the rest, draw back up to 7.
  PlayedHand play(List<CardId> five) {
    assert(!isOver);
    assert(five.length == playSize && five.every(hand.contains));
    final result = preview(five);
    history.add(result);
    played.addAll(five);
    final keep = hand.where((c) => !five.contains(c)).toList();
    final drawN = deckLeft < playSize ? deckLeft : playSize;
    final draw = _deck.sublist(0, drawN);
    _deck = _deck.sublist(drawN);
    hand = [...keep, ...draw];
    return result;
  }

  /// Odds for every option in the current hand. [samples] futures are shared
  /// across options. Seeded from the deal and turn so it doesn't flicker.
  List<OptionOdds> odds({int samples = 64}) => rankOptions(
        hand: hand,
        peek: peek,
        unseen: unseen,
        deckLeft: deckLeft,
        sc: scorer,
        rng: Rng(seed * 31 + turn + 7),
        samples: samples,
        withCats: true,
      );
}

/// Par for a deal: what the simulator's planner bot scores on it.
int parFor(int seed, RuleCard? rule, {int samples = 16}) =>
    parRun(seed, rule, samples: samples).fold(0, (a, b) => a + b);

/// The planner bot's points hand by hand, for a "par pace" readout.
List<int> parRun(int seed, RuleCard? rule, {int samples = 16}) {
  final g = GameState(seed: seed, rule: rule);
  final rng = Rng(seed * 7919 + 1);
  while (!g.isOver) {
    final ranked = rankOptions(
      hand: g.hand,
      peek: g.peek,
      unseen: g.unseen,
      deckLeft: g.deckLeft,
      sc: g.scorer,
      rng: rng,
      samples: samples,
    );
    var best = ranked.first;
    for (final o in ranked) {
      if (o.total > best.total) best = o;
    }
    g.play(best.option.play);
  }
  return [for (final h in g.history) h.points];
}

/// Greedy score for a deal (best hand right now, every turn). A floor.
int greedyFor(int seed, RuleCard? rule) {
  final g = GameState(seed: seed, rule: rule);
  while (!g.isOver) {
    final opts = optionsFor(g.hand, g.scorer);
    var best = opts.first;
    for (final o in opts) {
      if (o.now > best.now) best = o;
    }
    g.play(best.play);
  }
  return g.total;
}
