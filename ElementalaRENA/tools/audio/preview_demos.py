"""Before/after demos, mixed at the volumes the game's own code uses, so they show what a player would hear."""
import os

import numpy as np

from synth_core import GENERATED, PREVIEW, SR, db, limit, read_wav, secs, write_wav
from synth_sfx import SOUNDS

SFX = os.path.join(PREVIEW, "sfx")
MUSIC = os.path.join(PREVIEW, "music")
# MatchSettings defaults (master 0.9, sfx 0.85, music 0.6) and Sfx.play_music's -6 dB.
SFX_GAIN, MUSIC_GAIN = 0.9 * 0.85, 0.9 * 0.6 * db(-6.0)


class Take:
    """A short mock scene. Variants never repeat back to back, pitch varies like Sfx.play."""

    def __init__(self, folder, seconds, seed=7):
        from build_audio_preview import takes
        self.takes, self.folder = takes, folder
        self.rng = np.random.default_rng(seed)
        self.out = np.zeros((secs(seconds), 2))

    def add(self, x, at, gain):
        x = x if x.ndim == 2 else np.stack([x, x], axis=1)
        start = secs(at)
        m = min(len(x), len(self.out) - start)
        self.out[start:start + m] += x[:m] * gain

    def play(self, name, at, volume_db=0.0, pitch_variation=0.08):
        files = self.takes(self.folder, name)
        x = read_wav(files[self.rng.integers(len(files))])
        pitch = self.rng.uniform(1 - pitch_variation, 1 + pitch_variation)
        if pitch_variation:
            grid = np.arange(0, len(x) - 1, pitch)
            x = np.interp(grid, np.arange(len(x)), x) if x.ndim == 1 else x
        self.add(x, at, db(volume_db) * SFX_GAIN)

    def loop(self, name, at, seconds, volume_db=0.0):
        x = np.resize(read_wav(self.takes(self.folder, name)[0]), secs(seconds)).copy()
        m = secs(0.15)
        x[-m:] *= np.geomspace(1, 0.01, m)
        self.add(x, at, db(volume_db) * SFX_GAIN)

    def hit(self, at, amount):
        """What one landed Fire hit plays: GameFeel.on_hit plus DamageService's element impact."""
        self.play("hit_heavy" if amount >= 24 else "hit_light", at, np.clip(-6 + amount * 0.2, -6, 3), 0.12)
        if amount >= 12:
            self.play("land", at, np.clip(-12 + amount * 0.25, -10, -2), 0.1)
        if amount >= 6:
            self.play("fire_impact", at, -7)


def combo(folder, music=None):
    """Three jabs, flame dash, dragon's breath, an exploding nova, overheat, knockout."""
    t = Take(folder, 15.5)
    for at, volume, damage in ((0.4, -7, 7), (0.85, -7, 7), (1.35, -3, 13)):
        t.play("fire_burst", at, volume)
        t.play("whoosh", at, -10)
        t.hit(at + 0.13, damage)
    t.play("fire_burst", 2.5, -2)
    t.play("whoosh", 2.52, -4)
    t.hit(2.85, 14)
    t.play("land", 3.2, -4)
    t.play("fire_burst", 4.0, -2)
    t.loop("fire_loop", 4.05, 1.8)
    for tick in range(6):
        t.hit(4.35 + tick * 0.25, 6)
    t.play("fire_burst", 6.6, 0)
    t.play("nova", 7.1, 3)
    t.hit(7.12, 26)
    t.play("overheat", 8.7, 3)
    for at, volume, damage in ((10.6, -7, 7), (11.05, -7, 7), (11.55, -3, 28)):
        t.play("fire_burst", at, volume)
        t.hit(at + 0.13, damage)
    t.play("ko_sting", 11.7, 2, 0)
    if music is not None:
        t.out += np.resize(music, t.out.shape) * MUSIC_GAIN
    return t.out


def save(name, x, note):
    """Writes a demo; the game itself has no limiter, so report the raw peak it would have had."""
    raw = np.abs(x).max()
    x = limit(x, 0.97)
    m = secs(0.02)
    x[-m:] *= np.linspace(1, 0, m)[:, None]
    write_wav(os.path.join(PREVIEW, name), x)
    print(f"{name}: {len(x) / SR:.1f}s, raw mix peak {20 * np.log10(raw):+.1f} dBFS - {note}")


def build():
    gap = np.zeros((secs(0.9), 2))
    # 1. The same six Fire hits, old then new.
    parts = []
    for folder in (GENERATED, SFX):
        t = Take(folder, 5.2)
        for index in range(6):
            at = 0.2 + index * 0.75
            t.play("fire_burst", at, -7 if index % 3 < 2 else -3)
            t.hit(at + 0.13, 7 if index % 3 < 2 else 26)
        parts += [t.out, gap]
    save("demo_1_fire_hits_OLD_then_NEW.wav", np.concatenate(parts), "6 hits old, pause, 6 hits new")
    # 2. Every sound in this slice, old then new.
    parts = []
    for name in SOUNDS:
        for folder in (GENERATED, SFX):
            t = Take(folder, 2.6 if name.endswith("_loop") else 0.1)
            if name.endswith("_loop"):
                t.loop(name, 0, 2.4)
                parts += [t.out]
            else:
                for path in t.takes(folder, name)[:3]:
                    x = read_wav(path)
                    x = x if x.ndim == 2 else np.stack([x, x], axis=1)
                    parts += [x * SFX_GAIN, np.zeros((secs(0.25), 2))]
            parts.append(np.zeros((secs(0.5), 2)))
        parts.append(gap)
    save("demo_2_every_sound_OLD_then_NEW.wav", np.concatenate(parts), "order: " + ", ".join(SOUNDS))
    # 3. A mock Fire combo.
    save("demo_3a_fire_combo_OLD.wav", combo(GENERATED), "no music, as the game is today")
    save("demo_3b_fire_combo_NEW.wav", combo(SFX), "same script, new sounds")
    base, layer = read_wav(os.path.join(MUSIC, "battle.wav")), read_wav(os.path.join(MUSIC, "battle_intensity.wav"))
    save("demo_3c_fire_combo_NEW_with_music.wav", combo(SFX, base), "same script over the battle track")
    # 4. The battle track rising: part one plain, then the intensity layer fades in over 2 s.
    bar = secs(4 * 60 / 144)
    fade = np.clip((np.arange(len(base)) - 8 * bar) / secs(2.0), 0, 1)[:, None]
    save("demo_4_battle_music_intensity_rises.wav", (base + layer * fade), "layer enters at 13.3 s")
    # 5. Loop points: last 6 s straight into the first 6 s of each piece.
    menu = read_wav(os.path.join(MUSIC, "menu.wav"))
    k = secs(6)
    parts = [np.concatenate([x[-k:], x[:k], np.zeros((secs(1), 2))]) for x in (menu, base, base + layer)]
    save("demo_5_loop_points.wav", np.concatenate(parts), "menu, battle, battle + intensity; the seam is 6 s into each")
