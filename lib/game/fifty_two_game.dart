import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight, TextAlign;

import '../art/palette.dart';
import '../art/card_art.dart';
import '../engine/cards.dart';
import '../engine/daily.dart';
import '../engine/game_state.dart';
import '../engine/planner.dart';
import '../engine/scoring.dart';
import 'card_component.dart';
import 'ui.dart';

enum SortMode { dealt, rank, suit }

/// The whole prototype is one screen, laid out on a fixed 390 x 844 canvas
/// (an iPhone 14/15 in points) and letterboxed on other sizes.
class FiftyTwoGame extends FlameGame {
  FiftyTwoGame({required this.deal})
      : super(camera: CameraComponent.withFixedResolution(width: 390, height: 844));

  Deal deal;
  late GameState state;

  static const double w = 390;
  static final Vector2 handCard = Vector2(74, 104);
  static final Vector2 peekCard = Vector2(52, 73);
  static const double handY = 626; // card centres
  static const double peekY = 214;
  static final Vector2 deckPos = Vector2(344, peekY);

  final Map<CardId, CardComponent> _cards = {};
  final List<CardId> _selected = [];
  List<OptionOdds> _odds = const [];
  double _bestTotal = 1;
  SortMode sort = SortMode.dealt;
  bool _busy = false;

  late Button _playButton;
  late Button _sortButton;
  late RuleCardComponent _ruleCard;

  @override
  Color backgroundColor() => Palette.tableBottom;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    _buildStatic();
    _startDeal(deal);
  }

  void _buildStatic() {
    world.add(Painted(position: Vector2.zero(), size: Vector2(w, 844), painter: _paintTable)..priority = -10);
    world.add(Painted(position: Vector2.zero(), size: Vector2(w, 140), painter: _paintHeader));
    _ruleCard = RuleCardComponent(deal.rule, position: Vector2(16, 150), size: Vector2(108, 146));
    world.add(_ruleCard);
    world.add(Painted(position: Vector2(136, 150), size: Vector2(238, 146), painter: _paintPeekFrame)..priority = -1);
    world.add(Painted(position: Vector2(16, 312), size: Vector2(w - 32, 44), painter: _paintHistory));
    world.add(Painted(position: Vector2(16, 368), size: Vector2(w - 32, 150), painter: _paintOdds));
    world.add(Painted(position: Vector2(16, 700), size: Vector2(w - 32, 28), painter: _paintSelection));
    _sortButton = Button('SORT: DEALT', position: Vector2(16, 744), size: Vector2(112, 52), onPressed: _cycleSort, primary: false);
    _playButton = Button('PLAY 5', position: Vector2(140, 744), size: Vector2(w - 156, 52), onPressed: _play);
    world.addAll([_sortButton, _playButton]);
  }

  void _startDeal(Deal d) {
    deal = d;
    _ruleCard.rule = d.rule;
    for (final c in _cards.values) {
      c.removeFromParent();
    }
    _cards.clear();
    _selected.clear();
    state = GameState(seed: d.seed, rule: d.rule);
    _sync(initial: true);
  }

  void restart() {
    overlays.remove('end');
    _startDeal(deal);
  }

  void newPractice() {
    overlays.remove('end');
    final seed = math.Random().nextInt(900000) + 100000;
    _startDeal(practiceDeal(seed, RuleCard.values[seed % RuleCard.values.length]));
  }

  // ------------------------------------------------------------- layout

  List<CardId> get _displayHand {
    final h = List<CardId>.of(state.hand);
    switch (sort) {
      case SortMode.dealt:
        break;
      case SortMode.rank:
        h.sort((a, b) => rankOf(a) != rankOf(b) ? rankOf(a) - rankOf(b) : suitOf(a) - suitOf(b));
      case SortMode.suit:
        h.sort((a, b) => suitOf(a) != suitOf(b) ? suitOf(a) - suitOf(b) : rankOf(a) - rankOf(b));
    }
    return h;
  }

  Vector2 _handSlot(int i, int n) {
    const margin = 16.0;
    final span = w - 2 * margin - handCard.x;
    final step = n <= 1 ? 0.0 : math.min(span / (n - 1), handCard.x + 6);
    final total = step * (n - 1);
    final x0 = (w - total) / 2;
    // A gentle arc: outer cards sit a little lower.
    final t = n <= 1 ? 0.0 : (i / (n - 1)) * 2 - 1;
    return Vector2(x0 + step * i, handY + t * t * 8);
  }

  Vector2 _peekSlot(int i) => Vector2(136 + 10 + peekCard.x / 2 + i * (peekCard.x + 4), peekY);

  /// Bring every card component in line with [state], animating moves.
  void _sync({bool initial = false}) {
    final hand = _displayHand;
    final peek = state.peek;
    final live = {...hand, ...peek};

    for (final id in _cards.keys.toList()) {
      if (!live.contains(id)) _cards.remove(id);
    }

    for (var i = 0; i < hand.length; i++) {
      final id = hand[i];
      final slot = _handSlot(i, hand.length);
      var c = _cards[id];
      if (c == null) {
        c = CardComponent(id, size: handCard.clone(), onTap: _toggle, faceUp: !initial)
          ..position = deckPos.clone();
        _cards[id] = c;
        world.add(c);
        c.flipUp();
        c.moveTo(slot, delay: i * 0.04);
      } else {
        if (c.size != handCard) c.resizeTo(handCard.clone());
        c.moveTo(slot, delay: 0.05);
      }
      c
        ..onTap = _toggle // peek cards arrive without a handler
        ..priority = 100 + i
        ..interactive = !state.isOver
        ..selected = _selected.contains(id);
    }
    for (var i = 0; i < peek.length; i++) {
      final id = peek[i];
      var c = _cards[id];
      if (c == null) {
        c = CardComponent(id, size: peekCard.clone(), faceUp: false)..position = deckPos.clone();
        _cards[id] = c;
        world.add(c);
        c.flipUp();
      }
      c
        ..priority = 50 + i
        ..interactive = false;
      c.moveTo(_peekSlot(i), delay: 0.25 + i * 0.06);
    }

    _odds = state.isOver ? const [] : state.odds();
    _bestTotal = _odds.isEmpty ? 1 : _odds.map((o) => o.total).reduce(math.max);
    _refreshButtons();
  }

  void _refreshButtons() {
    _playButton
      ..enabled = !_busy && !state.isOver && _selected.length == playSize
      ..label = state.isOver ? 'DECK DONE' : (_selected.length == playSize ? 'PLAY 5' : 'PICK ${playSize - _selected.length} MORE');
    _sortButton.label = switch (sort) {
      SortMode.dealt => 'SORT: DEALT',
      SortMode.rank => 'SORT: RANK',
      SortMode.suit => 'SORT: SUIT',
    };
  }

  // ------------------------------------------------------------- input

  void _toggle(CardComponent c) {
    if (_busy) return;
    if (_selected.contains(c.card)) {
      _selected.remove(c.card);
      c.selected = false;
    } else if (_selected.length < playSize) {
      _selected.add(c.card);
      c.selected = true;
    }
    _refreshButtons();
  }

  void _cycleSort() {
    sort = SortMode.values[(sort.index + 1) % SortMode.values.length];
    final hand = _displayHand;
    for (var i = 0; i < hand.length; i++) {
      _cards[hand[i]]
        ?..priority = 100 + i
        ..moveTo(_handSlot(i, hand.length), duration: 0.22);
    }
    _refreshButtons();
  }

  void _play() {
    if (_busy || _selected.length != playSize || state.isOver) return;
    _busy = true;
    final five = List<CardId>.of(_selected);
    _selected.clear();
    final slot = state.turn;
    state.play(five);

    // Played cards gather into the history slot and fade.
    final target = _historySlotCentre(slot);
    for (var i = 0; i < five.length; i++) {
      final c = _cards.remove(five[i]);
      if (c == null) continue;
      c
        ..interactive = false
        ..selected = false
        ..priority = 300 + i;
      c.moveTo(target + Vector2((i - 2) * 3.0, 0), duration: 0.42, delay: i * 0.03);
      c.resizeTo(Vector2(24, 34), duration: 0.42, delay: i * 0.03);
      world.add(FadeOutAndRemove(c, delay: 0.34, duration: 0.2));
    }
    _sync();
    world.add(TimerComponent(
      period: 0.6,
      removeOnFinish: true,
      onTick: () {
        _busy = false;
        _refreshButtons();
        if (state.isOver) overlays.add('end');
      },
    ));
  }

  // ------------------------------------------------------------- painting

  static const _ts = TextStyle(color: Palette.ink, fontSize: 14);

  void _paintTable(Canvas c, Vector2 s) {
    final r = s.toRect();
    c.drawRect(r, Paint()..shader = Gradient.linear(Offset.zero, Offset(0, s.y), [Palette.tableTop, Palette.tableBottom]));
    // Felt rings behind the hand.
    final ring = Paint()
      ..color = Palette.tableLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var k = 0; k < 3; k++) {
      c.drawOval(Rect.fromCenter(center: const Offset(w / 2, handY + 6), width: 430.0 + k * 40, height: 190.0 + k * 30), ring);
    }
  }

  void _paintHeader(Canvas c, Vector2 s) {
    final title = layoutText('FIFTY-TWO', const TextStyle(color: Palette.brass, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 4));
    title.paint(c, const Offset(16, 54));
    final date = layoutText(deal.label.toUpperCase(), const TextStyle(color: Palette.inkDim, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6));
    date.paint(c, Offset(s.x - 16 - date.width, 57));

    final score = layoutText('${state.total}', const TextStyle(color: Palette.ink, fontSize: 40, fontWeight: FontWeight.w900, height: 1));
    score.paint(c, const Offset(16, 84));
    final lab = layoutText('SCORE', const TextStyle(color: Palette.inkFaint, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2));
    lab.paint(c, Offset(20 + score.width, 112));

    // Par, and the par pace: where the planner bot stood after as many hands.
    final played = state.history.length;
    final pace = deal.parHands.take(played).fold(0, (a, b) => a + b);
    final diff = state.total - pace;
    final parT = layoutText('PAR ${deal.par}', const TextStyle(color: Palette.brass, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1));
    parT.paint(c, Offset(s.x - 16 - parT.width, 84));
    final paceText = played == 0 ? 'par pace 0' : 'par pace $pace  ${diff >= 0 ? '+' : ''}$diff';
    final paceT = layoutText(paceText,
        TextStyle(color: played == 0 ? Palette.inkFaint : (diff >= 0 ? Palette.good : Palette.bad), fontSize: 12, fontWeight: FontWeight.w700));
    paceT.paint(c, Offset(s.x - 16 - paceT.width, 108));

    final handN = layoutText('HAND ${math.min(played + 1, handsPerDeck)} OF $handsPerDeck',
        const TextStyle(color: Palette.inkDim, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6));
    handN.paint(c, Offset((s.x - handN.width) / 2, 112));
  }

  void _paintPeekFrame(Canvas c, Vector2 s) {
    final rr = RRect.fromRectAndRadius(s.toRect(), const Radius.circular(10));
    c.drawRRect(rr, Paint()..color = Palette.panel);
    c.drawRRect(
        rr,
        Paint()
          ..color = Palette.panelLine
          ..style = PaintingStyle.stroke);
    final lab = layoutText('NEXT 3 CARDS', const TextStyle(color: Palette.inkDim, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2));
    lab.paint(c, const Offset(14, 12));
    final deckLab = layoutText('DECK', const TextStyle(color: Palette.inkDim, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2));
    final dx = deckPos.x - 136;
    deckLab.paint(c, Offset(dx - deckLab.width / 2, 12));

    // Deck pile: stacked backs, thinner as it empties.
    final left = state.deckLeft;
    final layers = (left / 8).ceil().clamp(0, 5);
    for (var i = layers - 1; i >= 0; i--) {
      final r = Rect.fromCenter(center: Offset(dx - i * 0.8, peekY - 150 - i * 1.6), width: peekCard.x, height: peekCard.y);
      CardArtProxy.back(c, r);
    }
    if (left == 0) {
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(dx, peekY - 150), width: peekCard.x, height: peekCard.y), const Radius.circular(5)),
          Paint()
            ..color = Palette.panelLine
            ..style = PaintingStyle.stroke);
    }
    final count = layoutText('$left left', const TextStyle(color: Palette.inkDim, fontSize: 11, fontWeight: FontWeight.w700));
    count.paint(c, Offset(dx - count.width / 2, s.y - 22));
    final hint = layoutText('drawn next, in order', const TextStyle(color: Palette.inkFaint, fontSize: 10.5));
    hint.paint(c, Offset(14, s.y - 21));
  }

  Vector2 _historySlotCentre(int i) {
    final slotW = (w - 32 - 9 * 4) / 10;
    return Vector2(16 + i * (slotW + 4) + slotW / 2, 312 + 22);
  }

  static const _abbr = {
    HandCat.high: 'HI',
    HandCat.pair: 'PR',
    HandCat.twoPair: '2P',
    HandCat.trips: '3K',
    HandCat.straight: 'ST',
    HandCat.flush: 'FL',
    HandCat.fullHouse: 'FH',
    HandCat.quads: '4K',
    HandCat.straightFlush: 'SF',
    HandCat.royal: 'RF',
  };

  void _paintHistory(Canvas c, Vector2 s) {
    final slotW = (s.x - 9 * 4) / 10;
    for (var i = 0; i < 10; i++) {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(i * (slotW + 4), 0, slotW, s.y), const Radius.circular(6));
      final done = i < state.history.length;
      final current = i == state.history.length;
      c.drawRRect(r, Paint()..color = done ? const Color(0x40000000) : Palette.panel);
      c.drawRRect(
          r,
          Paint()
            ..color = current ? Palette.brass : Palette.panelLine
            ..style = PaintingStyle.stroke
            ..strokeWidth = current ? 1.4 : 1);
      if (done) {
        final h = state.history[i];
        final a = layoutText(_abbr[h.cat]!, TextStyle(color: _catColor(h.cat), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5));
        a.paint(c, Offset(r.left + (slotW - a.width) / 2, 6));
        final p = layoutText('${h.points}', const TextStyle(color: Palette.ink, fontSize: 14, fontWeight: FontWeight.w800));
        p.paint(c, Offset(r.left + (slotW - p.width) / 2, 20));
      } else {
        final n = layoutText('${i + 1}', const TextStyle(color: Palette.inkFaint, fontSize: 11, fontWeight: FontWeight.w700));
        n.paint(c, Offset(r.left + (slotW - n.width) / 2, (s.y - n.height) / 2));
      }
    }
  }

  static Color _catColor(HandCat c) => switch (c) {
        HandCat.high => Palette.inkFaint,
        HandCat.pair || HandCat.twoPair => Palette.inkDim,
        HandCat.trips || HandCat.straight => const Color(0xFF8FC7E8),
        HandCat.flush || HandCat.fullHouse => Palette.good,
        _ => Palette.brass,
      };

  OptionOdds? get _selectedOdds {
    if (_selected.length != playSize) return null;
    final key = _selected.toSet();
    for (final o in _odds) {
      if (o.option.play.every(key.contains)) return o;
    }
    return null;
  }

  void _paintOdds(Canvas c, Vector2 s) {
    final rr = RRect.fromRectAndRadius(s.toRect(), const Radius.circular(12));
    c.drawRRect(rr, Paint()..color = Palette.panel);
    c.drawRRect(
        rr,
        Paint()
          ..color = Palette.panelLine
          ..style = PaintingStyle.stroke);
    final head = layoutText('ODDS', const TextStyle(color: Palette.inkDim, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2));
    head.paint(c, const Offset(14, 12));

    if (state.isOver) {
      _line(c, 'Deck finished. The last 2 cards are leftovers.', 36, Palette.inkDim);
      return;
    }
    final o = _selectedOdds;
    if (o == null) {
      _line(c, 'Pick the 5 cards to play.', 34, Palette.ink, size: 16, bold: true);
      _line(c, 'The 2 you keep join the next 3 shown above,', 62, Palette.inkDim);
      _line(c, 'plus ${math.max(0, math.min(5, state.deckLeft) - peekSize)} unseen. This panel shows what that keep is worth.', 80, Palette.inkDim);
      _line(c, state.deckLeft == 0 ? 'Last hand: nothing more to draw.' : '${state.remaining.length - peekSize} unseen cards left in the deck.', 108, Palette.inkFaint);
      return;
    }

    final keep = o.option.keep.map(cardLabel).join(' ');
    // Line 1: what the play scores.
    final nowT = layoutText('${o.option.cat.label}  ·  ${o.option.now} pts',
        const TextStyle(color: Palette.ink, fontSize: 17, fontWeight: FontWeight.w900));
    nowT.paint(c, const Offset(14, 30));

    if (state.deckLeft == 0) {
      _line(c, 'Last hand: kept cards are leftovers and score nothing.', 62, Palette.inkDim);
      _meter(c, s, o.total / _bestTotal, 100);
      return;
    }
    _line(c, 'Keep $keep  →  next hand ≈ ${o.nextEv.toStringAsFixed(1)} pts', 58, Palette.inkDim);
    final tp = o.chanceAtLeast(HandCat.twoPair), st = o.chanceAtLeast(HandCat.straight);
    _line(c, 'Next hand: ${_pct(tp)} two pair or better  ·  ${_pct(st)} straight or better', 78, Palette.inkDim, size: 12);
    _meter(c, s, o.total / _bestTotal, 104);
  }

  /// The plan meter compares this play (points now + expected next hand)
  /// with the best play the planner can find this turn.
  void _meter(Canvas c, Vector2 s, double ratio, double y) {
    ratio = ratio.isFinite ? ratio.clamp(0, 1) : 0;
    final lab = layoutText('PLAN', const TextStyle(color: Palette.inkFaint, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2));
    lab.paint(c, Offset(14, y + 8));
    final bar = Rect.fromLTWH(56, y + 9, s.x - 56 - 64, 10);
    c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(5)), Paint()..color = const Color(0x33000000));
    final col = ratio >= 0.97 ? Palette.good : (ratio >= 0.85 ? Palette.brass : Palette.bad);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * ratio, bar.height), const Radius.circular(5)),
        Paint()..color = col);
    final word = ratio >= 0.97 ? 'strong' : (ratio >= 0.85 ? 'fair' : 'weak');
    final t = layoutText(word, TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w800));
    t.paint(c, Offset(s.x - 14 - t.width, y + 6));
  }

  void _line(Canvas c, String text, double y, Color color, {double size = 13, bool bold = false}) {
    final t = layoutText(text, _ts.copyWith(color: color, fontSize: size, fontWeight: bold ? FontWeight.w900 : FontWeight.w500),
        maxWidth: w - 32 - 28);
    t.paint(c, Offset(14, y));
  }

  static String _pct(double p) => '${(p * 100).round()}%';

  void _paintSelection(Canvas c, Vector2 s) {
    if (state.isOver) return;
    String text;
    Color col = Palette.inkDim;
    if (_selected.isEmpty) {
      text = 'Tap 5 cards to play them as a poker hand';
    } else if (_selected.length < playSize) {
      text = '${_selected.length} of 5 picked';
    } else {
      final p = state.preview(_selected);
      text = '${p.cat.label} for ${p.points}';
      col = Palette.ink;
    }
    final t = layoutText(text, TextStyle(color: col, fontSize: 13, fontWeight: FontWeight.w700), maxWidth: s.x, align: TextAlign.center);
    t.paint(c, Offset((s.x - t.width) / 2, 4));
  }

  // ------------------------------------------------------------- results

  static const _emoji = {
    HandCat.high: '⬛',
    HandCat.pair: '⬜',
    HandCat.twoPair: '🟫',
    HandCat.trips: '🟨',
    HandCat.straight: '🟧',
    HandCat.flush: '🟦',
    HandCat.fullHouse: '🟩',
    HandCat.quads: '🟪',
    HandCat.straightFlush: '🟥',
    HandCat.royal: '🟥',
  };

  String shareText() {
    final diff = state.total - deal.par;
    final grid = state.history.map((h) => _emoji[h.cat]).join();
    return 'Fifty-Two · ${deal.label} · ${deal.rule.title}\n'
        '${state.total} (par ${deal.par}, ${diff >= 0 ? '+' : ''}$diff)\n$grid';
  }
}

/// Small indirection so the HUD can draw a card back without a component.
abstract final class CardArtProxy {
  static void back(Canvas c, Rect r) {
    c.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 2)), const Radius.circular(5)), Paint()..color = const Color(0x44000000));
    CardArt.draw(c, r, faceUp: false);
  }
}

