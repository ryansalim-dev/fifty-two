import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../art/palette.dart';
import '../art/suits.dart';
import '../art/table.dart';
import '../engine/daily.dart';
import '../engine/perks.dart';
import '../engine/scoring.dart';
import '../engine/tour.dart';
import '../game/fifty_two_game.dart';
import '../game/haptics.dart';
import '../game/sound.dart';
import 'how_to.dart';
import 'save.dart';
import 'title_screen.dart' show loadDaily;
import 'widgets.dart';

Deal randomPractice() {
  final seed = math.Random().nextInt(900000) + 100000;
  return practiceDeal(seed, RuleCard.values[seed % RuleCard.values.length]);
}

/// One table: the Flame game plus its Flutter overlays (results, perks,
/// rules, pause menu).
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.mode, this.deal, this.tour, this.date, this.onReady});
  final GameMode mode;
  final Deal? deal;
  final Tour? tour;
  final DateTime? date;

  /// For scripted screenshots: called with the game once it has loaded.
  final void Function(FiftyTwoGame game, GameScreenState screen)? onReady;

  @override
  State<GameScreen> createState() => GameScreenState();
}

class GameScreenState extends State<GameScreen> {
  late final Tour? tour = widget.tour;
  late final FiftyTwoGame game;

  @override
  void initState() {
    super.initState();
    final deal = widget.deal ?? (tour != null ? tour!.currentDeal : randomPractice());
    game = FiftyTwoGame(
      deal: deal,
      mode: widget.mode,
      onFinished: _finished,
      onMenu: () => _show('menu'),
      onHelp: () => _show('help'),
      onTutorialDone: () => Save.instance.markSeenTutorial(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await game.loaded;
      if (tour?.status == TourStatus.choosing) _show('perk');
      widget.onReady?.call(game, this);
    });
  }

  void _show(String o) {
    for (final k in ['menu', 'help', 'end', 'perk']) {
      game.overlays.remove(k);
    }
    game.overlays.add(o);
  }

  void hideOverlays() {
    for (final k in ['menu', 'help', 'end', 'perk']) {
      game.overlays.remove(k);
    }
  }

  Future<void> _finished(FiftyTwoGame g) async {
    final total = g.state.total, par = g.deal.par;
    switch (widget.mode) {
      case GameMode.daily:
        await Save.instance.recordDaily(widget.date ?? DateTime.now(), total, g.shareText());
      case GameMode.practice:
        await Save.instance.recordPractice(total - par);
      case GameMode.tour:
        tour!.finishDeal(total, par);
        await Save.instance.saveTour(tour);
      case GameMode.tutorial:
        await Save.instance.markSeenTutorial();
    }
    if (total >= par) {
      Haptics.heavy();
      Sound.win();
    } else {
      Haptics.medium();
      Sound.lose();
    }
    _show('end');
  }

  void showEnd() => _show('end');
  void showMenu() => _show('menu');
  void showPerks() => _show('perk');

  void _replay() {
    hideOverlays();
    game.restart();
  }

  void _nextDeal() {
    hideOverlays();
    game.loadDeal(tour!.currentDeal);
  }

  void _pick(Perk p) {
    tour!.pick(p);
    Save.instance.saveTour(tour);
    Haptics.heavy();
    Sound.perk();
    _nextDeal();
  }

  void _newTour() {
    Navigator.of(context).pushReplacement(fadeRoute(GameScreen(mode: GameMode.tour, tour: Tour(seed: math.Random().nextInt(1 << 30)))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Palette.feltDeep,
      body: GameWidget<FiftyTwoGame>(
        game: game,
        overlayBuilderMap: {
          'end': (context, g) => _EndPanel(screen: this),
          'perk': (context, g) => _PerkPicker(tour: tour!, onPick: _pick),
          'help': (context, g) => HowToPlay(onDone: hideOverlays),
          'menu': (context, g) => _PauseMenu(screen: this),
        },
      ),
    );
  }
}

class _Scrim extends StatelessWidget {
  const _Scrim({required this.child, this.dim = 0.62});
  final Widget child;
  final double dim;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (_, t, c) => ColoredBox(
          color: Color.fromRGBO(0, 0, 0, dim * t),
          child: Opacity(
            opacity: t,
            child: Transform.translate(offset: Offset(0, 30 * (1 - t)), child: c),
          ),
        ),
        child: SafeArea(child: Center(child: SingleChildScrollView(child: child))),
      );
}

class _EndPanel extends StatelessWidget {
  const _EndPanel({required this.screen});
  final GameScreenState screen;

  @override
  Widget build(BuildContext context) {
    final g = screen.game;
    final total = g.state.total, par = g.deal.par;
    final diff = total - par;
    final beat = diff >= 0;
    final tour = screen.tour;
    final mode = screen.widget.mode;
    final kicker = switch (mode) {
      GameMode.tour when tour!.status == TourStatus.won => 'TOUR COMPLETE',
      GameMode.tour when tour!.status == TourStatus.failed => 'TOUR OVER',
      GameMode.tutorial => beat ? 'FIRST DEAL: PAR BEATEN' : 'FIRST DEAL DONE',
      _ => beat ? 'PAR BEATEN' : 'SHORT OF PAR',
    };

    final buttons = <Widget>[];
    void add(String label, VoidCallback onTap, {PlaqueStyle style = PlaqueStyle.glass}) {
      buttons.add(Padding(
        padding: const EdgeInsets.only(top: 10),
        child: PlaqueButton(label: label, onTap: onTap, style: style, height: 50),
      ));
    }

    void copy() {
      Clipboard.setData(ClipboardData(text: g.shareText()));
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Result copied')));
    }

    switch (mode) {
      case GameMode.daily:
        add('COPY RESULT', copy, style: PlaqueStyle.brass);
        add('REPLAY DEAL', screen._replay);
        add('MAIN MENU', () => Navigator.of(context).pop());
      case GameMode.practice:
        add('NEW DEAL', () {
          screen.hideOverlays();
          g.loadDeal(randomPractice());
        }, style: PlaqueStyle.brass);
        add('REPLAY DEAL', screen._replay);
        add('MAIN MENU', () => Navigator.of(context).pop());
      case GameMode.tutorial:
        add('PLAY TODAY\'S DEAL', () async {
          final now = DateTime.now();
          final deal = await loadDaily(now);
          if (!context.mounted) return;
          Navigator.of(context).pushReplacement(fadeRoute(GameScreen(mode: GameMode.daily, deal: deal, date: now)));
        }, style: PlaqueStyle.brass);
        add('REPLAY DEAL', screen._replay);
        add('MAIN MENU', () => Navigator.of(context).pop());
      case GameMode.tour:
        switch (tour!.status) {
          case TourStatus.choosing:
            add('PICK A PERK', screen.showPerks, style: PlaqueStyle.brass);
          case TourStatus.playing:
            add('NEXT DEAL', screen._nextDeal, style: PlaqueStyle.brass);
          case TourStatus.failed:
          case TourStatus.won:
            add('NEW TOUR', screen._newTour, style: PlaqueStyle.brass);
            add('COPY RESULT', copy);
        }
        add('MAIN MENU', () => Navigator.of(context).pop());
    }

    return _Scrim(
      child: GlassPanel(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(kicker, style: const TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
          const SizedBox(height: 10),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: total.toDouble()),
            duration: Duration(milliseconds: 600 + total * 4),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => BrassText('${v.round()}', size: 64, spacing: 0),
          ),
          const SizedBox(height: 8),
          Text('${mode == GameMode.tour ? 'tour par' : 'par'} $par  ·  ${beat ? '+' : ''}$diff',
              style: TextStyle(color: beat ? Palette.good : Palette.bad, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 18, runSpacing: 6, children: [
            _Stat(painter: (c, s) => Icons52.target(c, Offset(s.width / 2, s.height / 2), 8, Palette.bounty),
                text: '${g.state.bountiesHit}/${g.state.bounties.length} bounties'),
            _Stat(painter: (c, s) => Icons52.flame(c, Offset(s.width / 2, s.height / 2), 16),
                text: '${g.state.burnsUsed} burns'),
          ]),
          if (tour != null) ...[const SizedBox(height: 14), _TourTrack(tour: tour)],
          const SizedBox(height: 14),
          if (mode == GameMode.tutorial)
            Text(
                beat
                    ? 'You know the game. The daily deal is the same for everyone today: see how you do.'
                    : 'Par is tough. The daily deal is the same for everyone today: give it a go.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Palette.inkDim, fontSize: 14, height: 1.4))
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0x44000000), borderRadius: BorderRadius.circular(12)),
              child: Text(g.shareText(), textAlign: TextAlign.center, style: const TextStyle(color: Palette.inkDim, fontSize: 13, height: 1.5)),
            ),
          const SizedBox(height: 6),
          ...buttons,
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.painter, required this.text});
  final void Function(Canvas c, Size s) painter;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 20, height: 20, child: CustomPaint(painter: _FnPainter(painter))),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Palette.ink, fontSize: 13, fontWeight: FontWeight.w800)),
      ]);
}

class _FnPainter extends CustomPainter {
  _FnPainter(this.fn);
  final void Function(Canvas c, Size s) fn;
  @override
  void paint(Canvas canvas, Size size) => fn(canvas, size);
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// Eight stops along the tour, filled as they're cleared.
class _TourTrack extends StatelessWidget {
  const _TourTrack({required this.tour});
  final Tour tour;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < tourLength; i++) ...[
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < tour.cleared
                  ? Palette.brass
                  : (i == tour.scores.length - 1 && tour.status == TourStatus.failed ? Palette.bad : const Color(0x22FFFFFF)),
              border: Border.all(color: Palette.brass.withValues(alpha: 0.5)),
            ),
            child: Text('${i + 1}',
                style: TextStyle(
                    color: i < tour.cleared ? const Color(0xFF2A1F12) : Palette.inkDim, fontSize: 11, fontWeight: FontWeight.w900)),
          ),
          if (i < tourLength - 1) Container(width: 10, height: 2, color: const Color(0x44FFFFFF)),
        ],
      ]),
      const SizedBox(height: 8),
      Text(
        tour.perks.isEmpty ? 'No perks yet' : tour.perks.map((p) => p.title).join(' · '),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Palette.inkDim, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ]);
  }
}

class _PerkPicker extends StatelessWidget {
  const _PerkPicker({required this.tour, required this.onPick});
  final Tour tour;
  final void Function(Perk) onPick;

  @override
  Widget build(BuildContext context) {
    final offer = tour.offer();
    final next = tour.dealIndex;
    return _Scrim(
      dim: 0.84,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        const BrassText('CHOOSE A PERK', size: 26, spacing: 3),
        const SizedBox(height: 8),
        Text('It lasts for the rest of the tour.\nNext: deal ${next + 1} of $tourLength · par ×${tourParScale(next).toStringAsFixed(2)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Palette.inkDim, fontSize: 13, fontWeight: FontWeight.w600, height: 1.4)),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < offer.length; i++) ...[
            if (i > 0) const SizedBox(width: 14),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 500 + i * 150),
              curve: Curves.easeOutBack,
              builder: (_, t, c) => Transform.translate(offset: Offset(0, 60 * (1 - t)), child: Transform.rotate(angle: (1 - t) * (i == 0 ? -0.2 : 0.2), child: c)),
              child: _PerkCard(perk: offer[i], onTap: () => onPick(offer[i])),
            ),
          ],
        ]),
      ]),
      ),
    );
  }
}

class _PerkCard extends StatelessWidget {
  const _PerkCard({required this.perk, required this.onTap});
  final Perk perk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 156,
          height: 230,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3C2F6E), Color(0xFF1E1638)]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Palette.brass, width: 1.6),
            boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: Column(children: [
            const SizedBox(height: 6),
            SizedBox(width: 90, height: 80, child: CustomPaint(painter: _PerkIcon(perk))),
            const SizedBox(height: 10),
            Text(perk.title.toUpperCase(),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Palette.brass, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            const SizedBox(height: 8),
            Expanded(
              child: Text(perk.text,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(color: Palette.ink, fontSize: 13, height: 1.3)),
            ),
            const Text('TAP TO TAKE', style: TextStyle(color: Palette.inkFaint, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 2)),
          ]),
        ),
      );
}

class _PerkIcon extends CustomPainter {
  _PerkIcon(this.perk);
  final Perk perk;

  @override
  void paint(Canvas c, Size s) {
    final ctr = Offset(s.width / 2, s.height / 2);
    final line = Paint()
      ..color = Palette.brass
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    c.drawCircle(ctr, 38, Paint()..color = Palette.brass.withValues(alpha: 0.10));
    switch (perk) {
      case Perk.extraPeek:
        final eye = Path()
          ..moveTo(ctr.dx - 30, ctr.dy)
          ..quadraticBezierTo(ctr.dx, ctr.dy - 26, ctr.dx + 30, ctr.dy)
          ..quadraticBezierTo(ctr.dx, ctr.dy + 26, ctr.dx - 30, ctr.dy);
        c.drawPath(eye, line);
        c.drawCircle(ctr, 9, Paint()..color = Palette.brass);
        c.drawCircle(ctr, 3.5, Paint()..color = const Color(0xFF1E1638));
      case Perk.flushFever:
        for (var i = 0; i < 5; i++) {
          SuitGlyphs.draw(c, 1, ctr + Offset((i - 2) * 15.0, (i - 2).abs() * 5.0 - 6), 8, Palette.suits[1]);
        }
        final x2 = TextPainter(
            text: const TextSpan(text: '×2', style: TextStyle(color: Palette.ink, fontSize: 18, fontWeight: FontWeight.w900)),
            textDirection: TextDirection.ltr)
          ..layout();
        x2.paint(c, ctr + Offset(-x2.width / 2, 12));
      case Perk.richBounties:
        Icons52.target(c, ctr - const Offset(0, 6), 22, Palette.bounty);
        final t = TextPainter(
            text: const TextSpan(text: '×1.5', style: TextStyle(color: Palette.ink, fontSize: 16, fontWeight: FontWeight.w900)),
            textDirection: TextDirection.ltr)
          ..layout();
        t.paint(c, ctr + Offset(-t.width / 2, 20));
      case Perk.fourthBounty:
        for (var i = 0; i < 4; i++) {
          Icons52.target(c, ctr + Offset((i % 2 - 0.5) * 34, (i ~/ 2 - 0.5) * 34), 13, i == 3 ? Palette.ink : Palette.bounty);
        }
      case Perk.freeBurn:
        Icons52.flame(c, ctr - const Offset(0, 4), 50);
        c.drawLine(ctr + const Offset(14, 22), ctr + const Offset(20, 28), line..color = Palette.good);
        c.drawLine(ctr + const Offset(20, 28), ctr + const Offset(32, 12), line);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PauseMenu extends StatefulWidget {
  const _PauseMenu({required this.screen});
  final GameScreenState screen;

  @override
  State<_PauseMenu> createState() => _PauseMenuState();
}

class _PauseMenuState extends State<_PauseMenu> {
  @override
  Widget build(BuildContext context) {
    final s = widget.screen;
    return _Scrim(
      child: GlassPanel(
        width: 300,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('PAUSED', style: TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
          const SizedBox(height: 6),
          Text(s.game.deal.label, style: const TextStyle(color: Palette.ink, fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          PlaqueButton(label: 'RESUME', height: 50, onTap: s.hideOverlays),
          const SizedBox(height: 10),
          PlaqueButton(label: 'RESTART DEAL', height: 50, style: PlaqueStyle.glass, onTap: s._replay),
          const SizedBox(height: 10),
          PlaqueButton(label: 'MAIN MENU', height: 50, style: PlaqueStyle.glass, onTap: () => Navigator.of(context).pop()),
          const SizedBox(height: 10),
          _Toggle('Sound', Sound.effects, (v) {
            Sound.effects = v;
            Save.instance.setSound(v);
            if (v) Sound.tap();
            setState(() {});
          }),
          _Toggle('Music', Sound.music, (v) {
            Sound.setMusic(v);
            Save.instance.setMusic(v);
            setState(() {});
          }),
          _Toggle('Haptics', Haptics.enabled, (v) {
            Haptics.enabled = v;
            Save.instance.setHaptics(v);
            if (v) Haptics.tap();
            setState(() {});
          }),
        ]),
      ),
    );
  }
}

/// One settings row in the pause menu.
class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.value, this.onChanged);
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: Row(children: [
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: const TextStyle(color: Palette.ink, fontSize: 16, fontWeight: FontWeight.w700))),
          Switch(value: value, activeThumbColor: Palette.brass, onChanged: onChanged),
        ]),
      );
}
