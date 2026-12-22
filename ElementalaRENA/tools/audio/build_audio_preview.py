"""Builds the audio preview: new sounds, music, before/after demos and a measurement report.

Writes only to build/audio_preview/ (git-ignored); nothing reaches the game until the owner approves it.
Run from the project folder:  python tools/audio/build_audio_preview.py [sfx] [music] [demos] [report]
"""
import glob
import os
import sys
import zlib

import numpy as np

from synth_core import GENERATED, PREVIEW, db, finish, limit, loudness, read_wav, write_wav
from synth_sfx import SOUNDS

SFX = os.path.join(PREVIEW, "sfx")
MUSIC = os.path.join(PREVIEW, "music")


def takes(folder, name):
    """Every variant of a sound: name.wav or name_1.wav, name_2.wav..."""
    single = os.path.join(folder, name + ".wav")
    if os.path.exists(single):
        return [single]
    return sorted(p for p in glob.glob(os.path.join(folder, name + "_*.wav")) if p[len(folder) + len(name) + 2:-4].isdigit())


def build_sfx():
    for name, (design, variants) in SOUNDS.items():
        # The volumes in the game's code were tuned to the current sounds, so match their loudness.
        target = float(np.mean([loudness(read_wav(p)) for p in takes(GENERATED, name)]))
        for v in range(1, variants + 1):
            x = design(np.random.default_rng(zlib.crc32(f"{name}{v}".encode())))
            if name.endswith("_loop"):
                spectrum = np.fft.rfft(x)
                f = np.fft.rfftfreq(len(x), 1 / 44100)
                x = np.fft.irfft(spectrum * (f ** 4 / (f ** 4 + 28.0 ** 4)), len(x))
                for _ in range(4):
                    x = limit(x * db(target - loudness(x)), 0.9, loop=True)
            else:
                x = finish(x, target)
            write_wav(os.path.join(SFX, f"{name}_{v}.wav" if variants > 1 else f"{name}.wav"), x)
    print("sfx written to", SFX)


def main():
    wanted = sys.argv[1:] or ["sfx", "music", "demos", "report"]
    if "sfx" in wanted:
        build_sfx()
    if "music" in wanted:
        import synth_music
        synth_music.build(MUSIC)
    if "demos" in wanted:
        import preview_demos
        preview_demos.build()
    if "report" in wanted:
        import measure_audio
        measure_audio.build()


if __name__ == "__main__":
    main()
