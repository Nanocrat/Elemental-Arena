# Session - 2026-12-22 - Fluidity Pass

**Owner request:** make the game feel fluid "like a triple A game": all six suggestions, plus a full camera and movement remake with a slow walk back so Fire's and Air's back flips work. Decision D69.

**Done**
- Movement: facing the aim, strafes, slow walk back, capped turn speed, sprint build-up; AI does the same (or turns and runs).
- Smooth drawing between physics ticks for fighters, projectiles, thrown props and camera; teleports snap.
- Camera remake: per-frame follow and wall avoidance, pull-back, landing dip, hit nudges, wall-run roll. No lock-on.
- Presses remembered 0.15 s; cancel rules (dodge, escapes, other abilities).
- Weight sway, step climbing, foot placement, look-at, hit bends, a low thump under solid hits, controller vibration with a setting.

**Bugs found on the way**
- Every step up a stair flashed the jump pose for two ticks (old): fixed with a short grace.
- Godot 4.4 crashed on quit when `_on_damaged` (a coroutine) kept `source as Node3D` in a local: moved into its own function.
- Independent review found eleven problems (online puppets cutting shots on their own clock, models sinking on ramps, a cut swing leaving its slow behind, and smaller ones). All fixed except Shadow Double's mirror, see [[Technical Debt]].

- Fire's cloth, the feet and the spine ran once more after a scene change removed the fighter, printing up to 1012 errors: they now stop when they leave the scene.

**Measured:** at 144 fps model, camera and projectile step evenly (0.0% variation; the raw 60 Hz body varies 116%). Walk back 2.4 m/s, jog 6.5, sprint 10.0. Climbing a 0.3 m step moves the model at most 0.08 m a frame.

**Pictures:** `build/strafe/sheet.png`, `build/body/sheet.png` (`tools/fighter_capture`, `--strafe=1`, `--body=1`).

**Not checked:** hand play, vibration on a real controller, frame time with six fighters. Tests: [[Testing Strategy]].

**Next:** owner plays it; then the other fighters' remodels.
