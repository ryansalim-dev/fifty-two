import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../art/palette.dart';
import '../engine/daily.dart';
import '../engine/progress.dart';
import '../engine/scoring.dart';
import '../engine/stats.dart';
import '../engine/tour.dart';

/// Local save: tour in progress, progress and unlocks, stats, the daily
/// log and settings. Small enough for shared_preferences.
class Save {
  Save._(this._p) {
    progress = _read('progress', Progress.fromJson) ?? Progress();
    stats = _read('stats', Stats.fromJson) ?? _migrateStats();
    daily = _read('daily_log', DailyLog.fromJson) ?? _migrateDaily();
  }
  final SharedPreferences _p;

  static Save? _instance;
  static Save get instance => _instance!;
  static bool get ready => _instance != null;

  static Future<Save> load() async => _instance ??= Save._(await SharedPreferences.getInstance());

  /// Drop the loaded save (tests swap in fresh mock prefs).
  static void reset() => _instance = null;

  late final Progress progress;
  late final Stats stats;
  late final DailyLog daily;

  T? _read<T>(String key, T Function(Map<String, dynamic>) f) {
    final s = _p.getString(key);
    if (s == null) return null;
    try {
      return f(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, Object json) => _p.setString(key, jsonEncode(json));
  Future<void> _flush() async {
    await _write('progress', progress.toJson());
    await _write('stats', stats.toJson());
    await _write('daily_log', daily.toJson());
  }

  // Saves from before stats existed kept a few loose keys.
  Stats _migrateStats() => Stats(
        bestTourCleared: _p.getInt('best_tour_cleared') ?? 0,
        bestTourTotal: _p.getInt('best_tour_total') ?? 0,
        toursPlayed: _p.getInt('tours_played') ?? 0,
      );

  DailyLog _migrateDaily() {
    final log = DailyLog();
    for (final k in _p.getKeys()) {
      if (!k.startsWith('daily_best_')) continue;
      final key = int.tryParse(k.substring(11));
      final best = _p.getInt(k);
      if (key == null || best == null) continue;
      log.days[key] = DailyEntry(best: best, share: _p.getString('daily_share_$key'));
    }
    return log;
  }

  // ---------------------------------------------------------------- tour

  Tour? get tour {
    final s = _p.getString('tour');
    if (s == null) return null;
    try {
      return Tour.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTour(Tour? t) async {
    if (t == null) {
      await _p.remove('tour');
      return;
    }
    await _p.setString('tour', jsonEncode(t.toJson()));
  }

  /// A new tour dealing from everything unlocked so far.
  Tour newTour(int seed) => Tour(seed: seed, rules: progress.rules, pool: progress.perks);

  int get bestTourCleared => stats.bestTourCleared;
  int get bestTourTotal => stats.bestTourTotal;
  int get toursPlayed => stats.toursPlayed;

  // ---------------------------------------------------------------- deals

  /// Record a finished deal in the stats, the daily log and progress, and
  /// report the XP and unlocks it earned. [date] is the daily deal's date.
  Future<ProgressReport> recordDeal({
    required StatMode? mode,
    required int score,
    required int par,
    required List<HandCat> handCats,
    required List<int> handPoints,
    required int bountiesHit,
    required int bountyCount,
    DateTime? date,
    String? share,
    Tour? tour,
    DateTime? today,
  }) async {
    final now = today ?? DateTime.now();
    final beat = score >= par;
    final feats = <Milestone>{};
    if (mode != null) {
      stats.recordDeal(
        mode: mode,
        score: score,
        par: par,
        handCats: handCats,
        handPoints: handPoints,
        bountiesHit: bountiesHit,
        bountyCount: bountyCount,
      );
    }
    if (mode == StatMode.daily && date != null) {
      daily.record(date, now, score: score, par: par, share: share ?? '');
      if (daily.currentStreak(now) >= 7) feats.add(Milestone.streakSeven);
    }
    var tourWon = false;
    if (tour != null) {
      if (tour.cleared >= 5) feats.add(Milestone.tourFive);
      tourWon = tour.status == TourStatus.won;
      if (tourWon) feats.add(Milestone.tourWon);
      if (tour.isOver && !(_p.getBool('tour_recorded_${tour.seed}') ?? false)) {
        await _p.setBool('tour_recorded_${tour.seed}', true);
        stats.recordTour(cleared: tour.cleared, total: tour.total, won: tourWon);
      }
    }
    final xp = xpForDeal(
      beatPar: beat,
      bounties: bountiesHit,
      tour: tour != null,
      tourCleared: tour?.cleared ?? 0,
      tourWon: tourWon,
      tutorial: mode == null,
    );
    final report = grant(progress, xp, feats..removeAll(progress.feats));
    await _flush();
    return report;
  }

  // ---------------------------------------------------------------- daily

  int? dailyBest(DateTime d) => daily[d]?.best;

  /// The first finished run of the day: what the share grid reports.
  String? dailyFirstShare(DateTime d) => daily[d]?.share;

  int get dailyStreak => daily.currentStreak(DateTime.now());

  // ---------------------------------------------------------------- practice

  int get practiceBestDiff => _p.getInt('practice_best_diff') ?? -999;
  Future<void> recordPractice(int diff) async {
    if (diff > practiceBestDiff) await _p.setInt('practice_best_diff', diff);
  }

  // ---------------------------------------------------------------- looks

  Future<void> equip(Object item) async {
    if (!progress.owns(item)) return;
    if (item is TableTheme) progress.table = item;
    if (item is CardBack) progress.back = item;
    await _write('progress', progress.toJson());
  }

  // ---------------------------------------------------------------- settings

  bool get seenHowTo => _p.getBool('seen_howto') ?? false;
  Future<void> markSeenHowTo() => _p.setBool('seen_howto', true);

  bool get haptics => _p.getBool('haptics') ?? true;
  Future<void> setHaptics(bool on) => _p.setBool('haptics', on);

  bool get sound => _p.getBool('sound') ?? true;
  Future<void> setSound(bool on) => _p.setBool('sound', on);

  bool get music => _p.getBool('music') ?? true;
  Future<void> setMusic(bool on) => _p.setBool('music', on);

  bool get fastAnimations => _p.getBool('fast_anims') ?? false;
  Future<void> setFastAnimations(bool on) => _p.setBool('fast_anims', on);

  SuitColors get suitColors => SuitColors.values.asNameMap()[_p.getString('suit_colors')] ?? SuitColors.lantern;
  Future<void> setSuitColors(SuitColors s) => _p.setString('suit_colors', s.name);

  // ------------------------------------------------------- deal in progress

  /// The deal being played when the app last closed: mode, seed, rule and
  /// its moves so far ({'b': card} burns and {'p': [cards]} plays).
  Map<String, dynamic>? get dealInProgress {
    final s = _p.getString('in_progress');
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDealInProgress(Map<String, dynamic>? d) =>
      d == null ? _p.remove('in_progress') : _p.setString('in_progress', jsonEncode(d));

  /// The guided first deal: offered on first launch until played or skipped.
  bool get seenTutorial => _p.getBool('seen_tutorial') ?? false;
  Future<void> markSeenTutorial() => _p.setBool('seen_tutorial', true);

  // ---------------------------------------------------------------- demo

  /// Fill the save with two months of plausible play, for the stats and
  /// collection screenshots. Only scripted scenes call this.
  Future<void> seedDemo(DateTime today) async {
    progress
      ..xp = xpAt(7) + 70
      ..feats.addAll({Milestone.tourFive, Milestone.streakSeven})
      ..table = TableTheme.teal
      ..back = CardBack.oxblood;
    final s = stats;
    s.modes[StatMode.daily]!
      ..played = 41
      ..beaten = 27
      ..best = (score: 248, par: 171);
    s.modes[StatMode.tour]!
      ..played = 23
      ..beaten = 16
      ..best = (score: 226, par: 158);
    s.modes[StatMode.practice]!
      ..played = 12
      ..beaten = 6
      ..best = (score: 204, par: 150);
    s
      ..parStreak = 4
      ..bestParStreak = 9
      ..bounties = 131
      ..allBounties = 14
      ..bestHand = (points: 130, cat: HandCat.straightFlush)
      ..bestTourCleared = 6
      ..bestTourTotal = 1194
      ..toursPlayed = 5;
    const counts = [61, 212, 148, 109, 52, 71, 39, 6, 1, 0];
    for (var i = 0; i < counts.length; i++) {
      s.hands[i] = counts[i];
    }
    // Most days played, a few missed, one caught up late.
    final skip = {9, 10, 17, 25, 33, 34, 40, 48, 52};
    for (var i = 0; i < 58; i++) {
      final d = DateTime(today.year, today.month, today.day - i);
      if (skip.contains(i)) continue;
      final par = 140 + (i * 37) % 70;
      final score = par + ((i * 53) % 90) - 38;
      daily.days[dateKey(d)] = DailyEntry(best: score, par: par, share: '', late: i == 19);
    }
    daily.days.remove(dateKey(today));
    await _flush();
  }
}
