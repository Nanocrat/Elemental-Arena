# Verdant Valley (rework)

_Status 2026-12-22: **in the game as map 0** (D75), approved step by step by the owner. Uncommitted, not hand-played._

## Why
Owner, 2026-12-22: every map should feel triple A, with stage hazards, unique interactions, proper animation and collision. The valley "needs a complete overhaul, no castle": fitting textures, dynamic lighting, bird models that look good, everything you'd expect from a valley. First of five maps; order: Valley, Caldera, Harbour, Stone Arena, Dojo.

## Goals, non-goals
- A lush green valley in golden morning light, in our painted toon look, made in Blender.
- Three telegraphed hazards that hurt but never decide a round alone, in sync online.
- **Gone:** castle, ruins, guardian statue, crates and camps, shrines, blood-red trees, sphere clouds, triangle birds.
- Not in scope: photoreal textures, downloaded assets, changes to fighters or other maps.

## Approaches considered
1. **Greybox GLB + art GLB on `GreyboxArenaBuilder`** (chosen): sculpted cliffs and authored spawns, same pipeline as the two best-looking maps.
2. Keep the Godot heightmap and swap the props: cheaper, but cliffs stay smooth heightfield slopes.
3. Remove the castle and relight: cheapest; can't reach the quality asked for.

## Layout (Godot metres: x east, z south; source of truth `tools/blender/verdant_valley/greybox.py`)
| Element | Metrics | Purpose |
|---|---|---|
| Bowl | ~72 × 76 m, 13-sided cliff line, cliffs 15-19 m | Wall-run faces, natural boundary |
| Meadow | Open, centred on 0,0; four rocks for cover | Main fighting floor |
| River | From the north pool down the west side, out by a south-west gorge; ~7 m of water, wading depth | Water skates it; others wade; flood path |
| Crossings | Stepping stones (north), fallen log (south, breakable later) | Dry ways over |
| Giant tree | East, on a rise; platform at +5 m, two root ramps | High ground with two routes |
| Cliff shelf | West, +4 m, a ramp at each end, three loose boulders | High ground; rockfall |
| Tall grass | Two patches, one near each duel spawn | Burns; birds feed there |
| Spawns | Duel 0, ±22 (same as today); 8 free-for-all ≥ 15 m apart; 3 per team | |

Two changes from the approved sketch: a second grass patch in the north and mirrored cover rocks, so neither spawn has an advantage.

## Hazards (built 2026-12-22)
| Hazard | Warning | Effect |
|---|---|---|
| Flash flood | Waterfall roars, river darkens, ~2.5 s | Surge sweeps anyone in the river downstream; small damage |
| Rockfall | Boulder rocks and dust falls | A struck boulder rolls off the shelf; damage and knockdown below |
| Wildfire | Flames | Today's `GrassFire`, with grass that visibly burns away |

The host decides timing and hits (as `DojoGong` does) and sends one RPC; every peer then plays the same flood, boulder or log itself. The AI gets out of the way through `danger_zone` nodes (`ValleyHazard`), and the flood is also a `terrain_hazards` member so the AI won't wade across.

| Piece | Script | Numbers |
|---|---|---|
| Flash flood | `ValleyFlood` | First after 28 s, then 38-52 s of calm; 2.6 s warning; 15 m/s; 10 damage once; Water rides it unhurt; feet above +0.6 m (the log) stay dry |
| Log | `ValleyLog` | 90 health; halves drift off; the next flood washes in a new one, solid once nobody stands there |
| Boulders (3) | `ValleyBoulder` | Any hit: rocks 0.75 s, rolls up to 25 m at the striker's nearest enemy below; 16 damage and a knockdown, spares the striker's side; a new one drops after 20 s |
| Grass fire | `GrassFire` + `VerdantArt` | Damage as before; the burn map (one texel per 1.6 m cell) shrivels grass and chars soil |
| Ice, charge, wind, quake | `ValleyElements` | Ice 9 s, flood breaks it; charged water 3 s, 4 damage per 0.6 s, 8 m; lists of the abilities that count are at the top of the script |

- **Damage cap:** flood, boulder and charged water take at most half of what a fighter has left (`ValleyHazard.MAX_SHARE`). Grass fire is not capped: it is a fighter's attack.
- Glass elements (Shadow, Lightning) take their usual 1.4x from hazards too.
- `GrassFire` spread is now seeded per round and cell, so both online peers burn the same patches (it used to differ per screen, on the old valley too).
Elements as designed: Water skates and freezes a crossing; Lightning electrifies the water; Air fans fire and scatters petals; Earth triggers the rockfall; the log breaks and washes back in.

## Life and light (art stage)
Modelled, rigged birds that perch, feed and scatter when a fight comes near; circling hawks; deer on the far slopes; fish; butterflies. Sun that moves slowly over a round, cloud shadows, light shafts. Grass that bends around fighters.

## Must keep working
Map index 0 and `OnlineDuel.SPAWNS[0]` (0, ±22); main menu backdrop and the Air, Lightning and Shadow select stages (`showcase_stage.gd`). The menu calls `stand_still(hour)`: no floods, sun held, because the stages set their own light. The valley can leave the tree and come back (its sound loops restart).

## Life, light and sound (built 2026-12-22)
Cosmetic only, so nothing is synced: each online player has their own birds and sun position.

| Piece | Script | Behaviour |
|---|---|---|
| 9 perching birds | `ValleyWildlife`, `ValleyPercher` | Stand on rocks, the oak's platform and the shelf, or feed at the edge of the tall grass. A fighter within 5.5 m, or a cast, rolling boulder or flood within 11 m, puts them up; they circle 7-13 s and land where no fighter is within 12 m |
| 7 swifts | `ValleyBird` | Circle overhead as before |
| 14 carp | `ValleyFish`, `fish.gdshader` | Hold against the current, dart from waders, hide from the flood, leap every 6-14 s |
| 60 butterflies | `butterfly.gdshader` | Flown by the shader round flowers; flit up from fighters, vanish where grass burnt |
| Sun | `ValleySun` | Morning, midday, late and back; 5 minutes each way, 40-56 degrees high |
| Light shafts | `VerdantArt._build_shafts`, `shaft.gdshader` | Cards along the sun's direction, under the trees and at the fall; go out under the drifting clouds |
| Sound | `ValleyWildlife._place_sounds` | River from its nearest point, waterfall, leaves; river and fall swell in a flood; grass fires crackle |

Perches are found by ray casts when the map starts, never on a boulder (it can roll away).

## Stages
1. Layout approved ✔
2. Greybox ✔ (`duel_verdant.tscn`, not in the map list)
3. Look preview ✔ built 2026-12-22, whole valley: `duel_verdant_art.tscn` → **approved**
4. Hazards (flood, rockfall, wildfire) and element interactions ✔ built 2026-12-22, preview `build/verdant_valley/verdant_hazards_preview.png`
5. More life (perching and scattering birds, butterflies, fish), moving sun, light shafts, sound ✔ built 2026-12-22, preview `build/verdant_valley/verdant_life_preview.png` → **owner preview**
6. Replace map 0, restage the menu, full test run — **done 2026-12-22**

## How the art is built
- `tools/blender/verdant_valley/`: `textures.py` (system Python: painted PNGs plus `verdant_noise.png`, the data map for wind, clouds and water), `kit.py` (helpers), `art.py` (`verdant_art.glb`), `plants.py` (`verdant_plants.glb`), `bird.py` (`valley_bird.glb`, clips Flap and Glide), `hazards.py` (`verdant_hazards.glb`: log halves and ice; run it after `art.py`, it cuts the finished log), `life.py` (`verdant_life.glb`: butterfly and carp). `bird.py` also writes `valley_bird_perched.glb` (clips Perch and Peck). All import the layout from `greybox.py`, so art and collision line up.
- `VerdantArt` gives each `Verdant_*` material a shader from `shaders/valley/` and scatters plants by the ground's vertex colours (r meadow, g path, b pebbles, a shade). `VerdantValleyBuilder.show_art` switches between the look and the plain blocks.
- Collision is still the hidden greybox; only the oak (`ART_DecoSolid_Oak`) adds its own. Its raised root edges must stop short of the platform, or fighters get stuck there.
- The valley shaders repeat the toon light in `valley_light.gdshaderinc` and add cloud shadows; fighters don't receive those cloud shadows.
- glTF flips v: in Godot the river's `UV.y` is 1 minus the metres from the pool.
- The flood adds no measurable GPU time (10.6 ms with and without, alternating in one run); about 30 burning cells: 11.5-12.6 ms.
- Wildlife and shafts add no measurable GPU time (10-11 ms with and without, alternating in one run) and about 0.6 ms of script time a frame. The moving sun makes 0.1% of the picture flicker.
- GPU time at 2558x1438, RTX 2060, no fighters or effects: 9.0-11.4 ms median, against 5.7-8.3 for the current valley in the same run.

## Greybox findings (2026-12-22)
- `verdant_test` passes (78 checks; halves run alone with `-- --part=ground` / `-- --part=paths`).
- Ramps need raised edges: without them a fighter caught on the low side of the shelf ramp (same lesson as [[Stone Arena]]). The roots and shelf paths keep a 1 m edge in the art.
- Cliffs are flat faces, not part of the terrain grid, so they stay clean to wall-run.
- GPU time on the RTX 2060 (window asked for 1920x1080; later runs showed it really opens at 2558x1438), spawn view, other programs running: current valley 6.4 ms; greybox 2.2-2.7; with ~75,000 bending grass blades 2.9; plus a moving sun 3.6. The art still has to fit in what is left.

Related: [[Maps]], [[Arena Architecture]].
