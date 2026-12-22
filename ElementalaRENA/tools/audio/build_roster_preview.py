"""Second audio preview: the other six elements, Fire's per-move sounds and the shared leftovers.

Writes only to build/audio_preview_2/. New sounds are matched to the loudness of the sound they replace.
Run from the project folder:  python tools/audio/build_roster_preview.py [sfx [names...]] | [demos] | [report]   (default: all)
"""
import os
import sys
import zlib

import numpy as np

from build_audio_preview import takes
from synth_core import GENERATED, ROOT, SR, db, finish, limit, loudness, read_wav, write_wav
from synth_elements import ELEMENTS
from synth_fire_moves import FIRE_MOVES
from synth_shared import SHARED

OUT = os.path.join(ROOT, "build", "audio_preview_2")
SFX = os.path.join(OUT, "sfx")
APPROVED = os.path.join(ROOT, "assets", "audio", "sfx")
GROUPS = {**ELEMENTS, "fire_moves": FIRE_MOVES, "shared": SHARED}
ALL = {name: entry for group in GROUPS.values() for name, entry in group.items()}


def current(name):
    """Files the game plays today for a name. An installed new sound must not count as its own reference."""
    approved = takes(APPROVED, name) if name not in ALL else []
    return approved or takes(GENERATED, name)


def build(names):
    for name in names:
        design, count, stands_for = ALL[name]
        target = float(np.mean([loudness(read_wav(p)) for p in current(stands_for)]))
        for v in range(1, count + 1):
            x = design(np.random.default_rng(zlib.crc32(f"{name}{v}".encode())))
            if name.endswith("_loop"):
                f = np.fft.rfftfreq(len(x), 1 / SR)
                x = np.fft.irfft(np.fft.rfft(x) * (f ** 4 / (f ** 4 + 28.0 ** 4)), len(x))
                for _ in range(4):
                    x = limit(x * db(target - loudness(x)), 0.9, loop=True)
            else:
                x = finish(x, target)
            write_wav(os.path.join(SFX, f"{name}_{v}.wav" if count > 1 else f"{name}.wav"), x)


def main():
    wanted = sys.argv[1:] or ["sfx", "demos", "report"]
    if "sfx" in wanted:
        build([name for name in wanted if name in ALL] or list(ALL))
    if "demos" in wanted:
        import roster_demos
        roster_demos.build()
    if "report" in wanted:
        import roster_report
        roster_report.build()


if __name__ == "__main__":
    main()
