import 'package:material_ui/material_ui.dart';

import '../art/card_art.dart';
import '../art/palette.dart';
import '../art/themes.dart';
import '../engine/perks.dart';
import '../engine/progress.dart';
import '../engine/scoring.dart';
import '../game/haptics.dart';
import '../game/sound.dart';
import 'progress_widgets.dart';
import 'save.dart';
import 'stats_screen.dart' show GlassCard, TopBar;
import 'widgets.dart';

/// Everything that unlocks: tables and card backs to pick from, and the
/// rule cards and perks that join the deck as you rank up.
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key, this.scroll = 0});

  /// Initial scroll offset (scripted screenshots).
  final double scroll;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  String? _note;
  late final ScrollController _scroll = ScrollController(initialScrollOffset: widget.scroll);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _equip(Object item) async {
    final p = Save.instance.progress;
    if (!p.owns(item)) {
      Haptics.tap();
      setState(() => _note = '${_name(item)}: ${Progress.rewardFor(item)!.requirement.toLowerCase()} to unlock.');
      return;
    }
    await Save.instance.equip(item);
    Looks.table = p.table;
    Looks.back = p.back;
    Haptics.medium();
    Sound.tap();
    setState(() => _note = null);
  }

  static String _name(Object item) => switch (item) {
        final TableTheme t => t.title,
        final CardBack b => b.title,
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final p = Save.instance.progress;
    final owned = [
      for (final r in rewards) if (p.unlocked(r)) r,
    ].length;
    return Scaffold(
      backgroundColor: Looks.tableLook.deep,
      body: TableBackdrop(
        child: SafeArea(
          child: Column(children: [
            TopBar(title: 'UNLOCKS', onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    RankBar(progress: p),
                    const SizedBox(height: 10),
                    Text(
                      'Every deal you finish earns XP: more for beating par, for bounties, and for each deal of a tour '
                      'you survive. $owned of ${rewards.length} unlocked.',
                      style: const TextStyle(color: Palette.inkDim, fontSize: 13, height: 1.4),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                _Heading('TABLES', 'Tap one to play on it.'),
                _Grid(
                  aspect: 0.82,
                  children: [
                    for (final t in TableTheme.values)
                      _Tile(
                        item: t,
                        title: t.title,
                        owned: p.owns(t),
                        equipped: p.table == t,
                        onTap: () => _equip(t),
                        art: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CustomPaint(painter: ItemPainter(t), size: Size.infinite),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _Heading('CARD BACKS', 'Tap one to deal with it.'),
                _Grid(
                  aspect: 0.62,
                  children: [
                    for (final b in CardBack.values)
                      _Tile(
                        item: b,
                        title: b.title,
                        owned: p.owns(b),
                        equipped: p.back == b,
                        onTap: () => _equip(b),
                        art: LayoutBuilder(builder: (context, box) {
                          final h = box.maxHeight, w = h / CardArt.aspect;
                          return Center(
                            child: SizedBox(
                              width: w.clamp(0, box.maxWidth),
                              height: h,
                              child: CustomPaint(painter: ItemPainter(b)),
                            ),
                          );
                        }),
                      ),
                  ],
                ),
                if (_note != null) ...[
                  const SizedBox(height: 10),
                  Text(_note!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Palette.brass, fontSize: 13, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 16),
                _Heading('RULE CARDS', 'Your rule cards are dealt in tours and practice. The daily deal keeps the classic two.'),
                for (final r in [...RuleCard.starter, ...RuleCard.values.where((r) => !RuleCard.starter.contains(r))])
                  _ListItem(item: r, title: r.title, text: r.text, owned: p.owns(r)),
                const SizedBox(height: 16),
                _Heading('TOUR PERKS', 'Unlocked perks can be offered from your next tour on.'),
                for (final k in Perk.values) _ListItem(item: k, title: k.title, text: k.text, owned: p.owns(k)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.sub);
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2.4)),
          const SizedBox(height: 3),
          Text(sub, style: const TextStyle(color: Palette.inkDim, fontSize: 12.5, height: 1.35)),
        ]),
      );
}

/// Three across.
class _Grid extends StatelessWidget {
  const _Grid({required this.children, required this.aspect});
  final List<Widget> children;
  final double aspect;

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: aspect,
        children: children,
      );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.item,
    required this.title,
    required this.owned,
    required this.equipped,
    required this.onTap,
    required this.art,
  });
  final Object item;
  final String title;
  final bool owned;
  final bool equipped;
  final VoidCallback onTap;
  final Widget art;

  @override
  Widget build(BuildContext context) {
    final req = Progress.rewardFor(item);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 7, 7, 6),
        decoration: BoxDecoration(
          color: const Color(0x66000000),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: equipped ? Palette.brass : Palette.brass.withValues(alpha: 0.25),
            width: 1.8,
          ),
        ),
        child: Column(children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              Opacity(opacity: owned ? 1 : 0.3, child: art),
              if (!owned) const Center(child: _Lock()),
              if (equipped)
                Positioned(
                  right: 2,
                  top: 2,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(color: Palette.brass, shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded, size: 16, color: Color(0xFF2A1F12)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(color: owned ? Palette.ink : Palette.inkDim, fontSize: 12, fontWeight: FontWeight.w800)),
          Text(owned ? (equipped ? 'In use' : 'Owned') : _short(req!),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: equipped ? Palette.brass : Palette.inkFaint, fontSize: 10.5, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

/// A requirement short enough for a tile.
String _short(Reward r) => r.level != null
    ? 'Rank ${r.level}'
    : switch (r.milestone!) {
        Milestone.tourFive => '5 tour deals',
        Milestone.tourWon => 'Win a tour',
        Milestone.streakSeven => '7-day streak',
      };

class _ListItem extends StatelessWidget {
  const _ListItem({required this.item, required this.title, required this.text, required this.owned});
  final Object item;
  final String title;
  final String text;
  final bool owned;

  @override
  Widget build(BuildContext context) {
    final req = Progress.rewardFor(item);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
        child: Row(children: [
          SizedBox(
            width: 64,
            height: 48,
            child: Opacity(opacity: owned ? 1 : 0.3, child: CustomPaint(painter: ItemPainter(item))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(title.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: owned ? Palette.brass : Palette.inkDim,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.3)),
                ),
                if (!owned) ...[
                  const SizedBox(width: 6),
                  const _Lock(size: 14),
                  const SizedBox(width: 4),
                  Text(_short(req!),
                      style: const TextStyle(color: Palette.inkDim, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ],
              ]),
              const SizedBox(height: 3),
              Text(text,
                  style: TextStyle(color: owned ? Palette.ink : Palette.inkFaint, fontSize: 13, height: 1.3)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Lock extends StatelessWidget {
  const _Lock({this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) => Icon(Icons.lock_rounded, size: size, color: Palette.ink);
}
