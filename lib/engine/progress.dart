import 'perks.dart';
import 'scoring.dart';

/// Felt colours for the table. Colours live in art/themes.dart.
enum TableTheme {
  teal('Teal Room'),
  claret('Claret'),
  midnight('Midnight'),
  moss('Moss'),
  plum('Plum'),
  ember('Ember Room');

  const TableTheme(this.title);
  final String title;
}

/// Card backs. Colours and patterns live in art/themes.dart.
enum CardBack {
  violet('Violet Lattice'),
  oxblood('Oxblood Rays'),
  navy('Navy Chevron'),
  jade('Jade Lattice'),
  ivory('Ivory Chevron'),
  goldLeaf('Gold Leaf');

  const CardBack(this.title);
  final String title;
}

/// Something that unlocks: a rule card, a tour perk, a table or a card back.
/// Exactly one of the four fields is set.
class Reward {
  const Reward._({this.rule, this.perk, this.table, this.back, this.level, this.milestone});
  const Reward.rule(RuleCard r, {int? level, Milestone? milestone}) : this._(rule: r, level: level, milestone: milestone);
  const Reward.perk(Perk p, {int? level, Milestone? milestone}) : this._(perk: p, level: level, milestone: milestone);
  const Reward.table(TableTheme t, {int? level, Milestone? milestone}) : this._(table: t, level: level, milestone: milestone);
  const Reward.back(CardBack b, {int? level, Milestone? milestone}) : this._(back: b, level: level, milestone: milestone);

  final RuleCard? rule;
  final Perk? perk;
  final TableTheme? table;
  final CardBack? back;

  /// Unlocked on reaching this table rank...
  final int? level;

  /// ...or by this feat.
  final Milestone? milestone;

  String get title => rule?.title ?? perk?.title ?? table?.title ?? back!.title;

  String get kind => rule != null
      ? 'Rule card'
      : perk != null
          ? 'Tour perk'
          : table != null
              ? 'Table'
              : 'Card back';

  /// How to unlock it, for a locked item.
  String get requirement => level != null ? 'Reach rank $level' : milestone!.text;
}

/// Feats that unlock something on their own, whatever your rank.
enum Milestone {
  tourFive('Clear 5 deals in one tour'),
  tourWon('Win a tour: all 8 deals'),
  streakSeven('Play the daily deal 7 days in a row');

  const Milestone(this.text);
  final String text;
}

/// Everything that unlocks, in the order a typical player meets it. The
/// teal table, violet back, the six starter rule cards and the five starting
/// perks are free.
const List<Reward> rewards = [
  Reward.rule(RuleCard.straightDouble, level: 2),
  Reward.back(CardBack.oxblood, level: 3),
  Reward.perk(Perk.straightEdge, level: 4),
  Reward.table(TableTheme.claret, level: 5),
  Reward.rule(RuleCard.tripsDouble, level: 6),
  Reward.back(CardBack.navy, level: 7),
  Reward.perk(Perk.fullBoat, level: 8),
  Reward.table(TableTheme.midnight, level: 9),
  Reward.rule(RuleCard.fullHouseDouble, level: 10),
  Reward.back(CardBack.jade, level: 11),
  Reward.perk(Perk.pocketChange, level: 12),
  Reward.table(TableTheme.moss, level: 13),
  Reward.rule(RuleCard.slim, level: 14),
  Reward.table(TableTheme.plum, level: 15),
  Reward.table(TableTheme.ember, milestone: Milestone.tourFive),
  Reward.back(CardBack.goldLeaf, milestone: Milestone.tourWon),
  Reward.back(CardBack.ivory, milestone: Milestone.streakSeven),
];

/// XP to go from [level] to the next one: 40, 60, 80...
int xpToNext(int level) => 40 + 20 * (level - 1);

/// Total XP at which [level] starts. Rank 1 starts at 0.
int xpAt(int level) {
  var t = 0;
  for (var l = 1; l < level; l++) {
    t += xpToNext(l);
  }
  return t;
}

int levelFor(int xp) {
  var l = 1;
  while (xp >= xpAt(l + 1)) {
    l++;
  }
  return l;
}

/// The name for a rank.
String rankTitle(int level) => switch (level) {
      1 => 'Newcomer',
      <= 3 => 'Regular',
      <= 5 => 'Card Sharp',
      <= 8 => 'High Roller',
      <= 11 => 'Table Captain',
      <= 14 => 'House Legend',
      _ => 'Fifty-Two Master',
    };

/// XP for one finished deal: 10 for playing it, 15 for beating par, 5 for
/// each bounty paid. Tour deals add 10 for each deal cleared so far, and 60
/// for winning the tour, so a long tour run is the quickest way up.
int xpForDeal({
  required bool beatPar,
  required int bounties,
  bool tour = false,
  int tourCleared = 0,
  bool tourWon = false,
  bool tutorial = false,
}) {
  if (tutorial) return 20;
  var xp = 10 + (beatPar ? 15 : 0) + 5 * bounties;
  if (tour && beatPar) xp += 10 * tourCleared;
  if (tourWon) xp += 60;
  return xp;
}

/// What the player owns: XP and feats. Everything else follows from these.
class Progress {
  Progress({this.xp = 0, Set<Milestone>? feats, this.table = TableTheme.teal, this.back = CardBack.violet})
      : feats = feats ?? {};

  int xp;
  final Set<Milestone> feats;
  TableTheme table;
  CardBack back;

  int get level => levelFor(xp);

  /// XP into the current rank and the size of that rank.
  (int, int) get rankProgress => (xp - xpAt(level), xpToNext(level));

  bool unlocked(Reward r) => r.level != null ? level >= r.level! : feats.contains(r.milestone);

  bool _free(Object o) =>
      o == TableTheme.teal || o == CardBack.violet || RuleCard.starter.contains(o) || Perk.starter.contains(o);

  bool owns(Object item) {
    if (_free(item)) return true;
    for (final r in rewards) {
      if (r.rule == item || r.perk == item || r.table == item || r.back == item) return unlocked(r);
    }
    return false;
  }

  /// The reward that unlocks [item], or null for a free one.
  static Reward? rewardFor(Object item) {
    for (final r in rewards) {
      if (r.rule == item || r.perk == item || r.table == item || r.back == item) return r;
    }
    return null;
  }

  List<RuleCard> get rules => [for (final r in RuleCard.values) if (owns(r)) r];
  List<Perk> get perks => [for (final p in Perk.values) if (owns(p)) p];

  /// The next rank's reward, if any is left.
  Reward? get nextReward {
    for (final r in rewards) {
      if (r.level != null && r.level! > level) return r;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'xp': xp,
        'feats': [for (final f in feats) f.name],
        'table': table.name,
        'back': back.name,
      };

  static Progress fromJson(Map<String, dynamic> j) => Progress(
        xp: j['xp'] as int? ?? 0,
        feats: {
          for (final n in (j['feats'] as List? ?? const []))
            if (Milestone.values.asNameMap()[n] case final Milestone m) m,
        },
        table: TableTheme.values.asNameMap()[j['table']] ?? TableTheme.teal,
        back: CardBack.values.asNameMap()[j['back']] ?? CardBack.violet,
      );
}

/// What one finished deal did to the player's progress, for the end panel.
class ProgressReport {
  const ProgressReport({
    required this.xpGained,
    required this.xpAfter,
    required this.levelBefore,
    required this.levelAfter,
    required this.unlocked,
  });
  final int xpGained;

  /// Total XP after the deal.
  final int xpAfter;
  final int levelBefore;
  final int levelAfter;
  final List<Reward> unlocked;

  bool get rankedUp => levelAfter > levelBefore;
}

/// Add [xp] and [newFeats] to [p] and report what that unlocked.
ProgressReport grant(Progress p, int xp, Set<Milestone> newFeats) {
  final before = [for (final r in rewards) p.unlocked(r)];
  final lb = p.level;
  p.xp += xp;
  p.feats.addAll(newFeats);
  return ProgressReport(
    xpGained: xp,
    xpAfter: p.xp,
    levelBefore: lb,
    levelAfter: p.level,
    unlocked: [for (var i = 0; i < rewards.length; i++) if (!before[i] && p.unlocked(rewards[i])) rewards[i]],
  );
}
