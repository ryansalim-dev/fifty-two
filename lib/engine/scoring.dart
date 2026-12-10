import 'bounties.dart';
import 'cards.dart';

/// Hand categories, weakest first. Ported from playtest/sim.py.
enum HandCat {
  high('High card', 0),
  pair('Pair', 2),
  twoPair('Two pair', 5),
  trips('Three of a kind', 10),
  straight('Straight', 15),
  flush('Flush', 20),
  fullHouse('Full house', 25),
  quads('Four of a kind', 50),
  straightFlush('Straight flush', 75),
  royal('Royal flush', 100);

  const HandCat(this.label, this.basePoints);
  final String label;
  final int basePoints;
}

/// Rule cards: one per deal. The first two are the playtest's and the only
/// ones the daily deal uses. The [starter] set is everyone's from the start;
/// the rest are unlocked by table rank (see progress.dart). Starter and
/// unlocked cards are dealt in tours and practice.
///
/// The last four change decisions rather than one hand type's points
/// (tuned in playtest/sim2.py, `RULES=1`): Face Value makes the kickers you
/// play matter, Climber makes the order of your hands matter, Open Book
/// trades burns for sight, and Kindling makes burning pay.
enum RuleCard {
  flushDouble('Flush Fever', 'Flushes score double', 'flush_double'),
  pairsZero('Pairs Are Cheap', 'Pairs score zero', 'pairs_zero'),
  straightDouble('Straight Shooter', 'Straights score double', 'straight_double'),
  tripsDouble('Set Piece', 'Three of a kind scores double', 'trips_double'),
  fullHouseDouble('Crowded House', 'Full houses score double', 'full_house_double'),
  slim('Slim Pickings', 'Pairs and two pair score zero', 'slim'),
  faceValue('Face Value', 'Every J, Q and K played +2', 'face_value'),
  climber('Climber', 'Beat your last hand\'s type: x2', 'climb'),
  openBook('Open Book', 'See the next 5, only 1 burn', 'open_deck'),
  kindling('Kindling', 'Every burn scores +4', 'kindling');

  const RuleCard(this.title, this.text, this.simKey);
  final String title;
  final String text;
  final String simKey;

  /// The two rule cards the daily deal alternates.
  static const classic = [flushDouble, pairsZero];

  /// The rule cards everyone starts with.
  static const starter = [flushDouble, pairsZero, faceValue, climber, openBook, kindling];
}

/// Face Value: points for each J, Q and K in a played hand.
const int facePoints = 2;

/// Kindling: points for each burn, paid with the hand that follows it.
const int kindlePoints = 4;

/// Open Book: peek cards on top of the usual, and the burn limit.
const int openBookExtraPeek = 2;
const int openBookBurns = 1;

bool _isStraight(List<int> ranks) {
  // A plays high or low; no wrap-around (the playtest cut wrap straights).
  var mask = 0;
  for (final r in ranks) {
    mask |= 1 << r;
    if (r == 14) mask |= 1 << 1;
  }
  for (var start = 1; start <= 10; start++) {
    final run = 0x1F << start;
    if (mask & run == run) return true;
  }
  return false;
}

/// Category of a played hand. Normally 5 cards; a short last hand (after a
/// third burn) has fewer, and then only rank hands count: no straight or flush.
HandCat category(List<CardId> five) {
  assert(five.isNotEmpty && five.length <= 5);
  final ranks = [for (final c in five) rankOf(c)];
  final full = five.length == 5;
  final suit0 = suitOf(five[0]);
  final flush = full && five.every((c) => suitOf(c) == suit0);
  final straight = full && ranks.toSet().length == 5 && _isStraight(ranks);
  final counts = List<int>.filled(15, 0);
  for (final r in ranks) {
    counts[r]++;
  }
  var c1 = 0, c2 = 0;
  for (final n in counts) {
    if (n > c1) {
      c2 = c1;
      c1 = n;
    } else if (n > c2) {
      c2 = n;
    }
  }
  if (straight && flush) {
    final s = ranks.toSet();
    return s.containsAll(const [10, 11, 12, 13, 14]) ? HandCat.royal : HandCat.straightFlush;
  }
  if (c1 == 4) return HandCat.quads;
  if (c1 == 3 && c2 >= 2) return HandCat.fullHouse;
  if (flush) return HandCat.flush;
  if (straight) return HandCat.straight;
  if (c1 == 3) return HandCat.trips;
  if (c1 == 2 && c2 == 2) return HandCat.twoPair;
  if (c1 == 2) return HandCat.pair;
  return HandCat.high;
}

int points(
  HandCat cat,
  RuleCard? rule, {
  bool flushFever = false,
  bool straightEdge = false,
  bool fullBoat = false,
  bool pocketChange = false,
}) {
  var p = cat.basePoints;
  if ((rule == RuleCard.pairsZero || rule == RuleCard.slim) && cat == HandCat.pair) p = 0;
  if (rule == RuleCard.slim && cat == HandCat.twoPair) p = 0;
  // A rule card and the matching tour perk stack: x2, or x3 with both.
  switch (cat) {
    case HandCat.flush:
      p *= 1 + (rule == RuleCard.flushDouble ? 1 : 0) + (flushFever ? 1 : 0);
    case HandCat.straight:
      p *= 1 + (rule == RuleCard.straightDouble ? 1 : 0) + (straightEdge ? 1 : 0);
    case HandCat.fullHouse:
      p *= 1 + (rule == RuleCard.fullHouseDouble ? 1 : 0) + (fullBoat ? 1 : 0);
    case HandCat.trips:
      if (rule == RuleCard.tripsDouble) p *= 2;
    case HandCat.pair:
    case HandCat.twoPair:
      if (pocketChange) p += 3;
    default:
  }
  return p;
}

/// All 21 ways to choose 5 of 7 (indexes), and the general k-of-n helper.
List<List<int>> combos(int n, int k) {
  final out = <List<int>>[];
  void rec(int start, List<int> cur) {
    if (cur.length == k) {
      out.add(List.of(cur));
      return;
    }
    for (var i = start; i < n; i++) {
      cur.add(i);
      rec(i + 1, cur);
      cur.removeLast();
    }
  }

  rec(0, []);
  return out;
}

final List<List<int>> combos7 = combos(7, 5);
final List<List<int>> combos6 = combos(6, 5);

/// Scores with caches, like the simulator's Scorer, plus the deal's bounties.
/// [mask] arguments are the set of bounties still open (bit i = bounty i).
class Scorer {
  Scorer(
    this.rule, {
    this.flushFever = false,
    this.straightEdge = false,
    this.fullBoat = false,
    this.pocketChange = false,
    this.bounties = const [],
  });
  final RuleCard? rule;
  final bool flushFever;
  final bool straightEdge;
  final bool fullBoat;
  final bool pocketChange;
  final List<Bounty> bounties;

  final Map<int, HandCat> _catCache = {};
  // One best-score cache per open-bounty mask and last hand (mask * 16 +
  // last): a card key already uses up to 52 bits, so they can't be packed
  // into it on the web.
  final Map<int, Map<int, int>> _bestCache = {};

  // Card sets keyed by a sum of powers of two: exact on the web up to 2^52.
  static final List<int> _bit = () {
    final b = <int>[];
    var p = 1;
    for (var i = 0; i < 52; i++) {
      b.add(p);
      p *= 2;
    }
    return b;
  }();

  static int keyOf(Iterable<CardId> cards) {
    var k = 0;
    for (final c in cards) {
      k += _bit[c];
    }
    return k;
  }

  HandCat cat(List<CardId> five) =>
      _catCache.putIfAbsent(keyOf(five), () => category(five));

  int pointsOf(HandCat c) =>
      points(c, rule, flushFever: flushFever, straightEdge: straightEdge, fullBoat: fullBoat, pocketChange: pocketChange);

  /// Hand points with the rule cards that look at the cards played (Face
  /// Value) or at the last hand (Climber). [last] is [nextLast] of the hand
  /// played before, 0 at the start of the deck.
  int handPoints(List<CardId> five, HandCat c, [int last = 0]) {
    var p = pointsOf(c);
    if (rule == RuleCard.faceValue) {
      for (final x in five) {
        final r = rankOf(x);
        if (r >= 11 && r <= 13) p += facePoints;
      }
    } else if (rule == RuleCard.climber && c.index > last) {
      p *= 2;
    }
    return p;
  }

  /// What a played hand leaves for the next one to beat: its category under
  /// Climber, 0 otherwise (so the caches stay shared).
  int nextLast(HandCat c) => rule == RuleCard.climber ? c.index : 0;

  /// Hand points only, no bounties.
  int score(List<CardId> five, [int last = 0]) => handPoints(five, cat(five), last);

  /// Bounties in [mask] that this play would pay, as a mask.
  int hits(List<CardId> five, HandCat c, int mask) {
    var out = 0;
    for (var i = 0; i < bounties.length; i++) {
      if (mask & _bit[i] != 0 && bounties[i].hit(five, c)) out |= _bit[i];
    }
    return out;
  }

  int bonusOf(int hitMask) {
    var b = 0;
    for (var i = 0; i < bounties.length; i++) {
      if (hitMask & _bit[i] != 0) b += bounties[i].reward;
    }
    return b;
  }

  /// Points for a play including any bounties it pays.
  int value(List<CardId> five, int mask, [int last = 0]) {
    final c = cat(five);
    final p = handPoints(five, c, last);
    if (mask == 0) return p;
    return p + bonusOf(hits(five, c, mask));
  }

  /// Best value from any 5 of [cards] (all of them if 5 or fewer).
  int bestOf(List<CardId> cards, [int mask = 0, int last = 0]) {
    if (cards.isEmpty) return 0;
    if (cards.length <= 5) return value(cards, mask, last);
    final cache = _bestCache.putIfAbsent(mask * 16 + last, () => {});
    final key = keyOf(cards);
    final hit = cache[key];
    if (hit != null) return hit;
    final table = cards.length == 7 ? combos7 : (cards.length == 6 ? combos6 : combos(cards.length, 5));
    var best = -1000000; // not `-1 << 30`: on the web that is a large positive number
    for (final idx in table) {
      final s = value([for (final i in idx) cards[i]], mask, last);
      if (s > best) best = s;
    }
    cache[key] = best;
    return best;
  }

  HandCat bestCatOf(List<CardId> cards, [int mask = 0, int last = 0]) {
    if (cards.length <= 5) return cards.isEmpty ? HandCat.high : cat(cards);
    final table = cards.length == 7 ? combos7 : combos(cards.length, 5);
    var best = HandCat.high;
    var bestPts = -1;
    for (final idx in table) {
      final five = [for (final i in idx) cards[i]];
      final s = value(five, mask, last);
      if (s > bestPts) {
        bestPts = s;
        best = cat(five);
      }
    }
    return best;
  }
}
