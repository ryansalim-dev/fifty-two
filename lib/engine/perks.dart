/// Tour perks. Each one lasts for the rest of the tour once picked.
enum Perk {
  extraPeek('Sharp Eye', '+1 peek card: see the next 4'),
  flushFever('Flush Fever', 'Flushes score x2 (x3 on a Flush Fever deal)'),
  richBounties('Big Game', 'Bounties pay x1.5'),
  fourthBounty('Long List', 'A 4th bounty every deal'),
  freeBurn('Clean Burn', 'Your 3rd burn no longer shortens the last hand'),
  straightEdge('Straight Edge', 'Straights x2 (x3 on a Straight Shooter deal)'),
  fullBoat('Full Boat', 'Full houses x2 (x3 on a Crowded House deal)'),
  pocketChange('Pocket Change', 'Pairs and two pair score +3');

  const Perk(this.title, this.text);
  final String title;
  final String text;

  /// The perks everyone starts with; the rest are unlocked by table rank.
  static const starter = [extraPeek, flushFever, richBounties, fourthBounty, freeBurn];
}

/// The perks in play for one deal. The daily and practice deals use none.
class Loadout {
  const Loadout([this.perks = const {}]);
  final Set<Perk> perks;

  bool has(Perk p) => perks.contains(p);
  int get peekSize => has(Perk.extraPeek) ? 4 : 3;
  int get bountyCount => has(Perk.fourthBounty) ? 4 : 3;
  double get bountyMult => has(Perk.richBounties) ? 1.5 : 1.0;
  bool get flushFever => has(Perk.flushFever);
  bool get freeBurn => has(Perk.freeBurn);

  static const none = Loadout();
}
