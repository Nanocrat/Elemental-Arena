"""Measurements and spectrograms for the second preview, plus a test of how far apart the elements are."""
import os

import numpy as np

from build_roster_preview import ALL, GROUPS, OUT, SFX, current
from build_audio_preview import takes
from measure_audio import BANDS, fingerprint, line, seam, sheet, spread
from roster_demos import IMPACT
from synth_core import SR, filt, read_wav


def tell_apart(files_by_element):
    """Takes each take in turn and asks which element its closest other take belongs to. Loudness is removed first."""
    prints = []
    for element, files in files_by_element.items():
        for path in files:
            p = fingerprint(read_wav(path))
            prints.append((element, p - p.max()))
    inside, outside, wrong = [], [], []
    for i, (element, p) in enumerate(prints):
        gaps = [(np.abs(p - q).mean(), other) for j, (other, q) in enumerate(prints) if j != i]
        inside += [g for g, other in gaps if other == element]
        outside += [g for g, other in gaps if other != element]
        if min(gaps)[1] != element:
            wrong.append(f"{element}->{min(gaps)[1]}")
    names = list(files_by_element)
    mean = {e: np.mean([p for x, p in prints if x == e], axis=0) for e in names}
    pairs = sorted((np.abs(mean[a] - mean[b]).mean(), f"{a}/{b}") for i, a in enumerate(names) for b in names[:i])
    return (f"same element {np.mean(inside):.1f} dB apart, different elements {np.mean(outside):.1f} dB; "
            f"closest pairs {', '.join(f'{n} {d:.1f}' for d, n in pairs[:3])}; {len(prints) - len(wrong)}/{len(prints)} matched to their own element {wrong}")


def edge(x):
    """A loop that doesn't really close clicks: where the 3 ms around the loop point rank for energy above 5 kHz (100 = loudest)."""
    around = np.roll(x, len(x) // 2)   # loop point now in the middle
    w = 132
    power = np.convolve(filt(around, "high", 5000, 4) ** 2, np.ones(w), "same")
    middle = len(x) // 2
    return 100 * (power < power[middle - 40:middle + 80].max()).mean()


def summary(files):
    parts = [read_wav(p) for p in files]
    peak = max(np.abs(x).max() for x in parts)
    return len(parts), min(len(x) for x in parts) / SR, max(len(x) for x in parts) / SR, 20 * np.log10(peak)


def build():
    full, short = [], []
    for group, sounds in GROUPS.items():
        full.append(f"==== {group}")
        rows = []
        for name, (_, _, stands_for) in sounds.items():
            old, new = current(stands_for), takes(SFX, name)
            full += [f"OLD {line(p)}" for p in old] + [f"NEW {line(p)}" for p in new]
            a, b = summary(old), summary(new)
            loud = [np.mean([float(line(p).split("loud")[1].split()[0]) for p in files]) for files in (old, new)]
            bands = ["/".join(f"{v:.0f}" for v in np.mean([[float(v) for v in line(p).split("bands%")[1].split()[:4]] for p in files], axis=0)) for files in (old, new)]
            extra = f" seam {seam(read_wav(old[0])):.2f}->{seam(read_wav(new[0])):.2f} edge {edge(read_wav(old[0])):.0f}->{edge(read_wav(new[0])):.0f}" if name.endswith("_loop") else f" spread {spread(old):.1f}->{spread(new):.1f}"
            short.append(f"{group:10s} {name:19s} (for {stands_for}) takes {a[0]}->{b[0]} len {a[2]:.2f}->{b[1]:.2f}-{b[2]:.2f} peak {a[3]:.1f}->{b[3]:.1f} loud {loud[0]:.1f}->{loud[1]:.1f} bands {bands[0]}->{bands[1]}{extra}")
            rows += [("OLD", old[:4]), ("NEW", new[:4])]
        for index in range(0, len(rows), 12):
            sheet(rows[index:index + 12], os.path.join(OUT, f"spectrograms_{group}_{index // 12 + 1}.png"))
    old = {e: current(n) for e, n in IMPACT.items() if e != "fire"} | {"fire": current("fire_impact")}
    new = {e: takes(SFX, n) if n in ALL else current(n) for e, n in IMPACT.items()}
    verdict = ["impacts told apart, OLD: " + tell_apart(old), "impacts told apart, NEW: " + tell_apart(new)]
    text = [f"bands {BANDS} Hz in % of energy; loud = loudest 200 ms, K-weighted; spread = mean dB between takes; seam <= 1 = loop point no bigger than a normal sample step; edge = high-frequency burst at the loop point as a percentile of the whole loop", ""] + short + [""] + verdict
    with open(os.path.join(OUT, "measurements.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(text + ["", "every file:"] + full + [line(p) for p in sorted(os.path.join(OUT, n) for n in os.listdir(OUT) if n.endswith(".wav"))]) + "\n")
    print("\n".join(text))
    clipped = [entry for entry in full if entry.startswith("NEW") and "clip 0" not in entry]
    print("new files with clipped samples:", clipped or "none")
