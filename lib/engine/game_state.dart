import 'bounties.dart';
import 'cards.dart';
import 'perks.dart';
import 'planner.dart';
import 'rng.dart';
import 'scoring.dart';

const int handSize = 7;
const int playSize = 5;
const int peekSize = 3;
const int handsPerDeck = 10;

/// Burns per deck. The first two only eat the 2 leftover cards; a third
/// makes the last hand 4 cards.
const int burnCap = 3;
const int freeBurns = 2;

class PlayedHand {
  PlayedHand(this.cards, this.cat, this.base, {this.bonus = 0, this.hits = const [], this.kindle = 0});
  final List<CardId> cards;
  final HandCat cat;

  /// Hand points before bounties.
  final int base;

  /// Bounty rewards paid by this hand.
  final int bonus;

  /// Indexes of the bounties this hand paid.
  final List<int> hits;

  /// Kindling: points for a burn made before this hand.
  final int kindle;

  int get points => base + bonus + kindle;
}

/// Shuffle a deck from a seed. The deal depends only on the seed.
List<CardId> dealFor(int seed) {
  final deck = newDeck();
  Rng(seed).shuffle(deck);
  return deck;
}

/// One run through one deck. Pure Dart, no Flutter, so it is unit-testable.
class GameState {
  GameState({required this.seed, required this.rule, this.loadout = Loadout.none})
      : bounties = makeBounties(seed, n: loadout.bountyCount, mult: loadout.bountyMult) {
    final deck = dealFor(seed);
    hand = deck.sublist(0, handSize);
    _deck = deck.sublist(handSize);
    openMask = (1 << bounties.length) - 1;
  }

  final int seed;
  final RuleCard? rule;
  final Loadout loadout;
  final List<Bounty> bounties;

  late List<CardId> hand;
  late List<CardId> _deck;
  final List<PlayedHand> history = [];
  final Set<CardId> played = {};
  final List<CardId> burned = [];

  /// Bounties not yet paid (bit i = bounty i).
  late int openMask;
  int burnsUsed = 0;
  bool burnedThisHand = false;

  late final Scorer scorer = Scorer(
    rule,
    flushFever: loadout.flushFever,
    straightEdge: loadout.has(Perk.straightEdge),
    fullBoat: loadout.has(Perk.fullBoat),
    pocketChange: loadout.has(Perk.pocketChange),
    bounties: bounties,
  );

  int get turn => history.length; // 0-based hands already played
  bool get isOver => history.length >= handsPerDeck;
  int get total => history.fold(0, (a, h) => a + h.points);
  int get deckLeft => _deck.length;
  int get peekCount => loadout.peekSize + (rule == RuleCard.openBook ? openBookExtraPeek : 0);

  /// Burns this deal allows: 3, or 1 under Open Book.
  int get burnLimit => rule == RuleCard.openBook ? openBookBurns : burnCap;

  /// What the last hand left to beat (Climber), 0 otherwise.
  int get last => history.isEmpty ? 0 : scorer.nextLast(history.last.cat);

  /// Kindling points earned by a burn this hand, paid when the hand is played.
  int kindleThisHand = 0;
  List<CardId> get peek => _deck.take(peekCount).toList();

  /// How many cards the next play takes: 5, or all of a short last hand.
  int get playCount => playCountFor(hand.length);

  /// Cards the player has not seen: still in the deck and not peeked.
  List<CardId> get unseen => _deck.skip(peekCount).toList();

  /// Every card not yet played, held or burned: what the tracker shows.
  List<CardId> get remaining => _deck.toList();

  int get bountiesHit => bounties.length - _bits(openMask);
  bool bountyOpen(int i) => openMask & (1 << i) != 0;

  /// An open bounty is live while the hand plus the deck could still make it.
  bool bountyLive(int i) => bountyOpen(i) && !isOver && bounties[i].possible([...hand, ..._deck]);

  int get burnsLeft => burnLimit - burnsUsed;
  bool get canBurn =>
      !isOver && !burnedThisHand && burnsUsed < burnLimit && _deck.isNotEmpty && turn < handsPerDeck - 1;

  /// Whether the next burn shortens the last hand.
  bool get nextBurnCosts => burnsUsed >= freeBurns && !loadout.freeBurn;

  /// Whether a burn already made the last hand short.
  bool get lastHandShort => burnsUsed > freeBurns && !loadout.freeBurn;

  TableView get view =>
      TableView(hand: hand, peek: peek, unseen: unseen, deckLeft: deckLeft, mask: openMask, last: last);

  /// Burn [card] from the hand: the top deck card takes its place. With the
  /// Clean Burn perk the third burn's card goes under the deck instead of out
  /// of the game, so the last hand stays full.
  void burn(CardId card) {
    assert(canBurn && hand.contains(card));
    final top = _deck.first;
    _deck = _deck.sublist(1);
    final i = hand.indexOf(card);
    hand = [...hand]..[i] = top;
    if (burnsUsed >= freeBurns && loadout.freeBurn) {
      _deck = [..._deck, card];
    } else {
      burned.add(card);
    }
    burnsUsed++;
    burnedThisHand = true;
    if (rule == RuleCard.kindling) kindleThisHand += kindlePoints;
  }

  PlayedHand preview(List<CardId> cards) {
    final cat = scorer.cat(cards);
    final hitMask = scorer.hits(cards, cat, openMask);
    return PlayedHand(cards, cat, scorer.handPoints(cards, cat, last),
        bonus: scorer.bonusOf(hitMask),
        hits: [for (var i = 0; i < bounties.length; i++) if (hitMask & (1 << i) != 0) i],
        kindle: kindleThisHand);
  }

  /// Play cards from the hand, keep the rest, draw back up to 7.
  PlayedHand play(List<CardId> cards) {
    assert(!isOver);
    assert(cards.length == playCount && cards.every(hand.contains));
    final result = preview(cards);
    history.add(result);
    played.addAll(cards);
    for (final i in result.hits) {
      openMask &= ~(1 << i);
    }
    final keep = hand.where((c) => !cards.contains(c)).toList();
    final need = handSize - keep.length;
    final drawN = deckLeft < need ? deckLeft : need;
    final draw = _deck.sublist(0, drawN);
    _deck = _deck.sublist(drawN);
    hand = [...keep, ...draw];
    burnedThisHand = false;
    kindleThisHand = 0;
    return result;
  }

  /// Odds for every option in the current hand. [samples] futures are shared
  /// across options. Seeded from the deal and turn so it doesn't flicker.
  List<OptionOdds> odds({int samples = 48}) =>
      rankOptions(view: view, sc: scorer, rng: Rng(seed * 31 + turn * 3 + burnsUsed + 7), samples: samples, withCats: true);

  /// The par bot's move for this position.
  Move botMove(Rng rng, {int samples = 10}) => bestMove(
        view: view,
        sc: scorer,
        rng: rng,
        samples: samples,
        canBurn: canBurn,
        burnCost: (nextBurnCosts ? paidBurnCost : freeBurnCost) - (rule == RuleCard.kindling ? kindlePoints : 0),
        burnKeepsDeck: burnsUsed >= freeBurns && loadout.freeBurn,
      );

  static int _bits(int m) {
    var n = 0;
    for (; m != 0; m &= m - 1) {
      n++;
    }
    return n;
  }
}

/// The par bot (sim2.py's expert) played through a whole deal.
GameState parGame(int seed, RuleCard? rule, {Loadout loadout = Loadout.none, int samples = 10}) {
  final g = GameState(seed: seed, rule: rule, loadout: loadout);
  final rng = Rng(seed * 7919 + 1);
  while (!g.isOver) {
    final m = g.botMove(rng, samples: samples);
    if (m.burn != null) g.burn(m.burn!);
    g.play(m.odds.option.play);
  }
  return g;
}

/// Par for a deal: what the par bot scores on it.
int parFor(int seed, RuleCard? rule, {Loadout loadout = Loadout.none, int samples = 10}) =>
    parGame(seed, rule, loadout: loadout, samples: samples).total;

/// The par bot's points hand by hand, for a "par pace" readout.
List<int> parRun(int seed, RuleCard? rule, {Loadout loadout = Loadout.none, int samples = 10}) =>
    [for (final h in parGame(seed, rule, loadout: loadout, samples: samples).history) h.points];

/// Greedy score for a deal (best hand right now, every turn, no burns). A floor.
int greedyFor(int seed, RuleCard? rule) {
  final g = GameState(seed: seed, rule: rule);
  while (!g.isOver) {
    final opts = optionsFor(g.hand, g.scorer, g.openMask, g.last);
    var best = opts.first;
    for (final o in opts) {
      if (o.now > best.now) best = o;
    }
    g.play(best.play);
  }
  return g.total;
}
