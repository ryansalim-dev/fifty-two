import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/painting.dart'
    show InlineSpan, PlaceholderAlignment, PlaceholderDimensions, TextPainter, TextSpan, TextStyle, TextDirection, FontWeight, TextAlign;
import 'package:flutter/widgets.dart' show SizedBox, WidgetSpan;

import '../art/palette.dart';
import '../art/suits.dart';
import '../engine/scoring.dart';
import 'haptics.dart';

const _suitChars = {'♠': 0, '♥': 1, '♦': 2, '♣': 3};

/// Laid-out canvas text. Suit symbols (♠ ♥ ♦ ♣) are drawn with the game's
/// own suit glyphs in the four deck colours instead of the font's, so they
/// match the cards and never depend on a font having them.
class Label {
  Label._(this._tp, this._suits, this._glyph, this._color);
  final TextPainter _tp;
  final List<int> _suits;
  final double _glyph;
  final Color? _color;

  double get width => _tp.width;
  double get height => _tp.height;

  void paint(Canvas c, Offset at) {
    _tp.paint(c, at);
    if (_suits.isEmpty) return;
    final boxes = _tp.inlinePlaceholderBoxes ?? const [];
    for (var i = 0; i < boxes.length && i < _suits.length; i++) {
      final b = boxes[i];
      final su = _suits[i];
      SuitGlyphs.draw(c, su, at + Offset((b.left + b.right) / 2, (b.top + b.bottom) / 2), _glyph,
          _color ?? Palette.suitsOnDark[su],
          facet: false);
    }
  }
}

Label layoutText(String text, TextStyle style,
    {double maxWidth = 1000, TextAlign align = TextAlign.left, Color? suitColor}) {
  final suits = <int>[];
  final spans = <InlineSpan>[];
  final buf = StringBuffer();
  final fs = style.fontSize ?? 14;
  for (final ch in text.split('')) {
    final su = _suitChars[ch];
    if (su == null) {
      buf.write(ch);
      continue;
    }
    if (buf.isNotEmpty) {
      spans.add(TextSpan(text: buf.toString()));
      buf.clear();
    }
    suits.add(su);
    spans.add(const WidgetSpan(child: SizedBox.shrink(), alignment: PlaceholderAlignment.middle));
  }
  if (buf.isNotEmpty) spans.add(TextSpan(text: buf.toString()));
  final tp = TextPainter(
      text: suits.isEmpty ? TextSpan(text: text, style: style) : TextSpan(style: style, children: spans),
      textDirection: TextDirection.ltr,
      textAlign: align);
  if (suits.isNotEmpty) {
    tp.setPlaceholderDimensions([
      for (final _ in suits)
        PlaceholderDimensions(size: Size(fs * 0.92, fs * 0.9), alignment: PlaceholderAlignment.middle),
    ]);
  }
  tp.layout(maxWidth: maxWidth);
  return Label._(tp, suits, fs * 0.4, suitColor);
}

enum ButtonStyle52 { primary, secondary, ember }

/// A button drawn in the game's style: a brass plaque, a dark glass one, or
/// an ember one for burning. Presses sink and spring back.
class Button extends PositionComponent with TapCallbacks {
  Button(this.label,
      {required Vector2 position, required Vector2 size, required this.onPressed, bool primary = true, ButtonStyle52? style, this.icon})
      : style = style ?? (primary ? ButtonStyle52.primary : ButtonStyle52.secondary),
        super(position: position, size: size);

  String label;
  bool enabled = true;
  ButtonStyle52 style;
  final void Function() onPressed;

  /// Optional icon painted left of the label, centred at the given offset.
  void Function(Canvas canvas, Offset at, bool enabled)? icon;
  bool _down = false;
  double _press = 0;
  double _pulse = 0;

  /// Glow to draw attention (e.g. the play button once 5 are picked).
  bool pulse = false;

  @override
  void update(double dt) {
    _press += ((_down ? 1.0 : 0.0) - _press) * (dt * 24).clamp(0, 1);
    _pulse = pulse ? (_pulse + dt) : 0;
  }

  @override
  void render(Canvas canvas) {
    final r = RRect.fromRectAndRadius(size.toRect(), Radius.circular(size.y / 2));
    final on = enabled;
    final sink = 3 * _press;
    switch (style) {
      case ButtonStyle52.primary:
      case ButtonStyle52.ember:
        final ember = style == ButtonStyle52.ember;
        final top = ember ? const Color(0xFFFFA25A) : const Color(0xFFF4D48C);
        final mid = ember ? Palette.ember : Palette.accent;
        final edge = ember ? const Color(0xFF7A2410) : const Color(0xFF7A5A1E);
        if (on && pulse) {
          final g = 0.35 + 0.25 * math.sin(_pulse * 5);
          canvas.drawRRect(
              r.inflate(4),
              Paint()
                ..color = mid.withValues(alpha: g)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
        }
        canvas.drawRRect(r.shift(const Offset(0, 4)), Paint()..color = const Color(0x66000000));
        canvas.drawRRect(r.shift(const Offset(0, 3)), Paint()..color = edge.withValues(alpha: on ? 1 : 0.35));
        final face = r.shift(Offset(0, sink));
        canvas.drawRRect(
            face,
            Paint()
              ..shader = Gradient.linear(Offset(0, sink), Offset(0, size.y + sink),
                  on ? [top, mid] : [top.withValues(alpha: 0.22), mid.withValues(alpha: 0.22)]));
        // Specular line along the top.
        canvas.drawRRect(
            face.deflate(2),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = const Color(0x66FFFFFF).withValues(alpha: on ? 0.4 : 0.1));
      case ButtonStyle52.secondary:
        canvas.drawRRect(r.shift(const Offset(0, 3)), Paint()..color = const Color(0x55000000));
        final face = r.shift(Offset(0, sink * 0.6));
        canvas.drawRRect(face, Paint()..color = const Color(0xCC0D2328));
        canvas.drawRRect(
            face,
            Paint()
              ..color = Palette.brass.withValues(alpha: on ? 0.55 : 0.2)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2);
    }
    final dark = style != ButtonStyle52.secondary;
    final tp = layoutText(
      label,
      TextStyle(
        color: dark ? const Color(0xFF2A1F12).withValues(alpha: on ? 1 : 0.45) : (on ? Palette.ink : Palette.inkFaint),
        fontSize: style == ButtonStyle52.primary ? 17 : 13.5,
        fontWeight: FontWeight.w900,
        letterSpacing: style == ButtonStyle52.primary ? 1.8 : 1.0,
      ),
      maxWidth: size.x - 12,
    );
    final iconW = icon == null ? 0.0 : 20.0;
    final x0 = (size.x - tp.width - iconW) / 2;
    final y = (size.y - tp.height) / 2 + (dark ? sink : sink * 0.6);
    icon?.call(canvas, Offset(x0 + 7, size.y / 2 + (dark ? sink : 0)), on);
    tp.paint(canvas, Offset(x0 + iconW, y));
  }

  @override
  void onTapDown(TapDownEvent event) {
    _down = enabled;
    if (enabled) Haptics.tap();
  }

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
    final c = Offset(size.x / 2, 40);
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
    title.paint(canvas, Offset((size.x - title.width) / 2, 64));
    final body = layoutText(rule.text, const TextStyle(color: Palette.inkDim, fontSize: 11, height: 1.15),
        maxWidth: size.x - 18, align: TextAlign.center);
    body.paint(canvas, Offset((size.x - body.width) / 2, 66 + title.height + 2));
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
