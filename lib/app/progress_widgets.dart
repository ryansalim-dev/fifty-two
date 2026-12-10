import 'package:material_ui/material_ui.dart';

import '../art/card_art.dart';
import '../art/palette.dart';
import '../art/perk_art.dart';
import '../art/rule_art.dart';
import '../art/table.dart';
import '../engine/perks.dart';
import '../engine/progress.dart';
import '../engine/scoring.dart';

/// A thin brass progress bar.
class BrassBar extends StatelessWidget {
  const BrassBar({super.key, required this.value, this.height = 8});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        // Full width of its slot: in a centred Column it would otherwise
        // shrink to a sliver.
        width: double.infinity,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0x44000000),
          borderRadius: BorderRadius.circular(height),
          border: Border.all(color: Palette.brass.withValues(alpha: 0.35), width: 0.8),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value.clamp(0.0, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFA47A2C), Color(0xFFF4D48C)]),
              borderRadius: BorderRadius.circular(height),
            ),
          ),
        ),
      );
}

/// Rank, title and XP into the rank, for the title screen and collection.
class RankBar extends StatelessWidget {
  const RankBar({super.key, required this.progress, this.onTap, this.compact = false});
  final Progress progress;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (into, size) = progress.rankProgress;
    final next = progress.nextReward;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(children: [
        _RankBadge(level: progress.level, size: compact ? 34 : 44),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: Text(rankTitle(progress.level).toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Palette.brass, fontSize: compact ? 11 : 13, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
              ),
              Text('$into / $size XP',
                  style: TextStyle(color: Palette.inkDim, fontSize: compact ? 10.5 : 12, fontWeight: FontWeight.w700)),
            ]),
            SizedBox(height: compact ? 4 : 6),
            BrassBar(value: into / size, height: compact ? 6 : 8),
            if (next != null) ...[
              SizedBox(height: compact ? 3 : 5),
              Text('Rank ${next.level}: ${next.kind.toLowerCase()} ${next.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Palette.inkFaint, fontSize: compact ? 10.5 : 11.5, fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.level, required this.size});
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF4D48C), Color(0xFFA47A2C)]),
          border: Border.all(color: const Color(0xFF7A5A1E), width: 1.4),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Text('$level',
            style: TextStyle(color: const Color(0xFF2A1F12), fontSize: size * 0.42, fontWeight: FontWeight.w900, height: 1)),
      );
}

/// XP earned by a deal, the rank bar filling, and anything it unlocked.
class ProgressStrip extends StatelessWidget {
  const ProgressStrip({super.key, required this.report});
  final ProgressReport report;

  @override
  Widget build(BuildContext context) {
    final after = report.levelAfter;
    return Column(children: [
      Row(children: [
        Text('+${report.xpGained} XP',
            style: const TextStyle(color: Palette.good, fontSize: 14, fontWeight: FontWeight.w900)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            report.rankedUp ? 'RANK UP · RANK $after' : 'RANK $after · ${rankTitle(after).toUpperCase()}',
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: report.rankedUp ? Palette.brass : Palette.inkDim,
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.4),
          ),
        ),
      ]),
      const SizedBox(height: 6),
      _FillingBar(report: report),
      for (final r in report.unlocked) ...[const SizedBox(height: 8), UnlockChip(reward: r)],
    ]);
  }
}

/// The rank bar, filling from where it stood before the deal (or from the
/// start of the new rank after a rank up).
class _FillingBar extends StatelessWidget {
  const _FillingBar({required this.report});
  final ProgressReport report;

  @override
  Widget build(BuildContext context) {
    final l = report.levelAfter;
    final start = xpAt(l), size = xpToNext(l);
    final end = report.xpAfter;
    final begin = report.rankedUp ? start : end - report.xpGained;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, t, _) => BrassBar(value: (begin + (end - begin) * t - start) / size),
    );
  }
}

/// A row announcing one unlock.
class UnlockChip extends StatelessWidget {
  const UnlockChip({super.key, required this.reward});
  final Reward reward;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutBack,
        builder: (_, t, c) => Transform.scale(scale: 0.8 + 0.2 * t, child: Opacity(opacity: t.clamp(0, 1), child: c)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
          decoration: BoxDecoration(
            color: const Color(0x33E2B862),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Palette.brass.withValues(alpha: 0.8)),
          ),
          child: Row(children: [
            SizedBox(width: 40, height: 40, child: RewardIcon(reward: reward)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('NEW ${reward.kind.toUpperCase()}',
                    style: const TextStyle(color: Palette.brass, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.8)),
                Text(reward.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Palette.ink, fontSize: 15, fontWeight: FontWeight.w900)),
              ]),
            ),
          ]),
        ),
      );
}

/// A small picture of a reward: its rule or perk icon, a felt swatch or a
/// card back.
class RewardIcon extends StatelessWidget {
  const RewardIcon({super.key, required this.reward, this.dim = false});
  final Reward reward;
  final bool dim;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: dim ? 0.35 : 1,
        child: CustomPaint(painter: ItemPainter(reward.rule ?? reward.perk ?? reward.table ?? reward.back!)),
      );
}

/// Paints any collectible: a RuleCard, Perk, TableTheme or CardBack.
class ItemPainter extends CustomPainter {
  ItemPainter(this.item);
  final Object item;

  @override
  void paint(Canvas c, Size s) {
    final ctr = Offset(s.width / 2, s.height / 2);
    switch (item) {
      case final RuleCard r:
        RuleArt.icon(c, r, ctr - Offset(0, s.height * 0.12), s: s.height / 48);
      case final Perk p:
        c.save();
        c.translate(ctr.dx, ctr.dy);
        c.scale(s.shortestSide / 80);
        PerkArt.draw(c, p, Offset.zero);
        c.restore();
      case final TableTheme t:
        final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.shortestSide * 0.22));
        c.save();
        c.clipRRect(r);
        c.scale(s.width / 120, s.height / 120);
        TableArt.draw(c, const Size(120, 120), printed: false, theme: t);
        c.restore();
      case final CardBack b:
        final h = s.height, w = h / CardArt.aspect;
        CardArt.draw(c, Rect.fromCenter(center: ctr, width: w, height: h), faceUp: false, backStyle: b);
    }
  }

  @override
  bool shouldRepaint(covariant ItemPainter old) => old.item != item;
}
