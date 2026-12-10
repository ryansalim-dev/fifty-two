import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight, TextAlign;

import '../art/card_art.dart';
import '../art/palette.dart';
import '../art/table.dart';
import '../art/themes.dart';
import '../art/suits.dart';
import '../engine/bounties.dart';
import '../engine/cards.dart';
import '../engine/daily.dart';
import '../engine/game_state.dart';
import '../engine/perks.dart';
import '../engine/planner.dart';
import '../engine/rng.dart';
import '../engine/scoring.dart';
import '../engine/tutorial.dart';
import 'card_component.dart';
import 'coach.dart';
import 'fx.dart';
import 'haptics.dart';
import 'sound.dart';
import 'ui.dart';

enum SortMode { dealt, rank, suit }

enum GameMode { daily, tour, practice, tutorial }

/// Steps of the guided first deal.
enum _T { hand, pick1, play1, peek, bounty, burn, pick2, play2, wrap, done }

/// The table, laid out on a fixed 390 x 844 canvas (an iPhone in points) and
/// letterboxed on other sizes.
class FiftyTwoGame extends FlameGame {
  FiftyTwoGame({required this.deal, required this.mode, this.onFinished, this.onMenu, this.onHelp, this.onScore, this.onTutorialDone, this.onMoves})
      : super(camera: CameraComponent.withFixedResolution(width: 390, height: 844));

  Deal deal;
  final GameMode mode;
  late GameState state;

  /// Called once the last hand's animations finish.
  final void Function(FiftyTwoGame game)? onFinished;
  final void Function()? onMenu;
  final void Function()? onHelp;

  /// Tapping the score plaque: the hands played so far this deal.
  final void Function()? onScore;

  /// Called when the guided first deal hands over to free play.
  final void Function()? onTutorialDone;

  /// Called after every burn and play with the deal's moves so far, so the
  /// app can save them and resume this deal after a restart.
  final void Function(List<Move52> moves)? onMoves;

  /// Fast animations: the whole table runs this much quicker.
  static bool fast = false;
  static const double fastSpeed = 1.7;

  /// Burns and plays of this deal so far, in order.
  final List<Move52> moves = [];

  static const double w = 390;
  static const double h = 844;
  static final Vector2 handCard = Vector2(74, 104);
  static const double handY = 618; // card centres
  static const double trayX = 124, trayY = 166, trayW = 250, trayH = 132;
  static const double peekY = trayY + 70;
  static final Vector2 deckPos = Vector2(trayX + trayW - 36, peekY);
  static const double bountyY = 308, historyY = 366, oddsY = 414, oddsH = 112;
  static const double stageY = 470;

  final Map<CardId, CardComponent> _cards = {};
  final List<CardId> _selected = [];
  List<OptionOdds> _odds = const [];
  double _bestTotal = 1;
  SortMode sort = SortMode.dealt;
  bool _busy = false;
  bool _showTracker = false;
  double _shownScore = 0;
  double _clock = 0;
  double _shake = 0;
  String? _tip;
  double _tipT = 0;
  bool _dragOverTray = false;
  final List<double> _bountyFlash = [0, 0, 0, 0];

  late Button _playButton;
  late Button _sortButton;
  late Button _burnButton;
  late RuleCardComponent _ruleCard;
  late final Sparks sparks = Sparks()..priority = 920;
  late final Coach coach = Coach(Vector2(w, h));

  // The guided first deal (GameMode.tutorial).
  TutorialPlan? _plan;
  _T _step = _T.done;

  @override
  Color backgroundColor() => Looks.tableLook.deep;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    _buildStatic();
    _startDeal(deal);
  }

  Vector2 get _peekCard {
    final n = state.peekCount;
    const avail = trayW - 20 - 66.0;
    final cw = math.min(52.0, (avail - (n - 1) * 6) / n);
    return Vector2(cw, cw * CardArt.aspect);
  }

  void _buildStatic() {
    world.add(Painted(position: Vector2.zero(), size: Vector2(w, h), painter: _paintTable)..priority = -10);
    world.add(Painted(position: Vector2.zero(), size: Vector2(w, 160), painter: _paintHud));
    world.add(_Tap(Vector2(14, 44), Vector2(40, 40), () => onMenu?.call(), _paintMenuIcon));
    world.add(_Tap(Vector2(w - 54, 44), Vector2(40, 40), () => onHelp?.call(), _paintHelpIcon));
    world.add(_Tap(Vector2(16, 90), Vector2(124, 62), () {
      if (onScore == null) return;
      Haptics.tap();
      onScore!();
    }, (_, _) {}));
    _ruleCard = RuleCardComponent(deal.rule, position: Vector2(16, trayY), size: Vector2(96, trayH));
    world.add(_ruleCard);
    world.add(Painted(position: Vector2(trayX, trayY), size: Vector2(trayW, trayH), painter: _paintTray)..priority = -1);
    world.add(_Tap(Vector2(16, bountyY), Vector2(w - 32, 50), _tapBounties, _paintBounties));
    world.add(Painted(position: Vector2(16, historyY), size: Vector2(w - 32, 40), painter: _paintHistory));
    world.add(_Tap(Vector2(16, oddsY), Vector2(w - 32, oddsH), () {
      _showTracker = !_showTracker;
      Haptics.tap();
    }, _paintOdds));
    world.add(Painted(position: Vector2(16, 682), size: Vector2(w - 32, 32), painter: _paintSelection)..priority = 500);
    _sortButton = Button('SORT', position: Vector2(16, 730), size: Vector2(74, 52), onPressed: _cycleSort, primary: false);
    _burnButton = Button('BURN',
        position: Vector2(98, 730),
        size: Vector2(104, 52),
        onPressed: _burnSelected,
        style: ButtonStyle52.ember,
        icon: (c, at, on) => Icons52.flame(c, at, 18, lit: on, flicker: _clock));
    _playButton = Button('PLAY 5', position: Vector2(210, 730), size: Vector2(w - 226, 52), onPressed: _play);
    world.addAll([_sortButton, _burnButton, _playButton, sparks, coach]);
  }

  void _startDeal(Deal d) {
    deal = d;
    _ruleCard.rule = d.rule;
    for (final c in _cards.values) {
      c.removeFromParent();
    }
    _cards.clear();
    _selected.clear();
    moves.clear();
    _shownScore = 0;
    state = GameState(seed: d.seed, rule: d.rule, loadout: d.loadout);
    _plan = mode == GameMode.tutorial ? TutorialPlan.forSeed(d.seed, d.rule) : null;
    _step = _plan == null ? _T.done : _T.hand;
    coach.hide();
    _sync(initial: true);
    Haptics.light();
    if (_plan != null) _after(1.1, _coachShow);
  }

  void _after(double s, void Function() f) =>
      world.add(TimerComponent(period: s, removeOnFinish: true, onTick: f));

  void restart() => _startDeal(deal);

  // ------------------------------------------------------------- scripting
  // Used by scripted launches (screenshots) and handy for debugging.

  /// Play [hands] hands as the par bot, instantly.
  void autoplay(int hands) {
    for (var i = 0; i < hands && !state.isOver; i++) {
      final m = botMove!;
      if (m.burn != null) state.burn(m.burn!);
      state.play(m.odds.option.play);
    }
    for (final c in _cards.values) {
      c.removeFromParent();
    }
    _cards.clear();
    _selected.clear();
    _shownScore = state.total.toDouble();
    _sync(initial: true);
  }

  /// Replay saved [saved] moves instantly: resume a deal after a restart.
  /// Stops at the first move that no longer fits.
  void resume(List<Move52> saved) {
    for (final m in saved) {
      if (state.isOver) break;
      if (m.burn != null) {
        if (!state.canBurn || !state.hand.contains(m.burn)) break;
        state.burn(m.burn!);
      } else {
        final play = m.play!;
        if (play.length != state.playCount || !play.every(state.hand.contains)) break;
        state.play(play);
      }
      moves.add(m);
    }
    for (final c in _cards.values) {
      c.removeFromParent();
    }
    _cards.clear();
    _selected.clear();
    _shownScore = state.total.toDouble();
    _sync(initial: true);
  }

  /// The par bot's move here, or null at the end.
  Move? get botMove => state.isOver ? null : state.botMove(Rng(state.seed + state.turn));

  /// The cards picked right now.
  List<CardId> get selected => List.unmodifiable(_selected);

  /// Select exactly these cards.
  void selectCards(List<CardId> cards) {
    final inHand = state.hand.toSet();
    _selected
      ..clear()
      ..addAll(cards.where(inHand.contains));
    for (final c in _cards.values) {
      c.selected = _selected.contains(c.card);
    }
    _refreshButtons();
    _coachSelection();
  }

  /// Play the selected cards (scripted scenes).
  void playSelected() => _play();

  /// The best play of the current hand with no burn, by the hint planner.
  List<CardId> get bestPlay {
    final o = _odds.isEmpty ? null : _odds.reduce((a, b) => b.total > a.total ? b : a);
    return o?.option.play ?? const [];
  }

  /// Make the bot's move with the full animation.
  void botPlayAnimated() {
    final m = botMove;
    if (m == null) return;
    if (m.burn != null) _burn(m.burn!);
    selectCards(m.odds.option.play);
    _play();
  }

  set showTracker(bool v) => _showTracker = v;

  /// Burn a card with the full animation.
  void burnCard(CardId c) {
    if (state.canBurn && state.hand.contains(c)) _burn(c);
  }

  void loadDeal(Deal d) => _startDeal(d);

  @override
  void update(double dt) {
    if (fast) dt *= fastSpeed;
    super.update(dt);
    _clock += dt;
    // Score counts up toward the real total.
    final target = state.total.toDouble();
    if (_shownScore < target) _shownScore = math.min(target, _shownScore + math.max(30, (target - _shownScore) * 4) * dt);
    if (_shownScore > target) _shownScore = target;
    for (var i = 0; i < _bountyFlash.length; i++) {
      _bountyFlash[i] = math.max(0, _bountyFlash[i] - dt);
    }
    if (_tipT > 0) {
      _tipT -= dt;
      if (_tipT <= 0) _tip = null;
    }
    // Screen shake for big hands.
    if (_shake > 0) {
      _shake = math.max(0, _shake - dt * 2.5);
      final a = _shake * 7;
      camera.viewfinder.position = Vector2(math.sin(_clock * 71) * a, math.cos(_clock * 53) * a);
    } else if (camera.viewfinder.position != Vector2.zero()) {
      camera.viewfinder.position = Vector2.zero();
    }
    _burnButton.icon = (c, at, on) => Icons52.flame(c, at, 18, lit: on, flicker: _clock);
    if (_plan != null) {
      final want = _coachCards;
      final g = 0.55 + 0.45 * math.sin(_clock * 5);
      for (final id in state.hand) {
        final c = _cards[id];
        if (c == null) continue;
        c.glow = want.contains(id) && !c.selected ? g : 0;
        // Fade the cards the lesson doesn't use, so the glowing ones stand out.
        c.shade = want.isEmpty || want.contains(id) ? 0 : 1;
      }
    }
  }

  // ------------------------------------------------------------- layout

  List<CardId> get _displayHand {
    final hd = List<CardId>.of(state.hand);
    switch (sort) {
      case SortMode.dealt:
        break;
      case SortMode.rank:
        hd.sort((a, b) => rankOf(a) != rankOf(b) ? rankOf(a) - rankOf(b) : suitOf(a) - suitOf(b));
      case SortMode.suit:
        hd.sort((a, b) => suitOf(a) != suitOf(b) ? suitOf(a) - suitOf(b) : rankOf(a) - rankOf(b));
    }
    return hd;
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

  Vector2 _peekSlot(int i) {
    final pc = _peekCard;
    return Vector2(trayX + 10 + pc.x / 2 + i * (pc.x + 6), peekY + 4);
  }

  /// Bring every card component in line with [state], animating moves.
  void _sync({bool initial = false, double dealDelay = 0}) {
    final hand = _displayHand;
    final peek = state.peek;
    final live = {...hand, ...peek};
    final pc = _peekCard;

    for (final id in _cards.keys.toList()) {
      if (!live.contains(id)) _cards.remove(id)?.removeFromParent();
    }

    var dealt = 0;
    for (var i = 0; i < hand.length; i++) {
      final id = hand[i];
      final slot = _handSlot(i, hand.length);
      var c = _cards[id];
      if (c == null) {
        c = CardComponent(id, size: pc.clone(), faceUp: false)..position = deckPos.clone();
        _cards[id] = c;
        world.add(c);
        c.flipUp();
        _after(dealDelay + dealt * 0.06 + 0.01, Sound.deal);
        c.resizeTo(handCard.clone(), delay: dealDelay + dealt * 0.06);
        c.moveTo(slot, delay: dealDelay + dealt * 0.06, duration: 0.38);
        dealt++;
      } else {
        if (c.size != handCard) c.resizeTo(handCard.clone(), delay: 0.02);
        c.moveTo(slot, delay: 0.04);
      }
      c
        ..onTap = _toggle
        ..onDragBegin = _dragBegin
        ..onDragMove = _dragMove
        ..onDrop = _drop
        ..onSwipeBegin = _swipeBegin
        ..onSwipe = _swipe
        ..draggable = true
        ..priority = 100 + i
        ..interactive = !state.isOver
        ..selected = _selected.contains(id);
    }
    for (var i = 0; i < peek.length; i++) {
      final id = peek[i];
      var c = _cards[id];
      if (c == null) {
        c = CardComponent(id, size: pc.clone(), faceUp: false)..position = deckPos.clone();
        _cards[id] = c;
        world.add(c);
        c.flipUp();
      } else if (c.size != pc) {
        c.resizeTo(pc.clone());
      }
      c
        ..priority = 50 + i
        ..interactive = false
        ..draggable = false;
      c.moveTo(_peekSlot(i), delay: dealDelay + 0.25 + i * 0.06);
    }

    _odds = state.isOver ? const [] : state.odds();
    _bestTotal = _odds.isEmpty ? 1 : _odds.map((o) => o.total).reduce(math.max);
    if (_bestTotal <= 0) _bestTotal = 1;
    _refreshButtons();
  }

  void _refreshButtons() {
    final n = state.playCount;
    final gate = _step == _T.done || _step == _T.play1 || _step == _T.play2;
    _playButton
      ..enabled = !_busy && _fullPick && gate
      ..pulse = _fullPick
      ..label = state.isOver ? 'DECK DONE' : (_selected.length == n ? 'PLAY $n' : 'PICK ${n - _selected.length} MORE');
    _sortButton.label = switch (sort) {
      SortMode.dealt => 'SORT',
      SortMode.rank => 'RANK',
      SortMode.suit => 'SUIT',
    };
    final canBurn = state.canBurn;
    _burnButton
      ..enabled = !_busy && canBurn && _selected.length == 1 && _burnAllowed(_selected.first)
      ..label = !canBurn
          ? (state.burnsLeft == 0 ? 'NO BURNS' : 'BURNED')
          : (_selected.length == 1 ? 'BURN ${state.burnsLeft}' : 'BURN');
  }

  void _say(String tip, {double seconds = 2.4}) {
    _tip = tip;
    _tipT = seconds;
  }

  // ------------------------------------------------------------- input

  void _toggle(CardComponent c) {
    if (_busy) return;
    if (!_cardAllowed(c.card)) {
      Haptics.light();
      return;
    }
    if (_selected.contains(c.card)) {
      _selected.remove(c.card);
      c.selected = false;
    } else if (_selected.length < state.playCount) {
      _selected.add(c.card);
      c.selected = true;
    }
    Haptics.tap();
    Sound.tap();
    _refreshButtons();
    _coachSelection();
  }

  // Swipe across the hand to pick (or unpick) several cards in one drag. The
  // first card decides which: a swipe from an unpicked card picks.
  bool _swipePicks = true;
  final Set<CardId> _swiped = {};

  void _swipeBegin(CardComponent c) {
    _swiped
      ..clear()
      ..add(c.card);
    _swipePicks = !_selected.contains(c.card);
    _toggle(c);
  }

  void _swipe(Vector2 at) {
    if (_busy) return;
    if (at.y < handY - handCard.y * 0.9 || at.y > handY + handCard.y * 0.7) return;
    CardComponent? hit;
    // Topmost card under the finger (later cards overlap earlier ones).
    for (final id in _displayHand) {
      final c = _cards[id];
      if (c == null) continue;
      if ((at.x - c.position.x).abs() <= c.size.x / 2) hit = c;
    }
    if (hit == null || !_swiped.add(hit.card)) return;
    if (_selected.contains(hit.card) != _swipePicks) _toggle(hit);
  }

  void _cycleSort() {
    Sound.button();
    sort = SortMode.values[(sort.index + 1) % SortMode.values.length];
    final hand = _displayHand;
    for (var i = 0; i < hand.length; i++) {
      _cards[hand[i]]
        ?..priority = 100 + i
        ..moveTo(_handSlot(i, hand.length), duration: 0.22);
    }
    _refreshButtons();
  }

  /// A full pick: exactly the cards the next play takes.
  bool get _fullPick => !state.isOver && state.playCount > 0 && _selected.length == state.playCount;

  Rect get _trayRect => const Rect.fromLTWH(trayX, trayY, trayW, trayH);

  void _dragBegin(CardComponent c) {
    if (!state.canBurn) _say(state.burnsLeft == 0 ? 'No burns left this deck' : 'One burn per hand');
    if (state.canBurn && !_burnAllowed(c.card)) _say('Not yet: follow the guide for now');
    Haptics.tap();
  }

  void _dragMove(CardComponent c) {
    final over = state.canBurn &&
        !_busy &&
        _burnAllowed(c.card) &&
        _trayRect.inflate(10).contains(Offset(c.position.x, c.position.y));
    if (over != _dragOverTray) {
      _dragOverTray = over;
      if (over) {
        Haptics.tap();
        Sound.tap();
      }
    }
  }

  void _drop(CardComponent c) {
    final over = _dragOverTray;
    _dragOverTray = false;
    if (over && state.canBurn && !_busy && _burnAllowed(c.card)) {
      _burn(c.card);
    } else {
      c.snapHome();
    }
  }

  void _burnSelected() {
    if (_selected.length == 1 && state.canBurn && !_busy && _burnAllowed(_selected.first)) _burn(_selected.first);
  }

  void _burn(CardId card) {
    _selected.remove(card);
    final costs = state.nextBurnCosts;
    moves.add(Move52.burn(card));
    onMoves?.call(List.of(moves));
    final top = state.peek.first;
    state.burn(card);
    final comp = _cards.remove(card);
    if (comp != null) {
      comp
        ..interactive = false
        ..selected = false
        ..priority = 450;
      final at = _peekSlot(0);
      comp.moveTo(at + Vector2(0, -6), duration: 0.22);
      comp.resizeTo(_peekCard, duration: 0.22);
      world.add(TimerComponent(
          period: 0.2,
          removeOnFinish: true,
          onTick: () {
            Sound.burn();
            sparks.flare(Rect.fromCenter(center: Offset(at.x, at.y), width: _peekCard.x + 10, height: _peekCard.y));
            sparks.burst(at, count: 18, colors: const [Color(0xFFFFD66B), Color(0xFFF2762E)], speed: 140, gravity: -30);
            world.add(BurnAway(comp));
          }));
    }
    final incoming = _cards[top];
    if (incoming != null) {
      world.add(Ring(incoming.position.clone(), color: Palette.ember, maxR: 40));
    }
    Haptics.medium();
    _say(costs
        ? 'Burned ${cardLabel(card)}: the last hand is now short'
        : state.kindleThisHand > 0
            ? 'Kindling +$kindlePoints: burned ${cardLabel(card)}, took ${cardLabel(top)}'
            : 'Burned ${cardLabel(card)}, took ${cardLabel(top)}');
    _sync();
    if (_step == _T.burn) {
      coach.hide();
      _step = _T.pick2;
      _after(0.9, _coachShow);
    }
  }

  void _play() {
    if (_busy || !_fullPick) return;
    _busy = true;
    final cards = List<CardId>.of(_selected);
    // Show the hand in the order it reads best.
    cards.sort((a, b) => rankOf(a) - rankOf(b));
    _selected.clear();
    final slot = state.turn;
    final result = state.play(cards);
    moves.add(Move52.play(cards));
    onMoves?.call(List.of(moves));
    final big = result.cat.index >= HandCat.fullHouse.index;
    Sound.cardsDown();
    if (_step == _T.play1 || _step == _T.play2) coach.hide();

    // The hand flies to the middle of the table, holds for a beat with its
    // call-out, then gathers into its history slot.
    final stageCard = Vector2(62, 87);
    final target = _historySlotCentre(slot);
    for (var i = 0; i < cards.length; i++) {
      final c = _cards.remove(cards[i]);
      if (c == null) continue;
      final at = Vector2(w / 2 + (i - (cards.length - 1) / 2) * 66, stageY + 10);
      c
        ..interactive = false
        ..selected = false
        ..priority = 300 + i;
      c.moveTo(at, duration: 0.3, delay: i * 0.03);
      c.resizeTo(stageCard.clone(), duration: 0.3, delay: i * 0.03);
      world.add(TimerComponent(
          period: 0.95 + i * 0.03,
          removeOnFinish: true,
          onTick: () {
            c.moveTo(target + Vector2((i - 2) * 3.0, 0), duration: 0.36);
            c.resizeTo(Vector2(24, 34), duration: 0.36);
            world.add(FadeOutAndRemove(c, delay: 0.26, duration: 0.18));
          }));
    }
    world.add(TimerComponent(
        period: 0.32,
        removeOnFinish: true,
        onTick: () {
          final color = _catColor(result.cat);
          world.add(HandBanner(result.cat.label, result.base, Vector2(w / 2, stageY - 66),
              tint: result.cat == HandCat.high ? Palette.inkDim : color, big: big));
          if (result.base > 0) Sound.chips(result.base);
          if (big) Sound.bigHand();
          if (result.base > 0) {
            sparks.burst(Vector2(w / 2, stageY), count: big ? 70 : 26, speed: big ? 300 : 180, colors: [color, Palette.brass]);
          }
          if (big) _shake = 1;
          big ? Haptics.heavy() : Haptics.medium();
          if (result.kindle > 0) {
            world.add(FloatText('KINDLING +${result.kindle}', Vector2(w / 2, stageY + 40),
                color: Palette.emberHot, fontSize: 16, boundsWidth: w));
          }
          for (var k = 0; k < result.hits.length; k++) {
            final bi = result.hits[k];
            final chip = _bountyChipCentre(bi);
            world.add(TimerComponent(
                period: 0.35 + k * 0.3,
                removeOnFinish: true,
                onTick: () {
                  _bountyFlash[bi] = 1.2;
                  Sound.bounty();
                  sparks.burst(chip, count: 40, speed: 220, colors: const [Color(0xFFF0C24B), Color(0xFFFFF3C4), Color(0xFF6FD3A8)]);
                  world.add(Ring(chip, maxR: 60, stroke: 4));
                  world.add(FloatText('BOUNTY +${state.bounties[bi].reward}', chip + Vector2(0, -20),
                      color: Palette.bounty, fontSize: 18, boundsWidth: w));
                  Haptics.heavy();
                }));
          }
        }));
    // The next cards come in once the stage is clear.
    world.add(TimerComponent(
        period: 0.9,
        removeOnFinish: true,
        onTick: () {
          _sync(dealDelay: 0.05);
        }));
    world.add(TimerComponent(
      period: state.isOver ? 1.6 : 1.3,
      removeOnFinish: true,
      onTick: () {
        _busy = false;
        _refreshButtons();
        if (_step == _T.play1) {
          _step = _T.peek;
          _coachShow();
        } else if (_step == _T.play2) {
          _step = _T.wrap;
          _after(0.6 + 0.3 * result.hits.length, _coachShow);
        }
        if (state.isOver) {
          if (state.total >= deal.par) sparks.confetti(w);
          onFinished?.call(this);
        }
      },
    ));
    _refreshButtons();
  }

  void _tapBounties() {
    if (state.bounties.isEmpty) return;
    final b = state.bounties;
    _say([for (var i = 0; i < b.length; i++) '${b[i].title} +${b[i].reward}'].join('  ·  '), seconds: 4);
    Haptics.tap();
  }

  // ------------------------------------------------------------- guided deal

  bool get tutorialActive => _step != _T.done;

  /// The guided deal's plan (scripted scenes).
  TutorialPlan? get tutorialPlan => _plan;

  bool _cardAllowed(CardId c) => switch (_step) {
        _T.done => true,
        _T.pick1 || _T.play1 => _plan!.firstPlay.contains(c),
        _T.pick2 || _T.play2 => _plan!.bountyPlay.contains(c),
        _T.burn => c == _plan!.burn,
        _ => false,
      };

  bool _burnAllowed(CardId c) => _step == _T.done || (_step == _T.burn && c == _plan!.burn);

  /// Glowing cards: the ones the current step asks for.
  Set<CardId> get _coachCards => switch (_step) {
        _T.pick1 => _plan!.firstPlay.toSet(),
        _T.pick2 => _plan!.bountyPlay.toSet(),
        _T.burn => {_plan!.burn},
        _ => const {},
      };

  void _coachSelection() {
    if (_plan == null) return;
    final want = switch (_step) {
      _T.pick1 || _T.play1 => _plan!.firstPlay,
      _T.pick2 || _T.play2 => _plan!.bountyPlay,
      _ => null,
    };
    if (want == null) return;
    final full = _selected.length == want.length && want.every(_selected.contains);
    final next = switch (_step) {
      _T.pick1 when full => _T.play1,
      _T.play1 when !full => _T.pick1,
      _T.pick2 when full => _T.play2,
      _T.play2 when !full => _T.pick2,
      _ => _step,
    };
    if (next != _step) {
      _step = next;
      _refreshButtons();
      _coachShow();
    }
  }

  Rect _cardRect(CardId id) {
    final c = _cards[id];
    if (c == null) return Rect.zero;
    return Rect.fromCenter(center: Offset(c.position.x, c.position.y), width: c.size.x + 10, height: c.size.y + 10);
  }

  static const Rect _handArea = Rect.fromLTWH(10, 548, w - 20, 130);

  Rect _buttonRect(Button b) => Rect.fromLTWH(b.position.x, b.position.y, b.size.x, b.size.y).inflate(6);

  void _coachShow() {
    final plan = _plan;
    if (plan == null) return;
    final b = plan.bounties.isEmpty ? null : state.bounties[plan.bounties.first];
    final extra = plan.bounties.length > 1 ? ' It pays ${plan.bounties.length} bounties at once.' : '';
    switch (_step) {
      case _T.hand:
        coach.show(
          title: 'Your first deal',
          body: 'You hold 7 cards. Each turn you play 5 of them as a poker hand, keep 2, and draw back up to 7. '
              'Ten hands use the whole deck: no reshuffle.',
          bubbleY: 330,
          spots: () => [_handArea],
          onContinue: () {
            _step = _T.pick1;
            _coachShow();
          },
        );
      case _T.pick1:
        coach.show(
          title: 'Pick a hand',
          body: 'Tap the 5 glowing cards. Together they make ${_a(plan.firstCat.label)}.',
          bubbleY: 400,
          spots: () => [_handArea],
        );
      case _T.play1:
        coach.show(
          title: 'Play it',
          body: 'Tap PLAY. The 2 cards you don\'t play stay in your hand for later.',
          bubbleY: 410,
          spots: () => [_buttonRect(_playButton)],
        );
      case _T.peek:
        coach.show(
          title: 'The peek',
          body: 'These are the next ${state.peekCount} cards in the deck, in order. Whenever you draw, you get exactly these, '
              'so you can plan ahead.',
          bubbleY: 318,
          spots: () => [_trayRect.inflate(4)],
          onContinue: () {
            _step = _T.bounty;
            _coachShow();
          },
        );
      case _T.bounty:
        coach.show(
          title: 'Bounties',
          body: 'Each deal has ${state.bounties.length} bounties. Each pays once, on top of the hand. '
              '${b == null ? '' : '${b.title} is worth +${b.reward}, and the ${cardLabel(plan.takes)} on top of the peek could get you there.'}',
          bubbleY: 372,
          spots: () => [const Rect.fromLTWH(16, bountyY, w - 32, 50).inflate(4), _cardRect(plan.takes)],
          onContinue: () {
            _step = _T.burn;
            _refreshButtons();
            _coachShow();
          },
        );
      case _T.burn:
        coach.show(
          title: 'Burn a card',
          body: 'Drag the ${cardLabel(plan.burn)} onto the peek, or tap it and then BURN. It leaves the game and the '
              '${cardLabel(plan.takes)} takes its place. One burn per hand, 3 per deck.',
          bubbleY: 372,
          spots: () => [_handArea, _trayRect.inflate(4), _buttonRect(_burnButton)],
        );
      case _T.pick2:
        coach.show(
          title: 'Go for the bounty',
          body: 'Now tap the 5 glowing cards: ${_a(plan.bountyCat.label)}.$extra',
          bubbleY: 400,
          spots: () => [_handArea],
        );
      case _T.play2:
        coach.show(
          title: 'Collect it',
          body: 'Tap PLAY to score the hand and the bounty.',
          bubbleY: 410,
          spots: () => [_buttonRect(_playButton)],
        );
      case _T.wrap:
        coach.show(
          title: 'Beat par',
          body: 'Par is what our bot scores on this exact deal: ${deal.par}. You have ${state.burnsLeft} burns left: '
              '${state.burnsUsed < freeBurns ? 'the next one is free, ' : ''}'
              'but a third burn makes your last hand 4 cards. The rest of the deal is yours.',
          bubbleY: 182,
          spots: () => [const Rect.fromLTWH(12, 86, w - 24, 80)],
          continueLabel: 'TAP TO PLAY ON',
          onContinue: () {
            _step = _T.done;
            coach.hide();
            _refreshButtons();
            onTutorialDone?.call();
          },
        );
      case _T.done:
        coach.hide();
    }
  }

  static String _a(String label) {
    final l = label.toLowerCase();
    return '${'aeiou'.contains(l[0]) ? 'an' : 'a'} $l';
  }

  // ------------------------------------------------------------- painting

  static const _ts = TextStyle(color: Palette.ink, fontSize: 14);

  void _paintTable(Canvas c, Vector2 s) => TableArt.drawCached(c, Size(s.x, s.y));

  void _paintMenuIcon(Canvas c, Vector2 s) {
    _roundIcon(c, s);
    final p = Paint()
      ..color = Palette.ink
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = -1; i <= 1; i++) {
      c.drawLine(Offset(13, 20 + i * 6.0), Offset(27, 20 + i * 6.0), p);
    }
  }

  void _paintHelpIcon(Canvas c, Vector2 s) {
    _roundIcon(c, s);
    final t = layoutText('?', const TextStyle(color: Palette.ink, fontSize: 19, fontWeight: FontWeight.w900));
    t.paint(c, Offset((s.x - t.width) / 2, (s.y - t.height) / 2));
  }

  void _roundIcon(Canvas c, Vector2 s) {
    final ctr = Offset(s.x / 2, s.y / 2);
    c.drawCircle(ctr + const Offset(0, 2), 17, Paint()..color = const Color(0x55000000));
    c.drawCircle(ctr, 17, Paint()..color = const Color(0xCC0D2328));
    c.drawCircle(
        ctr,
        17,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Palette.brass.withValues(alpha: 0.6));
  }

  void _plaque(Canvas c, Rect r) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(14));
    c.drawRRect(rr.shift(const Offset(0, 3)), Paint()..color = const Color(0x66000000));
    c.drawRRect(
        rr, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, const [Color(0xF0142F35), Color(0xF00A1C21)]));
    c.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Palette.brass.withValues(alpha: 0.7));
    c.drawRRect(
        rr.deflate(3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = Palette.brass.withValues(alpha: 0.25));
  }

  void _paintHud(Canvas c, Vector2 s) {
    // Deal label and perks in the top bar.
    final label = layoutText(deal.label.toUpperCase(),
        const TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2.2));
    label.paint(c, Offset((s.x - label.width) / 2, 50));
    final sub = deal.loadout.perks.isEmpty
        ? deal.rule.title
        : [for (final p in Perk.values) if (deal.loadout.has(p)) p.title].join(' · ');
    var subT = layoutText(sub, const TextStyle(color: Palette.inkDim, fontSize: 10.5, fontWeight: FontWeight.w700),
        maxWidth: s.x - 120, align: TextAlign.center);
    var subY = 68.0;
    if (subT.height > 16) {
      // A long perk list: two tight lines that stay clear of the plaques.
      subT = layoutText(sub, const TextStyle(color: Palette.inkDim, fontSize: 9.5, fontWeight: FontWeight.w700, height: 1.05),
          maxWidth: s.x - 116, align: TextAlign.center);
      subY = 65;
    }
    subT.paint(c, Offset((s.x - subT.width) / 2, subY));

    // Score plaque.
    const sr = Rect.fromLTWH(16, 90, 124, 62);
    _plaque(c, sr);
    final lab = layoutText('SCORE', const TextStyle(color: Palette.inkFaint, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2.4));
    lab.paint(c, const Offset(30, 98));
    final score = layoutText('${_shownScore.round()}',
        const TextStyle(color: Palette.ink, fontSize: 32, fontWeight: FontWeight.w900, height: 1));
    score.paint(c, const Offset(29, 112));
    // A small list mark: tap the plaque for the hands played.
    final mark = Paint()
      ..color = Palette.inkFaint
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final y = 100.0 + i * 4.5;
      c.drawCircle(Offset(sr.right - 23, y), 1, Paint()..color = Palette.inkFaint);
      c.drawLine(Offset(sr.right - 19, y), Offset(sr.right - 12, y), mark);
    }

    // Par plaque, with par pace: where par stood after as many hands.
    const pr = Rect.fromLTWH(w - 140, 90, 124, 62);
    _plaque(c, pr);
    final played = state.history.length;
    final pace = deal.pace(played);
    final diff = state.total - pace;
    final parLab = layoutText(mode == GameMode.tour ? 'TOUR PAR' : 'PAR',
        const TextStyle(color: Palette.inkFaint, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2.4));
    parLab.paint(c, Offset(pr.right - 14 - parLab.width, 98));
    final parT = layoutText('${deal.par}', const TextStyle(color: Palette.brass, fontSize: 32, fontWeight: FontWeight.w900, height: 1));
    parT.paint(c, Offset(pr.right - 14 - parT.width, 112));

    // Middle: hand counter, pips, and the pace call.
    final mid = (sr.right + pr.left) / 2;
    final handN = layoutText('HAND ${math.min(played + 1, handsPerDeck)}/$handsPerDeck',
        const TextStyle(color: Palette.ink, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.6));
    handN.paint(c, Offset(mid - handN.width / 2, 96));
    for (var i = 0; i < handsPerDeck; i++) {
      final x = mid - 45 + i * 10.0;
      final done = i < played;
      c.drawCircle(
          Offset(x, 120),
          done || i == played ? 3.2 : 2.6,
          Paint()
            ..color = done
                ? (state.history[i].bonus > 0 ? Palette.bounty : Palette.brass)
                : (i == played ? Palette.ink : Palette.inkFaint));
    }
    final paceText = played == 0 ? 'beat par' : '${diff >= 0 ? '+' : ''}$diff vs pace';
    final paceT = layoutText(paceText,
        TextStyle(color: played == 0 ? Palette.inkDim : (diff >= 0 ? Palette.good : Palette.bad), fontSize: 12, fontWeight: FontWeight.w800));
    paceT.paint(c, Offset(mid - paceT.width / 2, 132));

    // Progress rail toward par under the plaques.
    const bar = Rect.fromLTWH(16, 158, w - 32, 4);
    c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(2)), Paint()..color = const Color(0x55000000));
    final par = math.max(1, deal.par);
    final fill = (_shownScore / par).clamp(0.0, 1.0);
    c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * fill, bar.height), const Radius.circular(2)),
        Paint()..color = _shownScore >= par ? Palette.good : Palette.brass);
    final paceX = bar.left + bar.width * (pace / par).clamp(0.0, 1.0);
    c.drawCircle(Offset(paceX, bar.center.dy), 3.5, Paint()..color = Palette.ink);
  }

  void _paintTray(Canvas c, Vector2 s) {
    final rr = RRect.fromRectAndRadius(s.toRect(), const Radius.circular(12));
    c.drawRRect(rr, Paint()..color = const Color(0x40000000));
    final glow = _dragOverTray ? 1.0 : 0.0;
    c.drawRRect(
        rr,
        Paint()
          ..color = (glow > 0 ? Palette.ember : Palette.brass).withValues(alpha: glow > 0 ? 0.9 : 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = glow > 0 ? 2 : 1);
    final lab = layoutText('NEXT ${state.peekCount}',
        const TextStyle(color: Palette.inkDim, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2.2));
    lab.paint(c, const Offset(12, 10));

    final dx = deckPos.x - trayX;
    final deckLab = layoutText('DECK', const TextStyle(color: Palette.inkDim, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2.2));
    deckLab.paint(c, Offset(dx - deckLab.width / 2, 10));

    // Deck pile: stacked backs, thinner as it empties.
    final left = state.deckLeft;
    final layers = (left / 8).ceil().clamp(0, 5);
    final pc = Vector2(46, 46 * CardArt.aspect);
    for (var i = layers - 1; i >= 0; i--) {
      final r = Rect.fromCenter(center: Offset(dx - i * 0.8, 70 - i * 1.6), width: pc.x, height: pc.y);
      CardArtProxy.back(c, r);
    }
    if (left == 0) {
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(dx, 70), width: pc.x, height: pc.y), const Radius.circular(5)),
          Paint()
            ..color = Palette.panelLine
            ..style = PaintingStyle.stroke);
    } else {
      final badge = layoutText('$left', const TextStyle(color: Palette.ink, fontSize: 11, fontWeight: FontWeight.w900));
      final br = Rect.fromCenter(center: Offset(dx + 16, 96), width: badge.width + 12, height: 17);
      c.drawRRect(RRect.fromRectAndRadius(br, const Radius.circular(9)), Paint()..color = const Color(0xFF0A1C21));
      c.drawRRect(
          RRect.fromRectAndRadius(br, const Radius.circular(9)),
          Paint()
            ..color = Palette.brass.withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke);
      badge.paint(c, Offset(br.center.dx - badge.width / 2, br.center.dy - badge.height / 2));
    }
    // Burns left: three flames under the deck.
    for (var i = 0; i < state.burnLimit; i++) {
      final lit = i < state.burnsLeft;
      final costly = lit && i == state.burnsLeft - 1 && state.nextBurnCosts;
      Icons52.flame(c, Offset(dx - 16 + i * 16.0, s.y - 16), costly ? 12 : 13, lit: lit, flicker: _clock + i);
    }
    if (_dragOverTray) {
      final t = layoutText('DROP TO BURN', const TextStyle(color: Palette.emberHot, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.8));
      t.paint(c, Offset(12, s.y - 20));
    } else {
      final hint = layoutText(state.canBurn ? 'drag a card here to burn' : 'drawn next, in order',
          const TextStyle(color: Palette.inkFaint, fontSize: 10));
      hint.paint(c, Offset(12, s.y - 20));
    }
    // Glow on the top peek card while a burn is possible and a card is dragged.
    final top = state.peek.isEmpty ? null : _cards[state.peek.first];
    if (top != null) top.glow = _dragOverTray ? 1 : 0;
  }

  Vector2 _bountyChipCentre(int i) {
    final n = state.bounties.length;
    final cw = (w - 32 - (n - 1) * 6) / n;
    return Vector2(16 + i * (cw + 6) + cw / 2, bountyY + 25);
  }

  void _paintBounties(Canvas c, Vector2 s) {
    final b = state.bounties;
    final n = b.length;
    final cw = (s.x - (n - 1) * 6) / n;
    final preview = _fullPick ? state.preview(_selected) : null;
    for (var i = 0; i < n; i++) {
      final r = Rect.fromLTWH(i * (cw + 6), 0, cw, s.y);
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
      final open = state.bountyOpen(i);
      final live = state.bountyLive(i);
      final flash = _bountyFlash[i];
      final aimed = preview != null && preview.hits.contains(i);
      final color = !open ? Palette.good : (live ? Palette.bounty : Palette.bountyDead);
      c.drawRRect(rr.shift(const Offset(0, 2)), Paint()..color = const Color(0x55000000));
      c.drawRRect(
          rr,
          Paint()
            ..color = !open
                ? const Color(0xE6123A2E)
                : (live ? const Color(0xE6182A22) : const Color(0xCC111A1C)));
      if (flash > 0 || aimed) {
        final a = aimed ? 0.5 + 0.3 * math.sin(_clock * 8) : flash.clamp(0.0, 1.0);
        c.drawRRect(
            rr.inflate(2),
            Paint()
              ..color = Palette.bounty.withValues(alpha: a)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      }
      c.drawRRect(
          rr,
          Paint()
            ..color = color.withValues(alpha: live || !open ? 0.85 : 0.4)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2);
      Icons52.target(c, Offset(r.left + 15, r.top + 17), 7, color);
      final dead = open && !live;
      // Top right: the reward, PAID, or why it can no longer pay. Shrunk to
      // fit what is left of the row; a narrow chip says MISSED.
      final roomR = cw - 30 - 8;
      late Label tag;
      if (dead) {
        const st = TextStyle(color: Palette.inkFaint, fontSize: 8.5, fontWeight: FontWeight.w900, letterSpacing: 1);
        tag = fitText(state.isOver ? 'MISSED' : 'OUT OF REACH', st, roomR, minSize: 7.5);
        if (tag.width > roomR) tag = fitText('MISSED', st, roomR, minSize: 7);
      } else {
        tag = fitText(open ? '+${b[i].reward}' : 'PAID',
            TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: open ? 0 : 1.2), roomR,
            minSize: 9);
      }
      final tagX = r.right - 8 - tag.width;
      tag.paint(c, Offset(tagX, r.top + 17 - tag.height / 2));
      // The suit, when the chip has room for it beside the tag.
      if (b[i].kind == BountyKind.suitFlush && !dead && tagX - 4 >= r.left + 40.5) {
        SuitGlyphs.draw(c, b[i].param, Offset(r.left + 34, r.top + 17), 6.5, Palette.suitsOnDark[b[i].param], facet: false);
      }
      // One line: shrink the label to fit the chip, then abbreviate.
      final ls = TextStyle(
          color: !open ? Palette.good : (live ? Palette.ink : Palette.inkFaint),
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4);
      var t = fitText(b[i].short, ls, cw - 16, minSize: 7.5);
      if (t.width > cw - 16) t = fitText(b[i].short.replaceAll('STRAIGHT', 'STR.'), ls, cw - 16, minSize: 7);
      t.paint(c, Offset(r.left + 8, r.top + 30));
      if (dead) {
        final y = r.top + 30 + t.height / 2;
        c.drawLine(Offset(r.left + 8, y), Offset(r.left + 8 + t.width, y), Paint()..color = Palette.inkFaint);
      }
    }
  }

  Vector2 _historySlotCentre(int i) {
    final slotW = (w - 32 - 9 * 4) / 10;
    return Vector2(16 + i * (slotW + 4) + slotW / 2, historyY + 20);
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
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(i * (slotW + 4), 0, slotW, s.y), const Radius.circular(7));
      final done = i < state.history.length;
      final current = i == state.history.length;
      c.drawRRect(r, Paint()..color = done ? const Color(0x66000000) : const Color(0x33000000));
      c.drawRRect(
          r,
          Paint()
            ..color = current ? Palette.brass : Palette.panelLine
            ..style = PaintingStyle.stroke
            ..strokeWidth = current ? 1.6 : 1);
      if (done) {
        final hd = state.history[i];
        final a = layoutText(_abbr[hd.cat]!, TextStyle(color: _catColor(hd.cat), fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 0.5));
        a.paint(c, Offset(r.left + (slotW - a.width) / 2, 5));
        final p = layoutText('${hd.points}',
            TextStyle(color: hd.bonus > 0 ? Palette.bounty : Palette.ink, fontSize: 13, fontWeight: FontWeight.w900));
        p.paint(c, Offset(r.left + (slotW - p.width) / 2, 18));
      } else {
        final last = i == handsPerDeck - 1 && state.lastHandShort;
        final n = layoutText(last ? '${i + 1}·4' : '${i + 1}',
            TextStyle(color: last ? Palette.ember : Palette.inkFaint, fontSize: 11, fontWeight: FontWeight.w800));
        n.paint(c, Offset(r.left + (slotW - n.width) / 2, (s.y - n.height) / 2));
      }
    }
  }

  /// A hand type's two-letter tag, as on the table's hand strip.
  static String abbr(HandCat c) => _abbr[c]!;

  /// The colour a hand type is written in, on the table and in the hands list.
  static Color catColor(HandCat c) => _catColor(c);

  static Color _catColor(HandCat c) => switch (c) {
        HandCat.high => Palette.inkFaint,
        HandCat.pair || HandCat.twoPair => Palette.inkDim,
        HandCat.trips || HandCat.straight => const Color(0xFF8FC7E8),
        HandCat.flush || HandCat.fullHouse => Palette.good,
        _ => Palette.brass,
      };

  OptionOdds? get _selectedOdds {
    if (!_fullPick) return null;
    final key = _selected.toSet();
    for (final o in _odds) {
      if (o.option.play.every(key.contains)) return o;
    }
    return null;
  }

  void _panel(Canvas c, Vector2 s) {
    final rr = RRect.fromRectAndRadius(s.toRect(), const Radius.circular(14));
    c.drawRRect(rr, Paint()..color = const Color(0xB30A1C21));
    c.drawRRect(
        rr,
        Paint()
          ..color = Palette.panelLine
          ..style = PaintingStyle.stroke);
  }

  void _tabs(Canvas c, Vector2 s) {
    final odds = layoutText('ODDS',
        TextStyle(color: _showTracker ? Palette.inkFaint : Palette.brass, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2.2));
    odds.paint(c, const Offset(14, 10));
    final trk = layoutText('DECK TRACKER',
        TextStyle(color: _showTracker ? Palette.brass : Palette.inkFaint, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2.2));
    trk.paint(c, Offset(24 + odds.width, 10));
    final hint = layoutText('tap to switch', const TextStyle(color: Palette.inkFaint, fontSize: 9.5));
    hint.paint(c, Offset(s.x - 14 - hint.width, 10));
  }

  void _paintOdds(Canvas c, Vector2 s) {
    _panel(c, s);
    _tabs(c, s);
    if (_showTracker) {
      _paintTracker(c, s);
      return;
    }
    if (state.isOver) {
      _line(c, 'Deck finished.', 36, Palette.inkDim);
      return;
    }
    final o = _selectedOdds;
    final n = state.playCount;
    if (o == null) {
      if (_selected.length == 1 && state.canBurn && state.peek.isNotEmpty) {
        final costs = state.nextBurnCosts;
        _line(c, 'Burn ${cardLabel(_selected.first)}, take ${cardLabel(state.peek.first)}?', 30, Palette.emberHot, size: 15, bold: true);
        _line(c, costs ? 'This is your third burn: the last hand drops to 4 cards (no straights or flushes).' : 'Free burn: it only eats a leftover card at the end of the deck.',
            54, Palette.inkDim, size: 12);
        _line(c, 'Or drag a card onto the peek. One burn per hand, ${state.burnsLeft} left.', 88, Palette.inkFaint, size: 11.5);
        return;
      }
      _line(c, n == 5 ? 'Pick 5 cards to play.' : 'Last hand: play all $n.', 30, Palette.ink, size: 16, bold: true);
      _line(c, 'The 2 you keep join the next cards shown above. Pick 1 to burn it instead.', 54, Palette.inkDim, size: 12);
      _line(
          c,
          state.deckLeft == 0
              ? 'Last hand: nothing more to draw.'
              : '${state.unseen.length} unseen cards left · tap for the deck tracker',
          88,
          Palette.inkFaint,
          size: 11.5);
      return;
    }

    final keep = o.option.keep.map(cardLabel).join(' ');
    final bonus = o.option.bountyIn(state.scorer);
    final nowT = layoutText(
        '${o.option.cat.label}  ·  ${o.option.now} pts${bonus > 0 ? '  (bounty +$bonus)' : ''}',
        TextStyle(color: bonus > 0 ? Palette.bounty : Palette.ink, fontSize: 16, fontWeight: FontWeight.w900));
    nowT.paint(c, const Offset(14, 28));

    if (state.deckLeft == 0 || o.option.keep.isEmpty) {
      _line(c, 'Last hand: the cards you keep are leftovers.', 54, Palette.inkDim, size: 12);
      _meter(c, s, o.total / _bestTotal, 80);
      return;
    }
    _line(c, 'Keep $keep  →  next hand ≈ ${o.nextEv.toStringAsFixed(1)} pts', 52, Palette.inkDim, size: 12);
    final tp = o.chanceAtLeast(HandCat.twoPair), st = o.chanceAtLeast(HandCat.straight);
    _line(c, 'Next hand: ${_pct(tp)} two pair+  ·  ${_pct(st)} straight+', 68, Palette.inkDim, size: 11.5);
    _meter(c, s, o.total / _bestTotal, 84);
  }

  void _paintTracker(Canvas c, Vector2 s) {
    // 4 suits x 13 ranks. Bright: still to come. Ringed: in your hand. Dim: gone.
    final inDeck = state.remaining.toSet();
    final inHand = state.hand.toSet();
    const x0 = 34.0, y0 = 27.0;
    final cw = (s.x - x0 - 12) / 13;
    // Rows sized to leave the same margin under the last row as above the
    // tabs.
    const ch = 14.0;
    for (var r = 2; r <= 14; r++) {
      final t = layoutText(rankLabel(r), const TextStyle(color: Palette.inkFaint, fontSize: 9, fontWeight: FontWeight.w800));
      t.paint(c, Offset(x0 + (r - 2) * cw + (cw - t.width) / 2, y0 - 2));
    }
    for (var su = 0; su < 4; su++) {
      final y = y0 + 11 + su * (ch + 2);
      SuitGlyphs.draw(c, su, Offset(22, y + ch / 2), 6, Palette.suitsOnDark[su], facet: false);
      for (var r = 2; r <= 14; r++) {
        final id = cardOf(r, su);
        final cell = Rect.fromLTWH(x0 + (r - 2) * cw + 2, y + 1, cw - 4, ch - 2);
        final rr = RRect.fromRectAndRadius(cell, const Radius.circular(3));
        if (inDeck.contains(id)) {
          c.drawRRect(rr, Paint()..color = Palette.suitsOnDark[su].withValues(alpha: 0.9));
        } else if (inHand.contains(id)) {
          c.drawRRect(
              rr,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.4
                ..color = Palette.ink);
        } else {
          c.drawRRect(rr, Paint()..color = const Color(0x14FFFFFF));
        }
      }
    }
  }

  /// The plan meter compares this play (points now + expected next hand)
  /// with the best play the planner can find this turn.
  void _meter(Canvas c, Vector2 s, double ratio, double y) {
    ratio = ratio.isFinite ? ratio.clamp(0, 1) : 0;
    final lab = layoutText('PLAN', const TextStyle(color: Palette.inkFaint, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 2));
    lab.paint(c, Offset(14, y + 4));
    final bar = Rect.fromLTWH(56, y + 6, s.x - 56 - 64, 9);
    c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(5)), Paint()..color = const Color(0x55000000));
    final col = ratio >= 0.97 ? Palette.good : (ratio >= 0.85 ? Palette.brass : Palette.bad);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * ratio, bar.height), const Radius.circular(5)),
        Paint()..color = col);
    final word = ratio >= 0.97 ? 'strong' : (ratio >= 0.85 ? 'fair' : 'weak');
    final t = layoutText(word, TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w800));
    t.paint(c, Offset(s.x - 14 - t.width, y + 2));
  }

  void _line(Canvas c, String text, double y, Color color, {double size = 13, bool bold = false}) {
    final t = layoutText(text, _ts.copyWith(color: color, fontSize: size, fontWeight: bold ? FontWeight.w900 : FontWeight.w500),
        maxWidth: w - 32 - 28);
    t.paint(c, Offset(14, y));
  }

  static String _pct(double p) => '${(p * 100).round()}%';

  /// What a partial pick already makes from its ranks (Pair, Trips...), or
  /// null for nothing yet.
  static String? _soFar(List<CardId> cards) {
    final counts = <int, int>{};
    for (final c in cards) {
      counts[rankOf(c)] = (counts[rankOf(c)] ?? 0) + 1;
    }
    final n = counts.values.toList()..sort((a, b) => b - a);
    if (n.isEmpty || n.first < 2) return null;
    if (n.first >= 4) return HandCat.quads.label;
    if (n.first == 3) return n.length > 1 && n[1] >= 2 ? HandCat.fullHouse.label : HandCat.trips.label;
    return n.length > 1 && n[1] == 2 ? HandCat.twoPair.label : HandCat.pair.label;
  }

  void _paintSelection(Canvas c, Vector2 s) {
    String text;
    Color col = Palette.inkDim;
    if (_tip != null) {
      text = _tip!;
      col = Palette.ink;
    } else if (state.isOver) {
      return;
    } else if (_selected.isEmpty) {
      text = 'Tap ${state.playCount} cards to play them as a poker hand';
    } else if (_selected.length < state.playCount) {
      final so = _soFar(_selected);
      text = _selected.length == 1 && state.canBurn
          ? '1 picked · or BURN it for the top card'
          : so == null
              ? '${_selected.length} of ${state.playCount} picked'
              : '$so so far · ${_selected.length} of ${state.playCount}';
    } else {
      final p = state.preview(_selected);
      final climb = state.rule == RuleCard.climber && p.base > 0 && p.cat.index > state.last ? ' (climb x2)' : '';
      text = [
        '${p.cat.label} for ${p.base}$climb',
        if (p.bonus > 0) 'bounty ${p.bonus}',
        if (p.kindle > 0) 'kindling ${p.kindle}',
      ].join(' + ');
      col = p.bonus > 0 ? Palette.bounty : Palette.ink;
    }
    final t = layoutText(text, TextStyle(color: col, fontSize: 13, fontWeight: FontWeight.w800), maxWidth: s.x, align: TextAlign.center);
    t.paint(c, Offset((s.x - t.width) / 2, (s.y - t.height) / 2));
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
    final grid = state.history.map((hd) => _emoji[hd.cat]).join();
    return 'Fifty-Two · ${deal.label} · ${deal.rule.title}\n'
        '${state.total} (par ${deal.par}, ${diff >= 0 ? '+' : ''}$diff)\n'
        '$grid\n'
        '🎯 ${state.bountiesHit}/${state.bounties.length}  🔥 ${state.burnsUsed}/${state.burnLimit}';
  }
}

/// Small indirection so the HUD can draw a card back without a component.
abstract final class CardArtProxy {
  static void back(Canvas c, Rect r) {
    c.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 2)), const Radius.circular(5)), Paint()..color = const Color(0x44000000));
    CardArt.draw(c, r, faceUp: false);
  }
}

/// A painted, tappable HUD piece.
class _Tap extends PositionComponent with TapCallbacks {
  _Tap(Vector2 position, Vector2 size, this.onTap, this.painter) : super(position: position, size: size);
  final void Function() onTap;
  final void Function(Canvas canvas, Vector2 size) painter;

  @override
  void render(Canvas canvas) => painter(canvas, size);

  @override
  void onTapUp(TapUpEvent event) => onTap();
}

/// One move of a deal, for saving and resuming: a burn or a play.
class Move52 {
  const Move52.burn(CardId this.burn) : play = null;
  const Move52.play(List<CardId> this.play) : burn = null;
  final CardId? burn;
  final List<CardId>? play;

  Object toJson() => burn != null ? {'b': burn} : {'p': play};

  static Move52 fromJson(Object j) {
    final m = j as Map<String, dynamic>;
    return m.containsKey('b') ? Move52.burn(m['b'] as int) : Move52.play([for (final c in m['p'] as List) c as int]);
  }
}
