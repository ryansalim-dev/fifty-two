import 'package:fifty_two/app/game_screen.dart';
import 'package:fifty_two/app/save.dart';
import 'package:fifty_two/art/palette.dart';
import 'package:fifty_two/engine/daily.dart';
import 'package:fifty_two/engine/scoring.dart';
import 'package:fifty_two/game/fifty_two_game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The hands list behind the score, and the suit colour setting.
void main() {
  test('suit colour sets give each suit a colour, and save', () async {
    for (final s in SuitColors.values) {
      expect(Palette.suitsFor(s).length, 4);
      expect(Palette.suitsOnDarkFor(s).length, 4);
    }
    expect(Palette.suitsFor(SuitColors.bold).toSet().length, 4);
    expect(Palette.suitsFor(SuitColors.lantern).toSet().length, 4);
    expect(Palette.suitsFor(SuitColors.two).toSet().length, 2);

    Save.reset();
    SharedPreferences.setMockInitialValues({});
    await Save.load();
    expect(Save.instance.suitColors, SuitColors.lantern);
    await Save.instance.setSuitColors(SuitColors.bold);
    expect(Save.instance.suitColors, SuitColors.bold);
  });

  testWidgets('tapping the score lists the hands played', (tester) async {
    Save.reset();
    SharedPreferences.setMockInitialValues({'seen_howto': true});
    await Save.load();
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey<GameScreenState>();
    Future<void> settle(int n) => tester.runAsync(() async {
          for (var i = 0; i < n; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            await tester.pump(const Duration(milliseconds: 100));
          }
        });
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
          home: GameScreen(key: key, mode: GameMode.practice, deal: practiceDeal(424242, RuleCard.straightDouble))));
    });
    await settle(15);
    final g = key.currentState!.game;
    g.autoplay(3);
    await settle(4);

    // The score plaque sits at (16, 90) on the 390-wide table.
    await tester.tapAt(const Offset(70, 120));
    await settle(5);
    expect(g.overlays.isActive('hands'), isTrue);
    expect(find.text('HANDS THIS DEAL'), findsOneWidget);
    for (final h in g.state.history) {
      expect(find.text(h.cat.label), findsWidgets);
    }

    await tester.tap(find.text('BACK TO THE TABLE'));
    await settle(4);
    expect(g.overlays.isActive('hands'), isFalse);

    // Once the deal is done, the summary's hand strip opens the list too,
    // and its back button returns to the summary.
    g.autoplay(6);
    g.botPlayAnimated();
    await settle(40);
    expect(g.overlays.isActive('end'), isTrue);
    await tester.tap(find.text('YOUR HANDS'));
    await settle(4);
    expect(g.overlays.isActive('hands'), isTrue);
    await tester.tap(find.text('BACK TO THE SUMMARY'));
    await settle(4);
    expect(g.overlays.isActive('end'), isTrue);
    expect(tester.takeException(), isNull);
  });
}
