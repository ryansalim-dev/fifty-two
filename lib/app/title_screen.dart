import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../art/card_art.dart';
import '../art/palette.dart';
import '../art/table.dart';
import '../art/themes.dart';
import '../engine/cards.dart';
import '../engine/daily.dart';
import '../engine/tour.dart';
import '../engine/tutorial.dart';
import '../game/fifty_two_game.dart' show GameMode;
import 'game_screen.dart';
import 'collection_screen.dart';
import 'how_to.dart';
import 'progress_widgets.dart';
import 'stats_screen.dart';
import 'save.dart';
import 'widgets.dart';

Deal _dailyIsolate(DateTime d) => dailyDeal(d);

/// Daily deal for a date, curated off the UI thread where the platform allows.
Future<Deal> loadDaily(DateTime d) => compute(_dailyIsolate, DateTime(d.year, d.month, d.day));

class TitleScreen extends StatefulWidget {
  const TitleScreen({super.key, this.today, this.showHowTo = false, this.showWelcome = false, this.howToPage = 0});
  final DateTime? today;
  final bool showHowTo;

  /// The how-to page to open on (screenshot scenes).
  final int howToPage;

  /// First launch: offer the guided first deal.
  final bool showWelcome;

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 30))..repeat();
  late DateTime _today = widget.today ?? DateTime.now();
  late Future<Deal> _daily = loadDaily(_today);
  late bool _howTo = widget.showHowTo;
  late bool _welcome = widget.showWelcome && !widget.showHowTo;

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(fadeRoute(page));
    if (!mounted) return;
    // The day may have rolled over while playing.
    final now = widget.today ?? DateTime.now();
    if (dateKey(now) != dateKey(_today)) {
      _today = now;
      _daily = loadDaily(_today);
    }
    setState(() {});
  }

  Future<void> _playDaily() async {
    final deal = await _daily;
    if (!mounted) return;
    await _open(GameScreen(mode: GameMode.daily, deal: deal, date: _today));
  }

  Future<void> _playTour() async {
    var tour = Save.instance.tour;
    if (tour == null || tour.isOver) {
      tour = Save.instance.newTour(math.Random().nextInt(1 << 30));
      await Save.instance.saveTour(tour);
    }
    if (!mounted) return;
    await _open(GameScreen(mode: GameMode.tour, tour: tour));
  }

  Future<void> _playPractice() async => _open(const GameScreen(mode: GameMode.practice));

  Future<void> _playTutorial() async {
    Save.instance.markSeenHowTo();
    setState(() {
      _welcome = false;
      _howTo = false;
    });
    await _open(GameScreen(mode: GameMode.tutorial, deal: tutorialDeal()));
  }

  @override
  Widget build(BuildContext context) {
    final save = Save.instance;
    final tour = save.tour;
    final tourSub = tour != null && !tour.isOver
        ? 'Continue · deal ${tour.dealIndex + 1} of $tourLength · ${tour.perks.length} perk${tour.perks.length == 1 ? '' : 's'}'
        : (save.bestTourCleared > 0 ? 'Best: $tourLength deals, you cleared ${save.bestTourCleared}' : '8 deals · rising par · perks');
    return Scaffold(
      backgroundColor: Looks.tableLook.deep,
      body: TableBackdrop(
        child: Stack(fit: StackFit.expand, children: [
          AnimatedBuilder(animation: _clock, builder: (_, _) => CustomPaint(painter: _MotesPainter(_clock.value))),
          SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              final tight = box.maxHeight < 700;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(children: [
                  SizedBox(height: tight ? 4 : 18),
                  SizedBox(
                    height: tight ? 84 : 132,
                    child: AnimatedBuilder(
                      animation: _clock,
                      builder: (_, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _EmblemPainter(_clock.value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // One line each, shrunk on small screens and large type.
                  const FittedBox(fit: BoxFit.scaleDown, child: BrassText('FIFTY-TWO', size: 46, spacing: 5)),
                  const SizedBox(height: 10),
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('ONE DECK  ·  NO RESHUFFLE  ·  BEAT PAR',
                        maxLines: 1,
                        style: TextStyle(color: Palette.inkDim, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 2.2)),
                  ),
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutBack,
                      builder: (_, t, _) => AnimatedBuilder(
                        animation: _clock,
                        builder: (_, _) => CustomPaint(size: Size.infinite, painter: _FanPainter(t, _clock.value)),
                      ),
                    ),
                  ),
                  FutureBuilder<Deal>(
                    future: _daily,
                    builder: (context, snap) {
                      final d = snap.data;
                      final best = save.dailyBest(_today);
                      // Narrow phones drop the rule name once there is a best to show.
                      final narrow = box.maxWidth < 380 && best != null;
                      final sub = d == null
                          ? 'Shuffling today\'s deck…'
                          : [shortDate(_today), if (!narrow) d.rule.title, 'par ${d.par}', if (best != null) 'best $best']
                              .join(' · ');
                      return PlaqueButton(
                        label: 'DAILY DEAL',
                        sub: sub,
                        leading: const _MiniIcon(_IconKind.sun),
                        onTap: d == null ? null : _playDaily,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  PlaqueButton(
                    label: tour != null && !tour.isOver ? 'CONTINUE TOUR' : 'TOUR',
                    sub: tourSub,
                    style: PlaqueStyle.glass,
                    leading: const _MiniIcon(_IconKind.flag),
                    onTap: _playTour,
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _SmallButton('PRACTICE', _playPractice)),
                    const SizedBox(width: 12),
                    Expanded(child: _SmallButton('HOW TO PLAY', () => setState(() => _howTo = true))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _SmallButton('STATS', () => _open(StatsScreen(today: _today)))),
                    const SizedBox(width: 12),
                    Expanded(child: _SmallButton('UNLOCKS', () => _open(const CollectionScreen()))),
                  ]),
                  SizedBox(height: tight ? 12 : 20),
                  RankBar(progress: save.progress, compact: true, onTap: () => _open(const CollectionScreen())),
                  // Phones without a home indicator have no bottom inset:
                  // keep the footer clear of the rail.
                  SizedBox(height: MediaQuery.paddingOf(context).bottom > 0 ? 8 : 22),
                ]),
              );
            }),
          ),
          if (_howTo)
            HowToPlay(
              initialPage: widget.howToPage,
              onDone: () {
                Save.instance.markSeenHowTo();
                setState(() => _howTo = false);
              },
              onTutorial: _playTutorial,
            ),
          if (_welcome)
            _Welcome(
              onGuided: _playTutorial,
              onRules: () => setState(() {
                _welcome = false;
                _howTo = true;
              }),
              onSkip: () {
                Save.instance.markSeenHowTo();
                setState(() => _welcome = false);
              },
            ),
        ]),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PlaqueButton(label: label, height: 48, style: PlaqueStyle.glass, onTap: onTap);
}

class _EmblemPainter extends CustomPainter {
  _EmblemPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.height * 0.34, 50.0);
    Emblem.draw(canvas, Offset(size.width / 2, size.height / 2), r,
        spin: t * math.pi * 2 / 8, glow: 0.8 + 0.2 * math.sin(t * math.pi * 2 * 6));
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter old) => old.t != t;
}

/// A fan of the court cards and an ace, breathing slightly.
class _FanPainter extends CustomPainter {
  _FanPainter(this.enter, this.t);
  final double enter;
  final double t;

  static final _cards = [cardOf(11, 3), cardOf(12, 2), cardOf(14, 0), cardOf(13, 1), cardOf(10, 1)];

  @override
  void paint(Canvas canvas, Size size) {
    final cw = math.min(size.width * 0.27, size.height * 0.62 / CardArt.aspect);
    final ch = cw * CardArt.aspect;
    final pivot = Offset(size.width / 2, size.height * 0.5 + ch * 1.15);
    final breathe = math.sin(t * math.pi * 2 * 3) * 0.015;
    final order = [0, 4, 1, 3, 2]; // draw outer cards first, the ace on top
    for (final i in order) {
      final k = (i - 2).toDouble();
      final a = k * (0.24 + breathe) * enter;
      canvas.save();
      canvas.translate(pivot.dx, pivot.dy);
      canvas.rotate(a);
      final r = Rect.fromCenter(center: Offset(0, -ch * 1.15 - (i == 2 ? 10 * enter : 0)), width: cw, height: ch);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r.shift(const Offset(0, 6)), Radius.circular(cw * 0.09)),
          Paint()
            ..color = const Color(0x77000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      CardArt.draw(canvas, r, card: _cards[i]);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _FanPainter old) => old.t != t || old.enter != enter;
}

/// Dust drifting up through the lantern light.
class _MotesPainter extends CustomPainter {
  _MotesPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final p = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < 46; i++) {
      final x0 = rnd.nextDouble() * size.width;
      final speed = 0.3 + rnd.nextDouble() * 0.7;
      final phase = rnd.nextDouble();
      final y = size.height * (1 - ((t * speed * 3 + phase) % 1.0));
      final x = x0 + math.sin((t * 6 + phase) * math.pi * 2) * 12;
      final r = 0.8 + rnd.nextDouble() * 1.6;
      final a = 0.15 + 0.35 * math.sin(((t * 4 + phase) % 1) * math.pi);
      p.color = Palette.lantern.withValues(alpha: a * (1 - y / size.height * 0.6));
      canvas.drawCircle(Offset(x, y), r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _MotesPainter old) => old.t != t;
}

enum _IconKind { sun, flag }

class _MiniIcon extends StatelessWidget {
  const _MiniIcon(this.kind);
  final _IconKind kind;

  @override
  Widget build(BuildContext context) => SizedBox(width: 34, height: 34, child: CustomPaint(painter: _MiniIconPainter(kind)));
}

class _MiniIconPainter extends CustomPainter {
  _MiniIconPainter(this.kind);
  final _IconKind kind;

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    switch (kind) {
      case _IconKind.sun:
        final p = Paint()
          ..color = const Color(0xFF2A1F12)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          final d = Offset(math.cos(a), math.sin(a));
          canvas.drawLine(c + d * 10, c + d * (i.isEven ? 16 : 13.5), p);
        }
        canvas.drawCircle(c, 8, Paint()..color = const Color(0xFF2A1F12));
      case _IconKind.flag:
        final p = Paint()
          ..color = Palette.brass
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(c + const Offset(-9, 14), c + const Offset(-9, -14), p);
        final flag = Path()
          ..moveTo(c.dx - 9, c.dy - 13)
          ..quadraticBezierTo(c.dx, c.dy - 17, c.dx + 12, c.dy - 11)
          ..lineTo(c.dx + 12, c.dy)
          ..quadraticBezierTo(c.dx, c.dy - 6, c.dx - 9, c.dy - 2)
          ..close();
        canvas.drawPath(flag, Paint()..color = Palette.brass);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// First launch: a short welcome that offers the guided first deal.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onGuided, required this.onRules, required this.onSkip});
  final VoidCallback onGuided;
  final VoidCallback onRules;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (_, t, c) => ColoredBox(
          color: Color.fromRGBO(0, 0, 0, 0.7 * t),
          child: Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: c)),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: GlassPanel(
                width: 340,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    height: 96,
                    width: double.infinity,
                    child: CustomPaint(painter: _EmblemPainter(0.1)),
                  ),
                  const SizedBox(height: 6),
                  const Text('WELCOME TO THE TABLE',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
                  const SizedBox(height: 12),
                  const Text('Poker with one deck and no reshuffle.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Palette.ink, fontSize: 20, fontWeight: FontWeight.w900, height: 1.25)),
                  const SizedBox(height: 10),
                  const Text(
                      'The quickest way to learn is to play. A guided first deal shows you the peek, burns and bounties '
                      'as they come up. It takes about two minutes.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Palette.inkDim, fontSize: 14.5, height: 1.4)),
                  const SizedBox(height: 18),
                  PlaqueButton(label: 'PLAY A GUIDED DEAL', height: 54, onTap: onGuided),
                  const SizedBox(height: 10),
                  PlaqueButton(label: 'READ THE RULES', height: 46, style: PlaqueStyle.glass, onTap: onRules),
                  TextButton(onPressed: onSkip, child: const Text('Skip for now', style: TextStyle(color: Palette.inkDim))),
                ]),
              ),
            ),
          ),
        ),
      );
}
