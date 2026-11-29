import 'dart:ui';

import 'package:fifty_two/app/save.dart';
import 'package:fifty_two/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every scripted scene builds and runs its animations without throwing.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'seen_howto': true});
    await Save.load();
  });

  for (final scene in ['title', 'howto', 'select', 'burn', 'mid', 'tracker', 'bounty', 'end', 'tour', 'tour_perk', 'burnfx']) {
    testWidgets('scene $scene', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await tester.pumpWidget(FiftyTwoApp(args: {'scene': scene, 'date': '2026-11-30'}));
        for (var i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
      expect(tester.takeException(), isNull);
    });
  }
}
