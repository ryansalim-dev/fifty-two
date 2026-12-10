# Fifty-Two

One deck, no reshuffle. A single-player poker card game prototype in Flutter + Flame.

You hold 7 cards and can see the next 3 in the deck. Each turn you play 5 of your 7 as a poker hand, keep 2 and draw back to 7. Ten hands use the whole 52-card deck. Burn cards to bend the deck, chase three bounties, and beat the deal's **par**. Or go on a **tour**: 8 deals in a row with rising par and perks.

| Title | How to play | Picking a hand |
|---|---|---|
| ![](docs/screenshots/01_title.jpg) | ![](docs/screenshots/02_howto.jpg) | ![](docs/screenshots/03_select.jpg) |

| Burn flare | Bounty payout | Deck tracker |
|---|---|---|
| ![](docs/screenshots/04_burnfx.jpg) | ![](docs/screenshots/05_bounty.jpg) | ![](docs/screenshots/06_tracker.jpg) |

| Deal done | Tour: pick a perk | Tour deal with perks |
|---|---|---|
| ![](docs/screenshots/07_end.jpg) | ![](docs/screenshots/08_tour_perk.jpg) | ![](docs/screenshots/09_tour.jpg) |

| Welcome | Guided deal: burn | Pause: sound, music, haptics |
|---|---|---|
| ![](docs/screenshots/10_welcome.jpg) | ![](docs/screenshots/11_guided_burn.jpg) | ![](docs/screenshots/12_pause.jpg) |

| Rank up and unlock | Unlocks: tables and backs | An unlocked table, back and rule |
|---|---|---|
| ![](docs/screenshots/13_rankup.jpg) | ![](docs/screenshots/14_unlocks.jpg) | ![](docs/screenshots/15_themed.jpg) |

| Stats | Daily calendar | Unlocked perks on tour |
|---|---|---|
| ![](docs/screenshots/16_stats.jpg) | ![](docs/screenshots/17_calendar.jpg) | ![](docs/screenshots/18_new_perks.jpg) |

| Climber: a pair after quads won't climb | Face Value: kickers pay | Open Book: next 5, 1 burn |
|---|---|---|
| ![](docs/screenshots/19_rule_climber.jpg) | ![](docs/screenshots/20_rule_faceValue.jpg) | ![](docs/screenshots/21_rule_openBook.jpg) |

| Kindling: burns pay | How to play: rule cards | |
|---|---|---|
| ![](docs/screenshots/22_rule_kindling.jpg) | ![](docs/screenshots/23_howto_rules.jpg) | |

![All 52 faces and the back](docs/screenshots/sheet.png)

Screenshots come from throwaway, headless simulators (created, booted, shot with `tool/sim_shots.sh`, then deleted): iPhone 17 Pro and iPhone 18 Pro Max. Layout is also checked on an iPhone SE (3rd generation); `docs/qa/` has before/after shots of the fixes.

## Rules

- **First deal**: on first launch a welcome card offers a guided deal (also at the end of How to play). It is a fixed deal (seed 1296, `lib/engine/tutorial.dart`) with coach marks: play a three of a kind, meet the peek and the bounties, burn the 10♦ to pull in the A♥, then play a heart flush that pays two bounties, and play the rest freely. Cards and buttons outside the current lesson are locked until it hands over.
- **Core loop**: hold 7, play 5, keep 2, refill, 10 hands per deck. The next 3 cards are face up (the peek) and are exactly the next ones drawn.
- **Burn**: once per hand, burn one held card and the top peek card takes its place. Drag a card onto the peek, or pick 1 card and tap BURN. 3 burns per deck. The first two only eat the 2 leftover cards at the end of the deck, so they are free. A third burn makes your last hand 4 cards, and 4 cards score rank hands only (pair, two pair, trips, quads: no straight or flush).
- **Bounties**: every deal shows 3 bounties picked by the seed, each of a different kind, each paying once on top of the hand:

  | Bounty | Pays |
  |---|---|
  | Flush in a suit | +25 |
  | Straight through a rank (5 to 10) | +20 |
  | Three of a rank or better (trips, full house, quads) | +30 |
  | Straight or better with no J/Q/K | +25 |
  | Any full house | +30 |

  A bounty greys out ("out of reach") as soon as the hand plus the deck can no longer make it. The deck tracker (tap the odds panel) shows every card still to come.
- **Rule card**: one per deal. Everyone starts with six: *Flush Fever* (flushes x2) and *Pairs Are Cheap* (pairs score zero), which the daily deal alternates by date, plus four that change how you play rather than what one hand is worth:

  | Rule card | Effect | What it changes |
  |---|---|---|
  | Face Value | every J, Q and K played scores +2 | the kickers you play: dump faces with a pair, keep low cards for straights |
  | Climber | a hand whose type beats your last hand's scores x2 (a high-card hand resets the ladder) | the order you play hands in: pair, then two pair, then trips... |
  | Open Book | the peek shows 5 cards, but only 1 burn | sight for flexibility: plan two hands ahead instead of fixing the deck |
  | Kindling | every burn scores +4, paid with the next hand | burning becomes points: the 3rd, costly burn is worth a look |

  Four more unlock by rank and join tour and practice deals: *Straight Shooter* (straights x2), *Set Piece* (three of a kind x2), *Crowded House* (full houses x2) and *Slim Pickings* (pairs and two pair score zero). Par is always the bot playing the same rule, so every rule card is fair.
- **Par**: the par bot's score on this exact deal (see below). The HUD shows par pace hand by hand.
- **Daily deal**: one shared deal per local date, no perks. Deals are curated: the first seed for the date whose par falls in a mid band is used.
- **Tour**: 8 deals in a row. Tour par is the bot's score times 0.70 on deal 1, rising by 0.065 each deal (1.155 on deal 8). Beat it to go on and pick 1 of 2 perks for the rest of the tour; miss it and the tour ends. Perks:

  | Perk | Effect |
  |---|---|
  | Sharp Eye | +1 peek card (see the next 4) |
  | Flush Fever | flushes x2 (x3 on a Flush Fever deal) |
  | Big Game | bounties pay x1.5 |
  | Long List | a 4th bounty every deal |
  | Clean Burn | your 3rd burn goes under the deck instead of out of the game, so the last hand stays full |

  | Straight Edge (rank 4) | straights x2 (x3 on a Straight Shooter deal) |
  | Full Boat (rank 8) | full houses x2 (x3 on a Crowded House deal) |
  | Pocket Change (rank 12) | pairs and two pair score +3 |

  +2 peek was cut as too strong, and a plain +1 burn as too weak. A tour deals from the rule cards and perks you had unlocked when it started (saved with it), so an unlock mid-tour never changes the tour you're on.
- **Rank and unlocks** (`lib/engine/progress.dart`): every finished deal earns XP: 10 for playing, +15 for beating par, +5 per bounty. A tour deal you clear adds 10 for each deal cleared so far, and winning a tour adds 60, so a long tour run is the fastest way up. Rank n needs 40 + 20(n-1) more XP. Each rank from 2 to 15 unlocks one thing (rule card, perk, table or card back), and three feats unlock their own: clear 5 deals in a tour (Ember Room table), win a tour (Gold Leaf back), play the daily 7 days in a row (Ivory Chevron back). The end panel shows the XP, the rank bar filling and anything new; **Unlocks** on the title screen lists everything and lets you pick a table (6 felts) and card back (6 backs in three patterns: lattice, rays, chevron).
- **Stats** (`lib/engine/stats.dart`): deals played and how often you beat par (overall and per mode), the par streak (deals in a row at or above par) and its best, the daily streak and its best, best daily/tour/practice runs, best single hand, bounties paid and a count of every hand type played. A calendar shows each month's daily deals: brass for par beaten, red for short, a ring for a day played late. Tap a day for its best, par and grid, or to play that deal. Past deals count for stats and XP but not for the streak.
- **Share grid**: one coloured square per hand, plus bounties hit and burns used (`🎯 2/3  🔥 2/3`).
- **Saves**: tour progress, rank and unlocks, stats, the daily log and settings are kept locally (shared_preferences). Older saves (loose daily best and tour keys) migrate on first load.

## The look

The table is a teal felt card room under a hanging lantern, framed by a walnut rail with a brass inlay. Cards deal from the deck with a flip, played hands fly to the middle of the table with a call-out and sparks before tucking into the history row, burns scorch the card with an ember flare, bounties pay out with a ring burst and a floating reward, big hands shake the table, and a deal beaten rains confetti. The score counts up. Taps, plays, burns and payouts have haptics on iOS (toggle in the pause menu).

## Sound

Every sound is synthesized by `tool/make_sounds.py` (Python standard library only: sine partials, filtered noise, envelopes; no samples) into `assets/audio/`: card deals and taps, a slap of cards on felt, chip clinks sized to the points, a bell arpeggio for bounties, a flame whoosh for burns, a flourish for full house and up, win and short-of-par stingers, and a 27-second ambient loop (an original chord progression on soft keys, pad and bass, with its reverb tail wrapped to the start so it loops cleanly). The pause menu has Sound, Music and Haptics toggles. On iOS the audio session is "ambient": it mixes with the player's own music and respects the silent switch.

```sh
python3 tool/make_sounds.py   # rewrites assets/audio/*.wav
```

## Art

Every visual is drawn in code; there are no image files. See `lib/art/`. Canvas text draws ♠ ♥ ♦ ♣ with the game's own suit glyphs in the deck colours, so they never depend on a font.

- `suits.dart`: original suit glyphs built from simple geometry, each with a thin "facet" cut line.
- `card_art.dart`: card faces (paper stock, clipped inner frame, pip layouts) and court emblems instead of portraits: **J** a lantern, **Q** a crescent, **K** a sun. Aces sit in an orbit ring. The back is a woven brass lattice around a "52" medallion. Pictures are cached per card, so drawing is cheap at any size.
- `table.dart`: the felt, lantern glow and rail (rasterised once), the "52" sun-and-crescent emblem on the title screen, and HUD icons (flame for burns, target for bounties).
- `themes.dart`: the six table felts and six card backs, and which are in use.
- `rule_art.dart`, `perk_art.dart`: rule card and perk icons, shared by the table, perk picker and Unlocks screen.
- `palette.dart`: a four-colour deck (spades ink, hearts vermilion, diamonds saffron, clubs jade) so flush draws read at a glance on a phone.

Open the web build with `?sheet=1` to see every card on one page.

## Code map

```
lib/
  engine/          pure Dart, no Flutter: unit-tested
    rng.dart       32-bit xorshift + murmur mix; same output on iOS, Android and web
    cards.dart     card ids 0..51 (suit * 13 + rank - 2), same suit order as sim.py
    scoring.dart   hand categories, points table and rule cards (ported from sim.py)
    bounties.dart  bounty kinds, seeded generation, hit and "still possible" checks
    perks.dart     tour perks and the loadout a deal is played with
    planner.dart   option ranking and the par bot's move (burn or not, then play)
    game_state.dart  one run through a deck: burn, play, bounties; parGame/parRun, greedyFor
    daily.dart     date -> curated seed, rule card and par
    tour.dart      8-deal tour: deal seeds, rising par, perk offers, JSON save
    progress.dart  XP, ranks, the unlock list, tables and card backs
    stats.dart     lifetime stats and the daily log (streaks, calendar)
  art/             procedural assets
  game/            Flame: the table, cards (tap and drag), HUD, effects, haptics
  app/             Flutter: title screen, how to play, game screen overlays, stats, unlocks, local save
  main.dart        launch options and scripted screenshot scenes
test/engine_test.dart        scoring parity with sim.py (4,020 hands), RNG, loop, burn, short hand,
                             bounties, par bot, tour
test/app_smoke_test.dart     every screenshot scene builds and animates without errors
test/tutorial_test.dart      the guided deal's burn reaches a bounty
test/progress_test.dart      new rules and perks, tour pools and old saves, ranks and unlocks,
                             streaks, stats, save migration
tool/parity.dart             VM vs JS digest of deals, bounties, tours and pars
tool/bands.dart              par, luck CV and greedy gap per rule card (daily par bands)
tool/tour_sim.dart           how far the bot gets through tours (tour par tuning)
tool/tutorial_seed.dart      finds deals that fit the guided first deal
tool/make_sounds.py          synthesizes every sound and the music
tool/sim_shots.sh            screenshots scenes on a simulator
```

## Running

```sh
flutter pub get
flutter test
flutter run                        # pick a device
flutter build web --no-web-resources-cdn
```

Web builds take query parameters for testing: `?date=2026-11-29` for that day's daily, `?seed=123&rule=pairs` for a practice deal, `?sheet=1` for the art sheet, and `?scene=title|howto|welcome|menu|select|burn|burnfx|mid|tracker|bounty|end|tour|tour_perk` (plus the guided deal's `tut_hand|tut_pick|tut_play|tut_peek|tut_bounty|tut_burn|tut_pick2|tut_wrap`) for the scripted screenshot scenes. On iOS, `tool/sim_shots.sh <sim> <out-dir> <scene>...` shoots scenes from one debug build: it writes the scene into a `launch.txt` in the app's tmp folder before each launch (`--dart-define=SCENE=...` still works too). Use a throwaway simulator.

Web and native must agree on deals. After touching `engine/`, check:

```sh
dart run tool/parity.dart > /tmp/vm.txt
dart compile js -o /tmp/parity.js tool/parity.dart && node /tmp/parity.js > /tmp/js.txt
# no node? macOS ships JavaScriptCore's jsc:
#   echo 'var self=this;var console={log:print,error:print,warn:print};' > /tmp/pre.js
#   /System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc /tmp/pre.js /tmp/parity.js > /tmp/js.txt
diff /tmp/vm.txt /tmp/js.txt
```

(Bitwise ops on the web are 32-bit unsigned: `-1 << 30` is a large positive number there. That one bug made the planner play greedy on the web.)

## Numbers

Par is sim2.py's "expert" bot ported to Dart: each turn it weighs no burn against burning each held card (a burn costs it 2 points when free, 14 when it would shorten the last hand), with one hand of lookahead (10 sampled futures) and bounties counted in. Unlike sim2.py it never peeks at the card a burn would reveal. On 400 deals it averages 135 with no rule card (sim2.py's expert: 129 on burn + bounties), burns 2.4 times and hits 1.8 bounties per deal; greedy play averages 60. It takes about 19 ms per deal on the Dart VM. The daily par bands are 132 to 220 for Flush Fever and 115 to 180 for Pairs Are Cheap (30th to 90th percentile).

Rule cards (`dart run tool/bands.dart 300`; "cv" is the spread of par across deals, the luck of the deal; "beats greedy" is how often par beats playing the best hand on screen every turn):

| Rule | Par mean | CV | Greedy mean | Par beats greedy |
|---|---|---|---|---|
| none | 137 | 0.27 | 59 | 96% |
| Flush Fever | 157 | 0.30 | 65 | 98% |
| Pairs Are Cheap | 132 | 0.29 | 48 | 96% |
| Straight Shooter | 155 | 0.25 | 65 | 97% |
| Set Piece | 148 | 0.25 | 64 | 97% |
| Crowded House | 168 | 0.31 | 66 | 96% |
| Slim Pickings | 124 | 0.30 | 38 | 98% |
| Face Value | 160 | 0.23 | 86 | 96% |
| Climber | 209 | 0.27 | 92 | 96% |
| Open Book | 142 | 0.24 | 59 | 98% |
| Kindling | 145 | 0.25 | 59 | 98% |

The four decision cards were picked from seven candidates in `playtest/sim2.py` (`RULES=1 N=300 STRATS=greedy,instinct,expert python3 sim2.py`, then `analyze2.py`). Cut: *No Repeats* (same hand type twice in a row scores zero: too close to Climber), *Low Tide* (all cards 9 or lower x2: luck CV 0.33) and *Junk Mail* (high card scores 8: greedy play caught up, skill gap 0.99 sd). Open Book was tried at peek 4 with no burns and peek 5 with none; peek 5 with one burn left the most close calls per turn (4.8 options within 10% of the best).

Tour tuning (`tool/tour_sim.dart`, 100 tours, bot taking the first perk offered): the bot clears all 8 deals 39% of the time, never misses deal 1, and is out by deal 3 about 17% of the time; a human below the bot will usually end a tour somewhere in the middle.
