import 'cards.dart';
import 'rng.dart';
import 'scoring.dart';

/// One way to play a hand: which cards go out (5, or all of a short last
/// hand), which stay.
class PlayOption {
  PlayOption(this.play, this.keep, this.now, this.cat, this.hitMask);
  final List<CardId> play;
  final List<CardId> keep;

  /// Points now, bounties included.
  final int now;

  /// Bounty rewards in [now].
  int bountyIn(Scorer sc) => sc.bonusOf(hitMask);
  final HandCat cat;

  /// Bounties this play pays.
  final int hitMask;
}

/// Odds for one option: points now plus what the kept cards are likely to
/// become once the next draw lands (peek cards known, the rest sampled).
class OptionOdds {
  OptionOdds(this.option, this.nextEv, this.nextCats, {this.cost = 0});
  final PlayOption option;

  /// Expected best score of the next hand (bounties still open included).
  final double nextEv;

  /// Probability that the next hand's best category is each [HandCat].
  final Map<HandCat, double> nextCats;

  /// What the planner charges for a burn on this line (0 without one).
  final double cost;

  double get total => option.now + nextEv - cost;

  double chanceAtLeast(HandCat c) => nextCats.entries
      .where((e) => e.key.index >= c.index)
      .fold(0.0, (a, e) => a + e.value);
}

/// What the player can see of the deck: the hand, the peek (the next cards in
/// order) and how many unseen cards lie behind it.
class TableView {
  const TableView({
    required this.hand,
    required this.peek,
    required this.unseen,
    required this.deckLeft,
    this.mask = 0,
    this.last = 0,
  });
  final List<CardId> hand;
  final List<CardId> peek;
  final List<CardId> unseen;
  final int deckLeft;

  /// Open bounties.
  final int mask;

  /// What the last hand left to beat ([Scorer.nextLast]).
  final int last;
}

int playCountFor(int handLen) => handLen < 5 ? handLen : 5;

List<PlayOption> optionsFor(List<CardId> hand, Scorer sc, [int mask = 0, int last = 0]) {
  final n = playCountFor(hand.length);
  final table = hand.length == 7 && n == 5 ? combos7 : combos(hand.length, n);
  return [
    for (final idx in table)
      () {
        final play = [for (final i in idx) hand[i]];
        final keep = [
          for (var i = 0; i < hand.length; i++)
            if (!idx.contains(i)) hand[i]
        ];
        final cat = sc.cat(play);
        final hits = mask == 0 ? 0 : sc.hits(play, cat, mask);
        return PlayOption(play, keep, sc.handPoints(play, cat, last) + sc.bonusOf(hits), cat, hits);
      }()
  ];
}

/// Random orderings of unseen cards, shared by every option and every burn
/// line (common random numbers), so options are compared on the same futures.
List<List<CardId>> sampleFutures(List<CardId> unseen, int samples, Rng rng) {
  final k = unseen.length < 5 ? unseen.length : 5;
  if (k == 0) return const [[]];
  return [for (var i = 0; i < samples; i++) rng.sample(unseen, k)];
}

/// Possible next draws for a hand that keeps [keepLen] cards.
List<List<CardId>> drawsFor({
  required List<CardId> known,
  required List<List<CardId>> futures,
  required int deckLeft,
  required int keepLen,
}) {
  final need = [deckLeft, 7 - keepLen].reduce((a, b) => a < b ? a : b);
  if (need <= 0) return const [];
  final k = known.length < need ? known.length : need;
  final head = known.sublist(0, k);
  final unknownN = need - k;
  if (unknownN == 0 || futures.first.isEmpty) return [head];
  return [for (final f in futures) [...head, ...f.take(unknownN)]];
}

/// The planner: points now + expected best next hand, for each option.
List<OptionOdds> evaluate({
  required List<CardId> hand,
  required List<CardId> known,
  required List<List<CardId>> futures,
  required int deckLeft,
  required Scorer sc,
  int mask = 0,
  int last = 0,
  double cost = 0,
  bool withCats = false,
}) {
  final opts = optionsFor(hand, sc, mask, last);
  final draws = drawsFor(known: known, futures: futures, deckLeft: deckLeft, keepLen: opts.first.keep.length);
  if (draws.isEmpty) {
    return [for (final o in opts) OptionOdds(o, 0, const {}, cost: cost)];
  }
  final out = <OptionOdds>[];
  for (final o in opts) {
    final m2 = mask & ~o.hitMask;
    final l2 = sc.nextLast(o.cat);
    var sum = 0;
    final cats = <HandCat, double>{};
    for (final d in draws) {
      final next = [...o.keep, ...d];
      sum += sc.bestOf(next, m2, l2);
      if (withCats) {
        final c = sc.bestCatOf(next, m2, l2);
        cats[c] = (cats[c] ?? 0) + 1 / draws.length;
      }
    }
    out.add(OptionOdds(o, sum / draws.length, cats, cost: cost));
  }
  return out;
}

/// Odds for every play of the current hand, no burn. Used by the hint panel.
List<OptionOdds> rankOptions({
  required TableView view,
  required Scorer sc,
  required Rng rng,
  int samples = 16,
  bool withCats = false,
}) =>
    evaluate(
      hand: view.hand,
      known: view.peek,
      futures: sampleFutures(view.unseen, samples, rng),
      deckLeft: view.deckLeft,
      sc: sc,
      mask: view.mask,
      last: view.last,
      withCats: withCats,
    );

/// A full move: burn [burn] first (or nothing), then make [odds]'s play.
class Move {
  Move(this.burn, this.odds);
  final CardId? burn;
  final OptionOdds odds;
  double get value => odds.total;
}

/// Burn costs the planner charges, as in sim2.py's expert: a free burn
/// (one that only eats a leftover card) costs a little, a burn that shortens
/// the last hand costs a lot.
const double freeBurnCost = 2;
const double paidBurnCost = 14;

/// The expert bot from sim2.py: every play with no burn, and with a burn of
/// each held card, one hand of lookahead. Unlike sim2.py it does not peek at
/// the card a burn would reveal: burn lines sample it like any unseen card.
Move bestMove({
  required TableView view,
  required Scorer sc,
  required Rng rng,
  int samples = 10,
  bool canBurn = false,
  double burnCost = freeBurnCost,
  bool burnKeepsDeck = false,
}) {
  final futures = sampleFutures(view.unseen, samples, rng);
  Move? best;
  void consider(CardId? burn, List<OptionOdds> odds) {
    for (final o in odds) {
      if (best == null || o.total > best!.value) best = Move(burn, o);
    }
  }

  consider(
      null,
      evaluate(
          hand: view.hand,
          known: view.peek,
          futures: futures,
          deckLeft: view.deckLeft,
          sc: sc,
          mask: view.mask,
          last: view.last));
  if (canBurn && view.peek.isNotEmpty) {
    final top = view.peek.first;
    final known = view.peek.sublist(1);
    final left = view.deckLeft - (burnKeepsDeck ? 0 : 1);
    for (final c in view.hand) {
      final h2 = [for (final x in view.hand) if (x != c) x, top];
      consider(
          c,
          evaluate(
              hand: h2,
              known: known,
              futures: futures,
              deckLeft: left,
              sc: sc,
              mask: view.mask,
              last: view.last,
              cost: burnCost));
    }
  }
  return best!;
}
