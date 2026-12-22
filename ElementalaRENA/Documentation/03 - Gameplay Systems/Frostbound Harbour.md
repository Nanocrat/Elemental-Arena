# Frostbound Harbour (rework)

_Status 2026-12-22: layout and greybox **approved**; look preview built and tested, **waiting for the owner's look**. Not in the map list; the current Harbour is still map 3. Process as [[Verdant Valley]]; look → [[Environment Art Direction]]._

## Why
Third of the five map reworks (owner: triple A, stage hazards, unique interactions, proper animation and collision). What is wrong today (`harbor_builder.gd`):
- **Nothing happens.** The four pools only slow you down; no hazard, no timing, nothing to set off.
- **Lopsided.** The only quay (+2.4 m) is behind the north spawn; pools and ships match on neither side; one pool reaches to 2.5 m from the line between the spawns.
- **Dead ends.** Each ship has one way up, a plank 1.4 m wide.
- **Collision doesn't match what you see.** Low ice slabs, snow drifts and the ice round the hulls have none.
- **Too bright.** Near-white snow hides Air, Water and Lightning effects (contrast 1.3-1.7). Everything is boxes, prisms and cylinders.

## Goals, non-goals
- A harbour in the grip of winter: something huge swims under the ice, breaks it, and the cold closes it again.
- The middle is thick ice and never breaks, so close-range fighters always have ground to meet on.
- Hazards are telegraphed, hurt but never decide a round alone (`ValleyHazard.MAX_SHARE`), and match online.
- **Gone:** the pools, box houses, random ridges, two unrelated ships.
- Not in scope: downloaded assets, balance changes to fighters, slippery ice for everyone (only Water skates), thin ice that cracks under ordinary hits.

## Approaches considered
1. **One ship snapped in two across the middle, thin ice in the four corners** (chosen): a landmark you can fight on, an open middle, half-turn symmetry so both sides are equal.
2. Keep the quay and pools, redo art and add hazards: cheapest, but it stays lopsided and the ships stay dead ends.
3. The whole floor breaks into drifting floes: the most spectacular, but close-range fighters lose their ground, moving floors must match online, and the AI's path map is baked once.

## Layout (metres: x east, z south; one half is the other turned 180°)
Plan `build/frostbound_harbour/layout_plan.png`, drawn and checked by `tools/blender/frostbound_harbour/layout.py`, which holds every coordinate.

| Element | Metrics | Purpose |
|---|---|---|
| Basin | 76 × 70, ten-sided; ice cliffs east and west, 14-18 m | Wall-run faces, natural boundary |
| Middle | 24 m between the ship's halves, thick ice | Main fight |
| The Sundered Ship | Two halves 18 × 7 m, keel through 0,0; deck +3.5 | Landmark and high ground |
| Ways onto each half | The snapped deck dips to the ice (21°, 6.4 m wide); gangplank (24°, 2.5 m between its raised edges) | Two routes, no camping |
| Thin ice A, B | A (16.5, 13) 15 × 11; B (25, -19.7) 10 × 9; each with its opposite. 9% of the floor | Breaks and freezes again |
| Hanging anchors | (15.5, -11.6) and opposite, from the ship's cargo booms | Can be set swinging |
| Quay (north), breakwater (south) | 28 × 8, +2.5; stairs (27°) and a ramp (23°) each; the same 4 m wall behind both, under a roof too steep to stand on | High ground behind each side |
| Pressure ridges | Low 1.1 m at (7, -6), tall 2.4 m at (5, 9), and opposites | Cover, shelter from the wind |
| Spawns | Duel 0, ±17 (as today); 8 free-for-all ≥ 17 m apart: (0, 17) (33, -11) (24, 25) (32, 10), numbered in opposite pairs so 2-4 players start spread out; teams (0, 22) (±6, 24) | |

Both halves of the ship use the same collision; only the art says bow or stern. Ramps and decks get raised edges (lesson from [[Stone Arena]] and the valley), with gaps at the gangplank.

## Hazards and interactions (numbers are first guesses)
| Piece | Warning | Effect |
|---|---|---|
| **Whale breach**, first after 25 s, then about once a minute | A bowhead's shadow glides under the ice, the lighthouse beam swings to a thin sheet and stays on it, cracks spread, 3 s | It bursts up through the sheet: 14 damage and thrown clear (9 m/s up). The opposite sheet breaks with it, without a hit, so both sides lose the same ground |
| **Open water**, 18 s after a break | Frost creeps in from the edges for the last 3 s | Wading (0.6 speed); after the first second the cold takes 3 a second. Floes to hop across. Then it freezes; anyone in it ends up on top |
| **Squall**, 8 s after each breach | Foghorn, flags and lanterns swing round, 3 s | Three gusts of 1.2 s from the east or west, 4 m/s: 14 m of drift if you stand still, but walking beats it. No damage; it pushes you toward water. Behind a ridge, a hull or Earth's wall you are sheltered |
| **Hanging anchor** | Any hit: the chain groans, 0.6 s | Swings away from the striker, three passes of 1.7 s, 5.4 m each way; 14 damage and a knockdown, once per swing, spares the striker's side. Rests 12 s |

One clock runs it: breach, squall while the water is open, freeze, about 35 s of calm. The wind only ever blows across the line between the duel spawns and changes side each time, so it favours nobody.

| Element | Extra |
|---|---|
| Fire | A burning move melts a thin sheet open in 1.2 s, with a bank of steam |
| Water | Skates open water, and the cold does nothing; frost freezes a broken sheet at once |
| Earth | A quake calls the whale: the next breach comes now, at the sheet nearest the quake (at most every 20 s) |
| Air | During a squall, a gust turns the wind the way they aim |
| Lightning | Charges an anchor and its chain for 4 s: it arcs at rivals within 4 m, 4 damage per 0.6 s |

Shadow and Steel have no special one; everyone can swing anchors and push rivals into the water. Only Fire's sheet opens alone: that is the player's doing, and it freezes again like the others.

**Not a repeat:** the valley's ice is a bridge Water makes, the Caldera's crust is a way over that opens. Here the ground is safe and gets taken away.

## How it stays fair and in step
- The host runs the clock, picks the sheet and wind, resolves hits, and sends one RPC per event; every peer plays it out (as `ValleyFlood` does). Wind and throws move a fighter only on the peer that drives them.
- **AI:** `danger_zone` circles on both sheets from the warning on, and on a swinging anchor. Open sheets are `terrain_hazards` (`crosses`), and the baked path map leaves the sheets out, so its paths never need thin ice (in a straight run it still crosses solid ones). With all four open, every spawn and ramp is still joined by dry ice.
- `WaterZone` is already elliptical and fits an open sheet; `CharacterMovement.carry()` fits the wind. The bed is 1.2 m down with 27° edges, so anyone can walk out.
- `stand_still()` like the valley's: no whale, wind or swinging on Water's select stage.

## Look
| Role | Colour | Notes |
|---|---|---|
| Floor | Slate-teal ice `#4C626D` | Mid-dark and calm, faint trapped bubbles |
| Thin ice | Paler, clearer `#8FB4BE`, dark water showing through, white rim | You can always tell it from the floor |
| Snow | Shaded lavender-grey `#B4B8C6`, near white only on cliff tops and roofs | Kept off the fighting floor |
| Open water | Near-black blue `#10242E` | Reads as "not floor" |
| Ship, booms | Tarred oak `#4A3226`, iron `#3B4048`, rust-red stripe `#8A3A2A` | Warm against the ice |
| Light accents | Oil lamps and beam `#FFB65C` | The only warm light |

**Effects against ice:** today's Water, Air and Lightning colours reach contrast 3.2, 5.7 and 2.6 on the new floor (1.4, 1.3 and 1.7 on today's snow). Nothing on the map glows cyan or violet: the aurora is green and stays high, fog is grey-blue. Snowfall is fine and dim, and a squall never hides anything nearer than 25 m.

- **Landmark:** the Sundered Ship, ribs showing at the break, frozen rigging, booms with great anchors. On the north skyline a leaning stone lighthouse whose beam warns of the whale.
- **Light:** low amber sun sinking into blue dusk over a round, then the aurora; the beam passes over the ice; a squall dims it all and lamps swing.
- **Weather:** light snow, spindrift along the ice, the squall's driven snow, breath-like steam over open water.
- **Life:** seals hauled out beside the thin ice that slide in when a fight comes near; black guillemots on the rails and booms; an arctic fox on the quay; silver fish under the clear ice, which scatter just before the whale comes. The whale is a hazard and a spectacle: head and shoulders out, a breath of spray, gone.
- **Sound (our own, generated):** ice that sings and pings, deep groans before a break, whale song, foghorn, chain creak, wind, a bell buoy, lapping water.

**GPU:** no higher than the valley's (about 11 ms at 2558x1438). There is no grass to draw; the floor is one shader with painted depth (no screen refraction or reflections), the beam casts no shadows, and the whale is one model shown for seconds. Measured: see Art.

## Greybox (stage 2)
- `tools/blender/frostbound_harbour/greybox.py` → `assets/environments/frostbound_harbour/harbour_greybox.glb`: one half built twice, turned 180°; it refuses to pass with cracks, missing markers or unmatched ones. `FrostboundHarbourBuilder` loads it (`frostbound_environment.tscn`, `duel_frostbound.tscn`).
- The thin sheets are solid, flush with the floor, each over a basin 1.2 m deep. They sit outside the path map (`FrostboundHarbourBuilder._set_up_thin_ice`), so opening one later needs no new bake; `thin_ice["A_1"]` and so on give the sheets.
- Anchors hang still. Markers `ANCHOR_##` and `FLOE_*` are ready for the hazards stage.
- `frostbound_test`, four parts that run alone with `-- --part=ground|ice|paths|ai`: footing, spacing, opposites, boundary; crossing each sheet and walking out of each basin; every way up walked up and down on both sides; paths that stay off the thin ice; AI chases on the floor, onto a deck, off a deck, onto the quay and onto a sheet. `--rival=0..6` picks the AI's element.
- Greybox GPU time from the south spawn: 2.3 ms (2558x1438, RTX 2060, other programs running).
- Open: the AI runs straight at a launched or knocked-down fighter without using the path map (`AIFighterBrain._punish`), so under the quay it can press against the wall until they are up. That is in the shared AI, not this map.

## Art (stage 3)
- `tools/blender/frostbound_harbour/textures.py` paints ice, deep, cliff, snow, planks, timber, stone and iron (`assets/materials/textures/frostbound_harbour/`; the ice's alpha marks its cracks, `deep` holds bubbles, deep cracks and cloudiness as masks). `art.py` builds `harbour_art.glb` from the layout and greybox modules, so art and collision line up: about 61,000 triangles.
- `FrostboundArt` gives each `Frost_*` material its shader (`shaders/frostbound/`) from one table, and adds snow, spindrift, chimney smoke, lamps and the turning lighthouse beam. `FrostboundHarbourBuilder.show_art`: `frostbound_art_environment.tscn`, `duel_frostbound_art.tscn`. `frostbound_test -- --art` checks this version. The GLB is imported without LODs, as in [[Cinder Caldera]].
- **Ready for the hazards:** `art.piece(...)` returns `ART_ThinIce_<A|B>_<1|2>` (origin: middle of its top), `ART_Anchor_<1|2>` with its chain (origin: where it hangs from), `ART_Boom_<1|2>` (origin: at the mast) and `ART_Beam` (the lamp). `strain` (0-1) on the thin ice's shader spreads cracks from the middle. The open water in the basins is not drawn yet, only their dark beds.
- **Extra collision:** the ship's ribs, two barrels at the end of each deck, the stern's rudder, and the quays' crates and bollards (`ART_DecoSolid*`). The same on both halves except the rudder.
- **Readability:** walls and hulls turn pale with rime for the first two metres above whatever floor is in front of them, so Shadow stands out. Drawn floor `#506470` in the sun and `#445A7D` in shade: Water 3.0 and 3.4, Air 5.5 and 6.2, Lightning 2.5 and 2.8. On thin ice in the sun Lightning is weak (1.4), Water 1.7.
- **Differs from the plan above:** the sun stands at 38° instead of low (lower, the cliffs put most of the floor in shade); the warehouses and the ship's rails carry the rust red; frozen breakers stand on the sea wall; the open sea shows only from high up, icebergs barely over the wall.
- GPU at 2558x1438, map alone without fighters: 7.3-7.6 ms from the spawns, 9.4-9.9 ms from above; the valley in the same run 11.7-12.6 and 13.8-13.9 ms.

## Must keep working
Map index 3 and `OnlineDuel.SPAWNS[3]` (0, ±17); Water's select stage (`showcase_stage.gd`, (0, 11), clear by 4.4 m) and `menu_flow_test`; the environment scene's path and glow settings (`vfx_kit_test`); `modes_test`; `harbor_test`, rewritten for the new map. `ArenaMatch` reads the new spawn markers through `GreyboxArenaBuilder`.

## Stages
1. Layout sketch ✔ approved
2. Greybox, tested in Godot ✔ approved
3. Look preview ✔ built 2026-12-22, pictures `build/frostbound_harbour/look/` → **owner approval**
4. Hazards and element interactions → owner approval
5. Life, light, sound → owner preview
6. Replace map 3, full test run, exe

Related: [[Maps]], [[Arena Architecture]].
