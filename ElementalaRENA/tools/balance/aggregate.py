"""Turns the raw fights of one or more batches into fights.csv, abilities.csv and summary.md.

    python tools/balance/aggregate.py hard            # -> build/balance/hard_summary.md, hard_fights.csv, hard_abilities.csv
    python tools/balance/aggregate.py hard --compare=realtime   # also compares the same pairings in another batch

Win rates count timeouts and double knockouts as half a win each and leave out fights where a fighter
fell out of the map ("fell", or a timeout with an impossible distance). Intervals are 95% Wilson intervals.
"""
import argparse, csv, json, math, statistics as st
from collections import Counter, defaultdict
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "build" / "balance"
ELEMENTS = ["fire", "water", "earth", "air", "lightning", "shadow", "steel"]


def load(batch):
    fights = []
    for file in sorted((OUT / "raw" / batch).glob("*.jsonl")):
        fights += [json.loads(line) for line in file.open(encoding="utf-8") if line.strip()]
    return fights


def fell_out(fight):
    return fight["winner"] == "fell" or fight["mean_distance"] > 60


def wilson(wins, n, z=1.96):
    if n == 0:
        return 0.0, 1.0
    p, d = wins / n, 1 + z * z / n
    mid, half = (p + z * z / (2 * n)) / d, z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return max(mid - half, 0.0), min(mid + half, 1.0)


def rate(wins, n, z=1.96):
    low, high = wilson(wins, n, z)
    return f"{100 * wins / max(n, 1):.0f}% ({100 * low:.0f}-{100 * high:.0f})"


def score(fight, side):
    return 1.0 if fight["winner"] == side else 0.0 if fight["winner"] in "ab" else 0.5


def mean_ci(values):
    half = 1.96 * st.stdev(values) / math.sqrt(len(values)) if len(values) > 1 else 0.0
    return f"{st.mean(values):.1f} ± {half:.1f}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("batch")
    parser.add_argument("--compare", default="")
    args = parser.parse_args()
    everything = load(args.batch)
    fights = [f for f in everything if not fell_out(f)]
    text = [f"# Bot duels: batch `{args.batch}`", "",
            "Two AIs of the same difficulty. This measures how well the AI plays each element, not how balanced the elements are between people.", "",
            f"{len(fights)} fights, {min(f['at'] for f in fights)} to {max(f['at'] for f in fights)}; difficulty {sorted({f['difficulty'] for f in fights})}, map {sorted({f['map'] for f in fights})}.",
            f"Outcomes: {dict(Counter('decided' if f['winner'] in ('a', 'b') else f['winner'] for f in fights))}."]
    add = text.append
    if len(everything) > len(fights):
        add(f"Left out: {len(everything) - len(fights)} fight(s) where a fighter fell out of the map: {', '.join(f['id'] for f in everything if fell_out(f))}.")

    with (OUT / f"{args.batch}_fights.csv").open("w", newline="") as sheet:
        columns = ["id", "a", "b", "index", "winner", "seconds", "a_spawn", "a_first", "mean_distance", "close_share", "seed", "at", "difficulty", "map"]
        per_side = ["health", "dealt", "self_damage", "environment_damage", "healed", "ultimates", "first_ultimate", "ultimate_charge", "dodges", "autos_cut", "overheats", "controlled_seconds"]
        writer = csv.writer(sheet)
        writer.writerow(columns + [f"{s}_{c}" for s in "ab" for c in per_side])
        for f in fights:
            writer.writerow([f[c] for c in columns] + [f[f"side_{s}"][c] for s in "ab" for c in per_side])

    # Win rates
    wins, played = defaultdict(float), Counter()
    for f in fights:
        if f["a"] == f["b"]:
            continue
        for me, other, side in ((f["a"], f["b"], "a"), (f["b"], f["a"], "b")):
            wins[me, other] += score(f, side)
            played[me, other] += 1
    text += ["", "## Win rates", "", "Row element's win rate against the column, % of n fights. **Bold**: the 95% interval excludes 50%. **Bold***: it still does after correcting for 21 pairings.", "",
             "| | " + " | ".join(ELEMENTS) + " | all others (95% interval) |", "|---" * (len(ELEMENTS) + 2) + "|"]
    for me in ELEMENTS:
        cells = []
        for other in ELEMENTS:
            n = played[me, other]
            if not n:
                cells.append("–")
                continue
            low, high = wilson(wins[me, other], n)
            strict = wilson(wins[me, other], n, 3.04)
            cell = f"{100 * wins[me, other] / n:.0f}"
            cells.append(f"**{cell}***" if strict[0] > 0.5 or strict[1] < 0.5 else f"**{cell}**" if low > 0.5 or high < 0.5 else cell)
        n = sum(played[me, o] for o in ELEMENTS)
        add(f"| {me} | " + " | ".join(cells) + f" | {rate(sum(wins[me, o] for o in ELEMENTS), n)}, n={n} |")
    add("\nEvery pairing with its interval:\n")
    for i, a in enumerate(ELEMENTS):
        for b in ELEMENTS[i + 1:]:
            if played[a, b]:
                add(f"- {a} over {b}: {rate(wins[a, b], played[a, b])}, n={played[a, b]}")

    # Sides and order
    n = len(fights)
    south = sum(score(f, "a" if f["a_spawn"] == 0 else "b") for f in fights)
    first = sum(score(f, "a" if f["a_first"] else "b") for f in fights)
    text += ["", "## Spawn side and update order", "", f"- Player's spawn (z = +9) wins {rate(south, n)}, n={n}",
             f"- The fighter added to the scene first wins {rate(first, n)}, n={n}"]

    # Length
    def lengths(label, group):
        times = sorted(f["seconds"] for f in group)
        if times:
            q = st.quantiles(times, n=10) if len(times) > 1 else times * 9
            add(f"| {label} | {len(times)} | {mean_ci(times)} | {st.median(times):.0f} | {q[0]:.0f}-{q[8]:.0f} | {times[0]:.0f}-{times[-1]:.0f} | {100 * sum(60 <= t <= 90 for t in times) / len(times):.0f}% |")
    text += ["", "## Fight length (seconds)", "", "| | n | mean | median | middle 80% | range | in the 60-90 s target |", "|---|---|---|---|---|---|---|"]
    lengths("all", fights)
    for e in ELEMENTS:
        lengths(e, [f for f in fights if e in (f["a"], f["b"])])

    # Fighters
    sides = defaultdict(list)
    for f in fights:
        for s in "ab":
            sides[f[s]].append((f, f[f"side_{s}"], score(f, s)))
    text += ["", "## Per element, average per fight", "",
             "| | n | damage/s dealt | self damage | healed | ultimates | fights with one | first at (s) | dodges | autos cut | % time controlled | distance (m) |", "|---" * 12 + "|"]
    for e in ELEMENTS:
        rows = sides[e]
        if not rows:
            continue
        firsts = [r["first_ultimate"] for _, r, _ in rows if r["first_ultimate"] >= 0]
        avg = lambda key: st.mean(r[key] for _, r, _ in rows)
        add(f"| {e} | {len(rows)} | {mean_ci([r['dealt'] / f['seconds'] for f, r, _ in rows])} | {avg('self_damage'):.0f} | {avg('healed'):.0f} | {avg('ultimates'):.2f} | "
            f"{100 * len(firsts) / len(rows):.0f}% | {st.mean(firsts) if firsts else 0:.0f} | {avg('dodges'):.1f} | {avg('autos_cut'):.1f} | "
            f"{100 * sum(r['controlled_seconds'] for _, r, _ in rows) / sum(f['seconds'] for f, _, _ in rows):.0f}% | {st.mean(f['mean_distance'] for f, _, _ in rows):.1f} |")

    # Abilities
    text += ["", "## Abilities", "", "Landed = casts followed by at least one hit from that ability before its next cast. Some abilities have no damage of their own (heals, guards, walls, buffs), so 0% landed is expected there."]
    old = sum(f.get("tool", 1) < 2 for f in fights)
    if old:
        add(f"\n{old} of these fights were recorded before Air's ultimate was told apart from Air's Cyclone: in them, damage from air_eye_of_the_storm is counted under air_cyclone, so ignore the split between those two here.")
    with (OUT / f"{args.batch}_abilities.csv").open("w", newline="") as sheet:
        writer = csv.writer(sheet)
        writer.writerow(["element", "ability", "slot", "auto", "fights", "casts_per_fight", "fights_cast_share", "landed_share", "hits_per_cast", "damage_per_cast", "damage_per_fight", "damage_share", "recasts_per_fight", "total_casts"])
        for e in ELEMENTS:
            rows = sides[e]
            if not rows:
                continue
            total = sum(r["dealt"] for _, r, _ in rows)
            books, other, cast_in = defaultdict(Counter), Counter(), Counter()
            facts = {}
            for _, r, _ in rows:
                for key, b in r["abilities"].items():
                    facts[key] = b
                    books[key].update({k: b[k] for k in ("casts", "landed", "hits", "damage", "recasts")})
                    cast_in[key] += b["casts"] > 0
                other.update(r["other_damage"])
            text += ["", f"### {e} ({len(rows)} fighters)", "", "| ability | slot | casts/fight | fights cast in | landed | damage/cast | share of damage |", "|---|---|---|---|---|---|---|"]
            for key, b in sorted(books.items(), key=lambda item: -item[1]["damage"]):
                casts = b["casts"]
                add(f"| {key} | {facts[key]['slot'].replace(e + '_', '')} | {casts / len(rows):.1f} | {100 * cast_in[key] / len(rows):.0f}% | {rate(b['landed'], casts) if casts else '-'} | {b['damage'] / max(casts, 1):.1f} | {100 * b['damage'] / total:.0f}% |")
                writer.writerow([e, key, facts[key]["slot"], facts[key]["auto"], len(rows), round(casts / len(rows), 3), round(cast_in[key] / len(rows), 3), round(b["landed"] / max(casts, 1), 3),
                                 round(b["hits"] / max(casts, 1), 2), round(b["damage"] / max(casts, 1), 2), round(b["damage"] / len(rows), 2), round(b["damage"] / total, 4), round(b["recasts"] / len(rows), 3), casts])
            for label, amount in other.most_common():
                add(f"| *{label}* | – | | | | | {100 * amount / total:.1f}% |")

    # Another batch, same pairings
    if args.compare:
        theirs = [f for f in load(args.compare) if not fell_out(f)]
        pairs = {(f["a"], f["b"]) for f in theirs}
        ours = [f for f in fights if (f["a"], f["b"]) in pairs]
        text += ["", f"## `{args.batch}` against `{args.compare}` on the same pairings", "", f"| | {args.batch} (n={len(ours)}) | {args.compare} (n={len(theirs)}) | z |", "|---|---|---|---|"]
        measures = {"fight seconds": lambda f: f["seconds"], "damage/s, both": lambda f: (f["side_a"]["dealt"] + f["side_b"]["dealt"]) / f["seconds"],
                    "mean distance": lambda f: f["mean_distance"], "dodges/min": lambda f: 60 * (f["side_a"]["dodges"] + f["side_b"]["dodges"]) / f["seconds"],
                    "casts/min": lambda f: 60 * sum(b["casts"] for s in ("side_a", "side_b") for b in f[s]["abilities"].values()) / f["seconds"],
                    "landed share %": lambda f: 100 * sum(b["landed"] for s in ("side_a", "side_b") for b in f[s]["abilities"].values()) / max(1, sum(b["casts"] for s in ("side_a", "side_b") for b in f[s]["abilities"].values())),
                    "% time controlled": lambda f: 50 * (f["side_a"]["controlled_seconds"] + f["side_b"]["controlled_seconds"]) / f["seconds"],
                    "ultimates": lambda f: f["side_a"]["ultimates"] + f["side_b"]["ultimates"]}
        # Weighted so each pairing counts the same in both batches.
        for label, measure in measures.items():
            means, variances = [], []
            for group in (ours, theirs):
                per = [[measure(f) for f in group if (f["a"], f["b"]) == pair] for pair in pairs]
                per = [p for p in per if len(p) > 1]
                means.append(st.mean(st.mean(p) for p in per))
                variances.append(sum(st.variance(p) / len(p) for p in per) / len(per) ** 2)
            z = (means[1] - means[0]) / math.sqrt(sum(variances) or 1)
            add(f"| {label} | {means[0]:.1f} ± {1.96 * math.sqrt(variances[0]):.1f} | {means[1]:.1f} ± {1.96 * math.sqrt(variances[1]):.1f} | {z:+.1f} |")
        for a, b in sorted(pairs):
            mine, other = [f for f in ours if (f["a"], f["b"]) == (a, b)], [f for f in theirs if (f["a"], f["b"]) == (a, b)]
            add(f"| {a} beats {b} | {rate(sum(score(f, 'a') for f in mine), len(mine))} | {rate(sum(score(f, 'a') for f in other), len(other))} | |")

    path = OUT / f"{args.batch}_summary.md"
    path.write_text("\n".join(text) + "\n", encoding="utf-8")
    print(path)


if __name__ == "__main__":
    main()
