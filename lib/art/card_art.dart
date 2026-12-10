import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../engine/cards.dart';
import '../engine/progress.dart';
import 'palette.dart';
import 'suits.dart';
import 'themes.dart';

/// Procedural card art. Everything is drawn in a 100 x 140 design box and
/// scaled, then cached as a Picture per card and size, so there are no image
/// assets to ship and the art stays sharp at any resolution.
abstract final class CardArt {
  static const double designW = 100;
  static const double designH = 140;
  static const double aspect = designH / designW;

  static final Map<int, Picture> _faces = {};
  static final Map<CardBack, Picture> _backs = {};

  static Picture face(CardId c) => _faces.putIfAbsent(c, () => _record((cv) => _paintFace(cv, c)));

  /// Forget the cached faces, after the suit colours change.
  static void clearFaces() => _faces.clear();

  /// A card back: [style], or the one in use.
  static Picture back([CardBack? style]) {
    final b = style ?? Looks.back;
    return _backs.putIfAbsent(b, () => _record((cv) => _paintBack(cv, Looks.backLookOf(b))));
  }

  /// Draws a card (face or back) into [dst]. [backStyle] picks a back other
  /// than the one in use (the collection's previews).
  static void draw(Canvas canvas, Rect dst, {CardId? card, bool faceUp = true, CardBack? backStyle}) {
    canvas.save();
    canvas.translate(dst.left, dst.top);
    canvas.scale(dst.width / designW, dst.height / designH);
    canvas.drawPicture(faceUp && card != null ? face(card) : back(backStyle));
    canvas.restore();
  }

  static Picture _record(void Function(Canvas) paint) {
    final rec = PictureRecorder();
    paint(Canvas(rec));
    return rec.endRecording();
  }

  static final RRect _outline = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, designW, designH), const Radius.circular(9));

  // ---------------------------------------------------------------- face

  static void _paintFace(Canvas c, CardId card) {
    final rank = rankOf(card), suit = suitOf(card);
    final color = Palette.suits[suit];

    c.drawRRect(
      _outline,
      Paint()
        ..shader = Gradient.linear(const Offset(0, 0), const Offset(0, designH),
            [Palette.paper, Palette.paper, Palette.paperShade], [0, 0.6, 1]),
    );
    // Paper grain: a fixed scatter of faint flecks, seeded per card.
    final grain = Paint()..color = Palette.paperEdge.withValues(alpha: 0.18);
    var g = card * 2654435761 % 4294967296 + 1;
    for (var i = 0; i < 26; i++) {
      g = (g * 1103515245 + 12345) % 2147483648;
      final x = 6 + (g % 88).toDouble();
      g = (g * 1103515245 + 12345) % 2147483648;
      final y = 6 + (g % 128).toDouble();
      c.drawCircle(Offset(x, y), 0.6, grain);
    }
    c.drawRRect(
        _outline,
        Paint()
          ..color = Palette.paperEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    // Inner frame with clipped corners, tinted by suit.
    final frame = Path()
      ..moveTo(30, 6)
      ..lineTo(88, 6)
      ..lineTo(94, 12)
      ..lineTo(94, 108)
      ..moveTo(70, 134)
      ..lineTo(12, 134)
      ..lineTo(6, 128)
      ..lineTo(6, 32);
    c.drawPath(
        frame,
        Paint()
          ..color = color.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);

    _index(c, rank, suit, color);
    c.save();
    c.translate(designW, designH);
    c.rotate(math.pi);
    _index(c, rank, suit, color);
    c.restore();

    if (rank <= 10) {
      _pips(c, rank, suit, color);
    } else if (rank == 14) {
      _ace(c, suit, color);
    } else {
      _court(c, rank, suit, color);
    }
  }

  static void _index(Canvas c, int rank, int suit, Color color) {
    final label = rankLabel(rank);
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: label.length > 1 ? 21 : 24,
          fontWeight: FontWeight.w800,
          letterSpacing: label.length > 1 ? -1.5 : 0,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final cx = 16.0;
    tp.paint(c, Offset(cx - tp.width / 2, 9));
    SuitGlyphs.draw(c, suit, Offset(cx, 9 + tp.height + 8), 7, color);
  }

  static const _l = 35.0, _m = 50.0, _r = 65.0;

  static List<Offset> _pipLayout(int n) {
    const top = 32.0, bot = 108.0;
    double y(double t) => top + (bot - top) * t;
    final four = [y(0), y(1 / 3), y(2 / 3), y(1)];
    return switch (n) {
      2 => [Offset(_m, y(0)), Offset(_m, y(1))],
      3 => [Offset(_m, y(0)), Offset(_m, y(0.5)), Offset(_m, y(1))],
      4 => [Offset(_l, y(0)), Offset(_r, y(0)), Offset(_l, y(1)), Offset(_r, y(1))],
      5 => [..._pipLayout(4), Offset(_m, y(0.5))],
      6 => [for (final t in [0.0, 0.5, 1.0]) ...[Offset(_l, y(t)), Offset(_r, y(t))]],
      7 => [..._pipLayout(6), Offset(_m, y(0.25))],
      8 => [..._pipLayout(6), Offset(_m, y(0.25)), Offset(_m, y(0.75))],
      9 => [for (final yy in four) ...[Offset(_l, yy), Offset(_r, yy)], Offset(_m, y(0.5))],
      _ => [
          for (final yy in four) ...[Offset(_l, yy), Offset(_r, yy)],
          Offset(_m, y(1 / 6)),
          Offset(_m, y(5 / 6)),
        ],
    };
  }

  static void _pips(Canvas c, int rank, int suit, Color color) {
    final r = rank >= 9 ? 7.5 : 9.0;
    for (final p in _pipLayout(rank)) {
      if (p.dy > 70.5) {
        c.save();
        c.translate(p.dx, p.dy);
        c.rotate(math.pi);
        SuitGlyphs.draw(c, suit, Offset.zero, r, color);
        c.restore();
      } else {
        SuitGlyphs.draw(c, suit, p, r, color);
      }
    }
  }

  static void _ace(Canvas c, int suit, Color color) {
    const ctr = Offset(50, 70);
    final ring = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    c.drawCircle(ctr, 33, ring);
    c.drawCircle(ctr, 28, ring..strokeWidth = 0.6);
    for (var i = 0; i < 4; i++) {
      final a = math.pi / 4 + i * math.pi / 2;
      c.drawCircle(ctr + Offset(math.cos(a), math.sin(a)) * 33, 2.2, Paint()..color = color);
    }
    SuitGlyphs.draw(c, suit, ctr, 22, color);
  }

  /// Court cards get emblems, not portraits: J a lantern, Q a crescent,
  /// K a sun. Each holds its suit at the centre.
  static void _court(Canvas c, int rank, int suit, Color color) {
    const ctr = Offset(50, 72);
    final fill = Paint()..color = color;
    final soft = Paint()..color = color.withValues(alpha: 0.14);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (rank) {
      case 11: // Lantern
        c.drawLine(const Offset(50, 30), const Offset(50, 38), line);
        c.drawArc(Rect.fromCircle(center: const Offset(50, 30), radius: 6), math.pi, math.pi, false, line);
        final body = RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: 44, height: 56), const Radius.circular(14));
        c.drawRRect(body, soft);
        c.drawRRect(body, line);
        c.drawLine(const Offset(36, 44), const Offset(64, 44), line);
        c.drawLine(const Offset(36, 100), const Offset(64, 100), line);
        for (final x in [40.0, 60.0]) {
          c.drawLine(Offset(x, 48), Offset(x, 96), line..strokeWidth = 1);
        }
        line.strokeWidth = 2;
        c.drawRect(Rect.fromCenter(center: const Offset(50, 106), width: 20, height: 5), fill);
      case 12: // Crescent
        final moon = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: ctr, radius: 30)),
          Path()..addOval(Rect.fromCircle(center: ctr + const Offset(13, -9), radius: 25)),
        );
        c.drawCircle(ctr, 30, soft);
        c.drawPath(moon, fill);
        for (final p in const [Offset(70, 46), Offset(78, 62), Offset(66, 100)]) {
          _star(c, p, 4, color);
        }
      default: // Sun
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          final d = Offset(math.cos(a), math.sin(a));
          final long = i.isEven;
          c.drawLine(ctr + d * 25, ctr + d * (long ? 36 : 31), line);
        }
        c.drawCircle(ctr, 21, soft);
        c.drawCircle(ctr, 21, line);
    }
    final glyphC = rank == 12 ? ctr + const Offset(-10, 4) : ctr;
    if (rank == 12) {
      c.drawCircle(glyphC, 11, Paint()..color = Palette.paper);
    }
    SuitGlyphs.draw(c, suit, glyphC, rank == 12 ? 8 : 11, color);
  }

  static void _star(Canvas c, Offset p, double r, Color color) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 - math.pi / 2;
      final rr = i.isEven ? r : r * 0.35;
      final pt = p + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    c.drawPath(path..close(), Paint()..color = color);
  }

  // ---------------------------------------------------------------- back

  static void _paintBack(Canvas c, BackLook look) {
    final trim = look.trim;
    c.drawRRect(
      _outline,
      Paint()..shader = Gradient.radial(const Offset(50, 60), 90, [look.mid, look.deep]),
    );
    c.save();
    c.clipRRect(_outline.deflate(7));
    switch (look.pattern) {
      case BackPattern.lattice:
        // Woven lattice: two families of diagonals, a dot at each crossing.
        final weave = Paint()
          ..color = trim.withValues(alpha: 0.16)
          ..strokeWidth = 0.8;
        for (var k = -150.0; k < 260; k += 11) {
          c.drawLine(Offset(k, 0), Offset(k + designH, designH), weave);
          c.drawLine(Offset(k, designH), Offset(k + designH, 0), weave);
        }
        final dot = Paint()..color = trim.withValues(alpha: 0.28);
        for (var y = 5.5; y < designH; y += 11) {
          for (var x = ((y / 11).floor().isEven ? 0.0 : 5.5); x < designW; x += 11) {
            c.drawCircle(Offset(x, y), 0.9, dot);
          }
        }
      case BackPattern.rays:
        // Sunburst: alternating wedges from the centre, with rings.
        const ctr = Offset(50, 70);
        final wedge = Paint()..color = trim.withValues(alpha: 0.12);
        for (var i = 0; i < 36; i += 2) {
          final a0 = i * math.pi / 18, a1 = (i + 1) * math.pi / 18;
          c.drawPath(
              Path()
                ..moveTo(ctr.dx, ctr.dy)
                ..lineTo(ctr.dx + math.cos(a0) * 120, ctr.dy + math.sin(a0) * 120)
                ..lineTo(ctr.dx + math.cos(a1) * 120, ctr.dy + math.sin(a1) * 120)
                ..close(),
              wedge);
        }
        final ring = Paint()
          ..color = trim.withValues(alpha: 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7;
        for (var r = 44.0; r < 100; r += 9) {
          c.drawCircle(ctr, r, ring);
        }
      case BackPattern.chevron:
        // Stacked chevrons, alternating strong and faint rows.
        for (var y = -10.0, i = 0; y < designH + 10; y += 8, i++) {
          final p = Paint()
            ..color = trim.withValues(alpha: i.isEven ? 0.24 : 0.1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1;
          final path = Path()..moveTo(-4, y + 6);
          for (var x = -4.0; x < designW + 10; x += 12) {
            path
              ..lineTo(x + 6, y)
              ..lineTo(x + 12, y + 6);
          }
          c.drawPath(path, p);
        }
    }
    c.restore();
    final rim = Paint()
      ..color = trim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    c.drawRRect(_outline.deflate(5), rim);
    c.drawRRect(_outline.deflate(8), rim..strokeWidth = 0.6);

    // Medallion: a square turned 45 degrees around a ring, "52" inside.
    const ctr = Offset(50, 70);
    final med = Path()
      ..moveTo(50, 36)
      ..lineTo(84, 70)
      ..lineTo(50, 104)
      ..lineTo(16, 70)
      ..close();
    c.drawPath(med, Paint()..color = look.deep);
    c.drawPath(
        med,
        Paint()
          ..color = trim
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
    c.drawCircle(ctr, 20, Paint()..color = trim.withValues(alpha: 0.12));
    c.drawCircle(
        ctr,
        20,
        Paint()
          ..color = trim
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8);
    for (var s = 0; s < 4; s++) {
      final a = -math.pi / 2 + s * math.pi / 2;
      SuitGlyphs.draw(c, s, ctr + Offset(math.cos(a), math.sin(a)) * 27, 3.2, trim, facet: false);
    }
    final tp = TextPainter(
      text: TextSpan(
        text: '52',
        style: TextStyle(color: trim, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, ctr - Offset(tp.width / 2, tp.height / 2));
  }
}
