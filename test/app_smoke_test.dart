import 'dart:ui';

import 'package:fifty_two/app/save.dart';
import 'package:fifty_two/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every scripted scene builds and runs its animations without throwing.
void main() {
  setUp(() async {
    Save.reset();
    SharedPreferences.setMockInitialValues({'seen_howto': true});
    await Save.load();
  });

  for (final scene in [
    'title', 'howto', 'welcome', 'menu', 'select', 'partial', 'burn', 'mid', 'tracker', 'bounty', 'end', 'tour', 'tour_perk', 'burnfx', //
    'title_demo', 'stats', 'stats_day', 'collection', 'themed', 'unlock', 'tour_full', 'tour_perk_new', 'stats_more', 'collection_rules', //
    'tut_hand', 'tut_pick', 'tut_play', 'tut_peek', 'tut_bounty', 'tut_burn', 'tut_pick2', 'tut_wrap',
  ]) {
    testWidgets('scene $scene', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await tester.pumpWidget(FiftyTwoApp(args: {'scene': scene, 'date': '2026-11-30'}));
        for (var i = 0; i < (scene.startsWith('tut') ? 120 : 40); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
      expect(tester.takeException(), isNull);
    });
  }
}
