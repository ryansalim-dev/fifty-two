# Fifty-Two

One deck, no reshuffle. A single-player poker card game prototype in Flutter + Flame.

You hold 7 cards and can see the next 3 in the deck. Each turn you play 5 of your 7 as a poker hand, keep 2 and draw back to 7. Ten hands use the whole 52-card deck, and the last 2 cards are leftovers. Beat the deal's **par**.

| Start | Picking a hand | Mid-deck | Deck done |
|---|---|---|---|
| ![](docs/screenshots/a_start.png) | ![](docs/screenshots/b_selected.png) | ![](docs/screenshots/c_mid.png) | ![](docs/screenshots/d_end.png) |

![All 52 faces and the back](docs/screenshots/sheet.png)

## What's in this prototype

- **Core loop**: hold 7, play 5, keep 2, refill, 10 hands per deck. Tap to select, Sort cycles dealt/rank/suit.
- **Peek**: the next 3 cards are face up, and they are exactly the next ones drawn.
- **Odds hint**: once 5 cards are picked, the panel shows the hand's points, what the 2 kept cards are expected to make next hand (the 3 peek cards are known, the rest are sampled from unseen cards), the chance of two pair+ and straight+, and a **Plan** meter comparing this play with the best play the planner finds.
- **Par**: the score the playtest's planner bot gets on this exact deal, plus a running "par pace" so you can see how you're tracking hand by hand.
- **Rule card**: one per deal, either *Flush Fever* (flushes score double) or *Pairs Are Cheap* (pairs score zero), the two that tested best. The daily deal alternates them by date.
- **Seeded daily deal**: everyone on the same local date gets the same deal. Deals are curated: the first seed for the date whose par falls in a mid band is used, because deal difficulty varies about 7x.
- **Share grid**: the end screen has a copyable result with one coloured square per hand.

No menus, saves or monetization yet.

## Art

Every asset is drawn in code; there are no image files. See `lib/art/`.

- `suits.dart`: original suit glyphs built from simple geometry, each with a thin "facet" cut line.
- `card_art.dart`: card faces (paper stock, clipped inner frame, pip layouts) and court emblems instead of portraits: **J** a lantern, **Q** a crescent, **K** a sun. Aces sit in an orbit ring. The back is a woven brass lattice around a "52" medallion. Pictures are cached per card, so drawing is cheap at any size.
- `palette.dart`: a four-colour deck (spades ink, hearts vermilion, diamonds saffron, clubs jade) so flush draws read at a glance on a phone.

Open the web build with `?sheet=1` to see every card on one page.

## Code map

```
lib/
  engine/          pure Dart, no Flutter: unit-tested
    rng.dart       32-bit xorshift + murmur mix; same output on iOS, Android and web
    cards.dart     card ids 0..51 (suit * 13 + rank - 2), same suit order as sim.py
    scoring.dart   hand categories, points table and rule cards (ported from sim.py)
    planner.dart   option ranking: points now + expected best next hand
    game_state.dart  one run through a deck; parRun/parFor (planner bot), greedyFor
    daily.dart     date -> curated seed, rule card and par
  art/             procedural assets
  game/            Flame components: cards, HUD, buttons, the game screen
  main.dart        GameWidget + end-of-deck overlay
test/engine_test.dart        scoring parity with sim.py (fixture of 4,020 hands), RNG, loop, par
tool/parity.dart             VM vs JS digest of deals and pars
```

## Running

```sh
flutter pub get
flutter test
flutter run                        # pick a device
flutter build web --no-web-resources-cdn
```

Web builds take query parameters for testing: `?date=2026-11-29` for that day's daily, `?seed=123&rule=pairs` for a practice deal, `?sheet=1` for the art sheet.

Web and native must agree on deals. After touching `engine/`, check:

```sh
dart run tool/parity.dart > /tmp/vm.txt
dart compile js -o /tmp/parity.js tool/parity.dart && node /tmp/parity.js > /tmp/js.txt
diff /tmp/vm.txt /tmp/js.txt
```

(Bitwise ops on the web are 32-bit unsigned: `-1 << 30` is a large positive number there. That one bug made the planner play greedy on the web.)

## Numbers

Par is the playtest's planner bot (16 samples per option). On 60 deals with no rule card the Dart port averages 91 for the planner and 52 for greedy, against 86 and 47 in the Python playtest. The daily par bands are 82 to 150 for Flush Fever and 65 to 115 for Pairs Are Cheap.
