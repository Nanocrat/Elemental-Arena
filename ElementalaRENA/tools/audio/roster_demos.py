"""Demos for the second preview: per element an old/new pair and a mock combo, mixed at the game's own volumes."""
import os

import numpy as np

from build_roster_preview import ALL, OUT, SFX, current
from preview_demos import Take
from synth_core import SR, db, limit, read_wav, secs, write_wav
from synth_elements import ELEMENTS

IMPACT = {"fire": "fire_impact", "water": "water_impact", "earth": "rock_crack", "air": "air_impact",
          "lightning": "zap", "shadow": "shadow_impact", "steel": "metal_impact"}


class Scene(Take):
    """new=False plays what the game plays today, including the borrowed sound a new name would replace."""

    def __init__(self, seconds, new, seed=11):
        super().__init__(SFX, seconds, seed)
        installed = self.takes

        def pick(_folder, name):
            if name in ALL:
                return installed(SFX, name) if new else current(ALL[name][2])
            return current(name)
        self.takes = pick

    def strike(self, element, at, amount):
        """One landed hit: GameFeel.on_hit plus DamageService's element impact."""
        self.play("hit_heavy" if amount >= 24 else "hit_light", at, np.clip(-6 + amount * 0.2, -6, 3), 0.12)
        if amount >= 12:
            self.play("land", at, np.clip(-12 + amount * 0.25, -10, -2), 0.1)
        if amount >= 6:
            self.play(IMPACT[element], at, -7)


# Each script is a list of events: (time, name, dB), (time, name, dB, seconds) for loops, (time, None, damage) for a landed hit.
# "pair" is played old then new; "combo" only new.
SCRIPTS = {
    "water": {
        "pair": [(0.1, "whip_crack", -6), (0.25, None, 7), (0.75, "whip_crack", -6), (0.9, None, 7), (1.5, "water_splash", 0), (2.6, "ice_cast", -2),
                 (2.85, None, 12), (2.9, "ice_freeze", 0), (4.2, "ice_shatter", 4), (4.2, None, 26)],
        "combo": [(0.1, "whip_crack", -6), (0.25, None, 7), (0.6, "whip_crack", -6), (0.75, None, 7), (1.15, "whip_crack", -3), (1.3, None, 13),
                  (2.1, "water_wave", 0), (2.2, "ice_skate_loop", -8, 1.3), (3.1, None, 12), (3.9, "geyser", 3), (3.95, None, 30), (5.4, "water_heal", 0),
                  (7.0, "water_ultimate", 2)]},
    "earth": {
        "pair": [(0.1, "rock_crack", -2), (0.3, None, 8), (1.0, "stone_slide", 2), (2.1, "wall_rise", 3), (3.7, "boulder_impact", 4), (3.7, "earth_rumble", 0), (3.72, None, 28)],
        "combo": [(0.1, "rock_crack", -4), (0.3, None, 8), (0.75, "rock_crack", -4), (0.95, None, 8), (1.5, "rock_crack", 0), (1.7, None, 15),
                  (2.6, "wall_rise", 3), (4.0, "stone_slide", 2), (4.6, None, 18), (5.4, "whoosh", 0), (5.9, "boulder_impact", 4), (5.9, "earth_rumble", 0), (5.92, None, 28),
                  (7.6, "earth_ultimate", 2)]},
    "air": {
        "pair": [(0.1, "wind_gust", -8), (0.3, None, 7), (0.8, "wind_gust", -8), (1.0, None, 7), (1.7, "air_dash", 0), (2.6, "cyclone_loop", 0, 1.8), (4.5, "air_pop", 4), (4.6, None, 14)],
        "combo": [(0.1, "wind_gust", -8), (0.3, None, 7), (0.65, "wind_gust", -8), (0.85, None, 7), (1.3, "wind_gust", -3), (1.5, None, 13), (2.2, "air_dash", 0),
                  (3.0, "levitate_loop", -6, 1.6), (4.6, "wind_gust", 2), (4.8, None, 15), (5.7, "air_pop", 4), (5.8, None, 14), (7.2, "air_ultimate", 2)]},
    "lightning": {
        "pair": [(0.1, "zap", -10), (0.2, None, 6), (0.6, "zap", -10), (0.7, None, 6), (1.4, "lightning_blink", 2), (2.2, "electric_loop", -4, 1.4), (3.7, "thunder", 4), (3.7, None, 26)],
        "combo": [(0.1, "zap", -10), (0.2, None, 6), (0.5, "zap", -10), (0.6, None, 6), (0.95, "zap", -10), (1.05, None, 12), (1.7, "lightning_blink", 2), (2.3, "zap", 2), (2.35, None, 14),
                  (3.2, "electric_loop", -6, 1.4), (4.6, "thunder", 4), (4.62, None, 28), (7.0, "lightning_ultimate", 2)]},
    "shadow": {
        "pair": [(0.1, "shadow_slash", -10), (0.25, None, 7), (0.7, "shadow_slash", -10), (0.85, None, 7), (1.6, "shadow_cast", -6), (2.8, "shadow_grasp", -2), (2.85, None, 18), (4.1, "shadow_burst", 0), (4.15, None, 26)],
        "combo": [(0.1, "shadow_slash", -10), (0.25, None, 7), (0.6, "shadow_slash", -10), (0.75, None, 7), (1.15, "shadow_slash", -4), (1.3, None, 12), (2.0, "shadow_whoosh", -3),
                  (2.9, "shadow_cast", -6), (3.9, "shadow_grasp", -2), (3.95, None, 18), (5.3, "shadow_burst", 0), (5.35, None, 27), (7.2, "shadow_ultimate", 2)]},
    "steel": {
        "pair": [(0.1, "steel_swing", -4), (0.4, None, 14), (1.2, "steel_swing", -4), (1.5, None, 14), (2.4, "blade_ring", 0), (3.5, "steel_chain", 0), (4.5, "metal_impact", 4), (4.5, None, 26)],
        "combo": [(0.1, "steel_swing", -4), (0.4, None, 13), (0.95, "steel_swing", -4), (1.25, None, 13), (1.95, "steel_swing", -4), (2.3, None, 26), (3.1, "steel_chain", 0), (3.5, None, 6),
                  (4.4, "blade_ring", 0), (5.2, "metal_impact", 4), (5.2, None, 18), (6.8, "steel_ultimate", 2)]},
    "fire": {
        "pair": [(0.1, "fire_dash", -2), (1.2, "fire_orb", 0), (1.7, None, 14), (2.4, "fire_meteor", 0), (3.2, "fire_meteor_impact", 3), (3.22, None, 30), (4.7, "fire_vent", 2), (4.72, None, 20)],
        "combo": [(0.1, "fire_dash", -2), (0.4, None, 14), (1.1, "fire_breath", -2), (1.2, "fire_breath_loop", 0, 1.5), (1.6, None, 6), (1.95, None, 6), (2.3, None, 6),
                  (3.0, "fire_orb_charge", -4), (4.0, "fire_orb", 2), (4.4, None, 20), (4.6, "fire_kindle", -5), (6.6, "fire_kindle_burst", -2), (7.4, "fire_ultimate", 2), (7.9, "fire_crucible", 2)]},
}
ORDER = ["water", "earth", "air", "lightning", "shadow", "steel", "fire"]


def act(script, element, new, tail=1.6):
    length = max(event[0] + (event[3] if len(event) > 3 else 0) for event in script) + tail
    scene = Scene(length, new)
    for event in script:
        if event[1] is None:
            scene.strike(element, event[0], event[2])
        elif len(event) > 3:
            scene.loop(event[1], event[0], event[3], event[2])
        else:
            scene.play(event[1], event[0], event[2])
    m = secs(0.3)
    scene.out[-m:] *= np.linspace(1, 0, m)[:, None]
    return scene.out


def save(name, x, note):
    raw = np.abs(x).max()
    write_wav(os.path.join(OUT, name), limit(x, db(-0.3)))   # the game's master limiter does the same job
    print(f"{name}: {len(x) / SR:.1f}s, raw peak {20 * np.log10(raw):+.1f} dBFS - {note}")


def silence(seconds):
    return np.zeros((secs(seconds), 2))


def build():
    # Every element's main hit twice, as it lands in a fight.
    parts = []
    for element in ["fire", "water", "earth", "air", "lightning", "shadow", "steel"]:
        scene = Scene(1.9, True)
        scene.strike(element, 0.05, 16)
        scene.strike(element, 0.75, 16)
        parts.append(scene.out)
    save("demo_1_all_seven_main_hits.wav", np.concatenate(parts), "two hits each: fire, water, earth, air, lightning, shadow, steel")
    for index, element in enumerate(ORDER):
        script = SCRIPTS[element]
        old, new = act(script["pair"], element, False), act(script["pair"], element, True)
        combo = act(script["combo"], element, True, 2.6)
        name = f"demo_{index + 2}_{element}{'_moves' if element == 'fire' else ''}_OLD_then_NEW_then_COMBO.wav"
        starts = len(old) / SR + 0.8, (len(old) + len(new)) / SR + 1.6
        save(name, np.concatenate([old, silence(0.8), new, silence(0.8), combo]), f"new at {starts[0]:.1f}s, combo at {starts[1]:.1f}s")
    # Shared sounds, old then new: steps and jumps, the countdown, then menu, win and loss.
    parts = []
    for new in (False, True):
        scene = Scene(9.6, new)
        for step in range(5):
            scene.play("footstep", 0.1 + step * 0.32, -9, 0.15)
        scene.play("jump", 1.8, -8)
        scene.play("double_jump", 2.2, -3)
        scene.play("land", 2.8, -4)
        for count in range(3):
            scene.play("countdown_beep", 3.4 + count * 0.6, 0, 0.0)
        scene.play("fight_go", 5.2, 0, 0.0)
        scene.play("ui_hover", 6.6, -6, 0.0)
        scene.play("ui_click", 6.8)
        scene.play("victory", 6.9, 0, 0.0)
        parts += [scene.out[:secs(9.6)], silence(0.3)]
        ending = Scene(2.0, new)
        ending.play("defeat", 0.0, 0, 0.0)
        parts += [ending.out, silence(0.6)]
    save("demo_9_shared_OLD_then_NEW.wav", np.concatenate(parts)[:-secs(0.6)], "steps, jump, double jump, countdown, fight, menu hover and click, victory, defeat; new at 12.5s")
