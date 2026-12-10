"""Depth playtest for Fifty-Two: tests new systems on top of the one-deck core.

Core (unchanged from sim.py): one 52-card deck from a seed, hold 7, peek 3, play 5, keep 2,
refill, 10 hands. Same deal order as sim.py for a given seed.

Systems under test (each can be switched on alone):
  burn     - Once per hand, swap a held card for the top card of the deck (you can see it in
             the peek). Burns eat the deck: the first two use up the 2 leftover cards, so they
             are free; a third burn makes the last hand 4 cards. Max 3 per deck.
  bounties - Each deal shows 3 bounties from the seed, e.g. "Flush in hearts +25" or
             "Straight through a 7 +20". Each pays once.
  chain    - Hands of two pair or better build a chain. Each link adds x0.5 (max x3).
             A weaker hand breaks it.
  levels   - Each time you play a hand type, that type scores +50% more for the rest of the deck.

Bots:
  random   - any 5 cards, never burns
  greedy   - best points shown on screen right now (incl. bounty/chain); burns if it makes the
             hand on the table better right now (free burns only)
  instinct - greedy plus simple rules of thumb: keep pairs and suited cards, keep cards that
             fit an open bounty, protect the chain; burns the junk card when the peek helps
  planner  - the old planner (points now + expected next hand), blind to the new systems
  expert   - the planner made aware of every system, including when to burn

Usage: python3 sim2.py   (writes results2.json next to this file)
"""
import itertools, json, os, random, statistics
from multiprocessing import Pool

RANKS = range(2, 15)
SUITS = range(4)
DECK = [(r, s) for s in SUITS for r in RANKS]
SUIT_NAMES = ["spades", "hearts", "diamonds", "clubs"]
RANK_NAMES = {11: "J", 12: "Q", 13: "K", 14: "A"}

CATS = ["high", "pair", "twopair", "trips", "straight", "flush", "fullhouse", "quads", "sflush", "royal"]
CAT_IDX = {c: i for i, c in enumerate(CATS)}
BASE = {"high": 0, "pair": 2, "twopair": 5, "trips": 10, "straight": 15, "flush": 20,
        "fullhouse": 25, "quads": 50, "sflush": 75, "royal": 100}


def rn(r):
    return RANK_NAMES.get(r, str(r))


def is_straight(ranks):
    rs = set(ranks)
    if 14 in rs:
        rs.add(1)
    return any(all(s + i in rs for i in range(5)) for s in range(1, 11))


_cat_cache = {}


def category(cards):
    key = tuple(sorted(cards))
    v = _cat_cache.get(key)
    if v is not None:
        return v
    ranks = [c[0] for c in key]
    counts = sorted((ranks.count(r) for r in set(ranks)), reverse=True) + [0]
    if len(key) == 5:
        flush = len({c[1] for c in key}) == 1
        straight = len(set(ranks)) == 5 and is_straight(ranks)
    else:  # short last hand: only rank-based hands count
        flush = straight = False
    if straight and flush:
        v = "royal" if set(ranks) == {10, 11, 12, 13, 14} else "sflush"
    elif counts[0] == 4:
        v = "quads"
    elif counts[0] == 3 and counts[1] >= 2:
        v = "fullhouse"
    elif flush:
        v = "flush"
    elif straight:
        v = "straight"
    elif counts[0] == 3:
        v = "trips"
    elif counts[0] == 2 and counts[1] == 2:
        v = "twopair"
    elif counts[0] == 2:
        v = "pair"
    else:
        v = "high"
    _cat_cache[key] = v
    return v


# ---------------------------------------------------------------- bounties

def bounty_hit(b, five, cat):
    kind, p = b[0], b[1]
    ci = CAT_IDX[cat]
    if kind == "suit_flush":
        return cat in ("flush", "sflush", "royal") and five[0][1] == p
    if kind == "straight_thru":
        return cat in ("straight", "sflush", "royal") and any(c[0] == p for c in five)
    if kind == "set_of":
        return ci >= CAT_IDX["trips"] and sum(1 for c in five if c[0] == p) >= 3
    if kind == "no_face":
        return ci >= CAT_IDX["straight"] and not any(11 <= c[0] <= 13 for c in five)
    if kind == "full_house":
        return ci >= CAT_IDX["fullhouse"]
    return False


def make_bounties(seed, n=3, mult=1.0):
    """n bounties of different kinds, from the seed only."""
    rng = random.Random(seed * 31 + 17)
    kinds = rng.sample(["suit_flush", "straight_thru", "set_of", "no_face", "full_house"], n)
    out = []
    for k in kinds:
        if k == "suit_flush":
            s = rng.randrange(4)
            out.append((k, s, 25, f"Flush in {SUIT_NAMES[s]}"))
        elif k == "straight_thru":
            r = rng.choice([5, 6, 7, 8, 9, 10])
            out.append((k, r, 20, f"Straight through a {rn(r)}"))
        elif k == "set_of":
            r = rng.choice(list(RANKS))
            out.append((k, r, 30, f"Three {rn(r)}s or better"))
        elif k == "no_face":
            out.append((k, None, 25, "Straight or better, no J/Q/K"))
        else:
            out.append((k, None, 30, "Any full house"))
    return tuple((k, p, int(round(r * mult)), t) for k, p, r, t in out)


# ---------------------------------------------------------------- scoring with state
# state = (chain, levels tuple(len 10), open bounty mask, last hand's category index)

# Rule cards (one per deal). The first six are in the game; the rest are candidates.
STATEFUL = {"climb", "no_repeat"}


def rule_points(rule, cat, five, last, base, cfg):
    if rule is None:
        return base
    if rule == "flush_double" and cat == "flush":
        return base * 2
    if rule == "pairs_zero" and cat == "pair":
        return 0
    if rule == "straight_double" and cat == "straight":
        return base * 2
    if rule == "trips_double" and cat == "trips":
        return base * 2
    if rule == "full_house_double" and cat == "fullhouse":
        return base * 2
    if rule == "slim" and cat in ("pair", "twopair"):
        return 0
    if rule == "face_value":  # every J, Q, K played adds points
        return base + cfg.get("face_pts", 2) * sum(1 for c in five if 11 <= c[0] <= 13)
    if rule == "climb":  # a hand that outranks the last one scores double
        return base * 2 if CAT_IDX[cat] > last else base
    if rule == "no_repeat":  # the same hand type twice in a row scores zero
        return 0 if CAT_IDX[cat] == last and cat != "high" else base
    if rule == "low_tide":  # every card 9 or lower: double
        return base * 2 if all(c[0] <= cfg.get("low_max", 9) for c in five) else base
    if rule == "junk":  # a high-card hand scores something
        return cfg.get("junk_pts", 8) if cat == "high" else base
    return base


def score_play(five, state, cfg, bounties):
    cat = category(five)
    chain, levels, mask, last = state
    base = BASE[cat]
    if cfg.get("flush_double") and cat == "flush":
        base *= 2
    base = rule_points(cfg.get("rule"), cat, five, last, base, cfg)
    mult = 1.0
    qualifies = CAT_IDX[cat] >= CAT_IDX["twopair"]
    if cfg.get("chain") and qualifies:
        mult += 0.5 * min(chain, 4)
    if cfg.get("levels"):
        mult += 0.5 * levels[CAT_IDX[cat]]
    pts = int(round(base * mult))
    new_mask = mask
    if cfg.get("bounties") and mask:
        for i, b in enumerate(bounties):
            if mask >> i & 1 and bounty_hit(b, five, cat):
                pts += b[2]
                new_mask &= ~(1 << i)
    new_chain = (chain + 1 if qualifies else 0) if cfg.get("chain") else 0
    if cfg.get("levels") and base > 0:
        lv = list(levels)
        lv[CAT_IDX[cat]] += 1
        levels = tuple(lv)
    return pts, cat, (new_chain, levels, new_mask, CAT_IDX[cat] if cfg.get("rule") in STATEFUL else 0)


class Ctx:
    def __init__(self, cfg, bounties):
        self.cfg, self.bounties = cfg, bounties
        self.play_cache = {}
        self.best_cache = {}

    def play(self, five, state):
        key = (tuple(sorted(five)), state)
        v = self.play_cache.get(key)
        if v is None:
            v = score_play(list(key[0]), state, self.cfg, self.bounties)
            self.play_cache[key] = v
        return v

    def best(self, cards, state):
        """Best points from any 5 of cards (or all, if fewer) given state."""
        key = (tuple(sorted(cards)), state)
        v = self.best_cache.get(key)
        if v is not None:
            return v
        if len(key[0]) <= 5:
            v = self.play(key[0], state)[0] if key[0] else 0
        else:
            v = max(self.play(c, state)[0] for c in itertools.combinations(key[0], 5))
        self.best_cache[key] = v
        return v


def plays_of(hand):
    n = min(5, len(hand))
    for idx in itertools.combinations(range(len(hand)), n):
        yield [hand[i] for i in idx], [hand[i] for i in range(len(hand)) if i not in idx]


def keep_value(kept):
    if len(kept) < 2:
        return 0
    a, b = kept[0], kept[1]
    v = 0
    if a[0] == b[0]:
        v += 8
    if a[1] == b[1]:
        v += 4
    if a[0] != b[0] and abs(a[0] - b[0]) <= 2:
        v += 3
    return v


def bounty_keep_value(kept, state, bounties, cfg):
    if not cfg.get("bounties"):
        return 0
    mask = state[2]
    v = 0
    for i, b in enumerate(bounties):
        if not mask >> i & 1:
            continue
        kind, p = b[0], b[1]
        for c in kept:
            if kind == "suit_flush" and c[1] == p:
                v += 3
            elif kind in ("straight_thru", "set_of") and c[0] == p:
                v += 3
    return v


# ---------------------------------------------------------------- one run



def play_run(seed, strat, cfg, samples=10, cost_free=2.0, cost_paid=14.0):
    rng = random.Random(seed)
    deck = DECK[:]
    rng.shuffle(deck)
    brng = random.Random(seed * 7919 + sum(map(ord, strat)))
    bounties = make_bounties(seed, cfg.get("n_bounties", 3), cfg.get("bounty_mult", 1.0)) if cfg.get("bounties") else ()
    PEEK = cfg.get("peek", 3)
    BURN_CAP = cfg.get("burn_cap", 3)
    ctx = Ctx(cfg, bounties)
    blind = Ctx({k: v for k, v in cfg.items() if k in ("flush_double",)}, ())  # for the old planner
    hand, deck = deck[:7], deck[7:]
    state = (0, (0,) * 10, (1 << len(bounties)) - 1, 0)
    total, cats, burns = 0, [], 0
    BP = cfg.get("burn_pts", 0)
    log = {"live": [], "diff": 0, "turns": 0, "burn_turns": []}

    def greedy_pick(h, st):
        best, out = -1, None
        for play, kept in plays_of(h):
            p = ctx.play(play, st)[0]
            if p > best:
                best, out = p, (play, kept)
        return best, out

    for turn in range(10):
        can_burn = cfg.get("burn") and burns < BURN_CAP and deck and turn < 9
        burn_idx = None

        if strat == "random":
            play, kept = rng_choice(brng, list(plays_of(hand)))

        elif strat == "greedy":
            g, (play, kept) = greedy_pick(hand, state)
            if can_burn and burns < 2:
                top = deck[0]
                for i in range(len(hand)):
                    h2 = hand[:i] + hand[i + 1:] + [top]
                    g2, pk = greedy_pick(h2, state)
                    if g2 + BP > g:
                        g, burn_idx, (play, kept) = g2, i, pk

        elif strat == "instinct":
            def ivalue(h):
                best, out = -1e9, None
                for play, kept in plays_of(h):
                    p, cat, st2 = ctx.play(play, state)
                    v = p + keep_value(kept) + bounty_keep_value(kept, st2, bounties, cfg)
                    if cfg.get("chain") and st2[0] >= 2 and CAT_IDX[cat] < CAT_IDX["twopair"]:
                        v -= 4  # don't break a good chain lightly
                    if v > best:
                        best, out = v, (play, kept)
                return best, out
            v, (play, kept) = ivalue(hand)
            if can_burn and burns < 2:
                top = deck[0]
                for i in range(len(hand)):
                    v2, pk = ivalue(hand[:i] + hand[i + 1:] + [top])
                    if v2 + BP >= v + 3:
                        v, burn_idx, (play, kept) = v2, i, pk

        else:  # planner / expert
            use = blind if strat == "planner" else ctx

            def evaluate(h, dk, burn_cost):
                draw_n = min(5, len(dk))
                known = dk[:PEEK][:draw_n]
                unknown_n = draw_n - len(known)
                pool = dk[PEEK:]
                draws = [known] if unknown_n == 0 else [known + brng.sample(pool, unknown_n) for _ in range(samples)]
                vals = []
                for play, kept in plays_of(h):
                    p, cat, st2 = use.play(play, state if use is ctx else (0, (0,) * 10, 0, 0))
                    if use is not ctx:
                        st2 = (0, (0,) * 10, 0, 0)
                    ev = sum(use.best(kept + d, st2) for d in draws) / len(draws) if draw_n else 0
                    vals.append((p + ev - burn_cost, play, kept))
                return vals

            allv = [(v, p, k, None) for v, p, k in evaluate(hand, deck, 0)]
            if can_burn and strat == "expert":
                cost = (cost_free if burns < 2 else cost_paid) - BP
                top, rest = deck[0], deck[1:]
                for i in range(len(hand)):
                    h2 = hand[:i] + hand[i + 1:] + [top]
                    allv += [(v, p, k, i) for v, p, k in evaluate(h2, rest, cost)]
            allv.sort(key=lambda x: -x[0])
            bestv = allv[0][0]
            top_opts = [o for o in allv if o[0] == bestv]
            _, play, kept, burn_idx = brng.choice(top_opts)
            # decision density: distinct options within 10% (or 2 pts) of the best
            thr = bestv - max(2.0, 0.10 * abs(bestv))
            log["live"].append(sum(1 for o in allv if o[0] >= thr))
            g, _ = greedy_pick(hand, state)
            log["turns"] += 1
            if burn_idx is not None or ctx.play(play, state)[0] < g:
                log["diff"] += 1

        if burn_idx is not None:
            top = deck[0]
            deck = deck[1:]
            hand = hand[:burn_idx] + hand[burn_idx + 1:] + [top]
            burns += 1
            total += BP
            log["burn_turns"].append(turn)

        p, cat, state = ctx.play(play, state)
        total += p
        cats.append(cat)
        need = 7 - len(kept)
        draw, deck = deck[:need], deck[need:]
        hand = kept + draw
    done = bin(((1 << len(bounties)) - 1) & ~state[2]).count("1") if bounties else 0
    return {"seed": seed, "score": total, "cats": cats, "burns": burns, "bounties_done": done,
            "hit": [i for i in range(len(bounties)) if not state[2] >> i & 1], "kinds": [b[0] for b in bounties], "live": log["live"], "diff": log["diff"], "burn_turns": log["burn_turns"]}


def rng_choice(rng, xs):
    return rng.choice(xs)


def _job(a):
    return play_run(*a)


def summarize(runs):
    s = [r["score"] for r in runs]
    q = statistics.quantiles(s, n=20)
    return {"mean": round(statistics.mean(s), 1), "sd": round(statistics.pstdev(s), 1),
            "p5": q[0], "median": statistics.median(s), "p95": q[18]}


CONFIGS = {
    "base": {},
    "burn": {"burn": 1},
    "bounties": {"bounties": 1},
    "chain": {"chain": 1},
    "levels": {"levels": 1},
    "burn+bounties": {"burn": 1, "bounties": 1},
    "burn+chain": {"burn": 1, "chain": 1},
    "burn+bounties+chain": {"burn": 1, "bounties": 1, "chain": 1},
}


PERK_BASE = {"burn": 1, "bounties": 1}
RULE_CFGS = {
    "none": {},
    "flush_double": {"rule": "flush_double"},
    "pairs_zero": {"rule": "pairs_zero"},
    "straight_double": {"rule": "straight_double"},
    "trips_double": {"rule": "trips_double"},
    "full_house_double": {"rule": "full_house_double"},
    "slim": {"rule": "slim"},
    "face_value": {"rule": "face_value"},
    "climb": {"rule": "climb"},
    "no_repeat": {"rule": "no_repeat"},
    "low_tide": {"rule": "low_tide"},
    "junk": {"rule": "junk"},
    "open_deck": {"rule": "open_deck", "peek": 5, "burn": 0},
    "kindling": {"rule": "kindling", "burn_pts": 4},
}
TUNE_CFGS = {
    "face_value_3": {"rule": "face_value", "face_pts": 3},
    "kindling_6": {"rule": "kindling", "burn_pts": 6},
    "open_deck_4": {"rule": "open_deck", "peek": 4, "burn": 0},
    "open_deck_5_b1": {"rule": "open_deck", "peek": 5, "burn_cap": 1},
}
PERKS = {
    "none": {},
    "peek+1": {"peek": 4},
    "peek+2": {"peek": 5},
    "burn+1": {"burn_cap": 4},
    "bounty x1.5": {"bounty_mult": 1.5},
    "4th bounty": {"n_bounties": 4},
    "flush fever": {"flush_double": 1},
}


def main():
    global CONFIGS
    if os.environ.get("PERKS"):
        CONFIGS = {k: {**PERK_BASE, **v} for k, v in PERKS.items()}
    if os.environ.get("RULES"):
        CONFIGS = {k: {**PERK_BASE, **v} for k, v in (TUNE_CFGS if os.environ.get("TUNE") else RULE_CFGS).items()}
        if os.environ.get("EXTRA"):
            extra = json.loads(os.environ["EXTRA"])
            CONFIGS = {k: {**v, **extra.get(k, {})} for k, v in CONFIGS.items()}
    here = os.path.dirname(os.path.abspath(__file__))
    n = int(os.environ.get("N", 300))
    only = os.environ.get("ONLY")
    results = {}
    with Pool() as pool:
        for name, cfg in CONFIGS.items():
            if only and name not in only.split(","):
                continue
            for strat in os.environ.get("STRATS", "random,greedy,instinct,planner,expert").split(","):
                if strat == "expert" and name == "base":
                    continue  # identical to planner
                runs = pool.map(_job, [(seed, strat, cfg) for seed in range(n)], chunksize=10)
                results[f"{name}:{strat}"] = runs
                print(name, strat, summarize(runs), flush=True)
    with open(os.path.join(here, os.environ.get("OUT", "results2.json")), "w") as f:
        json.dump(results, f)


if __name__ == "__main__":
    main()
