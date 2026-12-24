# The Grand Dojo

_Status 2026-12-10 (late): **lighting pass (stage 8) done**; art pass 2 integrated — layout v3 greybox + `dojo_art.glb` in game, `dojo_test` walks through the gate to the overlook. Earlier: **greybox in game (stages 3-4 done); architecture kit (stage 5) approved; kit, textures and props approved; **art integrated in game (stage 9)**; lighting pass (stage 8) still to do.** Layout approved with the owner decisions below._
Art direction → [[Environment Art Direction]] (Grand Dojo theme sheet). Process → `environment-art` skill._

## Rework v2 (2026-12-22, D79: this is map 4)
Owner: cleaner, laid out like a real grand dojo, more detailed assets, Verdant Valley quality. The layout was approved from a drawn plan. **Everything below this section describes the old dojo (history).**
- **Layout** (`tools/blender/grand_dojo_v2/layout.py`): flat 42 x 42 m floor, pillars every 6 m, tatami aisles, one gallery at +4.5 with two stairs, kamiza dais +1 in the north (shrine, gong, two guardians), open-timber roof with high windows, E/W training halls with 3 doors each. South: porch, gravel garden with pond and practice deck, gate, overlook. Gone: the raised floor, the second balcony tier and the +9 perch.
- **Game:** `duel_dojo_v2.tscn`, `dojo_v2_environment.tscn`, `DojoV2Builder` (hazards inherited from `DojoBuilder`), `DojoArt` (extends `VerdantArt`: materials by name, plants, lamps, light shafts, reflection probes), `shaders/dojo/`.
- **Rules:** `*_NoShadow` meshes cast no shadow, `ART_DecoSolid*` get collision, vertex colour r = tone and g b a = outline direction. The sun enters by the east windows, so the east roof slopes cast no shadow.
- **Cost:** GPU 9-11 ms at 2558 x 1438, against 10-13 for the old dojo and 11-12.5 for Verdant Valley, measured back to back.
- **Tests:** `dojo_test` (about 85 s).

## Rework v3 preview: life, light and sound (2026-12-22, NOT live; map 4 is still v2)
Same layout, greybox, collision, spawns and hazards as v2; only looks and sound differ. Pictures: `build/grand_dojo_rework/v3_final/` (`final_preview.jpg` = before/after pairs).
- **Rebuild:** `tools/blender/grand_dojo_v3/`: `textures3.py [names]`, `build3.py -- <root> [hall] [court] [props]`, `garden3.py -- <root>`. They read v2's modules and patch them in memory, so v2's own output never changes. Solid decoration (`ART_DecoSolid_*`) must stay identical to v2's; the v3 test compares them. Sounds: `tools/audio/dojo_v3_sfx.py` → `dojo_*`.
- **Game:** `duel_dojo_v3.tscn` → `DojoV3Builder` (extends `DojoV2Builder`) → `DojoV3Art` (look), `DojoV3Life` (birds, koi, bamboo spout, incense, sounds), `DojoV3Sun` (morning to late in 5 minutes, always on the high-window side). `stand_still(hour)` holds the sun. Shaders `shaders/dojo/dojo_v3_*`.
- **Hall:** gold screens with pine, moon and cranes at the kamiza (our own painting), polished worn floor, sun pools that cross it, carved guardians with bronze lacing, straw dummies, ink screens in the training halls.
- **Garden:** koi pond, raked rings, lilies, trained pines, bamboo behind the wings, tipping bamboo spout, wind bells, fallen leaves; a crowned autumn forest and seven misty ranges.
- **Textures:** v3 has its own copies of the v2 textures it uses, imported compressed with mipmaps. All v2 dojo (and valley) textures are imported without mipmaps, which is why v2's roof shimmers.
- **Hanging things** swing from hooks stored in UV2 (metres below the hook, phase). One tempo per hook: a tempo that varies with height shears cloth apart over time.
- **Reflection probes** must not capture anything that reads the screen or depth texture (light shafts, pond): one invalid pixel turns every polished surface black, on some launches only. v3 puts those on layer `DojoV3Art.SCREEN_READERS`, which its probes skip. v2 (`DojoArt`) has the same setup unprotected.
- **Test:** `dojo_v3_test` (`--part=central|full|life`): everything `dojo_test` checks, plus life, sun, perches and solid decoration.
- **Swap (after the owner approves):** `match_settings.gd` `MAP_SCENES` and `online_duel.gd` `ENVIRONMENTS` → v3 scenes; `dojo_v2` → `dojo_v3` in `vfx_kit_test.gd`'s glow list; register `dojo_v3_test`; new map card; then all suites, the online test and an exe rebuild. Keep v2's files: v3 uses its greybox, scripts and Blender modules.

## Purpose
The first map built for the planned **free-for-all, 2v2 and 3v3** modes (up to 6 fighters), while still working for 1v1. Our 1v1 maps are about 60 m across (Caldera floor radius 30 m; Harbour box ±46 m), so the extra size here has to come from structure (balconies, corridors, side halls), not from a bigger empty floor.

## References
**Owner concept art** (`references/concept_art/Grand Dojo/`):
- `grand_dojo_interior.webp`: hall with a central plank floor and inlaid diamond ring, two balcony tiers on both sides, red pillars, an exposed truss ceiling with a skylight, an altar stair at the north end flanked by two guardian statues, hanging lanterns, elemental banners, stone braziers. It also has views of the balcony and the side hallway.
- `grand_dojo_exterior.webp`: a multi-roofed main hall on a stone podium, front stair, a courtyard with a matching floor ring, stone lanterns, side wings with railings, mountain cliffs, waterfalls and maples. Kit sheet: wall/window modules, torii-style gate, platform, stairs, ramps, drum, brazier, training dummy, crate, barrel.

**Online research (2026-12-10).** Used for design principles only. Per [[Owner Preferences]] we model everything ourselves and use no third-party assets.
- Multiplayer flow: deathmatch maps loop, so there are no dead ends. Lower levels mean close quarters; upper levels mean long sightlines but stay open on several sides so camping is weak. Arena modes that serve melee and ranged equally stay *tight* (New World shrank its arena twice). Sources: [Deathmatch Map Design: The Architecture of Flow](https://www.gamedeveloper.com/design/deathmatch-map-design-the-architecture-of-flow), [Lyra Fissure Arena](https://jasonvento.squarespace.com/game-projects/lyra-projects), [New World: Behind the Scenes, Arenas](https://www.newworld.com/en-us/news/articles/behind-the-scenes-arenas), [Riot: Twisted Treeline iteration](https://www.gamedeveloper.com/design/twisted-timeline-iterative-level-design-in-a-competitive-online-game).
- Courtyard arenas in melee games use a fenced square inside a larger courtyard, with the fight space about half the courtyard ([For Honor wiki: The Sanctuary](https://forhonor.fandom.com/wiki/The_Sanctuary), [Temple Garden](https://forhonor.fandom.com/wiki/Temple_Garden)). That maps directly onto "dojo floor inside a hall".
- Stylised temple kits that show the modular breakdown (wall/window bays, eave pieces, bracket stacks, railing segments). Look at them for module lists, never as sources: [Fab: Stylized Japanese Temple Architecture](https://www.fab.com/listings/554a009f-972b-4874-b726-7a691f9f8fe2), [CGTrader: Modular Japanese Temple Kit](https://www.cgtrader.com/3d-models/architectural/other/modular-japanese-temple-kit), [CGTrader: Low Poly Dojo Interior Kit](https://cgtrader.com/3d-models/interior/hall/low-poly-dojo-interior-kit).

## Movement metrics (from `character_movement.gd`, 2026-12-10)
| Metric | Value | Consequence |
|---|---|---|
| Capsule | r 0.42, h 1.8 | Doors ≥ 2.6 m high, corridors ≥ 4 m wide for 2 fighters + VFX |
| Run / sprint | 6.5 / 10 m/s | A 44 m floor takes ~4.4 s to cross at sprint |
| Jump | 10.3 m/s at g 24 → **~2.2 m** | Ledges ≤ 2 m can be jumped onto |
| Air jump | 9 m/s → about **+1.7 m** more | Up to ~3.9 m with a double jump (verify in greybox) |
| Wall run | 8 m/s, 0.15 gravity | Long flat walls (≥ 8 m) along corridors are wall-run lanes |

## Layout (approved draft; exact numbers live in `tools/blender/grand_dojo/greybox.py`)
```
                 N  (altar stair + 2 guardian statues, +2 m dais)
   ┌──────────────────────────────────────────────────┐
   │ W training hall │  balcony tier 2 (+8 m)  │ E training hall │
   │ (8 m wide,      │  balcony tier 1 (+4 m)  │ (team spawn B)  │
   │  team spawn A)  │  ┌────────────────┐     │                 │
   │   ◄── doors ──► │  │ CENTRAL FLOOR  │     │ ◄── doors ──►   │
   │                 │  │ 44 × 44 m, +1 m│     │                 │
   │                 │  └────────────────┘     │                 │
   │  corner stairs ↗ balcony 1 ↗ balcony 2 (both ends, no dead ends) │
   └──────────────────────────────────────────────────┘
                 S  (main doors → exterior courtyard, stair down, lanterns)
                     mountains / waterfalls = backdrop beyond the boundary
```
- **Central floor:** 44 × 44 m raised (+1 m) plank platform with the inlaid ring; low railings with gaps every pillar bay so fighters drop off and climb back on without stairs.
- **Balcony tier 1 (+4 m):** runs around E, W and N; reached by corner stairs and by double jump from railing-height ledges. Medium sightlines onto the floor.
- **Balcony tier 2 (+8 m):** shorter, at the N end only, so the long-range perch is reachable from two stairs and open on three sides.
- **Side training halls (E/W, about 8 × 40 m):** close-quarters loops linked to the floor by 3 doorways each; training dummies and racks as cover; long walls for wall runs. Team spawns in 2v2/3v3.
- **Exterior courtyard (S):** a smaller second fighting space (about 30 × 20 m) through the main doors; stone lanterns as cover; the same pillar and roof family as inside.
- **Spawns:** 8 FFA points spread around the floor edge and both halls (no two in line of sight at < 15 m); team spawns at the E/W halls.

## Owner decisions (2026-12-10)
1. **Courtyard is playable** (south, through the main doors, down a front stair).
2. **Balcony railings have gaps**: fighters can dive off at every gap.
3. **Breakable and interactive hazards**: braziers (fire zones), breakable weapon racks, a gong on the altar. Greybox places markers (`HAZARD_*`, `BREAK_*`, `INTERACT_*`); behaviour is built with the props stage.
4. **1v1 uses the central hall only** (floor, aisles, altar, balconies). Training halls and courtyard are fenced off by the boundary in 1v1 and open in FFA/team modes.
5. Left to Claude: greybox first, tested with the current 1v1 + AI. FFA/team spawn markers (`SPAWN_FFA_*`, `SPAWN_TEAM_A/B_*`) ship in the greybox so the mode work can use them.

## Greybox (2026-12-10)
- Source: `tools/blender/grand_dojo/greybox.py` (headless; layout constants in Godot coordinates) → `assets/environments/grand_dojo/dojo_greybox.glb` (117 blocks, ~1.4k tris, 32 marker empties). Renders: `build/grand_dojo/greybox/`.
- Game: map 4 **Grand Dojo** (`duel_dojo.tscn`, `dojo_environment.tscn`, `DojoBuilder`), with trimesh collision per block, `play_area` CENTRAL (1v1, default) or FULL, and markers read from the GLB (`marker()`, `markers(prefix)`).
- As built: floor 44×44 at +1 m with a ramp per side; altar dais +1.5 with two statues and the gong; hall 64×68 m, walls 16 m; tier 1 +4.5 (E, W, N; 4 stairs + landings); tier 2 perch +9 (2 stairs); railings 6 m with 2 m gaps; E/W training halls 10×44 m, 3 doors each, dummies + 2 breakable racks each; courtyard 48×27 m at −1.5 down a front stair, 4 stone lanterns, a gate; 6 brazier hazards.
- `dojo_test` (72 checks): markers, grounding, FFA spacing (closest 25 m), 1v1 boundary at both exits, AI closes in, nav paths to every spawn/probe, and a fighter **walks** to both balconies, the perch, both halls, the courtyard and the dais. In-game screenshots: `build/grand_dojo/ingame/`.
- Not done yet: hazard/breakable/gong behaviour (props stage), FFA/team spawning (mode work), roof/ceiling (with the architecture), lighting pass (the plain floor is over-bright under the sun).

## Architecture kit (stage 5, 2026-12-10, owner: "looking good")
- Source: `tools/blender/grand_dojo/build_dojo_kit.py` (headless, and live through BlendRelay into the `DOJO_Kit*` collections only). 25 pieces, ~4.9k tris total, validation clean (budgets, manifold, UVMap, `Dojo_*` material names, scale 1).
- Pieces: pillars (8-sided red lacquer on stepped stone plinth, gold neck band, bracket capital) at 16 m hall / 8 m gate / 4.6 m storey; tie beams 4/8 m (red) and an 8 m dark timber beam with beam-end noses; a 3-tier bracket stack; wall bays (paper, lit kumiko window, 4 × 3.5 m door); railings 6/4/2 m (1 m tall, capped posts) matching the greybox 6 m runs with 2 m gaps; stairs over each greybox ramp footprint (floor, balcony, dais, courtyard); balcony slab and landing; roof family (eave in 4 bends with tile ridges and rafter tails, upturned hip corner, slope, ridge, 8 m hip cap, finial).
- Materials (ToonStyle swap names): `Dojo_LacquerWood`, `Dojo_Timber`, `Dojo_FloorPlanks`, `Dojo_Stone`, `Dojo_RoofTile`, `Dojo_Paper`, `Dojo_Glow` (emissive window paper), `Dojo_Gold` (flat trim).
- Previews: `build/grand_dojo/kit/` (4 kit rows, interior balcony bay vignette, pavilion vignette + eave close-up).
- Not yet: integration (map 4 still loads `dojo_greybox.glb`; gameplay collision stays the greybox blocks when the kit goes in), textures, props, lighting. Door bay is 4.6 m wide (frame outside the greybox's 4 m opening), so it overlaps neighbouring 4 m bays by 0.3 m each side; the hall shell assembly will need a layout pass.

## Textures (stage 6, 2026-12-10, owner approved)
- Source: `tools/blender/grand_dojo/textures.py` (reuses `painted_textures.py`: planks, blocks; new `paper` and `roof_tiles` generators) → 7 PNGs in `assets/materials/textures/grand_dojo/`; 3×3 seam sheets in `build/grand_dojo/textures/` (no visible seams).
- The kit loads each PNG into its material (Base Color; Glow also Emission). UVs: metric box projection divided by each texture's tile size (2 m lacquer/timber/paper, 4 m floor/stone/roof = 256 px/m); wood grain follows each face's long axis; roof rows run down the slope.
- Previews: `build/grand_dojo/kit_textured/` (Workbench texture renders + a live BlendRelay Eevee capture). The Godot/ToonStyle look is checked at integration.

## Props (stage 7, 2026-12-10, owner: integrate)
- Source: `tools/blender/grand_dojo/build_dojo_props.py` (imports the kit script's builder; headless or live via BlendRelay into `DOJO_Props` + `DOJO_Props_VigAltar`). 19 props, ~4.2k tris, validation clean.
- Props: guardian statue (original armoured guardian, hands on a planted sword, ~7 m with plinth, fits the greybox statue blocks), gong (lacquer frame, bronze face; `INTERACT_Gong_01`), altar, brazier (stone pedestal, iron bowl, emissive `Dojo_Coals`; `HAZARD_Brazier_##`, 1.2 m tall like the greybox), hanging / standing / stone lanterns (`Dojo_Glow` paper), six element banners (Fire, Water, Earth, Air, Lightning, Shadow; our own angular emblems, unique-UV textures `dojo_banner_<element>.png` from `textures.py`), training dummy, weapon rack + broken rack (for `GB_Break_Rack_##`), taiko drum, crate, barrel.
- New materials: `Dojo_Iron` (flat), `Dojo_Coals` (emissive), `Dojo_Banner_<Element>`.
- Previews: `build/grand_dojo/props/` (3 prop rows, altar-end vignette at greybox positions, live Eevee capture).
- Placement of the props across the whole map comes with integration.

## Hazard behaviour (2026-12-10, D28, live on the greybox)
- **Braziers** (`DojoBrazier`, one per `HAZARD_Brazier_##`): lit fire bowls (particles + light). Touching or standing on one: 4 damage per 0.4 s tick, a 1 s burn and a hop away (fire benders take half). The AI treats them like lava (`crosses`) and paths around.
- **Racks** (`DojoBreakable` on each `GB_Break_Rack_##`): 40 health; attacks break them, the mesh and its collision go. Online the host decides the break and tells every peer. Rounds reload the arena, so racks come back each round.
- **Gong** (`DojoGong` at `INTERACT_Gong_01`): any attack rings it: everyone else within 9 m takes 6 damage and is thrown back (knockback 11, up 5, stun 0.45 s); then it rests 10 s. Collider is an invisible 3.4 × 3.7 × 0.5 m box until the gong prop is integrated.
- Tests: `dojo_test` checks the burn and push, rack break (no ultimate charge), gong shockwave, the striker being spared and the cooldown.

## Integration (stage 9, 2026-12-10)
- `tools/blender/grand_dojo/assemble_dojo.py` places the kit and props on the greybox layout (it imports `greybox.py`'s constants) and exports `assets/environments/grand_dojo/dojo_art.glb`: merged `ART_Floors/Walls/Balconies/Railings/Pillars/Props/Courtyard/Roof` meshes (~264k tris, ~40 draw calls) plus `DOJO_Break_Rack_01..04` and their `_Broken` versions. Walls fit the door spacing with bays of any width; rows 3-4 and out-of-reach faces use a bevel-free `_far` bay. The hall gets a hipped roof (pitch 0.35) over the 4-bend eaves with bracket stacks, a skirt roof at 8.6 m on the front and back facades, and trusses under the ceiling; the training halls get tiled roofs with eaves.
- The GLB carries no images: `DojoBuilder._attach_texture` loads `assets/materials/textures/grand_dojo/dojo_<material>.png` by material name, then `ToonStyle.to_toon`. The roof casts no shadow (interior stays lit until the lighting pass).
- `DojoBuilder` keeps loading the greybox for collision, markers and navigation but hides its meshes (`show_greybox` shows them for debugging). Racks swap to their broken art when they break. Gameplay is unchanged: same colliders, markers and boundaries.
- In-game screenshots: `build/grand_dojo/ingame_art/`. Open: lighting/colour grade (reds and paper read hot, window glow blooms, interior ceiling is black), mountain/waterfall backdrop, the floor's diamond inlay, gong/wood sounds, the map card (replaced 2026-12-10 by a capture of the lit hall, `assets/ui/maps/map_4.png`).
- 2026-12-10 readability pass (owner: "hard to see things", D31): ambient 0.85 → 1.25 (warmer grey), exposure 1.05 → 1.22, SSAO 1.4 → 0.9, fog and volumetric fog density halved (to 0.0018), floor fills 0.9 → 1.7 (range 30); plus project-wide MSAA 4x. Before/after: `build/refine/dojo_before.png`, `dojo_after.png`. FFA/team spawning now live (D30, [[Match Flow]]).

## Art pass 2 (2026-12-10, owner: richer floor and decoration, bigger courtyard with an exit; awaiting preview approval)
- New reference `references/concept_art/Grand Dojo/grand_dojo_views_2.webp` (floor emblem, open trusses + skylight, pillar lanterns, pedestal braziers; courtyard pond, maples, training posts, wings, waterfall backdrop).
- **Layout v2** (`greybox.py`, rendered to scratch only, not exported to the game yet): courtyard 60×36 m (was 48×27), rear gate exit (8 m) → stone path (z 68-80) → overlook terrace (28×14 m), pond rim / training posts / tree trunks as cover, invisible `GB_Boundary` walls along the new edges, new probes `VIEW_Gate_Path`, `VIEW_Overlook`. Game still loads layout v1 until approval.
- **Textures** (`textures.py`): floorboards with butt joints, golden inlay wood, water, maple, pine, bark, grass, rock, mountain, waterfall, two ink scrolls, the grand banner emblem.
- **Props** (`build_dojo_props.py`): pillar lantern, pedestal brazier, railing lantern, hanging scrolls ×2, shrine cabinet, candles, bronze censer, training post, weapon wall display, bench, grand banner, maples ×3, pines ×2, rocks ×4, bushes ×2, grass tufts, lily pads, jagged mountains.
- **Assembly** (`assemble_dojo.py`): floor emblem (nested diamond/square bands) and dark border; 24 pillar lanterns, aisle/dais pedestal braziers, taiko drums, shrine under the north balcony, scrolls, railing lanterns, more hanging lanterns, grand banner; **stacked roofs** (owner: 'multiple stacks of roofs'): massing blocked out live via BlendRelay (`DOJO_Massing`, hidden), then built as `TIERS` in `assemble_dojo.py` — skirt roof (8.6 m), main eaves (16 m), a set-back storey with a railed veranda under eaves at ~26 m, a second storey under eaves at ~35.6 m and a steep crowning hip (ridge ~47.6 m); storeys have lit windows inward (a ring of light above the trusses) and outward; brackets at every eave. Roofs are out of reach (max reach ~13 m from the perch), so no gameplay change; courtyard practice platform with emblem, pond, maples, bushes, grass, censer, training posts, side wings, rear gate, railed path and terrace; the dojo on a rock mesa over a valley with a ring of peaks and two waterfalls. New groups `ART_Deco` (no collision), `ART_DecoSolid` (Godot to give trimesh collision), `ART_Nature`, `ART_Backdrop`. Exterior walls (owner: windows off-centre, all-window walls boring): new bay kinds `plaster` / `pwindow` (grey plaster base band, white plaster with a timber nuki band, dark timber frames) and `…hi` variants for upper storeys (white to the sill); facade patterns mirror about each run's centre; windows sit centred in their panel; red columns set into the front wall. Interiors keep paper/lattice. ~434k tris. Previews: `build/grand_dojo/art_v2/`, stacked roofs `build/grand_dojo/art_v3/`, plaster facades `build/grand_dojo/art_v4/`.
- **Pass 5 (owner feedback):** every exterior storey has the grey base and timber bands (the `…hi` white-only variant is unused); the three added facade columns per side removed; the skirt roof continues down both sides (6.5 m, symmetric front/back) up to the training-hall roofs, so east and west elevations mirror; the upper storeys' inner faces (the 'wall in the middle' seen from the floor) removed and the hall closed with a coffered ceiling at the first tier; wooden stairs are open (treads, risers, deep stringers, a carriage beam) and every stair has sloped dojo railings (`stair_rail`, in `ART_DecoSolid` so they collide). **Layout v3** (`greybox.py`): the north floor ramp is replaced by a 10 m walkway from the floor onto the dais (the dais stair now rises 1.0 → 1.5), east/west floor ramps narrowed to 4 m (z -2..2) so they sit further from the balcony stairs; the south ramp is unchanged. Renders `build/grand_dojo/art_v5/`.
- **Pass 6 (owner feedback):** courtyard trees moved clear of the walls (`COURT_TREES`) and set in raked pebble beds with a closed stone kerb and grass growing through the pebbles (new `dojo_gravel` texture), two bushes beside each tree facing the courtyard, no loose grass on the paving; the pond is an uneven round shape (`POND` = centre + radius, rock rim, lilies) moved to the back-left corner and walkable (its greybox rim blocks removed); the practice platform extends toward the entrance (`PLATFORM`) with a scaled copy of the hall's emblem, and the stone lanterns stand at its corners (`COURT_LANTERNS`); no window next to a door/opening/the entrance pillars, one calm 3×2 lattice on every window; the skirt roof is a full ring at 9.4 m (clears the training roofs); the courtyard wings start at the hall's front wall, their pillars rise to carry the eaves, a front beam ties them, and their eave rows were fixed (they were offset by one piece) with end/back eaves and corners; rocks sunk so none hovers; waterfall cliffs are solid peaks. Every placement was checked against walls, lanterns and the pond (≥ 0.6 m). Renders `build/grand_dojo/art_v6/`.
- **Integrated (2026-12-10):** `greybox.py` (v3) and `assemble_dojo.py` exported to `assets/environments/grand_dojo/` (greybox 139 blocks / 34 markers; art ~445k tris). `DojoBuilder`: `FULL_BOUNDS` now runs to z 96 (gate path + overlook), `ART_DecoSolid` gets trimesh collision (stair railings, pedestal braziers, shrine, drums, censer, rocks). `dojo_test` adds the decoration-collision check and walks courtyard → gate path → overlook → courtyard. In-game screenshots `build/grand_dojo/ingame_v2/`. Open: lighting/colour pass (walls read warm-pink, roof shadows still off), the valley plane's far edge shows as a band at the horizon, map card still the greybox shot.

Backup: greybox v1 (script, GLB, `.blend`, renders) in `tools/blender/source/grand_dojo/backup_greybox_v1/` (Godot-ignored), kept while the dojo is rebuilt with BlendRelay (D27).

## Lighting pass (stage 8, 2026-12-10, owner: "Yes, do lighting")
- The roofs now cast shadows, so the hall interior is lit by its own lights: `assemble_dojo.py` exports `LIGHT_Lantern_##` (hanging lanterns) and `LIGHT_Brazier_##` (pedestal braziers) empties, and `DojoBuilder._add_lights` puts a warm omni at each (lanterns 1.3 / 15 m, braziers 1.5 / 9 m) plus four neutral `FloorFill` omnis over the fighting floor (0.9, 26 m, at y 11) so the floor stays the brightest, calmest area.
- Environment (`dojo_environment.tscn`): neutral ambient (0.52, 0.51, 0.52) at 0.85, glow threshold 1.3, saturation 0.95, sun shadow distance 140, softer sky fill. Kit: `Dojo_Glow` emission 0.85 (windows no longer bloom). Valley floor widened to ±3000 (no horizon band).
- Screenshots `build/grand_dojo/ingame_light/` (gameplay camera, floor to altar, east balcony, aisle, courtyard, overlook, training hall). Still open: the side training halls (FULL mode only) have no lanterns and read dark; interior walls read slightly warm; map card.

## Build stages (from the `environment-art` skill)
Concept analysis ✔ → layout sign-off ✔ → greybox in Blender ✔ → scale and traversal test in Godot ✔ → architecture kit ✔ → materials ✔ → props/decor ✔ → integration ✔ → lighting ✔ → **in-game test** → screenshot review.

Related: [[Maps]], [[Arena Architecture]], [[Add an Arena]], [[Blender Workflow]].

- 2026-12-12 (D50): art simplified for performance (roof ridges as single prisms, no bevels on bracket stacks and exterior bays): 445k → 354k triangles; Dojo FFA 48 → 56 fps on the owner's laptop. Previews `build/dojo_preview/`.
