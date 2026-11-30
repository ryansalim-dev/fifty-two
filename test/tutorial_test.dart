import 'package:fifty_two/engine/cards.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/engine/tutorial.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the guided deal teaches a burn that reaches a bounty', () {
    final plan = TutorialPlan.forSeed(tutorialSeed, tutorialRule)!;
    final g = GameState(seed: tutorialSeed, rule: tutorialRule);
    final first = g.play(plan.firstPlay);
    expect(first.hits, isEmpty);
    expect(first.base, greaterThan(0));
    // Hand 2: the burn card is held, the card it brings in is on top of the peek.
    expect(g.hand, contains(plan.burn));
    expect(g.peek.first, plan.takes);
    g.burn(plan.burn);
    final second = g.play(plan.bountyPlay);
    expect(second.hits, isNotEmpty);
    expect(second.cat, anyOf(HandCat.flush, HandCat.straight));
    expect(plan.bountyPlay, contains(plan.takes));
    // Sanity on the cards the lessons name.
    expect(cardLabel(plan.takes), isNotEmpty);
  });

  test('the guided deal has a par', () {
    expect(tutorialDeal().par, greaterThan(100));
  });
}
