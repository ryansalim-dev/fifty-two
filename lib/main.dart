import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app/collection_screen.dart';
import 'app/game_screen.dart';
import 'app/launch_args.dart';
import 'app/save.dart';
import 'app/stats_screen.dart';
import 'app/title_screen.dart';
import 'art/card_sheet.dart';
import 'art/themes.dart';
import 'engine/cards.dart';
import 'engine/daily.dart';
import 'engine/perks.dart';
import 'engine/progress.dart';
import 'engine/scoring.dart';
import 'engine/tour.dart';
import 'engine/tutorial.dart';
import 'game/fifty_two_game.dart';
import 'art/palette.dart';
import 'game/haptics.dart';
import 'game/sound.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final args = launchArgs();
  if (args['sheet'] == '1') {
    runApp(const Directionality(textDirection: TextDirection.ltr, child: CardSheet()));
    return;
  }
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Save.load();
  Haptics.enabled = Save.instance.haptics;
  FiftyTwoGame.fast = Save.instance.fastAnimations;
  Looks.table = Save.instance.progress.table;
  Looks.back = Save.instance.progress.back;
  Palette.suitColors = Save.instance.suitColors;
  runApp(FiftyTwoApp(args: args));
  // Audio loads after the first frame so it never holds up launch.
  Sound.init(effects: Save.instance.sound, music: Save.instance.music, startMusic: args['scene'] == null);
}

class FiftyTwoApp extends StatelessWidget {
  const FiftyTwoApp({super.key, this.args = const {}});
  final Map<String, String> args;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fifty-Two',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, scaffoldBackgroundColor: Looks.tableLook.deep),
      // The layouts are tuned for type sizes up to a little past the default;
      // larger Dynamic Type sizes are capped there so nothing clips.
      builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.25, child: child!),
      home: _home(),
    );
  }

  DateTime? get _date => DateTime.tryParse(args['date'] ?? '');

  /// The first screen. Plain launches get the title screen; launch options
  /// can jump straight to a deal (?seed=123&rule=pairs, ?date=2026-11-29) or
  /// to a scripted scene for screenshots (?scene=...).
  Widget _home() {
    final seed = int.tryParse(args['seed'] ?? '');
    if (seed != null) {
      final rule = args['rule'] == 'pairs'
          ? RuleCard.pairsZero
          : RuleCard.values.asNameMap()[args['rule']] ?? RuleCard.flushDouble;
      return GameScreen(mode: GameMode.practice, deal: practiceDeal(seed, rule));
    }
    final scene = args['scene'];
    if (scene != null) return sceneFor(scene, _date ?? DateTime(2026, 11, 30));
    if (_date != null) return GameScreen(mode: GameMode.daily, deal: dailyDeal(_date!), date: _date);
    return TitleScreen(showWelcome: !Save.instance.seenHowTo && !Save.instance.seenTutorial);
  }
}

/// Waits for demo stats to be written, then shows [child].
class _Seeded extends StatelessWidget {
  const _Seeded(this.date, this.child);
  final DateTime date;
  final Widget Function() child;

  static Future<void>? _seeding;

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _seeding ??= Save.instance.seedDemo(date),
        builder: (context, snap) => snap.connectionState == ConnectionState.done ? child() : const SizedBox(),
      );
}

/// Scripted states for the README screenshots.
Widget sceneFor(String scene, DateTime date) {
  void after(double s, void Function() f) => Future<void>.delayed(Duration(milliseconds: (s * 1000).round()), f);
  // rule_<name>: a practice deal under that rule card, a few hands in, with
  // the best play picked (Kindling burns first).
  final ruleScene = scene.startsWith('rule_') ? RuleCard.values.asNameMap()[scene.substring(5)] : null;
  if (ruleScene != null) {
    return GameScreen(
      mode: GameMode.practice,
      deal: practiceDeal(424242, ruleScene),
      onReady: (g, s) {
        after(1.0, () => g.autoplay(3));
        if (ruleScene == RuleCard.kindling) after(1.5, () => g.burnCard(g.state.hand[2]));
        after(2.2, () => g.selectCards(g.bestPlay));
      },
    );
  }
  switch (scene) {
    case 'title':
      return TitleScreen(today: date);
    case 'title_demo':
      return _Seeded(date, () => TitleScreen(today: date));
    case 'stats':
      return _Seeded(date, () => StatsScreen(today: date));
    case 'stats_day':
      return _Seeded(date, () => StatsScreen(today: date, picked: DateTime(date.year, date.month, date.day - 2), scroll: 380));
    case 'stats_more':
      return _Seeded(date, () => StatsScreen(today: date, scroll: 1100));
    case 'collection':
      return _Seeded(date, () => const CollectionScreen());
    case 'collection_rules':
      return _Seeded(date, () => const CollectionScreen(scroll: 900));
    case 'themed':
      // A deal on an unlocked table and back, a few hands in.
      Looks.table = TableTheme.midnight;
      Looks.back = CardBack.goldLeaf;
      return GameScreen(
        mode: GameMode.practice,
        deal: practiceDeal(424242, RuleCard.straightDouble),
        onReady: (g, s) => after(1.0, () => g.autoplay(3)),
      );
    case 'unlock':
      // The last hand of a deal that ranks up and unlocks a perk.
      return GameScreen(
        mode: GameMode.practice,
        deal: practiceDeal(777001, RuleCard.tripsDouble),
        onReady: (g, s) {
          Save.instance.progress.xp = xpAt(4) - 12;
          after(1.0, () {
            g.autoplay(9);
            g.botPlayAnimated();
          });
        },
      );
    case 'tour_perk_new':
      // A perk offer of two unlockable perks.
      final t = Tour(seed: 4242, pool: [Perk.straightEdge, Perk.fullBoat, Perk.pocketChange]);
      t.finishDeal(999, 1);
      return GameScreen(mode: GameMode.tour, tour: t);
    case 'tour_full':
      // The last deal of a tour with every perk unlocked and seven picked.
      final t = Tour(seed: 4242, rules: RuleCard.values, pool: Perk.values);
      for (var i = 0; i < 7; i++) {
        t.finishDeal(999, 1);
        t.pick(t.offer().first);
      }
      return GameScreen(mode: GameMode.tour, tour: t, onReady: (g, s) => after(1.2, () => g.autoplay(2)));
    case 'dead':
    case 'dead4':
      // A bounty that can no longer be made, mid deal (dead4: four bounties).
      final t = Tour(seed: 4242, rules: RuleCard.values, pool: Perk.values);
      for (var i = 0; i < 7; i++) {
        t.finishDeal(999, 1);
        t.pick(t.offer().first);
      }
      void toDead(FiftyTwoGame g) {
        bool dead() => [for (var i = 0; i < g.state.bounties.length; i++) g.state.bountyOpen(i) && !g.state.bountyLive(i)].any((d) => d);
        for (var i = 0; i < 8 && !dead(); i++) {
          g.autoplay(1);
        }
      }
      return scene == 'dead'
          ? GameScreen(
              mode: GameMode.practice,
              deal: practiceDeal(8, RuleCard.straightDouble),
              onReady: (g, s) => after(1.2, () => toDead(g)))
          : GameScreen(mode: GameMode.tour, tour: t, onReady: (g, s) => after(1.2, () => toDead(g)));
    case 'howto':
      return TitleScreen(today: date, showHowTo: true);
    case 'howto_rules':
      return TitleScreen(today: date, showHowTo: true, howToPage: 4);
    case 'welcome':
      return TitleScreen(today: date, showWelcome: true);
    case 'tut_hand':
    case 'tut_pick':
    case 'tut_play':
    case 'tut_peek':
    case 'tut_bounty':
    case 'tut_burn':
    case 'tut_pick2':
    case 'tut_wrap':
      // The guided first deal, stepped through to the named lesson.
      const steps = ['tut_hand', 'tut_pick', 'tut_play', 'tut_peek', 'tut_bounty', 'tut_burn', 'tut_pick2', 'tut_wrap'];
      final upTo = steps.indexOf(scene);
      return GameScreen(
        mode: GameMode.tutorial,
        deal: tutorialDeal(),
        onReady: (g, s) {
          final plan = g.tutorialPlan!;
          final script = <void Function()>[
            () => g.coach.tapContinue(), // -> pick
            () => g.selectCards(plan.firstPlay), // -> play
            g.playSelected, // -> peek
            () => g.coach.tapContinue(), // -> bounty
            () => g.coach.tapContinue(), // -> burn
            () => g.burnCard(plan.burn), // -> pick2
            () {
              g.selectCards(plan.bountyPlay);
              g.playSelected();
            }, // -> wrap
          ];
          // Wait after each action for its animation and the next lesson.
          const gaps = [0.9, 1.0, 1.8, 0.9, 0.9, 1.4, 0];
          var t = 1.6;
          for (var i = 0; i < upTo; i++) {
            after(t, script[i]);
            t += gaps[i];
          }
        },
      );
    case 'tour_perk':
    case 'tour':
      final t = Tour(seed: 4242);
      t.finishDeal(999, 1);
      if (scene == 'tour') {
        t.pick(t.offer().contains(Perk.extraPeek) ? Perk.extraPeek : t.offer().first);
        t.finishDeal(999, 1);
        t.pick(t.offer().contains(Perk.fourthBounty) ? Perk.fourthBounty : t.offer().first);
      }
      return GameScreen(
        mode: GameMode.tour,
        tour: t,
        onReady: (g, s) {
          if (scene == 'tour') after(1.2, () => g.autoplay(2));
        },
      );
    default:
      final deal = dailyDeal(date);
      if (scene.startsWith('suits_')) {
        Palette.suitColors = scene == 'suits_two' ? SuitColors.two : SuitColors.bold;
      }
      return GameScreen(
        mode: GameMode.daily,
        deal: deal,
        date: date,
        onReady: (g, s) {
          switch (scene) {
            case 'menu':
              after(1.2, s.showMenu);
            case 'select':
              after(1.2, () => g.selectCards(g.bestPlay));
            case 'partial':
              // A part pick holding a pair: the live preview and CLEAR chip.
              after(1.2, () {
                final h = g.state.hand;
                final pair = [
                  for (final a in h)
                    for (final b in h)
                      if (a < b && rankOf(a) == rankOf(b)) [a, b]
                ];
                final pick = pair.isEmpty ? h.take(2).toList() : pair.first;
                g.selectCards([...pick, h.firstWhere((c) => !pick.contains(c))]);
              });
            case 'burn':
              after(1.0, () => g.autoplay(1));
              after(1.6, () => g.selectCards([g.state.hand[2]]));
            case 'burnfx':
              after(1.0, () => g.autoplay(1));
              after(1.6, () => g.burnCard(g.state.hand[2]));
              after(1.95, g.pauseEngine);
            case 'mid':
              after(1.0, () => g.autoplay(5));
              after(1.6, () => g.selectCards(g.bestPlay));
            case 'hands':
              // The hands list behind the score, five hands in.
              after(1.0, () => g.autoplay(5));
              after(1.6, s.showHands);
            case 'suits_bold' || 'suits_two':
              after(1.0, () => g.autoplay(5));
              after(1.6, () => g.selectCards(g.bestPlay));
            case 'tracker':
              after(1.0, () {
                g.autoplay(6);
                g.showTracker = true;
              });
            case 'bounty':
              // Play up to the hand before the bot's first bounty, then play it live.
              after(0.8, () {
                for (var i = 0; i < 9; i++) {
                  final m = g.botMove!;
                  if (m.odds.option.hitMask != 0) break;
                  g.autoplay(1);
                }
              });
              after(2.0, g.botPlayAnimated);
              // Freeze on the payout burst for the screenshot.
              after(2.95, g.pauseEngine);
            case 'end' || 'end_hands':
              after(1.0, () {
                g.autoplay(9);
                g.botPlayAnimated();
              });
              if (scene == 'end_hands') after(5.0, s.showHands);
          }
        },
      );
  }
}
