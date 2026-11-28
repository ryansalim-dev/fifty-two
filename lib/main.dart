import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'art/card_sheet.dart';
import 'art/palette.dart';
import 'engine/daily.dart';
import 'engine/scoring.dart';
import 'game/fifty_two_game.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (Uri.base.queryParameters['sheet'] == '1') {
    runApp(const Directionality(textDirection: TextDirection.ltr, child: CardSheet()));
    return;
  }
  runApp(const FiftyTwoApp());
}

/// Picks the deal. Web builds accept ?seed=123 (practice) or ?date=2026-11-28.
Deal initialDeal() {
  final q = Uri.base.queryParameters;
  final seed = int.tryParse(q['seed'] ?? '');
  if (seed != null) {
    final rule = q['rule'] == 'pairs' ? RuleCard.pairsZero : RuleCard.flushDouble;
    return practiceDeal(seed, rule);
  }
  final date = DateTime.tryParse(q['date'] ?? '') ?? DateTime.now();
  return dailyDeal(date);
}

class FiftyTwoApp extends StatefulWidget {
  const FiftyTwoApp({super.key});

  @override
  State<FiftyTwoApp> createState() => _FiftyTwoAppState();
}

class _FiftyTwoAppState extends State<FiftyTwoApp> {
  late final FiftyTwoGame game = FiftyTwoGame(deal: initialDeal());

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fifty-Two',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        backgroundColor: Palette.tableBottom,
        body: GameWidget(
          game: game,
          overlayBuilderMap: {'end': (context, FiftyTwoGame g) => EndOverlay(game: g)},
        ),
      ),
    );
  }
}

class EndOverlay extends StatelessWidget {
  const EndOverlay({super.key, required this.game});
  final FiftyTwoGame game;

  @override
  Widget build(BuildContext context) {
    final total = game.state.total, par = game.deal.par;
    final diff = total - par;
    final beat = diff >= 0;
    return ColoredBox(
      color: const Color(0xB3000000),
      child: Center(
        child: Container(
          width: 320,
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
          decoration: BoxDecoration(
            color: const Color(0xFF16262C),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Palette.brass, width: 1.2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(beat ? 'UNDER THE WIRE' : 'DECK SPENT',
                  style: const TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
              const SizedBox(height: 10),
              Text('$total', style: const TextStyle(color: Palette.ink, fontSize: 56, fontWeight: FontWeight.w900, height: 1)),
              const SizedBox(height: 6),
              Text('par $par  ·  ${beat ? '+' : ''}$diff',
                  style: TextStyle(color: beat ? Palette.good : Palette.bad, fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(10)),
                child: Text(game.shareText(),
                    textAlign: TextAlign.center, style: const TextStyle(color: Palette.inkDim, fontSize: 13, height: 1.5)),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: game.shareText()));
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Copied')));
                    },
                    style: OutlinedButton.styleFrom(foregroundColor: Palette.ink, side: const BorderSide(color: Palette.panelLine)),
                    child: const Text('Copy result'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: game.restart,
                    style: FilledButton.styleFrom(backgroundColor: Palette.accent, foregroundColor: const Color(0xFF2A1F12)),
                    child: const Text('Replay deal'),
                  ),
                ),
              ]),
              TextButton(
                onPressed: game.newPractice,
                child: const Text('Practice on a random deal', style: TextStyle(color: Palette.inkDim)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
