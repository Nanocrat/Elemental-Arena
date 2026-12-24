# VFX Flipbooks
> **Superseded 2026-12-22 (D76) by [[Painted VFX]].** History only: none of these sheets are drawn in the game any more.

Every element's hit is a cel flipbook: four **white** layers (glow, rim, mid, core), each a 1024 px sheet of 4×4 = 16 frames, nothing within 4 px of a cell edge. The game tints and stacks them (`Vfx.FLIPBOOK_LAYERS`, `Vfx.ELEMENT_TINTS`), glow behind and core in front, and plays them once from `Vfx.element_burst` on hits of 6+ damage (`DamageService`).

| Element | Source | Played as |
|---|---|---|
| Fire | `tools/generate_fire_flipbook.py` (Pillow) | 4 `Sprite3D`s |
| Water, earth, air, shadow | `tools/generate_element_flipbooks.py` (Pillow; skips lightning unless given an out dir) | 4 `Sprite3D`s |
| Lightning | `tools/generate_lightning_hit_photocraft.py`: **drawn in PhotoCraft** (`photocraft-cli serve`, brush strokes and filled shapes from code; D37) | 4 one-shot `CPUParticles3D` (`Vfx.EMITTER_BURSTS`) |
| Lightning abilities (18 effects, D38) | `tools/generate_lightning_effects_photocraft.py` (PhotoCraft; imports the hit script's client and bolt maths) → `assets/vfx/lightning/abilities/<effect>/` + `effects.json` | `FlipbookFx` (4 `Sprite3D`s, 8 for beams) |

## Lightning hit (D37)
- Timeline over 0.55 s: F1 pinpoint flash; F2-4 a 9-point anime impact star snaps open, bolts fork out, a shock ring expands; F5-8 bolts re-strike every 2 frames (held on twos); F9-12 bolts detach outward; F13-16 spark shards slow and fade.
- The generator clears a 4 px strip on every cell edge after drawing; a check script found 0 pixels there on all four layers.
- Emitters: one particle each, `BILLBOARD_PARTICLES`, `particles_anim_*` 4×4, no loop, `anim_speed` 1 (the sheet plays once over the lifetime), tint in the particle colour, one random angle per hit shared by all four, `no_depth_test` so the spark draws over the target. (There is no hitstop since D40.)
- Hit feel per element on `ElementDefinition` "Hit Feel": `hit_flash` (white screen flash, `GameFeel.screen_flash`, real time), `hit_shake_scale`. Lightning: 0.3 / 1.25; every other element 0 / 1. Hitstop removed (D40).
- Preview: `references/previews/lightning_hit_preview.html` (game timing, layer toggles, compared with the old Pillow hit); in-engine frames `references/previews/lightning_hit_ingame.png` from `scenes/tests/lightning_hit_visual_test.tscn` (rendered, not headless).
- Regenerate: `python tools/generate_lightning_hit_photocraft.py [out_dir]` (needs PhotoCraft 0.24+; `PHOTOCRAFT_CLI` overrides the exe path).

## Lightning ability effects (D38)
`FlipbookFx.play(name, position, size, parent = null, direction = ZERO)` (`scripts/vfx/flipbook_fx.gd`). `FlipbookFx.EFFECTS` holds each effect's seconds, loop, facing (CAMERA billboard, UPRIGHT fixed-Y, GROUND flat, BEAM two crossed planes along `direction`), draw-over-target and ground row. One-shots free themselves; loops run until `stop()` or `life`. Frames run on game time with the step capped at 1/30 s so a load hitch can't skip the impact frames. Sheets import VRAM-compressed (`compress/mode=2`, ~1 MB each instead of 4).

| Ability | Effects | Where |
|---|---|---|
| Spark 1 / 2, Bolt Finisher | `spark_snap`, `finisher_slash` on every landed hit (replacing the element burst) | `AbilityDefinition.hit_flipbook` → `DamageService` |
| Ball Lightning | `ball_orb` loop is the orb (sphere meshes removed); `ball_detonate` | `BallLightningExecutor` |
| Blink | `blink_strike` where you leave, `blink_arrive` where you land, `afterimage_crackle` loop on the afterimage (`blink_arrive` again when it zaps) | `BlinkExecutor` |
| Thunderclap | `thunderclap_ground` flat + `ball_detonate` at chest (radial arcs, ring, burst removed) | `AreaBurstExecutor` THUNDER style |
| Counter Surge | `counter_guard` loop during the window; `counter_cross` on the attacker | `CounterSurgeExecutor` |
| Overcharge | `overcharge_sparks` loop on the body | `OverchargeExecutor` |
| Rail Shot | `rail_charge` loop at the hand (grows with charge; sphere removed), `rail_beam` stretched along the shot, `rail_muzzle` (the three beam arcs removed) | `RailShotExecutor` |
| Thunderstorm | `storm_cloud` loop is the cloud (sphere puffs removed, rain kept); `storm_marker` loop on the warning decal; `storm_strike` sized to reach the cloud (arcs, ring, burst removed) | `UltimateExecutor.ThunderstormEffect` |
| Static discharge | `static_discharge` on the stunned body (arcs, burst removed) | `StatusEffects._discharge_effects` |

Kept: flash lights, sounds, the arcs that show who got hit, existing aura particles (Counter, Overcharge), Thunderstorm rain and the projected warning decal (it follows slopes). Preview: `references/previews/lightning_effects_preview.html`; in-engine frames `references/previews/lightning_effects_ingame.png` (`scenes/tests/lightning_effects_visual_test.tscn`, rendered).

**Storm cloud rework (owner: "too cartoonish", approved "much better for now"):** no outline; rim = dark underside, mid = body set higher, core = faint tops + inner lightning, forked bolt drops out of the base on frames 11 and 14. Godot blends layers in **linear** light while the previews blend in sRGB, so faint bright overlays read brighter in game; the cloud highlights were cut 0.2 → 0.09 so a probed pixel matches the approved preview (0.48 vs 0.48). Future previews should composite in linear.

## Lightning leftovers and Fire (D39)
- `FlipbookFx.EFFECTS` entries take an optional 6th field, the element (default lightning): it picks `assets/vfx/<element>/abilities/` and `Vfx.ELEMENT_TINTS[element]`. `play(..., seconds)` overrides a pass's length; `set_beam(middle, direction)` re-aims a beam each frame.
- **Lightning leftovers:** `LightningArc.strike` now plays the drawn `zap_arc` strip (every zap in the game: orb, guard, Overcharge, Rail charge, Blink trail, hit zaps, Static orbs, showcase). The Counter Surge and Overcharge particle auras are gone (their drawn loops remain); Blink travels as a small `ball_orb` and its afterimage has no capsule; the autos' projectile is the drawn `spark_bolt` (`ElementalProjectile.flipbook` / `impact_flipbook` hide the scene's meshes and trail); double jump `jump_zap`; Ball launch and Rail end `spark_snap`; Overcharge cast `thunderclap_ground`.
- **Fire** (`tools/generate_fire_effects_photocraft.py`, teardrop `tongue()` flames, `assets/vfx/fire/abilities/`): autos `fire_jab` / `fire_finisher` (hit flipbooks; the fire punch projectile is a small `fireball`); Dragon's Breath `breath_stream` beam re-aimed every frame; Heat Vent `heat_vent_ring` + `fire_finisher`; Flame Dash wraps the dasher in `flame_patch`, its burning trail hazards draw `flame_patch`, end burst `fire_explosion`; Inferno Vortex `inferno_vortex` (torus rings and particles removed); Meteor / thrown fireballs `fireball` with `fire_explosion` impacts; Blazing Orb's charge is a `fireball` (the icicle path is untouched); Sunfall's falling `sun_orb` and `fire_explosion` + `heat_vent_ring` landing; double jump `flame_jump`. Any fire `ElementalHazard` (it ignites grass) draws `flame_patch` instead of particles.
- Owner asked for fireball, sun orb and inferno vortex to be less cartoonish: no outlines, soft edges, organic puffs/flares, a hazy funnel with rising ribbons.
- `tools/build_flipbook_preview.py` builds previews composited in linear light (matches the game).
- Not yet drawn for Fire: the heat aura on the fighter (hand flames, embers, smoke), the Burn status flames, spreading grass fire.
- **Drawn effects layered on fighters** (owner: "on top of the particles, apply some of these effects… make it look good"): the particles stay and drawn loops ride on top. Fire's `HeatAura`: a `fireball` on each fist (bone attachments, grows with Heat), a `flame_patch` ring at the feet above 65% Heat, a `fire_jab` with each shoulder flare. `StatusEffects`: Burn adds `flame_patch` on the burning body; Static adds `overcharge_sparks`, scaled by stacks. Checked by `lightning_test` ("a burning, charged fighter wears the drawn flames and sparks"); the hot Fire fighter by `scenes/tests/fighter_fx_visual_test.tscn` (`references/previews/fighter_fx_ingame.png`). Water drips, Air levitation and Shadow effects get theirs with each element's pass.
- **Fire v2/v3 (owner-approved, in game):** every fire `tongue()` has no outline and soft edges; `flame_patch` is a real little fire (nine overlapping flames swaying in a breeze, licks breaking off, sparks, ember bed); `fireball` is a dense churning ball with a hot heart and small licks all round; `sun_orb` has a white-hot heart shading to an orange limb, ~40 soft corona rays, plasma loops and specks; the vortex's base is `small_fire()`. New `ember_streaks()` particles (slivers stretched along their flight). Previews now show full 256 px frames (`build_flipbook_preview.py`, `--bright` for the arena floor; effects marked `sky` keep a sky background).

## Shared element tiers (D40)
`ElementFx`: cast flare, wind-up glow, impact (`Vfx.element_burst`), ground marks (`tools/generate_world_marks.py` → `assets/vfx/marks/<element>_mark.png`, white + alpha, tinted by `MARK_COLORS`) and the ultimate moment. Bespoke flipbooks above sit on top of these.

## Water (D41)
`tools/generate_water_effects_photocraft.py` (`assets/vfx/water/abilities/`): water is fine spray streaks (`spray()`), soft mist (`mist()`), teardrop droplets of many sizes (`drop()`, `ballistic()`), uneven soft foam (`soft_foam()`) and translucent sheets; ice is hard faceted shards and glints in the `TINT_SETS[&"ice"]` palette (`FlipbookFx` entry field 7). Wired: whip autos `splash_hit` / `tidal_crash` hit flipbooks and `whip_spray` off the tip every 0.09 s (the whip tube itself is unchanged, owner likes it); Riptide Lash `splash_hit`; Geyser `geyser_bubbles` on the warning decal, `geyser_column` + `tidal_crash` crown; Tidal Mend `heal_swirl` over its particles + `tidal_crash` at the feet; Tidal Surf `surf_wake` under the surfer, `splash_hit` start, `tidal_crash` end; Tidal Wave `wave_crest` replaces the foam capsule; Frostbind / Ice Snipe projectile is the ice spear `frost_bolt`, a BEAM turned to its velocity every frame (`ElementalProjectile`), impact `ice_burst`; Ice Snipe charge `icicle_frost` around the icicle; Freeze `frost_crust` on the ice block + `ice_burst`; Shatter `ice_burst`; Wet `wet_drips` over the drip particles; double jump `water_jump`. Checks: `water_melee_combo_test`, `elemental_abilities_test`, `ultimate_test`, `new_moves_test`. In-engine: `references/previews/water_effects_ingame.png`.
