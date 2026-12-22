# Cinder Caldera (rework)

_Status 2026-12-22: layout, greybox and look approved by the owner; hazards and element interactions built and tested offline and online (stage 4), waiting for approval. The old Caldera is still map 2. Process as [[Verdant Valley]]; look → [[Environment Art Direction]]._

## Why
Second of the five map reworks (owner: triple A, stage hazards, unique interactions, proper animation and collision). Today's map is code-built blocks and cylinders; its lava river runs straight between the duel spawns, so everyone funnels onto two narrow bridges, and nothing on it ever changes.

## Goals, non-goals
- A living volcano: the lava rises, spills, cools into ground you can walk on, and melts again.
- The middle is open to fight in; lava is a threat at your sides, not a wall between you.
- Hazards are telegraphed, hurt but never decide a round alone (`ValleyHazard.MAX_SHARE`), and match online.
- **Gone:** the river across the middle, the four stepping stones, cylinder columns, fire shrines.
- Not in scope: downloaded assets, balance changes to fighters.

## Approaches considered
1. **Two lava channels at the sides** (chosen): open middle, raised terraces beyond the lava, half-turn symmetry so both sides are equal.
2. Keep the river across the middle and redo only hazards and art: still two choke points, and the AI keeps clipping the lava at the crossings ([[Known Bugs]]).
3. A lava lake in the middle with a ring to fight on: striking, but close-range fighters would have nowhere to meet.

## Layout (metres: x east, z south; the north-east half is the south-west half turned 180°)
| Element | Metrics | Purpose |
|---|---|---|
| Crater | 14-sided, radius 38-39.5, cliffs of six-sided basalt columns 18-22 m | Wall-run faces, natural boundary |
| Middle floor | 25 m wide, open north to south | Main fight; four waist-high rocks for cover |
| Lava channels | 5 m wide: lavafall at (-21, -29), course (-17, -20) (-15, -8) (-15, 4) (-17, 12), pool at (-19, 16) | Risk at the sides; knock someone in |
| Terraces | +3.5 m, west and east | High ground |
| Ways up | Ramp (20°), stone arch over the lava (22°, 3.1 m between its rails), a steam vent's blast | Three routes, no camping |
| Basalt columns | (-10.5, -13), (-10.5, 3) | Can be knocked over |
| Steam vents | (-8, 9), (-10, -20) | Launch pads |
| Ember Spire | hollow chimney on the north rim, glowing inside | Landmark, and the warning for eruptions |
| Spawns | Duel 0, ±17 (as today, 14 m from lava); 8 free-for-all ≥ 16 m apart: (0, 17) (-26, -12) (-26, 4) (-14, 27); teams (0, 22) (±6, 24) | |

## Hazards and interactions (numbers are first guesses)
| Piece | Warning | Effect |
|---|---|---|
| Eruption, about once a minute | Spire roars and glows, ground shakes, cracks light up along the banks, 3 s | Lava rises 6 s and spills 3 m over the banks. Then it cools: 10 s of dark crust you can cross anywhere, which cracks and glows 2 s before it melts |
| Lava bombs, only during an eruption | Glowing ring on the ground, 1.5 s | Six land around the map; damage and a knockdown. Each leaves a hot rock that is cover for 12 s |
| Falling column | Rocks 0.6 s | Any hit topples it away from the attacker. Crushes what it lands on; across lava it is a bridge until it burns through (12 s). A new one rises later |
| Steam vent | Hiss and wisps, 1 s | Throws whoever stands on it up to terrace height. No damage: a tool |
| Lava | always there | As today: damage tick, burn, hop out; Fire takes half |

| Element | Extra |
|---|---|
| Fire | Lights a vent: a column of flame for 3 s |
| Water | Cools a stretch of lava into crust; sets a vent off at once |
| Earth | A quake topples nearby columns |
| Air | A gust bends a burning vent's flame, so it reaches further |
| Lightning | A strike on the bronze ore seams makes them spark for 3 s |

Shadow and Steel have no special one; everyone can topple columns, ride vents and knock rivals into lava.

## Look
| Role | Colour | Notes |
|---|---|---|
| Floor | Mid warm-grey ash `#6B6470` | Calm, light enough that Shadow reads on it |
| Rock | Blue-violet basalt `#3A3646` | Cool, so fire effects stand out |
| Lava | Deep red-orange `#D8401A`, yellow only in the falls | Darker and redder than Fire's own effects |
| Crust | Near-black with glowing seams | Reads as "safe for now" |
| Accents | Obsidian glass, bronze ore seams | |

Dusk sky with a smoke plume; lava light from below that swells with an eruption; lightning in the plume. Life: basking salamanders that scuttle off, circling vultures, ember moths, ash drift, heat haze, bursting lava bubbles.

## Must keep working
Map index 2 and `OnlineDuel.SPAWNS[2]` (0, ±17); Fire's select stage (`showcase_stage.gd`, (0, 6)) with no eruptions there; `LavaZone` for the AI (`crosses`), `caldera_test`, `modes_test`, `vfx_kit_test`. GPU cost no higher than the valley's (about 11 ms at 2558x1438).

## Greybox (stage 2)
- `tools/blender/cinder_caldera/greybox.py` → `assets/environments/cinder_caldera/caldera_greybox.glb`: one half is described and built twice, turned 180°. `CinderCalderaBuilder` loads it (`cinder_environment.tscn`, `duel_cinder.tscn`).
- `LavaChannel` (a `LavaZone` along a curve) always throws you toward the middle floor, since the other side is a terrace wall; under the arch it first pushes you out sideways, or the hop hits the arch's underside and you stay in.
- `cinder_test`, four parts that run alone with `-- --part=ground|lava|paths|ai`: footing, spacing, boundary, falling in at 9 places per channel, both ways up on both sides, AI chases up and down terraces without touching lava.
- Open: under the arch it takes up to about 2.5 s to get out, elsewhere about a second. Tune with the hazards.

## Art (stage 3)
- `tools/blender/cinder_caldera/textures.py` paints paving, ash and rock (`assets/materials/textures/cinder_caldera/`; the paving's alpha marks the joints that glow). `art.py` builds `caldera_art.glb` from the greybox module, so art and collision line up.
- `CalderaArt` gives each `Caldera_*` material its shader (`shaders/caldera/`), adds lava light, vent steam, ash, embers and the plume card. `set_eruption(0-1)` drives all of it for the hazard stage; the rock shader's `charge` lights the ore (Lightning) and the four `ART_Column_*` are separate meshes so they can fall.
- `CinderCalderaBuilder.show_art`: `cinder_art_environment.tscn`, `duel_cinder_art.tscn`. `cinder_test -- --art` checks this version.
- **The GLB must be imported without LODs** (`meshes/generate_lods=false` in its `.import`): a flat surface simplifies at zero error, so Godot always picks the simplified one and the vertex paint inside it (flow, heat, ash) is lost. `lod_bias` does not help.
- GPU 7-10 ms at 2558x1438 (valley 9-14 ms in the same run).

## Hazards (stage 4)
| Piece | Script | Numbers |
|---|---|---|
| Eruption | `CinderEruption` | First after 30 s, then 42-56 s calm; 3 s warning, 6 s spill, 10 s crust (last 2 s glow) |
| Rising lava, crust | `LavaChannel.rise/cool/melt` | Spills 2.9 m, level -0.22; while crusted `contains` and `crosses` are false and the sheet's own mesh is solid |
| Lava bomb | `CinderBomb` | Six, 0.8 s apart; ring 1.5 s, radius 2.6 m, 14 damage + knockdown; rock is cover 12 s |
| Falling column | `CinderColumn` | Rocks 0.6 s, falls 0.9 s, 20 damage + knockdown, spares the striker; lies 12 s, a new one after 16 s once nobody stands there |
| Steam vent | `CinderVent` | Every 8 s, staggered; hiss 1 s, lifts about 5 m. Flame 3 s, 5 damage per 0.5 s, bent by Air to 6.5 m |
| Element reactions | `CinderElements` | Water's crossing 9 s, two at most, broken by a spill; quake reaches 12 m; sparking ore 3 s, 4 damage per 0.6 s |

- The host decides (when, where the bombs land, which way a column falls and where it comes to rest); every peer plays it. Nodes have fixed names, so peers address the same ones.
- A column falling across the lava rests on the terrace edge at a slope that can be walked; the host finds that angle by sampling the ground along its fall.
- `tools/blender/cinder_caldera/hazards.py` builds `caldera_hazards.glb` (risen lava, crossing plate, bomb), also imported without LODs. The risen lava uses `lava.gdshader` with `rise`, `cooled`, `melt` and its own `clock`.
- Tests: `cinder_hazards_test` (parts eruption, bombs, vents, columns, bridges, elements, ai) and `cinder_online_test`, which needs the new Caldera as map 2, so until the swap run it on a copy with `OnlineDuel.ENVIRONMENTS[2]` changed.

## Stages
1. Layout sketch → owner approval (done)
2. Greybox, tested in Godot (done, see below)
3. Look preview → owner approval (done)
4. Hazards and element interactions built (see Hazards) → waiting for owner approval
5. Life, light, sound → owner preview
6. Replace map 2, full test run, exe

Related: [[Maps]], [[Arena Architecture]].
