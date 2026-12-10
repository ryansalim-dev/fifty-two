import 'dart:math' as math;
import 'dart:ui';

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

/// The Undealt mark: the Ember Card from the app icon. A tilted paper card
/// with a burnt, glowing bottom edge, a flame pip and spade + heart corner
/// pips. Geometry follows assets/branding/undealt_icon.svg (card units are
/// that file's pixels; the card is 646 tall).
abstract final class Emblem {
  static const _edge = <Offset>[
    Offset(260, 250), Offset(232, 268), Offset(196, 252), Offset(160, 276), Offset(118, 258),
    Offset(80, 282), Offset(40, 262), Offset(0, 286), Offset(-42, 264), Offset(-84, 284),
    Offset(-122, 260), Offset(-162, 280), Offset(-200, 256), Offset(-236, 272), Offset(-260, 254),
  ];

  static final Path _card = () {
    final p = Path()
      ..moveTo(-204, -360)
      ..lineTo(204, -360)
      ..quadraticBezierTo(260, -360, 260, -304);
    for (final o in _edge) {
      p.lineTo(o.dx, o.dy);
    }
    return p
      ..lineTo(-260, -304)
      ..quadraticBezierTo(-260, -360, -204, -360)
      ..close();
  }();

  static final Path _edgeLine = () {
    final p = Path()..moveTo(_edge.first.dx, _edge.first.dy);
    for (final o in _edge.skip(1)) {
      p.lineTo(o.dx, o.dy);
    }
    return p;
  }();

  /// The flame teardrop, centred at [c] with half-width [sx] and half-height [sy].
  static Path tear(Offset c, double sx, double sy) {
    Offset q(double x, double y) => Offset(c.dx + x * sx, c.dy + y * sy);
    final a = q(0, -1);
    final p = Path()..moveTo(a.dx, a.dy);
    void cub(Offset b, Offset d, Offset e) => p.cubicTo(b.dx, b.dy, d.dx, d.dy, e.dx, e.dy);
    cub(q(0.35, -0.45), q(0.66, -0.05), q(0.62, 0.38));
    cub(q(0.58, 0.78), q(0.30, 1), q(0, 1));
    cub(q(-0.30, 1), q(-0.58, 0.78), q(-0.62, 0.38));
    cub(q(-0.66, -0.05), q(-0.35, -0.45), q(0, -1));
    return p..close();
  }

  /// Draw the mark centred at [ctr]; the card is about 2.6 * [r] tall.
  /// [spin] drives a slow sway and the drifting sparks, [glow] the halo.
  static void draw(Canvas c, Offset ctr, double r, {double spin = 0, double glow = 1}) {
    c.drawCircle(
        ctr,
        r * 1.7,
        Paint()
          ..shader = Gradient.radial(ctr, r * 1.7, [
            Palette.ember.withValues(alpha: 0.42 * glow),
            Palette.emberDeep.withValues(alpha: 0.12 * glow),
            Palette.emberDeep.withValues(alpha: 0),
          ], const [0, 0.5, 1]));
    final k = r / 250;
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate((-6 + 1.2 * math.sin(spin * 3)) * math.pi / 180);
    c.scale(k);
    c.translate(0, 37);

    c.drawPath(_card.shift(const Offset(0, 26)),
        Paint()
          ..color = const Color(0x80000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 26 * k));
    c.drawPath(
        _card,
        Paint()
          ..shader = Gradient.linear(const Offset(0, -360), const Offset(0, 286),
              const [Color(0xFFFFF9EE), Color(0xFFF3E9D6), Color(0xFFE2C9A4)], const [0, 0.7, 1]));
    c.save();
    c.clipPath(_card);
    c.drawRect(
        const Rect.fromLTWH(-270, 130, 540, 170),
        Paint()
          ..shader = Gradient.linear(
              const Offset(0, 130), const Offset(0, 300), const [Color(0x00C98A52), Color(0xE67A3E1C)]));
    c.restore();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    c.drawPath(_edgeLine, edge..color = Palette.ember..strokeWidth = 9);
    c.drawPath(_edgeLine, edge..color = Palette.emberHot.withValues(alpha: 0.9)..strokeWidth = 3);

    // Flame pip: a soft halo, the flame, then its bright core.
    c.drawPath(
        tear(const Offset(0, -30), 210, 270),
        Paint()
          ..color = Palette.ember.withValues(alpha: 0.45 * glow.clamp(0, 1))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * k));
    c.drawPath(
        tear(const Offset(0, -30), 185, 245),
        Paint()
          ..shader = Gradient.linear(const Offset(0, 215), const Offset(0, -275),
              const [Palette.emberDeep, Palette.ember, Palette.emberHot], const [0, 0.45, 1]));
    c.drawPath(
        tear(const Offset(4, 90), 84, 120),
        Paint()
          ..shader = Gradient.radial(const Offset(4, 143), 140,
              const [Color(0xFFFFFBEA), Color(0xFFFFE9A8), Palette.emberHot], const [0, 0.6, 1]));

    SuitGlyphs.draw(c, 0, const Offset(-190, -282), 40, const Color(0xFF26304A), facet: false);
    SuitGlyphs.draw(c, 1, const Offset(-190, -194), 34, const Color(0xFFD2473A), facet: false);

    // Sparks lifting off the flame tip, looping with [spin].
    const sparks = [(104.0, -262.0, 9.0, Palette.emberHot), (140.0, -300.0, 6.0, Palette.ember), (92.0, -322.0, 5.0, Palette.emberHot)];
    for (var i = 0; i < sparks.length; i++) {
      final (x, y, rad, col) = sparks[i];
      final f = (spin * 1.5 + i / sparks.length) % 1.0;
      final a = f < 0.15 ? f / 0.15 : (1 - f) / 0.85;
      c.drawCircle(Offset(x + 10 * math.sin(f * math.pi * 2), y - 60 * f), rad, Paint()..color = col.withValues(alpha: a.clamp(0.0, 1.0)));
    }
    c.restore();
  }
}
