import 'package:material_ui/material_ui.dart';

import '../art/palette.dart';
import '../art/themes.dart';
import '../engine/daily.dart';
import '../engine/scoring.dart';
import '../engine/stats.dart';
import '../game/fifty_two_game.dart' show GameMode;
import '../game/haptics.dart';
import 'game_screen.dart';
import 'progress_widgets.dart';
import 'save.dart';
import 'title_screen.dart' show loadDaily;
import 'widgets.dart';

/// Lifetime stats and the calendar of past daily deals.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.today, this.picked, this.scroll = 0});
  final DateTime today;

  /// Initial scroll offset (scripted screenshots).
  final double scroll;

  /// A day to open with selected (scripted screenshots).
  final DateTime? picked;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late DateTime _month = DateTime(widget.today.year, widget.today.month);
  late DateTime? _picked = widget.picked;
  late final ScrollController _scroll = ScrollController(initialScrollOffset: widget.scroll);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _playDay(DateTime d) async {
    final deal = await loadDaily(d);
    if (!mounted) return;
    await Navigator.of(context).push(fadeRoute(GameScreen(mode: GameMode.daily, deal: deal, date: d)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final save = Save.instance;
    final s = save.stats;
    final log = save.daily;
    return Scaffold(
      backgroundColor: Looks.tableLook.deep,
      body: TableBackdrop(
        child: SafeArea(
          child: Column(children: [
            TopBar(title: 'STATS', onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
                GlassCard(child: RankBar(progress: save.progress)),
                const SizedBox(height: 12),
                _TileGrid(tiles: [
                  ('${s.played}', 'deals played', null),
                  (s.played == 0 ? '–' : '${(s.rate * 100).round()}%', 'beat par', s.played == 0 ? null : '${s.beaten} of ${s.played}'),
                  ('${s.parStreak}', 'par streak', 'best ${s.bestParStreak}'),
                  ('${log.currentStreak(widget.today)}', 'daily streak', 'best ${log.longestStreak()}'),
                ]),
                const SizedBox(height: 12),
                _Calendar(
                  month: _month,
                  today: widget.today,
                  log: log,
                  picked: _picked,
                  onMonth: (m) => setState(() => _month = m),
                  onPick: (d) => setState(() => _picked = d),
                ),
                if (_picked case final d?) ...[
                  const SizedBox(height: 10),
                  _DayPanel(day: d, today: widget.today, entry: log[d], onPlay: () => _playDay(d)),
                ],
                const SizedBox(height: 12),
                _Section(title: 'BEST', children: [
                  _Row('Daily deal', _best(s.modes[StatMode.daily]!)),
                  _Row('Tour', s.bestTourCleared == 0 && s.toursPlayed == 0
                      ? '–'
                      : '${s.bestTourCleared} of 8 deals · ${s.bestTourTotal} pts'),
                  _Row('Practice', _best(s.modes[StatMode.practice]!)),
                  _Row('Best hand', s.bestHand == null ? '–' : '${s.bestHand!.cat.label} · ${s.bestHand!.points} pts'),
                  _Row('Tours', '${s.toursPlayed} played · ${s.toursWon} won'),
                ]),
                const SizedBox(height: 12),
                _Section(title: 'PAR BY MODE', children: [
                  for (final m in StatMode.values) _RateRow(mode: m, stats: s.modes[m]!),
                ]),
                const SizedBox(height: 12),
                _Section(title: 'BOUNTIES', children: [
                  _Row('Bounties paid', '${s.bounties}'),
                  _Row('Deals with every bounty', '${s.allBounties}'),
                ]),
                const SizedBox(height: 12),
                _Section(title: 'HANDS PLAYED', children: [_HandBars(counts: s.hands)]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  static String _best(ModeStats m) {
    final b = m.best;
    if (b == null) return '–';
    final d = b.score - b.par;
    return '${b.score} · par ${b.par} (${d >= 0 ? '+' : ''}$d)';
  }
}

/// Back button and title, shared with the collection screen.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, required this.onBack});
  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 60,
        width: double.infinity,
        child: Stack(alignment: Alignment.center, children: [
          BrassText(title, size: 24, spacing: 4),
          Positioned(
            left: 12,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Haptics.tap();
                onBack();
              },
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x55000000),
                  border: Border.all(color: Palette.brass.withValues(alpha: 0.5)),
                ),
                child: const Icon(Icons.arrow_back_rounded, color: Palette.brass, size: 22),
              ),
            ),
          ),
        ]),
      );
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE0173A40), Color(0xE0091A1F)]),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Palette.brass.withValues(alpha: 0.45), width: 1),
        ),
        child: child,
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Palette.brass, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 2.4)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        // Label on the left, value flush right; long values wrap on the right.
        child: LayoutBuilder(
          builder: (context, c) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text(label, style: const TextStyle(color: Palette.inkDim, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.68),
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Palette.ink, fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      );
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});
  final List<(String, String, String?)> tiles;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var r = 0; r < tiles.length; r += 2) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _Tile(tiles[r])),
              const SizedBox(width: 10),
              Expanded(child: _Tile(tiles[r + 1])),
            ]),
          ),
        ],
      ]);
}

class _Tile extends StatelessWidget {
  const _Tile(this.t);
  final (String, String, String?) t;

  @override
  Widget build(BuildContext context) => GlassCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(t.$1, style: const TextStyle(color: Palette.ink, fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
          ),
          const SizedBox(height: 4),
          Text(t.$2.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Palette.brass, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
          if (t.$3 != null)
            Text(t.$3!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Palette.inkFaint, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _RateRow extends StatelessWidget {
  const _RateRow({required this.mode, required this.stats});
  final StatMode mode;
  final ModeStats stats;

  @override
  Widget build(BuildContext context) {
    final name = switch (mode) { StatMode.daily => 'Daily', StatMode.tour => 'Tour', StatMode.practice => 'Practice' };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(
          width: 72,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(name, style: const TextStyle(color: Palette.inkDim, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: BrassBar(value: stats.rate, height: 10)),
        const SizedBox(width: 8),
        SizedBox(
          width: 86,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(stats.played == 0 ? '–' : '${stats.beaten}/${stats.played} · ${(stats.rate * 100).round()}%',
                style: const TextStyle(color: Palette.ink, fontSize: 13, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }
}

class _HandBars extends StatelessWidget {
  const _HandBars({required this.counts});
  final List<int> counts;

  @override
  Widget build(BuildContext context) {
    final most = counts.fold(1, (a, b) => b > a ? b : a);
    return Column(children: [
      for (final c in HandCat.values.reversed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            SizedBox(
              width: 116,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(c.label,
                    maxLines: 1,
                    style: const TextStyle(color: Palette.inkDim, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: (counts[c.index] / most).clamp(0.0, 1.0),
                  child: Container(
                    height: 9,
                    decoration: BoxDecoration(
                      color: Palette.brass.withValues(alpha: c.index >= HandCat.straight.index ? 0.95 : 0.55),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 40,
              child: Text('${counts[c.index]}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Palette.ink, fontSize: 13, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
    ]);
  }
}

/// A month of daily deals: beaten par in brass, short of par in red, played
/// late with a hollow ring. Tap a day for its result, or to play it.
class _Calendar extends StatelessWidget {
  const _Calendar({
    required this.month,
    required this.today,
    required this.log,
    required this.picked,
    required this.onMonth,
    required this.onPick,
  });
  final DateTime month;
  final DateTime today;
  final DailyLog log;
  final DateTime? picked;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onPick;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  /// The first month with a daily deal in the log (or this one).
  DateTime get _first {
    if (log.days.isEmpty) return DateTime(today.year, today.month);
    final k = log.days.keys.reduce((a, b) => a < b ? a : b);
    return DateTime(k ~/ 10000, k ~/ 100 % 100);
  }

  @override
  Widget build(BuildContext context) {
    final thisMonth = DateTime(today.year, today.month);
    final canBack = month.isAfter(_first);
    final canNext = month.isBefore(thisMonth);
    final days = DateTime(month.year, month.month + 1, 0).day;
    // Weeks start on Monday.
    final lead = (DateTime(month.year, month.month, 1).weekday + 6) % 7;
    final played = [
      for (var d = 1; d <= days; d++)
        if (log[DateTime(month.year, month.month, d)] != null) d
    ].length;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      child: Column(children: [
        Row(children: [
          _Arrow(icon: Icons.chevron_left_rounded, onTap: canBack ? () => onMonth(DateTime(month.year, month.month - 1)) : null),
          Expanded(
            child: Column(children: [
              Text('${_months[month.month - 1].toUpperCase()} ${month.year}',
                  style: const TextStyle(color: Palette.brass, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 2.2)),
              const SizedBox(height: 2),
              Text('$played daily deal${played == 1 ? '' : 's'} played',
                  style: const TextStyle(color: Palette.inkFaint, fontSize: 11.5, fontWeight: FontWeight.w700)),
            ]),
          ),
          _Arrow(icon: Icons.chevron_right_rounded, onTap: canNext ? () => onMonth(DateTime(month.year, month.month + 1)) : null),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
            Expanded(
              child: Text(w,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Palette.inkFaint, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
        ]),
        const SizedBox(height: 4),
        for (var row = 0; row * 7 < lead + days; row++)
          Row(children: [
            for (var col = 0; col < 7; col++)
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: () {
                    final day = row * 7 + col - lead + 1;
                    if (day < 1 || day > days) return const SizedBox();
                    final date = DateTime(month.year, month.month, day);
                    return _DayCell(
                      day: day,
                      entry: log[date],
                      isToday: dateKey(date) == dateKey(today),
                      future: dateKey(date) > dateKey(today),
                      picked: picked != null && dateKey(picked!) == dateKey(date),
                      onTap: () {
                        Haptics.tap();
                        onPick(date);
                      },
                    );
                  }(),
                ),
              ),
          ]),
        const SizedBox(height: 8),
        const Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 4, children: [
          _Key(fill: Palette.brass, label: 'beat par'),
          _Key(fill: Color(0xFF8A3B34), label: 'short of par'),
          _Key(ring: true, label: 'played late'),
        ]),
      ]),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: onTap == null ? Palette.inkFaint.withValues(alpha: 0.2) : Palette.brass, size: 28),
        ),
      );
}

class _Key extends StatelessWidget {
  const _Key({this.fill, this.ring = false, required this.label});
  final Color? fill;
  final bool ring;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(4),
            border: ring ? Border.all(color: Palette.brass, width: 1.4) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: Palette.inkDim, fontSize: 11.5, fontWeight: FontWeight.w700)),
      ]);
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.entry,
    required this.isToday,
    required this.future,
    required this.picked,
    required this.onTap,
  });
  final int day;
  final DailyEntry? entry;
  final bool isToday;
  final bool future;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final beat = e?.beat;
    final Color? fill = e == null || e.late
        ? null
        : beat == null
            ? Palette.inkDim.withValues(alpha: 0.35)
            : beat
                ? Palette.brass
                : const Color(0xFF8A3B34);
    final textColor = fill == Palette.brass
        ? const Color(0xFF2A1F12)
        : future
            ? Palette.inkFaint.withValues(alpha: 0.25)
            : (e == null ? Palette.inkFaint : Palette.ink);
    return GestureDetector(
      onTap: future ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Today, unplayed, is a soft white tile (a ring means played late).
            color: fill ?? (isToday ? const Color(0x26FFFFFF) : null),
            borderRadius: BorderRadius.circular(9),
            border: picked
                ? Border.all(color: Palette.ink, width: 2)
                : e != null && e.late
                        ? Border.all(color: Palette.brass, width: 1.4)
                        : null,
          ),
          child: Text('$day', style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }
}

/// The picked day: its result if played, and a button to play the deal.
class _DayPanel extends StatelessWidget {
  const _DayPanel({required this.day, required this.today, required this.entry, required this.onPlay});
  final DateTime day;
  final DateTime today;
  final DailyEntry? entry;
  final VoidCallback onPlay;

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final isToday = dateKey(day) == dateKey(today);
    final String line;
    if (e == null) {
      line = isToday ? 'Not played yet today.' : 'Not played. Past deals count for stats and XP, not for the streak.';
    } else {
      final diff = e.par == null ? null : e.best - e.par!;
      line = [
        'Best ${e.best}',
        if (e.par != null) 'par ${e.par} (${diff! >= 0 ? '+' : ''}$diff)',
        '${e.plays} play${e.plays == 1 ? '' : 's'}',
        if (e.late) 'played late',
      ].join(' · ');
    }
    final grid = e?.share?.split('\n').skip(2).join('\n') ?? '';
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${_days[day.weekday - 1]} ${shortDate(day)}'.toUpperCase(),
            style: const TextStyle(color: Palette.brass, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2)),
        const SizedBox(height: 6),
        Text(line, style: const TextStyle(color: Palette.ink, fontSize: 14, fontWeight: FontWeight.w700, height: 1.35)),
        if (grid.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(grid, style: const TextStyle(color: Palette.inkDim, fontSize: 13, height: 1.4)),
        ],
        const SizedBox(height: 10),
        PlaqueButton(
          label: e == null ? 'PLAY THIS DEAL' : 'REPLAY THIS DEAL',
          height: 48,
          style: e == null ? PlaqueStyle.brass : PlaqueStyle.glass,
          onTap: onPlay,
        ),
      ]),
    );
  }
}
