import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../engine/progress.dart';
import 'palette.dart';
import 'suits.dart';
import 'themes.dart';

/// The card room, drawn in code: a teal felt table under a hanging lantern,
/// framed by a walnut rail with a brass inlay. Cached as one picture per size.
abstract final class TableArt {
  static final Map<(int, int, TableTheme), Picture> _cache = {};

  static final Map<(int, int, TableTheme), Image> _images = {};

  /// Draws the table from a raster cache (2x), which is cheaper per frame
  /// than replaying thousands of felt fibres. [theme] defaults to the one in use.
  static void drawCached(Canvas c, Size s, {bool printed = true, TableTheme? theme}) {
    final t = theme ?? Looks.table;
    final key = (s.width.round() * (printed ? 1 : -1), s.height.round(), t);
    final img = _images.putIfAbsent(key, () {
      final rec = PictureRecorder();
      final cv = Canvas(rec)..scale(2);
      _paint(cv, s, printed, Looks.tableLookOf(t));
      return rec.endRecording().toImageSync((s.width * 2).round(), (s.height * 2).round());
    });
    c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Offset.zero & s,
        Paint()..filterQuality = FilterQuality.medium);
  }

  static void draw(Canvas c, Size s, {bool printed = true, TableTheme? theme}) {
    final t = theme ?? Looks.table;
    final key = (s.width.round() * (printed ? 1 : -1), s.height.round(), t);
    final pic = _cache.putIfAbsent(key, () {
      final rec = PictureRecorder();
      _paint(Canvas(rec), s, printed, Looks.tableLookOf(t));
      return rec.endRecording();
    });
    c.drawPicture(pic);
  }

  static void _paint(Canvas c, Size s, bool printed, TableLook look) {
    final r = Offset.zero & s;
    // Felt: lit from above, falling off to the rail.
    c.drawRect(
      r,
      Paint()
        ..shader = Gradient.radial(
          Offset(s.width / 2, s.height * 0.42),
          s.height * 0.75,
          [look.light, look.felt, look.deep],
          const [0, 0.55, 1],
        ),
    );
    // Felt nap: a fixed scatter of fibres, lighter and darker.
    final rnd = math.Random(52);
    final light = Paint()..color = const Color(0x0DFFFFFF);
    final dark = Paint()..color = const Color(0x14000000);
    for (var i = 0; i < 2600; i++) {
      final p = Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height);
      final a = rnd.nextDouble() * math.pi;
      final d = Offset(math.cos(a), math.sin(a)) * (0.6 + rnd.nextDouble() * 1.4);
      c.drawLine(p - d, p + d, (i.isEven ? light : dark)..strokeWidth = 0.6);
    }
    // Lantern glow from above.
    c.drawRect(
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = Gradient.radial(
          Offset(s.width / 2, -s.height * 0.06),
          s.height * 0.62,
          [Palette.lantern.withValues(alpha: 0.20), Palette.lantern.withValues(alpha: 0.05), const Color(0x00000000)],
          const [0, 0.5, 1],
        ),
    );

    if (printed) _printedLines(c, s);

    // Vignette.
    c.drawRect(
      r,
      Paint()
        ..shader = Gradient.radial(
          Offset(s.width / 2, s.height * 0.48),
          s.height * 0.68,
          const [Color(0x00000000), Color(0x00000000), Color(0x8C000000)],
          const [0, 0.62, 1],
        ),
    );

    // Walnut rail with a brass inlay, following the phone's corners.
    final outer = RRect.fromRectAndRadius(r.deflate(1), const Radius.circular(46));
    final rail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..shader = Gradient.linear(Offset.zero, Offset(s.width, s.height), const [
        Palette.walnutLight,
        Palette.walnut,
        Palette.walnutLight,
        Palette.walnut,
      ], const [
        0,
        0.35,
        0.7,
        1
      ]);
    c.drawRRect(outer.deflate(3.5), rail);
    c.drawRRect(
        outer.deflate(8.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Palette.brass.withValues(alpha: 0.55));
    c.drawRRect(
        outer.deflate(10),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x40000000));
  }

  /// Lines printed on the felt, like a card table's: an arc around the hand
  /// with a double rule.
  static void _printedLines(Canvas c, Size s) {
    final ink = Paint()
      ..color = Palette.brass.withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final cx = s.width / 2;
    final arc = Rect.fromCenter(center: Offset(cx, s.height * 0.80), width: s.width * 1.25, height: s.height * 0.42);
    c.drawArc(arc, math.pi * 1.08, math.pi * 0.84, false, ink);
    c.drawArc(arc.inflate(7), math.pi * 1.1, math.pi * 0.8, false, ink..strokeWidth = 0.7);
  }
}

/// Small icons drawn in code for the HUD.
abstract final class Icons52 {
  /// A flame: one burn.
  static void flame(Canvas c, Offset ctr, double h, {bool lit = true, double flicker = 0}) {
    final w = h * 0.62;
    final tip = ctr + Offset(math.sin(flicker * 6.3) * w * 0.08, -h / 2);
    final body = Path()
      ..moveTo(tip.dx, tip.dy)
      ..cubicTo(ctr.dx + w * 0.55, ctr.dy - h * 0.1, ctr.dx + w * 0.62, ctr.dy + h * 0.42, ctr.dx, ctr.dy + h / 2)
      ..cubicTo(ctr.dx - w * 0.62, ctr.dy + h * 0.42, ctr.dx - w * 0.55, ctr.dy - h * 0.1, tip.dx, tip.dy)
      ..close();
    if (!lit) {
      c.drawPath(
          body,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Palette.inkFaint);
      return;
    }
    c.drawCircle(ctr + Offset(0, h * 0.12), h * 0.55, Paint()..color = Palette.ember.withValues(alpha: 0.18));
    c.drawPath(
        body,
        Paint()
          ..shader = Gradient.linear(Offset(ctr.dx, ctr.dy - h / 2), Offset(ctr.dx, ctr.dy + h / 2),
              const [Palette.emberHot, Palette.ember, Palette.emberDeep], const [0, 0.55, 1]));
    final core = Path()
      ..addOval(Rect.fromCenter(center: ctr + Offset(0, h * 0.2), width: w * 0.42, height: h * 0.42));
    c.drawPath(core, Paint()..color = const Color(0xFFFFF3C4));
  }

  /// A target: a bounty.
  static void target(Canvas c, Offset ctr, double r, Color color) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.16
      ..color = color;
    c.drawCircle(ctr, r, p);
    c.drawCircle(ctr, r * 0.55, p);
    c.drawCircle(ctr, r * 0.18, Paint()..color = color);
  }
}

/// The Fifty-Two medallion: a sun with a crescent bite, "52" at its heart.
/// Echoes the K (sun), Q (crescent) and the card back.
abstract final class Emblem {
  static void draw(Canvas c, Offset ctr, double r, {double spin = 0, double glow = 1}) {
    c.drawCircle(
        ctr,
        r * 1.5,
        Paint()
          ..shader = Gradient.radial(ctr, r * 1.5,
              [Palette.lantern.withValues(alpha: 0.35 * glow), Palette.lantern.withValues(alpha: 0)]));
    final ray = Paint()
      ..color = Palette.brass
      ..strokeWidth = r * 0.07
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 16; i++) {
      final a = spin + i * math.pi / 8;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(ctr + d * r * 1.02, ctr + d * r * (i.isEven ? 1.32 : 1.18), ray);
    }
    c.drawCircle(
        ctr, r, Paint()..shader = Gradient.radial(ctr - Offset(r * 0.3, r * 0.3), r * 1.4, const [Palette.backMid, Palette.backDeep]));
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..color = Palette.brass
      ..strokeWidth = r * 0.06;
    c.drawCircle(ctr, r, rim);
    c.drawCircle(ctr, r * 0.86, rim..strokeWidth = r * 0.02);
    // Crescent: a thin bright sliver along the upper left.
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: ctr, radius: r * 0.8)),
      Path()..addOval(Rect.fromCircle(center: ctr + Offset(r * 0.14, r * 0.1), radius: r * 0.76)),
    );
    c.drawPath(moon, Paint()..color = Palette.brass.withValues(alpha: 0.85));
    for (var s = 0; s < 4; s++) {
      final a = -math.pi / 2 + s * math.pi / 2 + math.pi / 4;
      SuitGlyphs.draw(c, s, ctr + Offset(math.cos(a), math.sin(a)) * r * 0.62, r * 0.09, Palette.brass, facet: false);
    }
    final tp = TextPainter(
      text: TextSpan(
        text: '52',
        style: TextStyle(color: Palette.brass, fontSize: r * 0.78, fontWeight: FontWeight.w900, letterSpacing: -r * 0.02, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, ctr - Offset(tp.width / 2, tp.height / 2));
  }
}
