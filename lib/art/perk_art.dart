import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../engine/perks.dart';
import 'palette.dart';
import 'suits.dart';
import 'table.dart';

/// Tour perk icons, drawn in code around [ctr] in about an 80 x 80 box.
/// Shared by the perk picker and the collection.
abstract final class PerkArt {
  static const _ink = Color(0xFF1E1638);

  static void _label(Canvas c, String t, Offset top, double size) {
    final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(color: Palette.ink, fontSize: size, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, top - Offset(tp.width / 2, 0));
  }

  static void draw(Canvas c, Perk perk, Offset ctr) {
    final line = Paint()
      ..color = Palette.brass
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    c.drawCircle(ctr, 38, Paint()..color = Palette.brass.withValues(alpha: 0.10));
    switch (perk) {
      case Perk.extraPeek:
        final eye = Path()
          ..moveTo(ctr.dx - 30, ctr.dy)
          ..quadraticBezierTo(ctr.dx, ctr.dy - 26, ctr.dx + 30, ctr.dy)
          ..quadraticBezierTo(ctr.dx, ctr.dy + 26, ctr.dx - 30, ctr.dy);
        c.drawPath(eye, line);
        c.drawCircle(ctr, 9, Paint()..color = Palette.brass);
        c.drawCircle(ctr, 3.5, Paint()..color = _ink);
      case Perk.flushFever:
        for (var i = 0; i < 5; i++) {
          SuitGlyphs.draw(c, 1, ctr + Offset((i - 2) * 15.0, (i - 2).abs() * 5.0 - 6), 8, Palette.suits[1]);
        }
        final x2 = TextPainter(
            text: const TextSpan(text: '×2', style: TextStyle(color: Palette.ink, fontSize: 18, fontWeight: FontWeight.w900)),
            textDirection: TextDirection.ltr)
          ..layout();
        x2.paint(c, ctr + Offset(-x2.width / 2, 12));
      case Perk.richBounties:
        Icons52.target(c, ctr - const Offset(0, 6), 22, Palette.bounty);
        final t = TextPainter(
            text: const TextSpan(text: '×1.5', style: TextStyle(color: Palette.ink, fontSize: 16, fontWeight: FontWeight.w900)),
            textDirection: TextDirection.ltr)
          ..layout();
        t.paint(c, ctr + Offset(-t.width / 2, 20));
      case Perk.fourthBounty:
        for (var i = 0; i < 4; i++) {
          Icons52.target(c, ctr + Offset((i % 2 - 0.5) * 34, (i ~/ 2 - 0.5) * 34), 13, i == 3 ? Palette.ink : Palette.bounty);
        }
      case Perk.freeBurn:
        Icons52.flame(c, ctr - const Offset(0, 4), 50);
        c.drawLine(ctr + const Offset(14, 22), ctr + const Offset(20, 28), line..color = Palette.good);
        c.drawLine(ctr + const Offset(20, 28), ctr + const Offset(32, 12), line);
      case Perk.straightEdge:
        for (var i = 0; i < 5; i++) {
          final r = RRect.fromRectAndRadius(
              Rect.fromCenter(center: ctr + Offset((i - 2) * 12.0, 4 - i * 5.0), width: 12, height: 17), const Radius.circular(2));
          c.drawRRect(r, Paint()..color = Palette.brass);
          c.drawRRect(
              r,
              Paint()
                ..color = _ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2);
        }
        _label(c, '×2', ctr + const Offset(0, 16), 18);
      case Perk.fullBoat:
        final hull = Path()
          ..moveTo(ctr.dx - 26, ctr.dy + 2)
          ..lineTo(ctr.dx + 26, ctr.dy + 2)
          ..lineTo(ctr.dx + 17, ctr.dy + 13)
          ..lineTo(ctr.dx - 17, ctr.dy + 13)
          ..close();
        c.drawPath(hull, Paint()..color = Palette.brass);
        c.drawLine(ctr + const Offset(0, 2), ctr + const Offset(0, -26), line);
        final sail = Path()
          ..moveTo(ctr.dx + 3, ctr.dy - 24)
          ..lineTo(ctr.dx + 20, ctr.dy - 3)
          ..lineTo(ctr.dx + 3, ctr.dy - 3)
          ..close();
        c.drawPath(sail, Paint()..color = Palette.ink);
        final jib = Path()
          ..moveTo(ctr.dx - 3, ctr.dy - 20)
          ..lineTo(ctr.dx - 3, ctr.dy - 3)
          ..lineTo(ctr.dx - 16, ctr.dy - 3)
          ..close();
        c.drawPath(jib, Paint()..color = Palette.brass.withValues(alpha: 0.7));
        _label(c, '×2', ctr + const Offset(0, 16), 16);
      case Perk.pocketChange:
        for (var i = 0; i < 4; i++) {
          final r = Rect.fromCenter(center: ctr + Offset(-8, 8 - i * 6.0), width: 30, height: 10);
          c.drawOval(r, Paint()..color = i.isEven ? Palette.brass : const Color(0xFFC99A44));
          c.drawOval(
              r,
              Paint()
                ..color = _ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1);
        }
        _label(c, '+3', ctr + const Offset(18, -4), 18);
    }
  }
}
