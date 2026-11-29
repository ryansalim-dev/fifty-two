"""Simulated playtest for the "one deck, no reshuffle" poker solitaire (working name Fifty-Two).

Core loop (from the research report):
  - One 52-card deck shuffled from a seed. Hold 7 cards. See the next PEEK cards of the deck.
  - Each turn play exactly 5 of the 7 as a poker hand, keep 2, refill to 7.
  - 10 hands per deck; the last 2 cards are leftovers.
  - Hands score on a fixed table (Poker Squares American scoring).

Bots:
  random  - plays any 5 cards
  greedy  - best hand right now
  saver   - best hand now, plus a bonus for keeping a pair / suited / connected pair
  planner - best (hand now + expected best next hand), using the peek and the remaining-cards
            tracker; unknown cards are sampled from the cards not yet seen

Usage: python3 sim.py   (writes results.json next to this file)
"""
import itertools, json, os, random, statistics, sys
from multiprocessing import Pool

RANKS = range(2, 15)  # 11=J 12=Q 13=K 14=A
SUITS = range(4)      # 0=spades 1=hearts 2=diamonds 3=clubs
DECK = [(r, s) for s in SUITS for r in RANKS]

CATS = ["high", "pair", "twopair", "trips", "straight", "flush", "fullhouse", "quads", "sflush", "royal"]
BASE_POINTS = {"high": 0, "pair": 2, "twopair": 5, "trips": 10, "straight": 15, "flush": 20,
               "fullhouse": 25, "quads": 50, "sflush": 75, "royal": 100}

COMBOS7 = list(itertools.combinations(range(7), 5))


def _is_straight(ranks, need, wrap):
    rs = set(ranks)
    if 14 in rs:
        rs.add(1)
    if wrap:
        # cyclic ranks 1..13 (A=1), allow K-A-2
        cyc = {(r - 1) % 13 for r in ranks}
        for start in range(13):
            if all(((start + i) % 13) in cyc for i in range(need)):
                return True
        return False
    for start in range(1, 11):
        if all((start + i) in rs for i in range(need)):
            return True
    return False


def category(cards, rules):
    ranks = [c[0] for c in cards]
    suits = [c[1] for c in cards]
    need = 4 if "four_card" in rules else 5
    wrap = "wrap_straights" in rules
    suit_counts = sorted((suits.count(s) for s in set(suits)), reverse=True)
    flush = suit_counts[0] >= need
    straight = _is_straight(ranks, need, wrap)
    counts = sorted((ranks.count(r) for r in set(ranks)), reverse=True)
    if straight and flush and suit_counts[0] == 5 and _is_straight(ranks, 5, wrap):
        return "royal" if set(ranks) == {10, 11, 12, 13, 14} else "sflush"
    if counts[0] == 4:
        return "quads"
    if counts[0] == 3 and counts[1] >= 2:
        return "fullhouse"
    if flush:
        return "flush"
    if straight:
        return "straight"
    if counts[0] == 3:
        return "trips"
    if counts[0] == 2 and counts[1] == 2:
        return "twopair"
    if counts[0] == 2:
        return "pair"
    return "high"


def points(cards, cat, rules, prev_cat):
    p = BASE_POINTS[cat]
    if "pairs_zero" in rules and cat == "pair":
        p = 0
    if "flush_double" in rules and cat == "flush":
        p *= 2
    if "highcard_penalty" in rules and cat == "high":
        p = -5
    if "no_spades" in rules and any(c[1] == 0 for c in cards):
        p = 0
    if "repeat_half" in rules and prev_cat is not None and cat == prev_cat:
        p = p // 2
    return p


class Scorer:
    def __init__(self, rules):
        self.rules = frozenset(rules)
        self.cat_cache = {}
        self.best_cache = {}

    def cat(self, five):
        key = tuple(sorted(five))
        v = self.cat_cache.get(key)
        if v is None:
            v = category(key, self.rules)
            self.cat_cache[key] = v
        return v

    def score(self, five, prev_cat=None):
        c = self.cat(five)
        return points(five, c, self.rules, prev_cat), c

    def best_of(self, cards):
        """Best score from any 5 of `cards` (ignores repeat rule, used for lookahead)."""
        key = tuple(sorted(cards))
        v = self.best_cache.get(key)
        if v is not None:
            return v
        if len(key) <= 5:
            v = self.score(key)[0] if len(key) == 5 else 0
        else:
            v = max(self.score(c)[0] for c in itertools.combinations(key, 5))
        self.best_cache[key] = v
        return v


def keep_value(kept):
    if len(kept) < 2:
        return 0
    a, b = kept
    v = 0
    if a[0] == b[0]:
        v += 8
    if a[1] == b[1]:
        v += 4
    if a[0] != b[0] and abs(a[0] - b[0]) <= 2:
        v += 3
    return v


def options(hand, sc, prev_cat):
    out = []
    for idx in COMBOS7[: len(COMBOS7)] if len(hand) == 7 else itertools.combinations(range(len(hand)), 5):
        play = [hand[i] for i in idx]
        kept = [hand[i] for i in range(len(hand)) if i not in idx]
        p, c = sc.score(play, prev_cat)
        out.append((play, kept, p, c))
    return out


def choose(strategy, hand, peek, unseen, deck_left, sc, prev_cat, rng, samples):
    opts = options(hand, sc, prev_cat)
    if strategy == "random":
        o = rng.choice(opts)
        return o, None
    if strategy == "greedy":
        best = max(o[2] for o in opts)
        o = rng.choice([o for o in opts if o[2] == best])
        return o, None
    if strategy == "saver":
        vals = [o[2] + keep_value(o[1]) for o in opts]
        best = max(vals)
        o = rng.choice([o for o, v in zip(opts, vals) if v == best])
        return o, None
    # planner
    draw_n = min(5, deck_left)
    if draw_n == 0:
        best = max(o[2] for o in opts)
        o = rng.choice([o for o in opts if o[2] == best])
        return o, {"vals": [o[2] for o in opts]}
    known = list(peek[:draw_n])
    n_unknown = draw_n - len(known)
    pool = list(unseen)
    if n_unknown == 0:
        draws = [known]
    else:
        draws = [known + rng.sample(pool, n_unknown) for _ in range(samples)]
    vals = []
    for play, kept, p, c in opts:
        ev = sum(sc.best_of(kept + d) for d in draws) / len(draws)
        vals.append(p + ev)
    best = max(vals)
    o = rng.choice([o for o, v in zip(opts, vals) if v == best])
    return o, {"vals": vals}


def play_run(seed, strategy, peek_n=3, rules=(), samples=16):
    rng = random.Random(seed)
    deck = DECK[:]
    rng.shuffle(deck)            # the deal depends only on the seed
    brng = random.Random(seed * 7919 + sum(map(ord, strategy)))  # bot's own randomness
    sc = Scorer(rules)
    if "no_peek" in rules:
        peek_n = 0
    hand, deck = deck[:7], deck[7:]
    total, cats, prev_cat = 0, [], None
    close_calls, decisions, diff_from_greedy = 0, 0, 0
    for turn in range(10):
        peek = deck[:peek_n]
        seen = set(hand) | set(peek)
        unseen = [c for c in deck if c not in seen]  # tracker: remaining cards not visible
        (play, kept, p, c), info = choose(strategy, hand, peek, unseen, len(deck), sc, prev_cat, brng, samples)
        if info is not None:
            vals = sorted(info["vals"], reverse=True)
            decisions += 1
            if len(vals) > 1 and vals[0] - vals[1] < 1.0:
                close_calls += 1
            g = max(sc.score([hand[i] for i in idx], prev_cat)[0] for idx in COMBOS7)
            if p < g:
                diff_from_greedy += 1
        total += p
        cats.append(c)
        prev_cat = c
        draw = deck[:5]
        deck = deck[5:]
        hand = kept + draw
    return {"seed": seed, "score": total, "cats": cats, "close": close_calls,
            "decisions": decisions, "sacrifices": diff_from_greedy}


def _job(args):
    return play_run(*args)


def summarize(runs):
    s = [r["score"] for r in runs]
    q = statistics.quantiles(s, n=20)
    return {"mean": statistics.mean(s), "sd": statistics.pstdev(s), "p5": q[0], "p25": q[4],
            "median": statistics.median(s), "p75": q[14], "p95": q[18], "min": min(s), "max": max(s)}


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    n_base = int(os.environ.get("N_BASE", 1000))
    n_rule = int(os.environ.get("N_RULE", 400))
    results = {}
    with Pool() as pool:
        # 1. strategies on the same seeds
        for strat in ["random", "greedy", "saver", "planner"]:
            runs = pool.map(_job, [(seed, strat, 3, ()) for seed in range(n_base)], chunksize=20)
            results[f"base:{strat}"] = runs
            print(strat, summarize(runs), flush=True)
        # 2. peek size for the planner
        for pk in [0, 1, 2, 5]:
            runs = pool.map(_job, [(seed, "planner", pk, ()) for seed in range(n_rule)], chunksize=20)
            results[f"peek:{pk}"] = runs
            print("peek", pk, summarize(runs), flush=True)
        # 3. rule cards
        for rule in ["pairs_zero", "flush_double", "wrap_straights", "four_card", "highcard_penalty",
                     "repeat_half", "no_spades", "no_peek"]:
            for strat in ["greedy", "planner"]:
                runs = pool.map(_job, [(seed, strat, 3, (rule,)) for seed in range(n_rule)], chunksize=20)
                results[f"rule:{rule}:{strat}"] = runs
                print(rule, strat, summarize(runs), flush=True)
    with open(os.path.join(here, "results.json"), "w") as f:
        json.dump(results, f)


if __name__ == "__main__":
    main()
