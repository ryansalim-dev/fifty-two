import 'package:material_ui/material_ui.dart';

import '../art/card_art.dart';
import '../art/palette.dart';
import '../art/rule_art.dart';
import '../art/table.dart';
import '../engine/cards.dart';
import '../engine/scoring.dart';
import 'widgets.dart';

class _Page {
  const _Page(this.title, this.body, this.art);
  final String title;
  final String body;
  final void Function(Canvas c, Size s) art;
}

void _cards(Canvas c, Size s, List<int> cards, {double w = 54, double gap = 8, double y = 0, Set<int> lift = const {}, bool fan = false}) {
  final total = cards.length * w + (cards.length - 1) * gap;
  var x = (s.width - total) / 2;
  for (var i = 0; i < cards.length; i++) {
    final hgt = w * CardArt.aspect;
    final dy = lift.contains(i) ? -14.0 : 0.0;
    final r = Rect.fromLTWH(x, y + dy + (fan ? ((i - (cards.length - 1) / 2).abs() * 4) : 0), w, hgt);
    c.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 3)), Radius.circular(w * 0.09)), Paint()..color = const Color(0x55000000));
    CardArt.draw(c, r, card: cards[i]);
    if (lift.contains(i)) {
      c.drawRRect(
          RRect.fromRectAndRadius(r.inflate(1.5), Radius.circular(w * 0.1)),
          Paint()
            ..color = Palette.brass
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
    x += w + gap;
  }
}

final _pages = <_Page>[
  _Page(
    'One deck. No reshuffle.',
    'You hold 7 cards. Play 5 as a poker hand, keep 2, draw back to 7. Ten hands use the whole deck, so every card you spend is gone for good.',
    (c, s) => _cards(c, s, [cardOf(14, 0), cardOf(13, 1), cardOf(12, 2), cardOf(11, 3), cardOf(10, 0), cardOf(4, 1), cardOf(4, 2)],
        w: 38, gap: 4, y: 30, lift: {0, 1, 2, 3, 4}, fan: true),
  ),
  _Page(
    'Read the peek',
    'The next 3 cards in the deck are face up, and they are exactly what you draw next. Tap the odds panel for the deck tracker: every card still to come.',
    (c, s) {
      _cards(c, s, [cardOf(7, 1), cardOf(8, 1), cardOf(9, 1)], w: 50, y: 18);
      CardArt.draw(c, Rect.fromLTWH(s.width - 70, 18, 50, 70), faceUp: false);
    },
  ),
  _Page(
    'Burn a card',
    'Once per hand, drag a card onto the peek (or pick 1 and tap BURN). The top peek card takes its place. You get 3 burns: the first two are free, a third leaves your last hand with only 4 cards, and 4 cards can\'t make a straight or flush.',
    (c, s) {
      _cards(c, s, [cardOf(2, 3), cardOf(13, 2)], w: 54, gap: 60, y: 16);
      final mid = Offset(s.width / 2, 54);
      final arrow = Paint()
        ..color = Palette.ember
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      c.drawLine(mid - const Offset(18, 0), mid + const Offset(18, 0), arrow);
      c.drawLine(mid + const Offset(18, 0), mid + const Offset(10, -7), arrow);
      c.drawLine(mid + const Offset(18, 0), mid + const Offset(10, 7), arrow);
      for (var i = 0; i < 3; i++) {
        Icons52.flame(c, Offset(s.width / 2 - 24 + i * 24.0, 120), 22, lit: true, flicker: i.toDouble());
      }
    },
  ),
  _Page(
    'Chase the bounties',
    'Each deal shows 3 bounties, like "Flush in hearts +25". Each pays once, on top of the hand. Once the cards a bounty needs are gone, it greys out.',
    (c, s) {
      for (var i = 0; i < 3; i++) {
        final r = Rect.fromLTWH(s.width / 2 - 150 + i * 102, 30, 96, 56);
        final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
        c.drawRRect(rr, Paint()..color = i == 2 ? const Color(0xCC111A1C) : const Color(0xE6182A22));
        c.drawRRect(
            rr,
            Paint()
              ..color = (i == 2 ? Palette.bountyDead : Palette.bounty)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2);
        Icons52.target(c, r.topLeft + const Offset(16, 18), 8, i == 2 ? Palette.bountyDead : Palette.bounty);
      }
    },
  ),
  _Page(
    'Read the rule card',
    'Every deal has one rule card. Some boost a hand, like Flush Fever. Others change how you play: Climber doubles a hand that beats your last one, Face Value pays for each J, Q and K you play, Open Book shows 5 cards but allows 1 burn, Kindling pays for burns.',
    (c, s) {
      const shown = [RuleCard.flushDouble, RuleCard.climber, RuleCard.faceValue, RuleCard.openBook];
      for (var i = 0; i < shown.length; i++) {
        final r = Rect.fromLTWH(s.width / 2 - 149 + i * 76, 22, 70, 100);
        final rr = RRect.fromRectAndRadius(r, const Radius.circular(9));
        c.drawRRect(rr, Paint()..color = const Color(0xFF2C2010));
        c.drawRRect(
            rr.deflate(3),
            Paint()
              ..color = Palette.brass
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1);
        RuleArt.icon(c, shown[i], r.center - const Offset(0, 6), s: 0.85);
      }
    },
  ),
  _Page(
    'Beat par',
    'Par is what our bot scores on this exact deal. The daily deal is the same for everyone today: beat par and share your grid.',
    (c, s) => Emblem.draw(c, Offset(s.width / 2, 70), 44),
  ),
  _Page(
    'Go on tour',
    'A tour is 8 deals in a row with par rising each deal. Beat par to go on, and pick 1 of 2 perks that last the rest of the tour. Miss par and the tour ends. Every deal earns XP: rank up to unlock rule cards, perks, tables and card backs.',
    (c, s) {
      for (var i = 0; i < 8; i++) {
        final x = s.width / 2 - 112 + i * 32.0;
        c.drawCircle(Offset(x, 70), 11, Paint()..color = i < 3 ? Palette.brass : const Color(0x33FFFFFF));
        if (i < 7) {
          c.drawLine(Offset(x + 11, 70), Offset(x + 21, 70), Paint()..color = const Color(0x55FFFFFF)..strokeWidth = 2);
        }
      }
    },
  ),
];

/// Seven illustrated pages of rules. Used from the title screen and in game.
class HowToPlay extends StatefulWidget {
  const HowToPlay({super.key, required this.onDone, this.onTutorial, this.initialPage = 0});
  final VoidCallback onDone;

  /// The page to open on (screenshot scenes).
  final int initialPage;

  /// Offers the guided first deal on the last page (from the title screen).
  final VoidCallback? onTutorial;

  @override
  State<HowToPlay> createState() => _HowToPlayState();
}

class _HowToPlayState extends State<HowToPlay> {
  late final _ctrl = PageController(initialPage: widget.initialPage);
  late int _page = widget.initialPage;

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return ColoredBox(
      color: const Color(0xC0000000),
      child: SafeArea(
        child: Center(
          child: GlassPanel(
            width: 350,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('HOW TO PLAY',
                  style: TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
              const SizedBox(height: 10),
              SizedBox(
                height: 372,
                child: PageView.builder(
                  controller: _ctrl,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) {
                    final p = _pages[i];
                    return SingleChildScrollView(child: Column(children: [
                      SizedBox(height: 140, width: double.infinity, child: CustomPaint(painter: _ArtPainter(p.art))),
                      const SizedBox(height: 8),
                      Text(p.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Palette.ink, fontSize: 22, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 10),
                      Text(p.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Palette.inkDim, fontSize: 14.5, height: 1.4)),
                    ]));
                  },
                ),
              ),
              const SizedBox(height: 10),
              Wrap(alignment: WrapAlignment.center, children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                        color: i == _page ? Palette.brass : Palette.inkFaint, borderRadius: BorderRadius.circular(4)),
                  ),
              ]),
              const SizedBox(height: 16),
              PlaqueButton(
                label: last ? 'LET\'S PLAY' : 'NEXT',
                height: 52,
                onTap: () => last
                    ? widget.onDone()
                    : _ctrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic),
              ),
              Wrap(alignment: WrapAlignment.center, children: [
                if (widget.onTutorial != null)
                  TextButton(
                    onPressed: widget.onTutorial,
                    child: const Text('Play a guided deal',
                        style: TextStyle(color: Palette.brass, fontWeight: FontWeight.w700)),
                  ),
                if (!last)
                  TextButton(
                    onPressed: widget.onDone,
                    child: const Text('Skip', style: TextStyle(color: Palette.inkDim)),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.art);
  final void Function(Canvas c, Size s) art;

  @override
  void paint(Canvas canvas, Size size) => art(canvas, size);

  @override
  bool shouldRepaint(covariant _ArtPainter old) => false;
}
