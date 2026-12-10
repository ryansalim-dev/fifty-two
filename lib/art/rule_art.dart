import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../engine/scoring.dart';
import 'palette.dart';
import 'suits.dart';
import 'table.dart';

/// Rule card icons, drawn in code. Shared by the table's rule card and the
/// collection. Drawn around [c] at [s] times the table's size (about 70 x 40).
abstract final class RuleArt {
  static const _facet = Color(0xFF2A1F12);

  static void _text(Canvas canvas, String t, Offset at, double size) {
    final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(color: Palette.ink, fontSize: size, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, 0));
  }

  static void icon(Canvas canvas, RuleCard rule, Offset c, {double s = 1}) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(s);
    const o = Offset.zero;
    switch (rule) {
      case RuleCard.flushDouble:
        for (var i = 0; i < 5; i++) {
          SuitGlyphs.draw(canvas, 1, o + Offset((i - 2) * 13.0, (i - 2).abs() * 3.0 - 4), 5.5, Palette.brass, facetColor: _facet);
        }
        _text(canvas, '×2', const Offset(0, 8), 15);
      case RuleCard.pairsZero:
        SuitGlyphs.draw(canvas, 0, const Offset(-9, -2), 10, Palette.brass, facetColor: _facet);
        SuitGlyphs.draw(canvas, 3, const Offset(9, -2), 10, Palette.brass, facetColor: _facet);
        _text(canvas, '= 0', const Offset(0, 10), 15);
      case RuleCard.straightDouble:
        // Five little cards stepping up.
        final card = Paint()..color = Palette.brass;
        final edge = Paint()
          ..color = _facet
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
        for (var i = 0; i < 5; i++) {
          final r = RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset((i - 2) * 9.0, 2 - i * 3.0), width: 9, height: 13), const Radius.circular(1.6));
          canvas.drawRRect(r, card);
          canvas.drawRRect(r, edge);
        }
        _text(canvas, '×2', const Offset(0, 8), 15);
      case RuleCard.tripsDouble:
        for (var i = 0; i < 3; i++) {
          SuitGlyphs.draw(canvas, [0, 1, 3][i], Offset((i - 1) * 15.0, i == 1 ? -6 : -3), 7, Palette.brass, facetColor: _facet);
        }
        _text(canvas, '×2', const Offset(0, 8), 15);
      case RuleCard.fullHouseDouble:
        final house = Path()
          ..moveTo(-12, -2)
          ..lineTo(0, -13)
          ..lineTo(12, -2)
          ..lineTo(9, -2)
          ..lineTo(9, 6)
          ..lineTo(-9, 6)
          ..lineTo(-9, -2)
          ..close();
        canvas.drawPath(house, Paint()..color = Palette.brass);
        canvas.drawRect(const Rect.fromLTWH(-2.5, 0, 5, 6), Paint()..color = _facet);
        _text(canvas, '×2', const Offset(0, 8), 15);
      case RuleCard.slim:
        for (var i = 0; i < 4; i++) {
          SuitGlyphs.draw(canvas, [0, 3, 1, 2][i], Offset((i - 1.5) * 10.0 + (i < 2 ? -3 : 3), -3), 5.5, Palette.brass,
              facetColor: _facet);
        }
        _text(canvas, '= 0', const Offset(0, 8), 15);
      case RuleCard.faceValue:
        // J, Q, K on three small cards, fanned.
        final card = Paint()..color = Palette.brass;
        for (var i = 0; i < 3; i++) {
          canvas.save();
          canvas.translate((i - 1) * 11.0, -3 + (i == 1 ? -2 : 0));
          canvas.rotate((i - 1) * 0.22);
          final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 12, height: 16), const Radius.circular(2));
          canvas.drawRRect(r, card);
          canvas.drawRRect(
              r,
              Paint()
                ..color = _facet
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1);
          final tp = TextPainter(
              text: TextSpan(
                  text: 'JQK'[i], style: const TextStyle(color: _facet, fontSize: 9.5, fontWeight: FontWeight.w900)),
              textDirection: TextDirection.ltr)
            ..layout();
          tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
          canvas.restore();
        }
        _text(canvas, '+2', const Offset(0, 8), 15);
      case RuleCard.climber:
        // Three steps rising, with an arrow over them.
        final step = Paint()..color = Palette.brass;
        for (var i = 0; i < 3; i++) {
          final hgt = 4.0 + i * 4;
          canvas.drawRect(Rect.fromLTWH(-16 + i * 11.0, 6 - hgt, 9, hgt), step);
        }
        final arrow = Paint()
          ..color = Palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(const Offset(-16, -7), const Offset(8, -13), arrow);
        canvas.drawLine(const Offset(8, -13), const Offset(3, -14.5), arrow);
        canvas.drawLine(const Offset(8, -13), const Offset(4.5, -9), arrow);
        _text(canvas, '×2', const Offset(0, 8), 15);
      case RuleCard.openBook:
        // An open book: two pages and a spine.
        final page = Paint()..color = Palette.brass;
        final left = Path()
          ..moveTo(0, -8)
          ..quadraticBezierTo(-8, -13, -17, -10)
          ..lineTo(-17, 4)
          ..quadraticBezierTo(-8, 1, 0, 6)
          ..close();
        final right = Path()
          ..moveTo(0, -8)
          ..quadraticBezierTo(8, -13, 17, -10)
          ..lineTo(17, 4)
          ..quadraticBezierTo(8, 1, 0, 6)
          ..close();
        canvas.drawPath(left, page);
        canvas.drawPath(right, page);
        final rule = Paint()
          ..color = _facet
          ..strokeWidth = 1;
        canvas.drawLine(const Offset(0, -8), const Offset(0, 6), rule);
        for (var k = 0; k < 3; k++) {
          final y = -6.0 + k * 3.5;
          canvas.drawLine(Offset(-13, y), Offset(-4, y + 1), rule);
          canvas.drawLine(Offset(4, y + 1), Offset(13, y), rule);
        }
        _text(canvas, '5', const Offset(0, 8), 15);
      case RuleCard.kindling:
        Icons52.flame(canvas, const Offset(0, -4), 20);
        _text(canvas, '+4', const Offset(0, 8), 15);
    }
    canvas.restore();
  }
}
