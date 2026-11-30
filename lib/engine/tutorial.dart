import 'cards.dart';
import 'daily.dart';
import 'game_state.dart';
import 'planner.dart';
import 'scoring.dart';

/// The guided first deal. Seed 1296 (found with `tool/tutorial_seed.dart`)
/// opens with a clean three of a kind, and on the second hand burning one card
/// pulls in the card that makes a bounty-paying flush. The lessons follow the
/// cards, so the plan is worked out from the deal itself.
const int tutorialSeed = 1296;
const RuleCard tutorialRule = RuleCard.flushDouble;

Deal tutorialDeal() =>
    Deal(seed: tutorialSeed, rule: tutorialRule, parHands: parRun(tutorialSeed, tutorialRule), label: 'First deal');

/// What the guided hands are: the first play, then the burn and the bounty
/// play of the second hand.
class TutorialPlan {
  const TutorialPlan({
    required this.firstPlay,
    required this.firstCat,
    required this.burn,
    required this.takes,
    required this.bountyPlay,
    required this.bountyCat,
    required this.bounties,
  });

  final List<CardId> firstPlay;
  final HandCat firstCat;

  /// The card to burn on hand 2, and the peek card that replaces it.
  final CardId burn;
  final CardId takes;
  final List<CardId> bountyPlay;
  final HandCat bountyCat;

  /// Indexes of the bounties the second play pays.
  final List<int> bounties;

  /// Works the plan out on a fresh state for [seed], or null if the deal
  /// doesn't fit the lessons (no bounty that only a burn reaches).
  static TutorialPlan? forSeed(int seed, RuleCard rule) {
    final g = GameState(seed: seed, rule: rule);
    final o0 = g.odds()..sort((a, b) => b.total.compareTo(a.total));
    final p0 = o0.first.option;
    if (p0.hitMask != 0 || p0.now <= 0) return null;
    g.play(p0.play);
    if (optionsFor(g.hand, g.scorer, g.openMask).any((o) => o.hitMask != 0)) return null;
    final top = g.peek.first;
    for (final b in g.hand) {
      final h = [...g.hand]..[g.hand.indexOf(b)] = top;
      final hits = optionsFor(h, g.scorer, g.openMask).where((o) => o.hitMask != 0).toList();
      if (hits.isEmpty) continue;
      hits.sort((x, y) => y.now.compareTo(x.now));
      final p1 = hits.first;
      return TutorialPlan(
        firstPlay: p0.play,
        firstCat: p0.cat,
        burn: b,
        takes: top,
        bountyPlay: p1.play,
        bountyCat: p1.cat,
        bounties: [for (var i = 0; i < g.bounties.length; i++) if (p1.hitMask & (1 << i) != 0) i],
      );
    }
    return null;
  }
}
