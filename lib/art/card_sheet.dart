import 'package:flutter/widgets.dart';

import '../engine/cards.dart';
import 'card_art.dart';
import 'palette.dart';

/// Every card face plus the back on one page, for reviewing the art.
/// Open the web build with ?sheet=1.
class CardSheet extends StatelessWidget {
  const CardSheet({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Palette.tableBottom,
        child: CustomPaint(painter: _SheetPainter(), size: Size.infinite),
      );
}

class _SheetPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cols = 14, gap = 8.0, pad = 16.0;
    final w = (size.width - 2 * pad - gap * (cols - 1)) / cols;
    final h = w * CardArt.aspect;
    for (var s = 0; s < 4; s++) {
      for (var r = 2; r <= 14; r++) {
        final x = pad + (r - 2) * (w + gap), y = pad + s * (h + gap);
        CardArt.draw(canvas, Rect.fromLTWH(x, y, w, h), card: cardOf(r, s));
      }
    }
    CardArt.draw(canvas, Rect.fromLTWH(pad + 13 * (w + gap), pad, w, h), faceUp: false);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
