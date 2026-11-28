import 'dart:math' as math;
import 'dart:ui';

/// Original suit glyphs, built from simple geometry in a unit box
/// (-1..1 on both axes, y down). Each glyph also has a "facet": a thin cut
/// line drawn in paper colour that gives the deck its own look.
abstract final class SuitGlyphs {
  static final List<Path> shapes = [_spade(), _heart(), _diamond(), _club()];
  static final List<Path> facets = [_spadeFacet(), _heartFacet(), _diamondFacet(), _clubFacet()];

  static Path _heart() {
    // Two lobes from arcs meeting in a sharp point: a slightly squarer heart.
    return Path()
      ..moveTo(0, 0.92)
      ..cubicTo(-0.30, 0.62, -1.0, 0.18, -0.96, -0.32)
      ..cubicTo(-0.92, -0.80, -0.30, -0.98, 0, -0.52)
      ..cubicTo(0.30, -0.98, 0.92, -0.80, 0.96, -0.32)
      ..cubicTo(1.0, 0.18, 0.30, 0.62, 0, 0.92)
      ..close();
  }

  static Path _spade() {
    final p = Path()
      ..moveTo(0, -0.98)
      ..cubicTo(0.34, -0.56, 1.0, -0.20, 0.94, 0.24)
      ..cubicTo(0.90, 0.64, 0.38, 0.72, 0.10, 0.44)
      ..lineTo(0.30, 0.96)
      ..lineTo(-0.30, 0.96)
      ..lineTo(-0.10, 0.44)
      ..cubicTo(-0.38, 0.72, -0.90, 0.64, -0.94, 0.24)
      ..cubicTo(-1.0, -0.20, -0.34, -0.56, 0, -0.98)
      ..close();
    return p;
  }

  static Path _diamond() {
    // A cut gem: the sides bow inward a touch.
    return Path()
      ..moveTo(0, -1)
      ..quadraticBezierTo(0.26, -0.40, 0.76, 0)
      ..quadraticBezierTo(0.26, 0.40, 0, 1)
      ..quadraticBezierTo(-0.26, 0.40, -0.76, 0)
      ..quadraticBezierTo(-0.26, -0.40, 0, -1)
      ..close();
  }

  static Path _club() {
    // Three discs in a trefoil and a flared stem.
    final p = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, -0.50), radius: 0.42))
      ..addOval(Rect.fromCircle(center: const Offset(-0.50, 0.14), radius: 0.42))
      ..addOval(Rect.fromCircle(center: const Offset(0.50, 0.14), radius: 0.42))
      ..addOval(Rect.fromCircle(center: const Offset(0, 0.02), radius: 0.24));
    final stem = Path()
      ..moveTo(-0.08, 0.10)
      ..lineTo(0.08, 0.10)
      ..quadraticBezierTo(0.10, 0.70, 0.34, 0.96)
      ..lineTo(-0.34, 0.96)
      ..quadraticBezierTo(-0.10, 0.70, -0.08, 0.10)
      ..close();
    return Path.combine(PathOperation.union, p, stem);
  }

  static Path _heartFacet() => Path()
    ..moveTo(-0.62, -0.42)
    ..quadraticBezierTo(-0.56, -0.70, -0.28, -0.66);

  static Path _spadeFacet() => Path()
    ..moveTo(-0.14, -0.62)
    ..quadraticBezierTo(-0.52, -0.26, -0.62, 0.12);

  static Path _diamondFacet() => Path()
    ..moveTo(0, -0.70)
    ..lineTo(0, 0.70)
    ..moveTo(-0.46, 0)
    ..lineTo(0.46, 0);

  static Path _clubFacet() => Path()
    ..addArc(Rect.fromCircle(center: const Offset(0, -0.50), radius: 0.26), math.pi * 1.05, math.pi * 0.5);

  /// Draw suit [s] centred at [c] with half-size [r].
  static void draw(Canvas canvas, int s, Offset c, double r, Color color,
      {bool facet = true, Color facetColor = const Color(0xFFF6EFE2)}) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(r);
    canvas.drawPath(shapes[s], Paint()..color = color..isAntiAlias = true);
    if (facet && r >= 7) {
      canvas.drawPath(
        facets[s],
        Paint()
          ..color = facetColor.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4 / r
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }
}
