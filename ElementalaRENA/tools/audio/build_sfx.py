"""Builds assets/audio/sfx/ from CC0 source packs (see assets/audio/sfx/CREDITS.md).

Each output is a recipe: one or more source takes, trimmed to their onset, optionally
pitched (resampled), cut to a length with a fade-out, mixed, then matched to the RMS
loudness of the generated placeholder it replaces (so the volumes set in code still fit).

Usage: python tools/audio/build_sfx.py <folder with the decoded source .wav files>
(OGGs from the packs must be decoded to .wav first, e.g. with oggdec; spaces in names -> _.)
"""
import os
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "assets", "audio", "sfx")
GEN_DIR = os.path.join(ROOT, "assets", "audio", "generated")
RATE = 44100

# name -> list of variants; a variant is (length_s, [(source, gain, pitch, start_s), ...], loop)
# pitch < 1 lowers and lengthens, start_s skips into the take after its onset.
def v(length, layers, loop=False):
    return (length, layers, loop)

RECIPES = {
    # Basic attacks and generic hits: a sharp crack plus a low thud for body.
    "hit_light": [
        v(0.28, [("bfh1_hit_10", 1.0, 1.0, 0), ("bfh1_hit_02", 0.45, 1.0, 0)]),
        v(0.28, [("bfh1_hit_11", 1.0, 0.9, 0), ("bfh1_hit_02", 0.45, 1.1, 0)]),
        v(0.30, [("bfh1_hit_13", 1.0, 1.0, 0), ("bfh1_hit_02", 0.4, 0.95, 0)]),
    ],
    "hit_heavy": [
        v(0.6, [("bfh1_hit_07", 1.0, 0.85, 0), ("shieldhit", 0.6, 1.0, 0)]),
        v(0.6, [("bfh1_hit_06", 1.0, 0.8, 0), ("bfh1_hit_02", 0.8, 0.8, 0)]),
    ],
    "whoosh": [
        v(0.22, [("swish-1", 1.0, 1.0, 0)]),
        v(0.22, [("swish-5", 1.0, 1.0, 0)]),
        v(0.25, [("swish-9", 1.0, 1.0, 0)]),
    ],
    # Fire
    "fire_burst": [  # ignition whoosh up front, fire-staff crackle behind (v2, 2026-12-11)
        v(0.7, [("flame_0", 1.0, 1.0, 0), ("LEGIT_FIR_Fire_Staff_1-Audio", 0.45, 1.0, 0.05)]),
        v(0.7, [("flame_0", 1.0, 1.12, 0), ("LEGIT_FIR_Fire_Staff_3-Audio", 0.45, 1.0, 0.05)]),
        v(0.7, [("flame_0", 1.0, 0.9, 0), ("LEGIT_FIR_Fire_Staff_16-Audio", 0.4, 1.0, 0.05)]),
    ],
    "fire_impact": [  # a deep firework boom under the flame
        v(0.6, [("bang_03", 0.9, 1.0, 0), ("LEGIT_FIR_Fire_Staff_8-Audio", 0.8, 1.0, 0)]),
        v(0.6, [("bang_07", 0.7, 0.85, 0), ("LEGIT_FIR_Fire_Staff_9-Audio", 0.8, 1.0, 0)]),
    ],
    "fire_loop": [v(2.5, [("LEGIT_FIR_Fire_Staff_25-Audio", 1.0, 1.0, 2.0)], True)],
    "overheat": [v(1.5, [("LEGIT_FIR_Fire_Staff_10-Audio", 1.0, 0.9, 0), ("powerdown", 0.3, 0.7, 0)])],
    # Water
    "water_splash": [
        v(0.8, [("splash_04", 1.0, 1.0, 0)]),
        v(0.7, [("splash_08", 1.0, 1.0, 0)]),
    ],
    "water_impact": [
        v(0.45, [("splash_06", 1.0, 1.0, 0), ("bfh1_hit_02", 0.35, 1.0, 0)]),
        v(0.45, [("splash_15", 1.0, 1.0, 0), ("bfh1_hit_02", 0.35, 1.1, 0)]),
    ],
    "whip_crack": [
        v(0.35, [("swish-2", 1.0, 1.2, 0), ("splash_10", 0.8, 1.1, 0.0)]),
        v(0.35, [("swish-12", 1.0, 1.2, 0), ("splash_09", 0.8, 1.1, 0.0)]),
    ],
    "geyser": [v(1.4, [("splash_07", 1.0, 0.85, 0), ("loop_water_01", 0.6, 1.0, 0)])],
    # Earth
    "rock_crack": [
        v(0.45, [("bfh1_rock_breaking_03", 1.0, 1.0, 0)]),
        v(0.6, [("bfh1_rock_breaking_02", 1.0, 1.0, 0)]),
    ],
    "boulder_impact": [v(0.9, [("bfh1_rock_breaking_01", 1.0, 0.85, 0), ("bfh1_hit_02", 0.9, 0.7, 0)])],
    "earth_rumble": [v(1.4, [("deathboom", 1.0, 0.9, 0), ("bfh1_falling_04", 0.45, 0.6, 0)])],
    "wall_rise": [v(0.9, [("bfh1_falling_04", 1.0, 0.7, 0), ("deathboom", 0.4, 1.0, 0)])],
    "stone_slide": [
        v(0.7, [("bfh1_falling_05", 1.0, 0.8, 0)]),
        v(0.8, [("bfh1_falling_07", 1.0, 0.8, 0)]),
    ],
    # Air
    "wind_gust": [  # real wind gusts with a soft swish inside (v2, 2026-12-11)
        v(0.55, [("short_wind_sound", 1.0, 1.15, 0.0), ("swish-7", 0.45, 0.8, 0)]),
        v(0.55, [("Wind3", 1.0, 1.2, 0.0), ("swish-9", 0.45, 0.8, 0)]),
        v(0.55, [("qubodup-slomo1", 1.0, 1.25, 0.0)]),
    ],
    "air_impact": [  # qubodup's whoosh-into-hit takes
        v(0.45, [("qubodup-megaswosh1", 1.0, 1.0, 0)]),
        v(0.45, [("qubodup-megaswosh2", 1.0, 1.0, 0)]),
    ],
    # Lightning keeps the generated placeholders (owner preferred them, 2026-12-11).
    "nova": [v(1.5, [("cannon_02", 1.0, 0.85, 0), ("flame_0", 0.8, 0.7, 0), ("LEGIT_FIR_Fire_Staff_1-Audio", 0.5, 0.8, 0)])],
    # Shadow: water/slime takes pitched down into ink.
    "shadow_impact": [
        v(0.4, [("slime_04", 1.0, 0.65, 0), ("bfh1_hit_06", 0.4, 0.8, 0)]),
        v(0.4, [("slime_15", 1.0, 0.65, 0), ("bfh1_hit_02", 0.5, 0.9, 0)]),
    ],
    "shadow_whoosh": [
        v(0.35, [("swish-8", 1.0, 0.65, 0), ("slime_09", 0.25, 0.6, 0)]),
        v(0.35, [("swish-6", 1.0, 0.65, 0), ("slime_14", 0.25, 0.6, 0)]),
    ],
}


def load(path):
    sr, x = wavfile.read(path)
    if x.dtype == np.int16:
        x = x.astype(np.float32) / 32768.0
    elif x.dtype == np.int32:
        x = x.astype(np.float32) / 2147483648.0
    elif x.dtype == np.uint8:
        x = (x.astype(np.float32) - 128.0) / 128.0
    else:
        x = x.astype(np.float32)
    if x.ndim > 1:
        x = x.mean(axis=1)
    if sr != RATE:
        x = resample(x, int(len(x) * RATE / sr)).astype(np.float32)
    return x


def onset(x):
    peak = np.abs(x).max() + 1e-9
    idx = int(np.argmax(np.abs(x) > peak * 0.08))
    return max(idx - int(RATE * 0.004), 0)


def layer(src_dir, name, gain, pitch, start, length):
    x = load(os.path.join(src_dir, name + ".wav"))
    x = x[onset(x) + int(start * RATE):]
    if pitch != 1.0:  # resampling: lower pitch = longer, darker
        x = resample(x, int(len(x) / pitch)).astype(np.float32)
    n = int(length * RATE)
    x = x[:n]
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    return x * gain


def rms(x):
    return float(np.sqrt(np.mean(x ** 2)) + 1e-9)


def target_rms(name):
    """Loudness of the generated placeholder this replaces (mean over its variants)."""
    values = []
    for f in os.listdir(GEN_DIR):
        if f.endswith(".wav") and (f == name + ".wav" or (f.startswith(name + "_") and f[len(name) + 1:-4].isdigit())):
            values.append(rms(load(os.path.join(GEN_DIR, f))))
    return float(np.mean(values)) if values else 0.12


def build(src_dir):
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, variants in RECIPES.items():
        want = target_rms(name)
        for i, (length, layers, loop) in enumerate(variants):
            mix = sum(layer(src_dir, s, g, p, st, length) for s, g, p, st in layers)
            n = len(mix)
            if loop:
                # Crossfade the tail into the head so the loop has no click.
                fade = int(min(0.15, length * 0.25) * RATE)
                ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
                head = mix[:fade].copy()
                mix = mix[: n - fade]
                tail_src = layer(src_dir, layers[0][0], layers[0][1], layers[0][2], layers[0][3] + length - fade / RATE, fade / RATE)
                mix[:fade] = head * ramp + tail_src * (1.0 - ramp)
            else:
                fade = int(min(0.08, length * 0.3) * RATE)
                mix[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)
                attack = int(0.003 * RATE)
                mix[:attack] *= np.linspace(0.0, 1.0, attack, dtype=np.float32)
            mix *= want / rms(mix)
            peak = np.abs(mix).max()
            if peak > 1.9:  # very peaky takes: allow at most ~6 dB of soft limiting
                mix *= 1.9 / peak
            if np.abs(mix).max() > 0.9:  # soft limiter instead of hard clipping
                mix = 0.97 * np.tanh(mix / 0.97)
            out = name + (".wav" if len(variants) == 1 else "_%d.wav" % (i + 1))
            wavfile.write(os.path.join(OUT_DIR, out), RATE, (mix * 32767).astype(np.int16))
            print("%-22s %.2fs  rms %.3f (target %.3f)" % (out, len(mix) / RATE, rms(mix), want))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    build(sys.argv[1])
