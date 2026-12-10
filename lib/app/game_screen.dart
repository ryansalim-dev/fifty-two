import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../art/card_art.dart';
import '../art/palette.dart';
import '../art/perk_art.dart';
import '../art/suits.dart';
import '../art/table.dart';
import '../engine/cards.dart';
import '../engine/daily.dart';
import '../engine/game_state.dart';
import '../engine/perks.dart';
import '../engine/progress.dart';
import '../art/themes.dart';
import '../engine/scoring.dart';
import '../engine/stats.dart';
import '../engine/tour.dart';
import '../game/fifty_two_game.dart';
import '../game/haptics.dart';
import '../game/sound.dart';
import 'how_to.dart';
import 'progress_widgets.dart';
import 'save.dart';
import 'title_screen.dart' show loadDaily;
import 'widgets.dart';

/// A practice deal from a random seed, with a rule card from those unlocked.
Deal randomPractice() {
  final seed = math.Random().nextInt(900000) + 100000;
  final rules = Save.ready ? Save.instance.progress.rules : RuleCard.starter;
  return practiceDeal(seed, rules[seed % rules.length]);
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
    final saved = _saved;
    final deal = widget.deal ??
        (tour != null
            ? tour!.currentDeal
            : saved != null
                ? practiceDeal(saved['seed'] as int, RuleCard.values.byName(saved['rule'] as String))
                : randomPractice());
    game = FiftyTwoGame(
      deal: deal,
      mode: widget.mode,
      onFinished: _finished,
      onMenu: () => _show('menu'),
      onHelp: () => _show('help'),
      onScore: () => _show('hands'),
      onTutorialDone: () => Save.instance.markSeenTutorial(),
      onMoves: _keeps ? _saveMoves : null,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await game.loaded;
      _resume();
      if (tour?.status == TourStatus.choosing) _show('perk');
      widget.onReady?.call(game, this);
    });
  }

  // ------------------------------------------------- resume after a restart

  /// Real play saves its moves; the guided deal and scripted scenes don't.
  bool get _keeps => widget.mode != GameMode.tutorial && widget.onReady == null && Save.ready;

  /// A saved practice deal to pick up when practice opens with no deal.
  Map<String, dynamic>? get _saved {
    if (!_keeps || widget.deal != null || widget.mode != GameMode.practice) return null;
    final d = Save.instance.dealInProgress;
    if (d == null || d['mode'] != GameMode.practice.name) return null;
    if (RuleCard.values.asNameMap()[d['rule']] == null || d['seed'] is! int) return null;
    return d;
  }

  void _saveMoves(List<Move52> moves) => Save.instance.saveDealInProgress({
        'mode': widget.mode.name,
        'seed': game.deal.seed,
        'rule': game.deal.rule.name,
        'moves': [for (final m in moves) m.toJson()],
      });

  void _forgetMoves() {
    if (_keeps) Save.instance.saveDealInProgress(null);
  }

  /// Replay the saved moves if they belong to this deal.
  void _resume() {
    if (!_keeps || tour?.status == TourStatus.choosing) return;
    final d = Save.instance.dealInProgress;
    if (d == null || d['mode'] != widget.mode.name || d['seed'] != game.deal.seed || d['rule'] != game.deal.rule.name) return;
    final List<Move52> moves;
    try {
      moves = [for (final j in d['moves'] as List) Move52.fromJson(j as Object)];
    } catch (_) {
      return;
    }
    if (moves.isEmpty) return;
    game.resume(moves);
    if (game.state.isOver) _finished(game);
  }

  void _show(String o) {
    for (final k in _overlays) {
      game.overlays.remove(k);
    }
    game.overlays.add(o);
  }

  static const _overlays = ['menu', 'help', 'end', 'perk', 'hands'];

  void hideOverlays() {
    for (final k in _overlays) {
      game.overlays.remove(k);
    }
  }

  /// What the last finished deal earned, for the end panel.
  ProgressReport? report;

  Future<void> _finished(FiftyTwoGame g) async {
    _forgetMoves();
    final st = g.state;
    final total = st.total, par = g.deal.par;
    switch (widget.mode) {
      case GameMode.daily:
        break;
      case GameMode.practice:
        await Save.instance.recordPractice(total - par);
      case GameMode.tour:
        tour!.finishDeal(total, par);
        await Save.instance.saveTour(tour);
      case GameMode.tutorial:
        await Save.instance.markSeenTutorial();
    }
    report = await Save.instance.recordDeal(
      mode: switch (widget.mode) {
        GameMode.daily => StatMode.daily,
        GameMode.tour => StatMode.tour,
        GameMode.practice => StatMode.practice,
        GameMode.tutorial => null,
      },
      score: total,
      par: par,
      handCats: [for (final h in st.history) h.cat],
      handPoints: [for (final h in st.history) h.points],
      bountiesHit: st.bountiesHit,
      bountyCount: st.bounties.length,
      date: widget.mode == GameMode.daily ? (widget.date ?? DateTime.now()) : null,
      share: g.shareText(),
      tour: tour,
    );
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
  void showHands() => _show('hands');

  void _replay() {
    report = null;
    _forgetMoves();
    hideOverlays();
    game.restart();
  }

  void _nextDeal() {
    report = null;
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
    final t = Save.instance.newTour(math.Random().nextInt(1 << 30));
    Save.instance.saveTour(t);
    Navigator.of(context).pushReplacement(fadeRoute(GameScreen(mode: GameMode.tour, tour: t)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Looks.tableLook.deep,
      body: GameWidget<FiftyTwoGame>(
        game: game,
        overlayBuilderMap: {
          'end': (context, g) => _EndPanel(screen: this),
          'perk': (context, g) => _PerkPicker(tour: tour!, onPick: _pick),
          'help': (context, g) => HowToPlay(onDone: hideOverlays),
          'menu': (context, g) => _PauseMenu(screen: this),
          'hands': (context, g) => _HandsPanel(screen: this),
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
          screen.report = null;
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
          if (screen.report case final r?) ...[const SizedBox(height: 14), ProgressStrip(report: r)],
          const SizedBox(height: 14),
          if (mode == GameMode.tutorial)
            Text(
                beat
                    ? 'You know the game. The daily deal is the same for everyone today: see how you do.'
                    : 'Par is tough. The daily deal is the same for everyone today: give it a go.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Palette.inkDim, fontSize: 14, height: 1.4))
          else
            _HandStrip(hands: g.state.history, onTap: screen.showHands),
          const SizedBox(height: 6),
          ...buttons,
        ]),
      ),
    );
  }
}

/// The deal's hands as tiles (type and points), under a label. Tapping it
/// opens the full hands list.
class _HandStrip extends StatelessWidget {
  const _HandStrip({required this.hands, required this.onTap});
  final List<PlayedHand> hands;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(color: const Color(0x44000000), borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            const Row(children: [
              Expanded(
                child: Text('YOUR HANDS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Palette.inkFaint, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 2)),
              ),
              Expanded(
                child: Text('tap for details',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Palette.inkFaint, fontSize: 11)),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < hands.length; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(child: _HandTile(hands[i])),
              ],
            ]),
          ]),
        ),
      );
}

class _HandTile extends StatelessWidget {
  const _HandTile(this.hand);
  final PlayedHand hand;

  @override
  Widget build(BuildContext context) => Container(
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0x55000000),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: hand.bonus > 0 ? Palette.bounty.withValues(alpha: 0.7) : Palette.panelLine),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(FiftyTwoGame.abbr(hand.cat),
                style: TextStyle(color: FiftyTwoGame.catColor(hand.cat), fontSize: 9.5, fontWeight: FontWeight.w900)),
            Text('${hand.points}',
                style: TextStyle(color: hand.bonus > 0 ? Palette.bounty : Palette.ink, fontSize: 13, fontWeight: FontWeight.w900)),
          ]),
        ),
      );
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
            // Longer names shrink to fit rather than cut off.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(perk.title.toUpperCase(),
                  maxLines: 1,
                  style: const TextStyle(color: Palette.brass, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            ),
            const SizedBox(height: 8),
            // Shrinks rather than clips under TAP TO TAKE with large text.
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 132,
                  child: Text(perk.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Palette.ink, fontSize: 13, height: 1.3)),
                ),
              ),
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
  void paint(Canvas c, Size s) => PerkArt.draw(c, perk, Offset(s.width / 2, s.height / 2));

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Every hand played this deal, with its cards and what it scored. Opened
/// by tapping the score.
class _HandsPanel extends StatelessWidget {
  const _HandsPanel({required this.screen});
  final GameScreenState screen;

  @override
  Widget build(BuildContext context) {
    final g = screen.game;
    final hands = g.state.history;
    final over = g.state.isOver;
    final back = over ? screen.showEnd : screen.hideOverlays;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: back,
      child: _Scrim(
        child: GlassPanel(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('HANDS THIS DEAL',
                style: TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
            const SizedBox(height: 4),
            Text('${g.state.total} pts  ·  par ${g.deal.par}',
                style: const TextStyle(color: Palette.ink, fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            if (hands.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('No hands played yet.', style: TextStyle(color: Palette.inkDim, fontSize: 14)),
              )
            else
              for (var i = 0; i < hands.length; i++) _HandRow(i + 1, hands[i]),
            const SizedBox(height: 12),
            PlaqueButton(label: over ? 'BACK TO THE SUMMARY' : 'BACK TO THE TABLE', height: 46, onTap: back),
          ]),
        ),
      ),
    );
  }
}

class _HandRow extends StatelessWidget {
  const _HandRow(this.n, this.hand);
  final int n;
  final PlayedHand hand;

  @override
  Widget build(BuildContext context) {
    final extras = [
      if (hand.bonus > 0) '+${hand.bonus} bounty',
      if (hand.kindle > 0) '+${hand.kindle} kindling',
    ];
    return Container(
      height: 40,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(9)),
      child: Row(children: [
        SizedBox(
          width: 18,
          child: Text('$n', style: const TextStyle(color: Palette.inkFaint, fontSize: 12, fontWeight: FontWeight.w900)),
        ),
        SizedBox(width: 5 * 20.0, height: 30, child: CustomPaint(painter: _MiniCards(hand.cards))),
        const SizedBox(width: 8),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hand.cat.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: FiftyTwoGame.catColor(hand.cat), fontSize: 13, fontWeight: FontWeight.w900)),
            if (extras.isNotEmpty)
              Text(extras.join('  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Palette.bounty, fontSize: 10.5, fontWeight: FontWeight.w700)),
          ]),
        ),
        Text('${hand.points}',
            style: TextStyle(
                color: hand.bonus > 0 ? Palette.bounty : Palette.ink, fontSize: 17, fontWeight: FontWeight.w900)),
      ]),
    );
  }
}

/// A hand's cards, small and overlapping.
class _MiniCards extends CustomPainter {
  _MiniCards(this.cards);
  final List<CardId> cards;

  @override
  void paint(Canvas c, Size s) {
    final h = s.height, w = h / CardArt.aspect;
    for (var i = 0; i < cards.length; i++) {
      CardArt.draw(c, Rect.fromLTWH(i * (s.width - w) / 4, 0, w, h), card: cards[i]);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniCards old) => old.cards != cards;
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
          _Toggle('Fast animations', FiftyTwoGame.fast, (v) {
            FiftyTwoGame.fast = v;
            Save.instance.setFastAnimations(v);
            setState(() {});
          }),
          _SuitColorsRow(Palette.suitColors, () {
            final next = SuitColors.values[(Palette.suitColors.index + 1) % SuitColors.values.length];
            Palette.suitColors = next;
            CardArt.clearFaces();
            Save.instance.setSuitColors(next);
            Haptics.tap();
            Sound.tap();
            setState(() {});
          }),
        ]),
      ),
    );
  }
}

/// The suit colours row: tap to cycle Lantern, Bold and Two-color, with
/// the four suits drawn in the colours picked.
class _SuitColorsRow extends StatelessWidget {
  const _SuitColorsRow(this.value, this.onTap);
  final SuitColors value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Row(children: [
            const SizedBox(width: 6),
            const Expanded(
                child: Text('Suit colors', style: TextStyle(color: Palette.ink, fontSize: 16, fontWeight: FontWeight.w700))),
            Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0x33000000),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Palette.brass.withValues(alpha: 0.6)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 50, height: 16, child: CustomPaint(painter: _SuitSwatch(value))),
                const SizedBox(width: 6),
                Text(value.title.toUpperCase(),
                    style: const TextStyle(color: Palette.brass, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              ]),
            ),
            const SizedBox(width: 4),
          ]),
        ),
      );
}

class _SuitSwatch extends CustomPainter {
  _SuitSwatch(this.colors);
  final SuitColors colors;

  @override
  void paint(Canvas c, Size s) {
    final cols = Palette.suitsOnDarkFor(colors);
    for (var su = 0; su < 4; su++) {
      SuitGlyphs.draw(c, su, Offset(6 + su * 12.7, s.height / 2), 5.6, cols[su], facet: false);
    }
  }

  @override
  bool shouldRepaint(covariant _SuitSwatch old) => old.colors != colors;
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
