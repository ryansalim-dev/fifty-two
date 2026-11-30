import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart' show TextStyle, FontWeight, TextAlign;

import '../art/palette.dart';
import 'ui.dart';

/// Coach marks for the guided first deal: dims the table except for a few
/// spotlit areas and shows a speech panel. A "tap to continue" step catches
/// every tap; an action step lets taps through to the spotlit cards and
/// buttons (the game decides which ones respond).
class Coach extends PositionComponent with TapCallbacks {
  Coach(Vector2 size) : super(size: size, priority: 800);

  List<Rect> Function() spots = () => const [];
  String title = '';
  String body = '';
  double bubbleY = 300;
  VoidCallback? onContinue;
  String continueLabel = 'TAP TO CONTINUE';

  bool _shown = false;
  double _a = 0;
  double _t = 0;
  Label? _titleL, _bodyL, _contL;

  bool get blocking => _shown && onContinue != null;

  void show({
    required String title,
    required String body,
    required double bubbleY,
    List<Rect> Function()? spots,
    VoidCallback? onContinue,
    String continueLabel = 'TAP TO CONTINUE',
  }) {
    this.title = title;
    this.body = body;
    this.bubbleY = bubbleY;
    this.spots = spots ?? () => const [];
    this.onContinue = onContinue;
    this.continueLabel = continueLabel;
    _titleL = null;
    _shown = true;
    _t = 0;
  }

  /// Same as tapping the panel on a "tap to continue" step.
  void tapContinue() => onContinue?.call();

  void hide() {
    _shown = false;
    onContinue = null;
  }

  @override
  void update(double dt) {
    _t += dt;
    final target = _shown ? 1.0 : 0.0;
    _a += (target - _a) * (dt * 9).clamp(0, 1);
    if ((_a - target).abs() < 0.01) _a = target;
  }

  @override
  bool containsLocalPoint(Vector2 point) => blocking && _a > 0.5;

  @override
  void onTapUp(TapUpEvent event) {
    if (_t < 0.35) return; // don't skip a step with the tap that opened it
    final f = onContinue;
    if (f != null) f();
  }

  static const _pad = 18.0;

  void _layout() {
    final w = size.x - 40 - 2 * _pad;
    _titleL = layoutText(title.toUpperCase(),
        const TextStyle(color: Palette.brass, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2.4),
        maxWidth: w);
    _bodyL = layoutText(body, const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.35),
        maxWidth: w);
    _contL = layoutText(continueLabel,
        const TextStyle(color: Palette.inkDim, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 2.2),
        maxWidth: w, align: TextAlign.center);
  }

  @override
  void render(Canvas canvas) {
    final c = canvas;
    if (_a <= 0) return;
    if (_titleL == null) _layout();
    final holes = [for (final r in spots()) RRect.fromRectAndRadius(r, const Radius.circular(14))];

    // Dim everything except the spotlit areas (merged, so overlapping spots
    // don't cancel each other out).
    var lit = Path();
    for (final h in holes) {
      lit = Path.combine(PathOperation.union, lit, Path()..addRRect(h));
    }
    final dim = Path.combine(PathOperation.difference, Path()..addRect(size.toRect().inflate(40)), lit);
    c.drawPath(dim, Paint()..color = Color.fromRGBO(0, 0, 0, 0.62 * _a));
    final pulse = 0.5 + 0.5 * math.sin(_t * 4);
    if (holes.isNotEmpty) {
      c.drawPath(
          lit,
          Paint()
            ..color = Palette.brass.withValues(alpha: (0.35 + 0.4 * pulse) * _a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 + 1.5 * pulse
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    }

    // The speech panel.
    final tl = _titleL!, bl = _bodyL!, cl = _contL!;
    final cont = onContinue != null;
    final h = _pad + tl.height + 8 + bl.height + (cont ? 14 + cl.height : 0) + _pad;
    final rise = 10 * (1 - _a);
    final r = Rect.fromLTWH(20, bubbleY + rise, size.x - 40, h);
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(16));
    c.saveLayer(r.inflate(30), Paint()..color = Color.fromRGBO(0, 0, 0, _a));
    c.drawRRect(rr.shift(const Offset(0, 6)),
        Paint()
          ..color = const Color(0x99000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    c.drawRRect(rr, Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, const [Color(0xFA1A3C43), Color(0xFA0C2025)]));
    c.drawRRect(
        rr,
        Paint()
          ..color = Palette.brass.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
    var y = r.top + _pad;
    tl.paint(c, Offset(r.left + _pad, y));
    y += tl.height + 8;
    bl.paint(c, Offset(r.left + _pad, y));
    y += bl.height + 14;
    if (cont) {
      c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 0.55 + 0.45 * pulse));
      cl.paint(c, Offset(r.center.dx - cl.width / 2, y));
      c.restore();
    }
    c.restore();
  }
}
