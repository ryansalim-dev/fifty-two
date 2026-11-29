import 'daily.dart';
import 'game_state.dart';
import 'perks.dart';
import 'rng.dart';
import 'scoring.dart';

/// Deals in a tour.
const int tourLength = 8;

/// Tour par is the par bot's score (with no perks) times this, rising each
/// deal, so the perks you pick are what keeps you ahead. Tuned with
/// `dart run tool/tour_sim.dart`.
double tourParScale(int dealIndex) => 0.70 + 0.065 * dealIndex;

enum TourStatus {
  /// Ready to play deal [Tour.dealIndex].
  playing,

  /// Just beat par: pick a perk before the next deal.
  choosing,

  /// Missed par. The tour is over.
  failed,

  /// Beat all [tourLength] deals.
  won,
}

/// A tour: 8 deals in a row. Beat par to go on and pick 1 of 2 perks for the
/// rest of the tour; miss par and the tour ends. Pure state, saved as JSON.
class Tour {
  Tour({
    required this.seed,
    this.dealIndex = 0,
    List<Perk>? perks,
    List<int>? scores,
    List<int>? pars,
    this.status = TourStatus.playing,
  })  : perks = perks ?? [],
        scores = scores ?? [],
        pars = pars ?? [];

  final int seed;
  int dealIndex;
  final List<Perk> perks;
  final List<int> scores;
  final List<int> pars;
  TourStatus status;

  bool get isOver => status == TourStatus.failed || status == TourStatus.won;

  /// Deals beaten so far.
  int get cleared => status == TourStatus.failed ? scores.length - 1 : scores.length;

  int get total => scores.fold(0, (a, b) => a + b);

  int dealSeed(int i) => Rng(seed * 13 + i + 1).nextU32();

  RuleCard ruleFor(int i) => RuleCard.values[Rng(seed * 17 + i + 5).nextInt(RuleCard.values.length)];

  Loadout get loadout => Loadout(perks.toSet());

  Deal dealAt(int i) {
    final s = dealSeed(i), rule = ruleFor(i);
    return Deal(
      seed: s,
      rule: rule,
      parHands: parRun(s, rule),
      label: 'Tour ${i + 1}/$tourLength',
      loadout: loadout,
      parScale: tourParScale(i),
    );
  }

  Deal get currentDeal => dealAt(dealIndex);

  /// Two perks not yet taken (fewer once the pool runs dry), from the seed.
  List<Perk> offer() {
    final pool = [for (final p in Perk.values) if (!perks.contains(p)) p];
    final rng = Rng(seed * 19 + dealIndex + 3);
    return rng.sample(pool, pool.length < 2 ? pool.length : 2);
  }

  /// Record the score of the current deal against its par.
  void finishDeal(int score, int par) {
    assert(status == TourStatus.playing);
    scores.add(score);
    pars.add(par);
    if (score < par) {
      status = TourStatus.failed;
    } else if (dealIndex + 1 >= tourLength) {
      status = TourStatus.won;
    } else {
      status = offer().isEmpty ? TourStatus.playing : TourStatus.choosing;
      dealIndex++;
    }
  }

  void pick(Perk p) {
    assert(status == TourStatus.choosing && offer().contains(p));
    perks.add(p);
    status = TourStatus.playing;
  }

  Map<String, dynamic> toJson() => {
        'seed': seed,
        'deal': dealIndex,
        'perks': [for (final p in perks) p.name],
        'scores': scores,
        'pars': pars,
        'status': status.name,
      };

  static Tour fromJson(Map<String, dynamic> j) => Tour(
        seed: j['seed'] as int,
        dealIndex: j['deal'] as int,
        perks: [for (final n in (j['perks'] as List)) Perk.values.byName(n as String)],
        scores: (j['scores'] as List).cast<int>().toList(),
        pars: (j['pars'] as List).cast<int>().toList(),
        status: TourStatus.values.byName(j['status'] as String),
      );
}
