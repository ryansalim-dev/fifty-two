import 'package:material_ui/material_ui.dart';

import '../art/palette.dart';
import '../art/table.dart';
import '../art/themes.dart';
import '../engine/progress.dart';
import '../game/haptics.dart';
import '../game/sound.dart';

enum PlaqueStyle { brass, glass, ember }

/// The game's button outside the table: a brass plaque, a dark glass one or
/// an ember one. Sinks when pressed.
class PlaqueButton extends StatefulWidget {
  const PlaqueButton({
    super.key,
    required this.label,
    required this.onTap,
    this.sub,
    this.style = PlaqueStyle.brass,
    this.leading,
    this.height = 64,
  });
  final String label;
  final String? sub;
  final VoidCallback? onTap;
  final PlaqueStyle style;
  final Widget? leading;
  final double height;

  @override
  State<PlaqueButton> createState() => _PlaqueButtonState();
}

class _PlaqueButtonState extends State<PlaqueButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final (top, mid, edge, text) = switch (widget.style) {
      PlaqueStyle.brass => (const Color(0xFFF4D48C), Palette.accent, const Color(0xFF7A5A1E), const Color(0xFF2A1F12)),
      PlaqueStyle.ember => (const Color(0xFFFFA25A), Palette.ember, const Color(0xFF7A2410), const Color(0xFF2A1208)),
      PlaqueStyle.glass => (const Color(0xF0173A40), const Color(0xF00B1F24), const Color(0xFF050E10), Palette.ink),
    };
    final sink = _down ? 3.0 : 0.0;
    final radius = BorderRadius.circular(widget.height / 2.6);
    return GestureDetector(
      onTapDown: on
          ? (_) {
              setState(() => _down = true);
              Haptics.tap();
              Sound.button();
            }
          : null,
      onTapCancel: () => setState(() => _down = false),
      onTapUp: on
          ? (_) {
              setState(() => _down = false);
              widget.onTap!();
            }
          : null,
      child: Opacity(
        opacity: on ? 1 : 0.45,
        child: SizedBox(
          height: widget.height + 4,
          child: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 4,
              height: widget.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: edge,
                  borderRadius: radius,
                  boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 10, offset: Offset(0, 4))],
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 60),
              left: 0,
              right: 0,
              top: sink,
              height: widget.height,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, mid]),
                  borderRadius: radius,
                  border: Border.all(
                      color: widget.style == PlaqueStyle.glass ? Palette.brass.withValues(alpha: 0.6) : const Color(0x55FFFFFF),
                      width: 1.2),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(children: [
                  if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 14)],
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: widget.leading == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(widget.label,
                              maxLines: 1,
                              style: TextStyle(
                                  color: text,
                                  fontSize: widget.height < 56 ? 15 : 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: widget.height < 56 ? 1.4 : 2)),
                        ),
                        if (widget.sub != null) ...[
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(widget.sub!,
                                maxLines: 1,
                                style: TextStyle(
                                    color: text.withValues(alpha: 0.72), fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A dark glass panel with a brass rim, for dialogs.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(22, 22, 22, 18), this.width = 340});
  final Widget child;
  final EdgeInsets padding;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        padding: padding,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF5173A40), Color(0xF5091A1F)]),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Palette.brass.withValues(alpha: 0.8), width: 1.4),
          boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: child,
      );
}

/// Brass gradient text for titles.
class BrassText extends StatelessWidget {
  const BrassText(this.text, {super.key, this.size = 40, this.spacing = 4});
  final String text;
  final double size;
  final double spacing;

  @override
  Widget build(BuildContext context) => ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF0C2), Color(0xFFE2B862), Color(0xFFA47A2C)],
          stops: [0, 0.55, 1],
        ).createShader(r),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: size,
              fontWeight: FontWeight.w900,
              letterSpacing: spacing,
              height: 1,
              shadows: const [Shadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 4))],
            )),
      );
}

/// The card room behind menus.
class TableBackdrop extends StatelessWidget {
  const TableBackdrop({super.key, this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        RepaintBoundary(child: CustomPaint(painter: _TablePainter(Looks.table))),
        ?child,
      ]);
}

class _TablePainter extends CustomPainter {
  _TablePainter(this.theme);
  final TableTheme theme;

  @override
  void paint(Canvas canvas, Size size) => TableArt.draw(canvas, size, printed: false, theme: theme);

  @override
  bool shouldRepaint(covariant _TablePainter old) => old.theme != theme;
}

/// Fade-and-rise page transition used between menus and the table.
Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(c), child: child),
        );
      },
    );
