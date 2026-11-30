import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/painting.dart' show TextStyle, FontWeight, Shadow;

import 'ui.dart';

class _Spark {
  _Spark(this.p, this.v, this.life, this.size, this.color, this.drag, this.gravity, this.shrink);
  Vector2 p;
  Vector2 v;
  final double life;
  double age = 0;
  final double size;
  final Color color;
  final double drag;
  final double gravity;
  final bool shrink;
}

/// One shared particle layer: sparks, embers and confetti, drawn additively.
class Sparks extends Component {
  final List<_Spark> _all = [];
  final _rnd = math.Random();

  /// A radial burst at [at].
  void burst(
    Vector2 at, {
    int count = 24,
    List<Color> colors = const [Color(0xFFFFE19A), Color(0xFFE2B862)],
    double speed = 160,
    double life = 0.7,
    double size = 2.2,
    double gravity = 120,
    double drag = 2.2,
    double spread = math.pi * 2,
    double angle = 0,
    bool shrink = true,
  }) {
    for (var i = 0; i < count; i++) {
      final a = angle + (_rnd.nextDouble() - 0.5) * spread;
      final sp = speed * (0.35 + _rnd.nextDouble() * 0.65);
      _all.add(_Spark(
        at.clone() + Vector2((_rnd.nextDouble() - 0.5) * 4, (_rnd.nextDouble() - 0.5) * 4),
        Vector2(math.cos(a), math.sin(a)) * sp,
        life * (0.6 + _rnd.nextDouble() * 0.6),
        size * (0.6 + _rnd.nextDouble() * 0.8),
        colors[_rnd.nextInt(colors.length)],
        drag,
        gravity,
        shrink,
      ));
    }
  }

  /// Rising embers over a rect: the burn flare.
  void flare(Rect r, {int count = 46}) {
    for (var i = 0; i < count; i++) {
      final x = r.left + _rnd.nextDouble() * r.width;
      final y = r.top + r.height * (0.3 + _rnd.nextDouble() * 0.7);
      _all.add(_Spark(
        Vector2(x, y),
        Vector2((_rnd.nextDouble() - 0.5) * 40, -60 - _rnd.nextDouble() * 120),
        0.5 + _rnd.nextDouble() * 0.6,
        1.5 + _rnd.nextDouble() * 2.5,
        const [Color(0xFFFFD66B), Color(0xFFF2762E), Color(0xFFFF9A3C), Color(0xFFB8321C)][_rnd.nextInt(4)],
        1.2,
        -40,
        true,
      ));
    }
  }

  /// Confetti from the top of the screen: a deal beaten.
  void confetti(double width, {int count = 90}) {
    const cols = [Color(0xFFD2473A), Color(0xFFD88B17), Color(0xFF1E8A6E), Color(0xFFE2B862), Color(0xFFF3ECDD)];
    for (var i = 0; i < count; i++) {
      _all.add(_Spark(
        Vector2(_rnd.nextDouble() * width, -10 - _rnd.nextDouble() * 80),
        Vector2((_rnd.nextDouble() - 0.5) * 60, 40 + _rnd.nextDouble() * 80),
        2.4 + _rnd.nextDouble() * 1.4,
        2.5 + _rnd.nextDouble() * 2,
        cols[_rnd.nextInt(cols.length)],
        0.3,
        60,
        false,
      ));
    }
  }

  @override
  void update(double dt) {
    for (final s in _all) {
      s.age += dt;
      s.v.y += s.gravity * dt;
      s.v.scale(math.max(0, 1 - s.drag * dt));
      s.p += s.v * dt;
    }
    _all.removeWhere((s) => s.age >= s.life);
  }

  final Paint _paint = Paint()..blendMode = BlendMode.plus;
  final Paint _glow = Paint()
    ..blendMode = BlendMode.plus
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

  @override
  void render(Canvas canvas) {
    for (final s in _all) {
      final t = s.age / s.life;
      final a = (1 - t).clamp(0.0, 1.0);
      final r = s.shrink ? s.size * (1 - t * 0.7) : s.size;
      _glow.color = s.color.withValues(alpha: a * 0.5);
      canvas.drawCircle(Offset(s.p.x, s.p.y), r * 2.2, _glow);
      _paint.color = s.color.withValues(alpha: a);
      canvas.drawCircle(Offset(s.p.x, s.p.y), r, _paint);
    }
  }
}

/// Text that pops, floats up and fades: "+25", "BOUNTY!".
class FloatText extends PositionComponent {
  FloatText(this.text, Vector2 at,
      {this.color = const Color(0xFFFFE19A),
      this.fontSize = 20,
      this.rise = 46,
      this.life = 1.1,
      this.delay = 0,
      this.boundsWidth})
      : super(position: at, anchor: Anchor.center, priority: 950);

  /// Keep the text inside 0..boundsWidth (with a margin) so it never runs
  /// off the table edge.
  final double? boundsWidth;
  final String text;
  final Color color;
  final double fontSize;
  final double rise;
  final double life;
  double delay;
  double _t = 0;
  late final _tp = layoutText(
      text,
      TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 6, offset: Offset(0, 2))],
      ));
  late final double _y0 = position.y;

  @override
  void onLoad() {
    final bw = boundsWidth;
    if (bw != null) {
      final half = _tp.width / 2 + 22;
      position.x = position.x.clamp(half, math.max(half, bw - half));
    }
  }

  @override
  void update(double dt) {
    if (delay > 0) {
      delay -= dt;
      return;
    }
    _t += dt;
    position.y = _y0 - rise * Curves.easeOutCubic.transform((_t / life).clamp(0, 1));
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    if (delay > 0) return;
    final k = (_t / life).clamp(0.0, 1.0);
    final pop = k < 0.15 ? Curves.easeOutBack.transform(k / 0.15) : 1.0;
    final a = k > 0.7 ? 1 - (k - 0.7) / 0.3 : 1.0;
    canvas.save();
    canvas.scale(pop);
    if (a < 1) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, a));
    _tp.paint(canvas, Offset(-_tp.width / 2, -_tp.height / 2));
    if (a < 1) canvas.restore();
    canvas.restore();
  }
}

/// The big call-out when a hand is played: "FLUSH" over "+40".
class HandBanner extends PositionComponent {
  HandBanner(this.title, this.points, Vector2 at, {this.tint = const Color(0xFFE2B862), this.big = false})
      : super(position: at, anchor: Anchor.center, priority: 940);
  final String title;
  final int points;
  final Color tint;
  final bool big;
  double _t = 0;
  static const double life = 1.25;

  late final _title = layoutText(
      title.toUpperCase(),
      TextStyle(
        color: tint,
        fontSize: big ? 30 : 24,
        fontWeight: FontWeight.w900,
        letterSpacing: 3,
        shadows: const [Shadow(color: Color(0xE6000000), blurRadius: 10, offset: Offset(0, 3))],
      ));
  late final _pts = layoutText(
      points > 0 ? '+$points' : '0',
      const TextStyle(
        color: Color(0xFFF3ECDD),
        fontSize: 20,
        fontWeight: FontWeight.w900,
        shadows: [Shadow(color: Color(0xE6000000), blurRadius: 8, offset: Offset(0, 2))],
      ));

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final k = (_t / life).clamp(0.0, 1.0);
    final pop = k < 0.18 ? Curves.easeOutBack.transform(k / 0.18) : 1.0 + (k - 0.18) * 0.06;
    final a = k > 0.75 ? 1 - (k - 0.75) / 0.25 : 1.0;
    canvas.save();
    canvas.scale(0.6 + 0.4 * pop);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, a.clamp(0, 1)));
    // A soft band of shadow behind the words.
    final band = Rect.fromCenter(center: const Offset(0, 6), width: _title.width + 80, height: 74);
    canvas.drawRRect(
        RRect.fromRectAndRadius(band, const Radius.circular(37)),
        Paint()
          ..color = const Color(0x8C000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    _title.paint(canvas, Offset(-_title.width / 2, -_title.height + 4));
    _pts.paint(canvas, Offset(-_pts.width / 2, 8));
    canvas.restore();
    canvas.restore();
  }
}

/// A ring that expands and fades: a bounty paying, a card landing.
class Ring extends PositionComponent {
  Ring(Vector2 at, {this.color = const Color(0xFFF0C24B), this.maxR = 46, this.life = 0.6, this.stroke = 3})
      : super(position: at, anchor: Anchor.center, priority: 930);
  final Color color;
  final double maxR;
  final double life;
  final double stroke;
  double _t = 0;

  @override
  void update(double dt) {
    _t += dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final k = (_t / life).clamp(0.0, 1.0);
    final r = maxR * Curves.easeOutCubic.transform(k);
    canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * (1 - k) + 0.5
          ..color = color.withValues(alpha: 1 - k));
  }
}
