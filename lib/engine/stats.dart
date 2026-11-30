import 'daily.dart';
import 'scoring.dart';

/// Modes that count toward stats. The guided first deal doesn't.
enum StatMode { daily, tour, practice }

/// Played and beaten counts for one mode.
class ModeStats {
  ModeStats({this.played = 0, this.beaten = 0, this.best});
  int played;
  int beaten;

  /// Best score in this mode, with its par.
  ({int score, int par})? best;

  double get rate => played == 0 ? 0 : beaten / played;

  Map<String, dynamic> toJson() => {
        'played': played,
        'beaten': beaten,
        if (best != null) 'best': [best!.score, best!.par],
      };

  static ModeStats fromJson(Map<String, dynamic>? j) {
    if (j == null) return ModeStats();
    final b = j['best'] as List?;
    return ModeStats(
      played: j['played'] as int? ?? 0,
      beaten: j['beaten'] as int? ?? 0,
      best: b == null ? null : (score: b[0] as int, par: b[1] as int),
    );
  }
}

/// Lifetime numbers across every finished deal.
class Stats {
  Stats({
    Map<StatMode, ModeStats>? modes,
    List<int>? hands,
    this.parStreak = 0,
    this.bestParStreak = 0,
    this.bounties = 0,
    this.allBounties = 0,
    this.bestHand,
    this.bestTourCleared = 0,
    this.bestTourTotal = 0,
    this.toursPlayed = 0,
    this.toursWon = 0,
  })  : modes = modes ?? {for (final m in StatMode.values) m: ModeStats()},
        hands = hands ?? List<int>.filled(HandCat.values.length, 0);

  final Map<StatMode, ModeStats> modes;

  /// Hands played by category (index = HandCat.index).
  final List<int> hands;

  /// Deals in a row at or above par, and the best such run.
  int parStreak;
  int bestParStreak;

  /// Bounties paid, and deals where every bounty paid.
  int bounties;
  int allBounties;

  /// The best single hand: its points (with bounties) and category.
  ({int points, HandCat cat})? bestHand;

  int bestTourCleared;
  int bestTourTotal;
  int toursPlayed;
  int toursWon;

  int get played => modes.values.fold(0, (a, m) => a + m.played);
  int get beaten => modes.values.fold(0, (a, m) => a + m.beaten);
  double get rate => played == 0 ? 0 : beaten / played;

  /// Record a finished deal. [handPoints] and [handCats] are per hand.
  void recordDeal({
    required StatMode mode,
    required int score,
    required int par,
    required List<HandCat> handCats,
    required List<int> handPoints,
    required int bountiesHit,
    required int bountyCount,
  }) {
    final m = modes[mode]!;
    m.played++;
    final beat = score >= par;
    if (beat) m.beaten++;
    if (m.best == null || score - par > m.best!.score - m.best!.par) m.best = (score: score, par: par);
    parStreak = beat ? parStreak + 1 : 0;
    if (parStreak > bestParStreak) bestParStreak = parStreak;
    bounties += bountiesHit;
    if (bountiesHit == bountyCount && bountyCount > 0) allBounties++;
    for (var i = 0; i < handCats.length; i++) {
      hands[handCats[i].index]++;
      final p = handPoints[i];
      if (bestHand == null || p > bestHand!.points || (p == bestHand!.points && handCats[i].index > bestHand!.cat.index)) {
        bestHand = (points: p, cat: handCats[i]);
      }
    }
  }

  /// Record a tour once it ends.
  void recordTour({required int cleared, required int total, required bool won}) {
    toursPlayed++;
    if (won) toursWon++;
    if (cleared > bestTourCleared || (cleared == bestTourCleared && total > bestTourTotal)) {
      bestTourCleared = cleared;
      bestTourTotal = total;
    }
  }

  Map<String, dynamic> toJson() => {
        'modes': {for (final e in modes.entries) e.key.name: e.value.toJson()},
        'hands': hands,
        'parStreak': parStreak,
        'bestParStreak': bestParStreak,
        'bounties': bounties,
        'allBounties': allBounties,
        if (bestHand != null) 'bestHand': [bestHand!.points, bestHand!.cat.name],
        'bestTourCleared': bestTourCleared,
        'bestTourTotal': bestTourTotal,
        'toursPlayed': toursPlayed,
        'toursWon': toursWon,
      };

  static Stats fromJson(Map<String, dynamic> j) {
    final modes = (j['modes'] as Map?)?.cast<String, dynamic>() ?? const {};
    final hands = List<int>.filled(HandCat.values.length, 0);
    final saved = (j['hands'] as List?)?.cast<int>() ?? const [];
    for (var i = 0; i < saved.length && i < hands.length; i++) {
      hands[i] = saved[i];
    }
    final bh = j['bestHand'] as List?;
    return Stats(
      modes: {for (final m in StatMode.values) m: ModeStats.fromJson((modes[m.name] as Map?)?.cast<String, dynamic>())},
      hands: hands,
      parStreak: j['parStreak'] as int? ?? 0,
      bestParStreak: j['bestParStreak'] as int? ?? 0,
      bounties: j['bounties'] as int? ?? 0,
      allBounties: j['allBounties'] as int? ?? 0,
      bestHand: bh == null ? null : (points: bh[0] as int, cat: HandCat.values.byName(bh[1] as String)),
      bestTourCleared: j['bestTourCleared'] as int? ?? 0,
      bestTourTotal: j['bestTourTotal'] as int? ?? 0,
      toursPlayed: j['toursPlayed'] as int? ?? 0,
      toursWon: j['toursWon'] as int? ?? 0,
    );
  }
}

/// One day's daily deal as the player played it.
class DailyEntry {
  DailyEntry({required this.best, this.par, this.share, this.late = false, this.plays = 1});

  /// Best score that day.
  int best;

  /// The deal's par (unknown for days saved before the calendar existed).
  int? par;

  /// The first finished run's share grid.
  String? share;

  /// Played only after its date had passed: shows on the calendar but
  /// doesn't count toward the streak.
  bool late;

  int plays;

  bool? get beat => par == null ? null : best >= par!;

  Map<String, dynamic> toJson() => {
        'best': best,
        'par': ?par,
        'share': ?share,
        if (late) 'late': true,
        'plays': plays,
      };

  static DailyEntry fromJson(Map<String, dynamic> j) => DailyEntry(
        best: j['best'] as int,
        par: j['par'] as int?,
        share: j['share'] as String?,
        late: j['late'] as bool? ?? false,
        plays: j['plays'] as int? ?? 1,
      );
}

/// Every daily deal played, by date key (yyyymmdd).
class DailyLog {
  DailyLog([Map<int, DailyEntry>? days]) : days = days ?? {};
  final Map<int, DailyEntry> days;

  DailyEntry? operator [](DateTime d) => days[dateKey(d)];

  /// Record a finished run of [date]'s deal, played on [today].
  void record(DateTime date, DateTime today, {required int score, required int par, required String share}) {
    final k = dateKey(date);
    final late = dateKey(today) > k;
    final e = days[k];
    if (e == null) {
      days[k] = DailyEntry(best: score, par: par, share: share, late: late);
      return;
    }
    e.plays++;
    if (score > e.best) e.best = score;
    e.par ??= par;
    e.share ??= share;
    // A day first played late becomes on time if it is replayed on the day,
    // which can only happen for today.
    if (!late) e.late = false;
  }

  bool _onTime(DateTime d) {
    final e = days[dateKey(d)];
    return e != null && !e.late;
  }

  /// Days in a row with an on-time daily, ending today, or yesterday when
  /// today isn't played yet (the streak is still alive until midnight).
  int currentStreak(DateTime today) {
    var d = DateTime(today.year, today.month, today.day);
    if (!_onTime(d)) d = _prev(d);
    var n = 0;
    while (_onTime(d)) {
      n++;
      d = _prev(d);
    }
    return n;
  }

  /// The longest run of on-time days ever.
  int longestStreak() {
    final keys = [for (final e in days.entries) if (!e.value.late) e.key]..sort();
    var best = 0, run = 0;
    DateTime? last;
    for (final k in keys) {
      final d = DateTime(k ~/ 10000, k ~/ 100 % 100, k % 100);
      run = last != null && dateKey(_prev(d)) == dateKey(last) ? run + 1 : 1;
      if (run > best) best = run;
      last = d;
    }
    return best;
  }

  static DateTime _prev(DateTime d) => DateTime(d.year, d.month, d.day - 1);

  Map<String, dynamic> toJson() => {for (final e in days.entries) '${e.key}': e.value.toJson()};

  static DailyLog fromJson(Map<String, dynamic> j) => DailyLog({
        for (final e in j.entries) int.parse(e.key): DailyEntry.fromJson((e.value as Map).cast<String, dynamic>()),
      });
}
