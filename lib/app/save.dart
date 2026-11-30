import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../engine/daily.dart';
import '../engine/tour.dart';

/// Local save: tour in progress, best scores, settings. Small enough for
/// shared_preferences.
class Save {
  Save._(this._p);
  final SharedPreferences _p;

  static Save? _instance;
  static Save get instance => _instance!;
  static bool get ready => _instance != null;

  static Future<Save> load() async => _instance ??= Save._(await SharedPreferences.getInstance());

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
    if (t.isOver) await recordTour(t);
  }

  int get bestTourCleared => _p.getInt('best_tour_cleared') ?? 0;
  int get bestTourTotal => _p.getInt('best_tour_total') ?? 0;
  int get toursPlayed => _p.getInt('tours_played') ?? 0;

  Future<void> recordTour(Tour t) async {
    final key = 'tour_recorded_${t.seed}';
    if (_p.getBool(key) ?? false) return;
    await _p.setBool(key, true);
    await _p.setInt('tours_played', toursPlayed + 1);
    if (t.cleared > bestTourCleared || (t.cleared == bestTourCleared && t.total > bestTourTotal)) {
      await _p.setInt('best_tour_cleared', t.cleared);
      await _p.setInt('best_tour_total', t.total);
    }
  }

  // ---------------------------------------------------------------- daily

  int? dailyBest(DateTime d) => _p.getInt('daily_best_${dateKey(d)}');

  /// The first finished run of the day: what the share grid reports.
  String? dailyFirstShare(DateTime d) => _p.getString('daily_share_${dateKey(d)}');

  Future<void> recordDaily(DateTime d, int score, String share) async {
    final k = dateKey(d);
    final best = dailyBest(d);
    if (best == null || score > best) await _p.setInt('daily_best_$k', score);
    if (dailyFirstShare(d) == null) await _p.setString('daily_share_$k', share);
    // Streak of days with a finished daily.
    final last = _p.getInt('daily_last') ?? 0;
    if (last != k) {
      final yesterday = dateKey(d.subtract(const Duration(days: 1)));
      await _p.setInt('daily_streak', last == yesterday ? dailyStreak + 1 : 1);
      await _p.setInt('daily_last', k);
    }
  }

  int get dailyStreak => _p.getInt('daily_streak') ?? 0;

  // ---------------------------------------------------------------- practice

  int get practiceBestDiff => _p.getInt('practice_best_diff') ?? -999;
  Future<void> recordPractice(int diff) async {
    if (diff > practiceBestDiff) await _p.setInt('practice_best_diff', diff);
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

  /// The guided first deal: offered on first launch until played or skipped.
  bool get seenTutorial => _p.getBool('seen_tutorial') ?? false;
  Future<void> markSeenTutorial() => _p.setBool('seen_tutorial', true);
}
