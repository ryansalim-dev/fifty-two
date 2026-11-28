import 'cards.dart';
import 'rng.dart';
import 'scoring.dart';

/// One way to play a 7-card hand: which 5 go out, which 2 stay.
class PlayOption {
  PlayOption(this.play, this.keep, this.now, this.cat);
  final List<CardId> play;
  final List<CardId> keep;
  final int now;
  final HandCat cat;
}

/// Odds for one option: points now plus what the kept cards are likely to
/// become once the next draw lands (peek cards known, the rest sampled).
class OptionOdds {
  OptionOdds(this.option, this.nextEv, this.nextCats);
  final PlayOption option;

  /// Expected best score of the next hand.
  final double nextEv;

  /// Probability that the next hand's best category is each [HandCat].
  final Map<HandCat, double> nextCats;

  double get total => option.now + nextEv;

  double chanceAtLeast(HandCat c) => nextCats.entries
      .where((e) => e.key.index >= c.index)
      .fold(0.0, (a, e) => a + e.value);
}

List<PlayOption> optionsFor(List<CardId> hand, Scorer sc) {
  final table = hand.length == 7 ? combos7 : combos(hand.length, 5);
  return [
    for (final idx in table)
      () {
        final play = [for (final i in idx) hand[i]];
        final keep = [
          for (var i = 0; i < hand.length; i++)
            if (!idx.contains(i)) hand[i]
        ];
        final cat = sc.cat(play);
        return PlayOption(play, keep, points(cat, sc.rule), cat);
      }()
  ];
}

/// Possible next draws: the peek cards are certain, the rest come from cards
/// the player has not seen. Shared by every option (common random numbers),
/// so options are compared on the same futures.
List<List<CardId>> sampleDraws({
  required List<CardId> peek,
  required List<CardId> unseen,
  required int deckLeft,
  required int samples,
  required Rng rng,
}) {
  final drawN = deckLeft < 5 ? deckLeft : 5;
  final known = peek.take(drawN).toList();
  final nUnknown = drawN - known.length;
  if (nUnknown == 0) return [known];
  return [for (var i = 0; i < samples; i++) [...known, ...rng.sample(unseen, nUnknown)]];
}

/// The simulator's planner: maximise points now + expected best next hand.
List<OptionOdds> rankOptions({
  required List<CardId> hand,
  required List<CardId> peek,
  required List<CardId> unseen,
  required int deckLeft,
  required Scorer sc,
  required Rng rng,
  int samples = 16,
  bool withCats = false,
}) {
  final opts = optionsFor(hand, sc);
  if (deckLeft == 0) {
    return [for (final o in opts) OptionOdds(o, 0, const {})];
  }
  final draws = sampleDraws(peek: peek, unseen: unseen, deckLeft: deckLeft, samples: samples, rng: rng);
  final out = <OptionOdds>[];
  for (final o in opts) {
    var sum = 0;
    final cats = <HandCat, double>{};
    for (final d in draws) {
      final next = [...o.keep, ...d];
      sum += sc.bestOf(next);
      if (withCats) {
        final c = sc.bestCatOf(next);
        cats[c] = (cats[c] ?? 0) + 1 / draws.length;
      }
    }
    out.add(OptionOdds(o, sum / draws.length, cats));
  }
  return out;
}
