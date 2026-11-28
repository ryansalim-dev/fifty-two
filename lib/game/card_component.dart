import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/animation.dart';

import '../art/card_art.dart';
import '../engine/cards.dart';

/// One playing card on the table. Draws the procedural art, lifts when
/// selected, and can flip from back to face.
class CardComponent extends PositionComponent with TapCallbacks {
  CardComponent(this.card, {required Vector2 size, this.onTap, bool faceUp = true})
      : _flip = faceUp ? 1 : 0,
        super(size: size, anchor: Anchor.center);

  final CardId card;
  void Function(CardComponent)? onTap;

  bool selected = false;
  bool interactive = false;
  double opacity = 1;

  double _flip; // 0 = back, 1 = face
  double _flipTarget = 1;
  double _lift = 0;

  void flipUp() => _flipTarget = 1;

  _Tween? _move;
  _Tween? _resize;

  /// Glide to [target] (centre). Replaces any move in flight.
  void moveTo(Vector2 target, {double duration = 0.32, double delay = 0}) =>
      _move = _Tween(position.clone(), target.clone(), duration, delay);

  void resizeTo(Vector2 target, {double duration = 0.32, double delay = 0}) =>
      _resize = _Tween(size.clone(), target.clone(), duration, delay);

  @override
  void update(double dt) {
    super.update(dt);
    if (_move != null) {
      position.setFrom(_move!.step(dt));
      if (_move!.done) _move = null;
    }
    if (_resize != null) {
      size.setFrom(_resize!.step(dt));
      if (_resize!.done) _resize = null;
    }
    final liftTarget = selected ? 1.0 : 0.0;
    _lift += (liftTarget - _lift) * math.min(1, dt * 18);
    if (_flip != _flipTarget) {
      _flip = (_flip + dt * 3.2).clamp(0, 1);
    }
  }

  @override
  void render(Canvas canvas) {
    final lift = _lift * size.y * 0.22;
    final squash = (math.cos(_flip * math.pi)).abs(); // 1 -> 0 -> 1 across the flip
    final faceUp = _flip > 0.5;
    final w = size.x * squash;
    final rect = Rect.fromLTWH((size.x - w) / 2, -lift, w, size.y);

    // Shadow grows as the card lifts.
    final shadow = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: (0.28 + 0.14 * _lift) * opacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 5 * _lift);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.shift(Offset(0, 3 + 6 * _lift)), Radius.circular(size.x * 0.09)),
      shadow,
    );
    if (opacity < 1) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    }
    CardArt.draw(canvas, rect, card: card, faceUp: faceUp);
    if (selected) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.inflate(1.5), Radius.circular(size.x * 0.1)),
        Paint()
          ..color = const Color(0xFFE2B862).withValues(alpha: _lift)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }
    if (opacity < 1) canvas.restore();
  }

  @override
  bool containsLocalPoint(Vector2 point) {
    // Include the lifted area so a raised card is still easy to tap.
    final lift = _lift * size.y * 0.22;
    return point.x >= 0 && point.x <= size.x && point.y >= -lift && point.y <= size.y;
  }

  @override
  void onTapUp(TapUpEvent event) {
    if (interactive) onTap?.call(this);
  }
}

/// Fades a card out and removes it.
class FadeOutAndRemove extends Component {
  FadeOutAndRemove(this.card, {this.duration = 0.35, this.delay = 0});
  final CardComponent card;
  final double duration;
  double delay;
  double _t = 0;

  @override
  void update(double dt) {
    if (delay > 0) {
      delay -= dt;
      return;
    }
    _t += dt;
    card.opacity = (1 - _t / duration).clamp(0, 1);
    if (_t >= duration) {
      card.removeFromParent();
      removeFromParent();
    }
  }
}

/// Ease-out-cubic tween with a start delay. Flame's MoveToEffect inside a
/// DelayedEffectController left cards in place, so cards tween themselves.
class _Tween {
  _Tween(this.from, this.to, this.duration, this.delay);
  Vector2 from;
  final Vector2 to;
  final double duration;
  double delay;
  double _t = 0;
  bool _started = false;

  bool get done => _t >= duration;

  Vector2 step(double dt) {
    if (delay > 0) {
      delay -= dt;
      return from;
    }
    _started = true;
    _t = math.min(duration, _t + dt);
    final k = Curves.easeOutCubic.transform(duration == 0 ? 1 : _t / duration);
    return from + (to - from) * k;
  }

  bool get started => _started;
}
