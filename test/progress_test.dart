import 'package:fifty_two/app/save.dart';
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/perks.dart';
import 'package:fifty_two/engine/progress.dart';
import 'package:fifty_two/engine/rng.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/engine/stats.dart';
import 'package:fifty_two/engine/tour.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('new rule cards and perks', () {
    test('rule points', () {
      expect(points(HandCat.straight, RuleCard.straightDouble), 30);
      expect(points(HandCat.straight, RuleCard.straightDouble, straightEdge: true), 45);
      expect(points(HandCat.trips, RuleCard.tripsDouble), 20);
      expect(points(HandCat.fullHouse, RuleCard.fullHouseDouble), 50);
      expect(points(HandCat.fullHouse, RuleCard.fullHouseDouble, fullBoat: true), 75);
      expect(points(HandCat.pair, RuleCard.slim), 0);
      expect(points(HandCat.twoPair, RuleCard.slim), 0);
      expect(points(HandCat.trips, RuleCard.slim), 10);
      expect(points(HandCat.pair, RuleCard.pairsZero, pocketChange: true), 3);
      expect(points(HandCat.twoPair, null, pocketChange: true), 8);
      // The classic rules are unchanged.
      expect(points(HandCat.straight, RuleCard.flushDouble), 15);
      expect(points(HandCat.flush, RuleCard.flushDouble), 40);
    });

    test('the par bot plays every rule card', () {
      for (final r in RuleCard.values) {
        expect(parFor(11, r), greaterThan(0), reason: r.name);
      }
    });

    test('perks reach the scorer', () {
      final g = GameState(seed: 3, rule: RuleCard.flushDouble, loadout: Loadout({Perk.straightEdge, Perk.fullBoat}));
      expect(g.scorer.pointsOf(HandCat.straight), 30);
      expect(g.scorer.pointsOf(HandCat.fullHouse), 50);
    });

    test('the daily deal only uses the classic rule cards', () {
      for (var d = 1; d <= 6; d++) {
        expect(RuleCard.classic, contains(dailyDeal(DateTime(2026, 11, d)).rule));
      }
    });
  });

  group('tour pools', () {
    test('a tour saved before unlocks deals exactly as before', () {
      final old = Tour.fromJson({'seed': 99, 'deal': 0, 'perks': [], 'scores': [], 'pars': [], 'status': 'playing'});
      expect(old.rules, RuleCard.classic);
      expect(old.pool, Perk.starter);
      for (var i = 0; i < tourLength; i++) {
        // The old formula: RuleCard.values had just the two classic cards.
        expect(old.ruleFor(i), RuleCard.classic[Rng(99 * 17 + i + 5).nextInt(2)]);
      }
    });

    test('offers only come from the pool, and the pool round-trips', () {
      final t = Tour(seed: 5, pool: [Perk.extraPeek, Perk.straightEdge, Perk.pocketChange], rules: RuleCard.values);
      t.finishDeal(10, 1);
      expect(t.offer().every(t.pool.contains), isTrue);
      final back = Tour.fromJson(t.toJson());
      expect(back.pool, t.pool);
      expect(back.rules, RuleCard.values);
      expect(back.offer(), t.offer());
    });
  });

  group('progress', () {
    test('rank thresholds', () {
      expect(levelFor(0), 1);
      expect(levelFor(39), 1);
      expect(levelFor(40), 2);
      expect(levelFor(xpAt(10)), 10);
      expect(levelFor(xpAt(10) - 1), 9);
    });

    test('xp for a deal', () {
      expect(xpForDeal(beatPar: false, bounties: 0), 10);
      expect(xpForDeal(beatPar: true, bounties: 2), 35);
      expect(xpForDeal(beatPar: true, bounties: 1, tour: true, tourCleared: 3), 60);
      expect(xpForDeal(beatPar: true, bounties: 0, tour: true, tourCleared: 8, tourWon: true), 165);
    });

    test('ranking up unlocks rewards in order', () {
      final p = Progress();
      expect(p.rules, RuleCard.starter);
      expect(p.perks, Perk.starter);
      expect(p.owns(TableTheme.teal), isTrue);
      expect(p.owns(TableTheme.claret), isFalse);
      final r = grant(p, xpAt(4), {});
      expect(r.levelBefore, 1);
      expect(r.levelAfter, 4);
      expect([for (final u in r.unlocked) u.title], ['Straight Shooter', 'Oxblood Rays', 'Straight Edge']);
      expect(p.rules, contains(RuleCard.straightDouble));
      expect(p.perks, contains(Perk.straightEdge));
      final m = grant(p, 0, {Milestone.tourWon});
      expect([for (final u in m.unlocked) u.back], [CardBack.goldLeaf]);
    });

    test('every reward item is reachable and listed once', () {
      final items = [for (final r in rewards) r.rule ?? r.perk ?? r.table ?? r.back];
      expect(items.toSet().length, items.length);
      final p = Progress(xp: xpAt(30), feats: Milestone.values.toSet());
      for (final i in [...RuleCard.values, ...Perk.values, ...TableTheme.values, ...CardBack.values]) {
        expect(p.owns(i), isTrue, reason: '$i');
      }
    });
  });

  group('daily log', () {
    DateTime d(int day) => DateTime(2026, 11, day);

    test('streaks count on-time days only', () {
      final log = DailyLog();
      for (final day in [20, 21, 22, 24, 25, 26, 27]) {
        log.record(d(day), d(day), score: 100, par: 90, share: '');
      }
      expect(log.currentStreak(d(27)), 4);
      // Still alive the next day until it is played.
      expect(log.currentStreak(d(28)), 4);
      expect(log.currentStreak(d(29)), 0);
      expect(log.longestStreak(), 4);
      // Catching up on the 23rd late doesn't join the two runs.
      log.record(d(23), d(28), score: 80, par: 90, share: '');
      expect(log[d(23)]!.late, isTrue);
      expect(log.longestStreak(), 4);
    });

    test('streaks cross month ends', () {
      final log = DailyLog();
      for (final day in [DateTime(2026, 10, 30), DateTime(2026, 10, 31), DateTime(2026, 11, 1)]) {
        log.record(day, day, score: 1, par: 1, share: '');
      }
      expect(log.currentStreak(DateTime(2026, 11, 1)), 3);
      expect(log.longestStreak(), 3);
    });

    test('best score and first share are kept', () {
      final log = DailyLog();
      log.record(d(5), d(5), score: 120, par: 150, share: 'first');
      log.record(d(5), d(5), score: 170, par: 150, share: 'second');
      final e = log[d(5)]!;
      expect(e.best, 170);
      expect(e.share, 'first');
      expect(e.plays, 2);
      expect(e.beat, isTrue);
      expect(DailyLog.fromJson(log.toJson())[d(5)]!.best, 170);
    });
  });

  group('stats', () {
    test('par streak, best hand and mode rates', () {
      final s = Stats();
      void deal(int score, int par, {StatMode mode = StatMode.daily}) => s.recordDeal(
            mode: mode,
            score: score,
            par: par,
            handCats: const [HandCat.flush, HandCat.pair],
            handPoints: [score - 2, 2],
            bountiesHit: 3,
            bountyCount: 3,
          );
      deal(150, 140);
      deal(160, 140);
      deal(100, 140, mode: StatMode.tour);
      deal(200, 140);
      expect(s.played, 4);
      expect(s.beaten, 3);
      expect(s.parStreak, 1);
      expect(s.bestParStreak, 2);
      expect(s.bestHand!.points, 198);
      expect(s.modes[StatMode.tour]!.rate, 0);
      expect(s.hands[HandCat.flush.index], 4);
      expect(s.allBounties, 4);
      final back = Stats.fromJson(s.toJson());
      expect(back.bestParStreak, 2);
      expect(back.modes[StatMode.daily]!.best!.score, 200);
    });
  });

  group('save', () {
    setUp(Save.reset);

    test('old daily keys migrate into the log', () async {
      SharedPreferences.setMockInitialValues({
        'daily_best_20261128': 140,
        'daily_share_20261128': 'grid',
        'best_tour_cleared': 3,
        'best_tour_total': 400,
        'tours_played': 2,
      });
      final save = await Save.load();
      expect(save.dailyBest(DateTime(2026, 11, 28)), 140);
      expect(save.dailyFirstShare(DateTime(2026, 11, 28)), 'grid');
      expect(save.bestTourCleared, 3);
      expect(save.toursPlayed, 2);
    });

    test('recording deals earns xp, unlocks and persists', () async {
      SharedPreferences.setMockInitialValues({});
      var save = await Save.load();
      final today = DateTime(2026, 11, 30);
      final r = await save.recordDeal(
        mode: StatMode.daily,
        score: 200,
        par: 150,
        handCats: const [HandCat.flush],
        handPoints: const [200],
        bountiesHit: 3,
        bountyCount: 3,
        date: today,
        share: 'x',
        today: today,
      );
      expect(r.xpGained, 40);
      expect(r.rankedUp, isTrue);
      expect(r.unlocked.single.rule, RuleCard.straightDouble);
      expect(save.newTour(1).rules, contains(RuleCard.straightDouble));
      Save.reset();
      save = await Save.load();
      expect(save.progress.xp, 40);
      expect(save.stats.played, 1);
      expect(save.daily[today]!.best, 200);
    });

    test('a won tour unlocks the gold leaf back once', () async {
      SharedPreferences.setMockInitialValues({});
      final save = await Save.load();
      final t = Tour(seed: 3);
      for (var i = 0; i < tourLength; i++) {
        t.finishDeal(10, 1);
        if (t.status == TourStatus.choosing) t.pick(t.offer().first);
      }
      expect(t.status, TourStatus.won);
      Future<ProgressReport> rec() => save.recordDeal(
            mode: StatMode.tour,
            score: 10,
            par: 1,
            handCats: const [],
            handPoints: const [],
            bountiesHit: 0,
            bountyCount: 3,
            tour: t,
          );
      final r = await rec();
      expect([for (final u in r.unlocked) u.back], containsAll([CardBack.goldLeaf]));
      expect([for (final u in r.unlocked) u.table], contains(TableTheme.ember));
      expect(save.stats.toursWon, 1);
      await rec();
      expect(save.stats.toursWon, 1);
    });
  });
}
