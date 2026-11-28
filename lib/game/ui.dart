import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight, TextAlign;

import '../art/palette.dart';
import '../art/suits.dart';
import '../engine/scoring.dart';

TextPainter layoutText(String text, TextStyle style, {double maxWidth = 1000, TextAlign align = TextAlign.left}) =>
    TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textAlign: align)
      ..layout(maxWidth: maxWidth);

/// A rounded button drawn in the game's style.
class Button extends PositionComponent with TapCallbacks {
  Button(this.label, {required Vector2 position, required Vector2 size, required this.onPressed, this.primary = true})
      : super(position: position, size: size);

  String label;
  bool enabled = true;
  final bool primary;
  final void Function() onPressed;
  bool _down = false;

  @override
  void render(Canvas canvas) {
    final r = RRect.fromRectAndRadius(size.toRect(), Radius.circular(size.y / 2));
    final on = enabled;
    if (primary) {
      canvas.drawRRect(
        r.shift(Offset(0, _down ? 1 : 3)),
        Paint()..color = const Color(0xFF7A5A1E).withValues(alpha: on ? 1 : 0.3),
      );
      canvas.drawRRect(
        r.shift(Offset(0, _down ? 1 : 0)),
        Paint()..color = on ? Palette.accent : Palette.accent.withValues(alpha: 0.25),
      );
    } else {
      canvas.drawRRect(r, Paint()..color = Palette.panel);
      canvas.drawRRect(
          r,
          Paint()
            ..color = Palette.panelLine
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
    }
    final tp = layoutText(
      label,
      TextStyle(
        color: primary ? const Color(0xFF2A1F12).withValues(alpha: on ? 1 : 0.5) : Palette.inkDim,
        fontSize: primary ? 17 : 13,
        fontWeight: FontWeight.w800,
        letterSpacing: primary ? 1.6 : 0.8,
      ),
    );
    tp.paint(canvas, Offset((size.x - tp.width) / 2, (size.y - tp.height) / 2 + (primary && _down ? 1 : 0)));
  }

  @override
  void onTapDown(TapDownEvent event) => _down = enabled;
  @override
  void onTapCancel(TapCancelEvent event) => _down = false;
  @override
  void onTapUp(TapUpEvent event) {
    _down = false;
    if (enabled) onPressed();
  }
}

/// The visible rule card for this deal.
class RuleCardComponent extends PositionComponent {
  RuleCardComponent(this.rule, {required Vector2 position, required Vector2 size})
      : super(position: position, size: size);
  RuleCard rule;

  @override
  void render(Canvas canvas) {
    final rr = RRect.fromRectAndRadius(size.toRect(), const Radius.circular(10));
    canvas.drawRRect(rr.shift(const Offset(0, 3)), Paint()..color = const Color(0x55000000));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = Gradient.linear(Offset.zero, Offset(0, size.y), [const Color(0xFF3A2B12), const Color(0xFF22190B)]),
    );
    final rim = Paint()
      ..color = Palette.brass
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(rr.deflate(4), rim);

    final kicker = layoutText('RULE', const TextStyle(color: Palette.brassDim, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 2.5));
    kicker.paint(canvas, Offset((size.x - kicker.width) / 2, 12));

    // Icon: the rule, drawn.
    final c = Offset(size.x / 2, 52);
    switch (rule) {
      case RuleCard.flushDouble:
        for (var i = 0; i < 5; i++) {
          SuitGlyphs.draw(canvas, 1, c + Offset((i - 2) * 13.0, (i - 2).abs() * 3.0 - 4), 5.5, Palette.brass, facetColor: const Color(0xFF2A1F12));
        }
        final x2 = layoutText('×2', const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w900));
        x2.paint(canvas, c + Offset(-x2.width / 2, 8));
      case RuleCard.pairsZero:
        SuitGlyphs.draw(canvas, 0, c + const Offset(-9, -2), 10, Palette.brass, facetColor: const Color(0xFF2A1F12));
        SuitGlyphs.draw(canvas, 3, c + const Offset(9, -2), 10, Palette.brass, facetColor: const Color(0xFF2A1F12));
        final z = layoutText('= 0', const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w900));
        z.paint(canvas, c + Offset(-z.width / 2, 10));
    }

    final title = layoutText(rule.title.toUpperCase(),
        const TextStyle(color: Palette.brass, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1.2),
        maxWidth: size.x - 14, align: TextAlign.center);
    title.paint(canvas, Offset((size.x - title.width) / 2, 82));
    final body = layoutText(rule.text, const TextStyle(color: Palette.inkDim, fontSize: 11.5, height: 1.2),
        maxWidth: size.x - 18, align: TextAlign.center);
    body.paint(canvas, Offset((size.x - body.width) / 2, 86 + title.height + 4));
  }
}

/// Generic paint-callback component for HUD pieces that redraw from state.
class Painted extends PositionComponent {
  Painted({required Vector2 position, required Vector2 size, required this.painter})
      : super(position: position, size: size);
  void Function(Canvas canvas, Vector2 size) painter;

  @override
  void render(Canvas canvas) => painter(canvas, size);
}
