
import 'package:fifty_two/app/game_screen.dart';
import 'package:fifty_two/app/save.dart';
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/game_state.dart';
import 'package:fifty_two/engine/rng.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/game/fifty_two_game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A deal left mid-way is picked up where it stopped.
void main() {
  const seed = 424242;
  const rule = RuleCard.straightDouble;

  // Two hands of the par bot, as saved moves.
  final ref = GameState(seed: seed, rule: rule);
  final moves = <Move52>[];
  for (var i = 0; i < 2; i++) {
    final m = ref.botMove(Rng(seed + ref.turn));
    if (m.burn != null) {
      ref.burn(m.burn!);
      moves.add(Move52.burn(m.burn!));
    }
    ref.play(m.odds.option.play);
    moves.add(Move52.play(m.odds.option.play));
  }

  test('moves round-trip through JSON', () {
    final back = [for (final m in moves) Move52.fromJson(m.toJson())];
    expect([for (final m in back) m.toJson().toString()], [for (final m in moves) m.toJson().toString()]);
  });

  testWidgets('practice resumes the saved deal', (tester) async {
    Save.reset();
    SharedPreferences.setMockInitialValues({'seen_howto': true});
    await Save.load();
    await Save.instance.saveDealInProgress({
      'mode': 'practice',
      'seed': seed,
      'rule': rule.name,
      'moves': [for (final m in moves) m.toJson()],
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey<GameScreenState>();
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: GameScreen(key: key, mode: GameMode.practice)));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
      }
    });
    final g = key.currentState!.game;
    expect(g.deal.seed, seed);
    expect(g.state.turn, 2);
    expect(g.state.total, ref.total);
    expect(g.state.hand, ref.hand);
    expect(g.moves.length, moves.length);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swipe picks across the hand, a swipe back unpicks them', (tester) async {
    Save.reset();
    SharedPreferences.setMockInitialValues({'seen_howto': true});
    await Save.load();
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey<GameScreenState>();
    Future<void> settle([int n = 12]) => tester.runAsync(() async {
          for (var i = 0; i < n; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            await tester.pump(const Duration(milliseconds: 100));
          }
        });
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: GameScreen(key: key, mode: GameMode.practice, deal: practiceDeal(seed, rule))));
    });
    await settle(25);
    final g = key.currentState!.game;

    // A sideways swipe from the first card to the last picks five.
    final gesture = await tester.startGesture(const Offset(53, 630));
    for (var x = 53.0; x <= 340; x += 12) {
      await gesture.moveTo(Offset(x, 630));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await settle(4);
    expect(g.selected.length, 5);
    expect(g.selected, g.state.hand.take(5).toList());
    expect(g.state.burnsUsed, 0);

    // Swiping back over the picked cards unpicks them all.
    final back = await tester.startGesture(const Offset(53, 610));
    for (var x = 53.0; x <= 340; x += 12) {
      await back.moveTo(Offset(x, 610));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await back.up();
    await settle(4);
    expect(g.selected, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
