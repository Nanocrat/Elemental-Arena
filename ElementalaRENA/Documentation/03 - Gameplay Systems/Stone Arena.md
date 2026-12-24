# Stone Arena (second rework: "the hollow colosseum")

_Status 2026-12-23: **in the game as map 1** since 2026-12-22 (all stages done, owner approved). Not hand-played, sounds not heard. The 2026-12-11 arena below is out of the map list; its files stay because many suites load `duel_arena.tscn`. Process as [[Verdant Valley]]; look → [[Environment Art Direction]]._

## Why
Owner, 2026-12-22: "rework stone arena and bring it to the same level as the new verdant valley". What holds today's arena back (`build/stone_arena/ingame_art/`): one brick pattern on every wall, seating that reads as stripes, blocky statues half hidden behind it, a bare floor, and nothing that moves or changes during a round. The friends' playtest (D59) also asked to "cover some maps from up top"; Stone Arena was picked for that and it was never done.

## Goals, non-goals
- An arena inside a hollowed mesa: a roof overhead, daylight through one broken opening, giants holding it up.
- The fight changes during a round. Hazards are telegraphed, hurt but never decide a round alone (`ValleyHazard.MAX_SHARE`), and match online.
- **Gone:** brick on every wall, stripe seating, the two blocky statues, the obelisks, the open sky.
- Not in scope: downloaded assets, balance changes to fighters, other maps.

## Approaches considered
1. **Keep the proven layout, rebuild everything you see, add a roof, a moving floor and falling braziers** (recommended): spawns, terrace, stairs and ramps are tested and already owner-approved.
2. New layout from scratch: more novelty, but it throws away the part that works and re-opens training, the online test and Earth's select stage.
3. New art only: cheapest, but the map would still never change, which is half of what makes the valley better.

## Layout changes (metres; x east, z south). Everything not listed stays as in "Proposed layout" below
| Element | Metrics | Purpose |
|---|---|---|
| Vault | Solid rock, underside 18 m at the rim to 27 m at the skylight | Closes the map from above; clears the 14 m flight cap even from the terrace (16.5 m) |
| Skylight | Broken opening about 22 m across (widened from 16 m so the beam lights the middle of the floor) over the centre, invisible lid | Sunbeam and landmark |
| Four giants | 20 m tall, on the diagonals behind the terrace (apothem 34.5), out of reach | Carry the roof; one per element (Fire SE, Water SW, Earth NW, Air NE); replace obelisks and statues |
| Rising platforms | Four, 4.5 × 4.5 m, +2.5 m, at (±13, ±6.25); smaller than the sketch to keep clear of the ramps and stones | Way to the terrace without a ramp |
| Rising walls | Two, 1 × 9 m, 3.5 m high, at x ±5 | Wall-run, cover, three lanes |
| Hanging braziers | Four, 7 m up, at (0, ±13.5) and (±16.5, 0) | Knock-down hazard |
| Fixed ground | Centre circle (4 m, King of the Hill) and every spawn never move | |

## Hazards and interactions (numbers are first guesses)
| Piece | Warning | Effect |
|---|---|---|
| Moving floor, first after 30 s, then about every 45 s | Gong, giants' eyes light, seams of the next blocks glow, 3 s | Changes between **Steps** (platforms up), **Lanes** (walls up) and **Open pit** (everything down, stones and low walls too). A rising block lifts whoever stands on it; no damage: a tool |
| Hanging brazier | Any hit: it swings and the chain creaks, 0.75 s | Falls: damage and knockdown below, then burns a 2.5 m patch for 5 s. A new one is lowered after 20 s |
| Standing stones | as today | Break and regrow |

| Element | Extra |
|---|---|
| Earth | A quake raises the nearest sunken platform or wall for 8 s (not the standing stones) |
| Fire | A brazier it knocks down burns 8 s instead of 5; any Fire ability beside a doused wreck lights it again |
| Water | A brazier it knocks down leaves no fire; any Water ability beside burning coals puts them out |
| Air | A gust within 11 m knocks the nearest brazier ahead loose; it lands 3.6 m further along the wind |
| Lightning | A strike on a brazier runs down the bronze and jolts whoever is under it |

Shadow and Steel have no special one; everyone can drop braziers and ride blocks. From the floor not every move reaches a bowl (7 m up): Fire, Earth, Air and Lightning do it with left clicks, Water with Frostbind, Shadow with Dusk Blades. No Steel move touched one in tests, so a Sword Throw aimed at the bowl counts as a hit (`ColosseumElements`).

## Look
| Role | Colour | Notes |
|---|---|---|
| Floor | Cool worn limestone `#8C8A82` to `#A09C92`, large slabs with carved ring and block seams | Calm; seams double as the warning |
| Built stone | Big carved sandstone blocks with relief bands; brick only as repairs | Fewer, larger shapes |
| Living rock | Red-brown banded mesa, the vault and behind the seats | Building grows out of the rock |
| Accent | Jade seams and eyes, bronze chains and braziers, worn banners | |
| Green | Roots, hanging vines, moss and ferns under the skylight only | Shows where the light falls |

Light: cool dim cave, one warm sunbeam that crosses the floor over the round (dust in it), brazier light at the edges. The floor stays the brightest area (Shadow and dark outfits must read). Life: swallows through the skylight, bats that scatter when the floor moves, lizards on warm stone, sand trickling from the vault. Sound: echoing drips, chains, grinding stone, gong.

## Must keep working
Map index 1 and `OnlineDuel.SPAWNS[1]` (0, ±9); training mode and Earth's select stage (`showcase_stage.gd`) with the floor and braziers still; `stone_test`, `modes_test`, `training_test`, the online test. Navigation: one baked mesh per floor state, so the AI routes round raised blocks. GPU cost no higher than the valley's (about 11 ms at 2558x1438); the roof also hides the backdrop, which helps.

## Stages
1. Layout sketch → **approved 2026-12-22**
2. Greybox with the moving floor, tested in Godot: **done**
3. Look preview → **approved 2026-12-22**
4. Hazards and element interactions: **built and tested, waiting for the owner's approval**
5. Life, light, sound, second look pass: **built, waiting for the owner's look and a listen**
6. Replace map 1, new map card, full test run, exe

## How it is built
- Sources, all scripted: `tools/blender/hollow_colosseum/` `greybox.py` (layout, collision, markers), `giants.py` (the four giants), `art.py` (everything visible; imports the greybox's numbers; writes `floor_plan.json`), `textures.py` (tiles and the floor map painted from that plan), `life.py` (bat, lizard). Order: art, textures, life, then `--import`. New textures need VRAM compression and mipmaps set in their `.import` (without mipmaps they shimmer).
- `ColosseumBuilder` loads the hidden greybox, bakes one navigation mesh per floor layout and swaps them when the floor settles. `stand_still()` freezes the floor, braziers and sun (training does this; Earth's select stage must call it in stage 6).
- `ColosseumFloor` runs the moves: every round starts in HALL (stones and low walls), first change after 30 s, then every 40–50 s: 3 s warning, 1.3 s move into Steps, Lanes or Pit. The host picks; peers follow one RPC.
- `ColosseumArt` dresses the art: `shaders/colosseum/` stone (triplanar grain, rock beds with broad cool shadows, moss, daylight from the opening, baked hollows in vertex alpha), floor (one 4096 map over 44 m; the sun pool gets a soft rim of its own), glow, banner, beam, motes, falling, pool, bat, lizard. It borrows the valley's light include, sky, ivy, trees and flame. The sun aims through the skylight at a spot that crosses the floor in 150 s and back.
- Light: a bright warm pool (`POOL_RADIUS` 10 m, soft rim, `floor.gdshader`) in a cooler, darker hall. The beam is one leaning column (`BEAM_RADIUS` 7.5 m; `beam.gdshader` walks each view ray through it): clear sides, brighter core, gone about 3.5 m above the floor. Dust shows only in the sun. It replaced volumetric fog and card shafts; cool depth fog is light.
- The giants stand out by value: more daylight, a pale edge light and their element's glow from the pedestal (`edge_light`, `accent` in `stone.gdshader`) against a darker vault. The vault's beds are few and broad (`calm` smooths the light over its ledges).
- The braziers (`BRAZIER_LIGHT`) warm walls, floor and roof round them. The even cave light skips the vault (`VAULT_LAYER`) and the bounce light skips the floor (`FLOOR_LAYER`), which it used to burn to cream.
- The look: four different giants (Fire, Water with a pouring jar, Earth, Air with wings), carved ribs ending in a broken ring at the opening, an arcade over the seats, the lord's box (W), a rock slide through the seats (E), banners and reliefs per element, roots, ivy, ferns, lamps, offerings, falling sand.
- Life (`ColosseumLife`, cosmetic, not synced): bats leave when the floor warns and grit falls when it moves, swallows come and go through the opening (`ColosseumSwallow`), lizards on the parapets run from fighters (`ColosseumLizard`). Sounds are made by `tools/audio/colosseum_sfx.py` (`colosseum_*`: gong, grind, chains, drips, bats, three quiet loops).
- Only pieces the beam can reach cast shadows (`CASTERS`). GPU at 2558x1438 on the RTX 2060: 8–11 ms on a fairly quiet PC against 12–14 ms for the valley; later rounds on a busy PC were mixed. The lighting pass itself costs nothing extra (old and new switched within one run). Script cost of the art and life is below what the frame-time measurement can tell apart.
- Screenshots: `tools/map_capture/` with `colosseum_shots.json`, `colosseum_life_shots.json`; `colosseum_fighter_capture.tscn --element=5` shows Shadow on the floor. `colosseum_motion_capture.tscn` films a moving camera and `colosseum_motion_check.py` scores shimmer: under half of the valley's, only flames, leaves and moving fighters show. Tests: `colosseum_test` (`--part=ground|floor|paths|braziers|elements|life`, one part per run, `--art` for the finished look), `colosseum_online_test` (two players), `colosseum_hazard_shots.json`.
- `ColosseumBrazier` (four, `Brazier_01..04`): hanging → swinging 0.75 s → falling 0.7 s → down → gone → lowered after 20 s. 14 damage and a knockdown within 2.2 m (not the striker or their team); coals 3 damage per 0.5 s (Fire fighters half) to everyone in them, the striker too, and never a killing blow. The host decides and picks the landing point; peers play the same fall from one RPC. The AI avoids the coals (`terrain_hazards`).
- `ColosseumElements` extends the shared `ArenaElements` (the host watches casts). `ColosseumFloor.raise_near` raises one block; a floor change takes it over. The AI's paths don't know about a block raised this way.

---

# First rework (2026-12-11, in the game now)

_Status 2026-12-11: layout **approved by the owner**; **greybox (stage 3) and the scale/traversal test (stage 4) done**.  Next: architecture kit (stage 5, owner preview). Process → `environment-art` skill; look → [[Environment Art Direction]]; reference pipeline → [[Grand Dojo]]._

## Why
Map 1 is still the legacy walled square (`arena_environment.tscn`): a 48 × 48 m floor, four 6 m walls, two cover boxes, two pillars and four primitive shrines, all Godot primitives with noise textures. That breaks the Blender-only rule ([[Blender Workflow]]) and the shape language, it has no verticality, and team modes on it use computed spawns (`ArenaMatch._computed_spawn`). Current State already lists "retire Stone Arena". This rework replaces it in place and keeps index 1.

## What must keep working
| User | Dependency |
|---|---|
| Online test | `MatchSettings` index 1; `OnlineDuel.SPAWNS[1]` = floor at z ±9, y 0.05 |
| Training mode (D21) | `MatchSettings.TRAINING_MAP` → this map |
| Element select | Earth's showcase stage loads `arena_environment.tscn` (`showcase_stage.gd`) |
| Modes (D30/D32) | 1v1, FFA 4, 2v2, 3v3 all allowed on every map |

## Design principles carried over from the Grand Dojo
- Built in Blender from scripts: `tools/blender/stone_arena/` (greybox, textures, kit, props, assemble) → `assets/environments/stone_arena/`. A hidden greybox handles collision and markers, and a visible art GLB sits over it.
- Shape language: angular, bevelled where light catches, base/body/cap layering, one pillar family.
- Calm floor, best-lit area; height from structure (terrace, gates), not a bigger empty floor.
- Loops, no dead ends; the upper level is open on several sides.
- Authored markers in the greybox: `SPAWN_DUEL_*`, `SPAWN_TEAM_A/B_01-03`, `SPAWN_FFA_01-08`, `HAZARD_*`.

## Theme: a quarry colosseum cut into a mesa (Earth's home stage)
| Role | Material | Colour (approx.) | Notes |
|---|---|---|---|
| Floor | Cool buff limestone flagstones | `#8C8A82` → `#A09C92` | Calm; kept **cooler than Earth's ochre VFX** so Earth attacks still pop |
| Retaining walls, steps | Warm sandstone blocks | `#9A7A58`, mortar `#4A3A2C` | Big ashlar blocks with chamfered edges; wall-run surfaces |
| Caps, lintels, monoliths | Dark slate | `#4E5552` | The "cap" layer; also the cover stones |
| Accent | Jade inlay, banners | `#3F7A5A` | Team-neutral; glyphs are our own design |
| Practicals | Bronze braziers, warm fire | `#B0703A` / flame | Warm light against a cool dusk ambient |
| Backdrop | Layered red-brown mesas, stepped seating | `#7A4A34` → haze | Out of bounds; detail falls off with distance |

Signature pieces: two N/S **gateways** (slate pylons + lintel, the team gates), two **seated guardian statues** carved into the E/W cliff (backdrop), **stepped seating** behind the terrace, four **elemental obelisks** replacing the primitive shrines.

## Proposed layout (stage 2)
```
                      N  (Team B gate, +3 m terrace, stair down)
          ┌───────────────[ GATEWAY ]───────────────┐
          │ terrace +3 m (5 m deep, parapet w/ gaps) │
          │   ╱ramp                         ramp╲    │
          │  ┌─────────────────────────────────┐    │
 seating  │  │      ▭ low wall      ▭ low wall │    │  seating
 + statue │  │                                 │    │  + statue
   (W)    │  │  ▮▮ monoliths   ·   monoliths ▮▮│    │   (E)
          │  │        FLOOR octagon 44 m, y 0  │    │
          │  │      ▭ low wall      ▭ low wall │    │
          │  └─────────────────────────────────┘    │
          │   ╲ramp                         ramp╱    │
          └───────────────[ GATEWAY ]───────────────┘
                      S  (Team A gate)
```
| Element | Metrics | Purpose |
|---|---|---|
| Floor | Octagon, 44 m across the flats, y 0 | Same scale as the other 1v1 maps (~60 m overall) |
| Terrace | Ring at **+2.5 m** (was +3.0 in the draft), 7.5 m deep, outer edge at apothem 29.5 m | Height play. A jump peaks at ~3.1 m, so 3 m only grazed the edge (`stone_test`); 2.5 m is one clean jump |
| Retaining wall | 2.5 m high, ~18 m runs per octagon face | Wall-run lanes |
| Ramps | 4 at the diagonal faces, 4 m wide | Loops floor ↔ terrace; no dead ends |
| Gate stairs | N and S, 10 m wide, terrace → floor | Team bases with a direct route in |
| Parapet | 1.0 m, gaps every 6 m | Drop off anywhere; cover from floor fire |
| Monoliths | 2 pairs at x ±10, z 0 (1.6 × 2.2 × 3.5 m), **breakable, regrow after 12 s** | Break the E-W lines of sight through the centre; Earth's home stage has stone that comes back |
| Low walls | 4 at (±7, ±12), 5 × 1.2 m | Crouch-height cover near each base; mirror-symmetric |
| Spawns | Duel z ±9 on the floor (online-compatible); teams 3 per gate on the terrace (z ±26); FFA 8 around the ring | 2v2 and 3v3 start apart and come down their own stair |

## Owner decisions (2026-12-11)
1. Layout approved.
2. **Standing stones break and regrow** (owner, 2026-12-11): 90 HP each, rise back out of the floor 12 s (game time) after breaking, once no fighter stands in their spot. They reuse `DojoBreakable` (now with `regrow_seconds`), so hits charge no ultimate and online the host decides break and regrow. The navigation mesh is baked with them standing.
3. Name: not answered; keeps **"Stone Arena"**.

## Greybox (2026-12-11)
- Source: `tools/blender/stone_arena/greybox.py` (headless; layout constants in Godot coordinates) → `assets/environments/stone_arena/stone_greybox.glb` (77 blocks, 940 tris, 25 markers). Renders `build/stone_arena/greybox/`; in-game shots `build/stone_arena/ingame_greybox/`.
- As built: floor octagon apothem 22 at y 0; terrace ring to apothem 29.5 at +2.5; back wall to y 8 and three out-of-bounds seating tiers; N/S gate stairs 10 m wide and 7 m into the floor; diagonal ramps 9 × 4 m along the wall (rising the same way on every face, so the map is symmetric under a quarter turn); parapet 1 m with 4 m pieces and 2 m gaps, open at stair and ramp heads; gateways (pylons at x ±6.5, lintel to y 10) at z ±23.5; monolith pairs at x ±10; low walls at (±7, ±12); obelisks on the diagonal terraces; E/W statue blocks at x ±44.
- **Side rails** (1 m, on the slope) along the open sides of both gate stairs and the inner side of every ramp: a stair or ramp is entered only from its foot. Added after `stone_test` caught a fighter stuck against a ramp's knee-high side (an intermittent failure, about one run in three; 4/4 runs pass with rails). Monoliths are named `GB_Break_Monolith_##`. Greybox now 85 blocks, 1036 tris.
- Markers: `SPAWN_DUEL_1/2` (z ±9, same as `OnlineDuel.SPAWNS[1]`), `SPAWN_TEAM_A_*` (south gate, z 26.5), `SPAWN_TEAM_B_*` (north gate), 8 `SPAWN_FFA_*` (closest pair 19.2 m), 9 `VIEW_*` probes.
- Godot: `GreyboxArenaBuilder` (new shared base, also used by `DojoBuilder`) loads the greybox, collision and markers and provides `spawn_position`/`ffa_spawn`/`team_spawn`; `ArenaMatch` places FFA/team fighters on any such map. `StoneArenaBuilder` adds a tall invisible octagon boundary (apothem 30) and the nav bake.
- `stone_test`: spawns grounded, markers on solid ground, boundary holds, one jump through a parapet gap reaches the terrace, a standing stone breaks (no ultimate charge), waits while a fighter stands in its spot and then regrows at full health, nav paths to every marker, a fighter walks to five terrace faces by ramps and stairs, the AI closes 18 → ~3 m, 2v2 starts at the gates.

## References (2026-12-11, owner: "look for textures online that can help")
Per [[Owner Preferences]] nothing was downloaded or reused: online material is used for principles only, and every texture is painted by our own script (`tools/blender/stone_arena/textures.py`, shared painter `painted_textures.py`, owner's style reference `references/texture_starter_pack/`).
- Stylised stone texturing: read as a specific stone through big shapes, edge highlights and pattern scale relative to the block, not noise ([80.lv: stylized textures in Substance Designer](https://80.lv/articles/stylized-textures-production-in-substance-designer), [80.lv: hand-painted texture guide (VSQUAD)](https://80.lv/articles/001agt-hand-painted-texture-guide-from-vsquad/), [80.lv: stylized stone bricks](https://80.lv/articles/tutorial-stylized-stone-bricks-in-substance/?amp=1)). Our painter already does lit bevel rims and flat facets; tile sizes were set so courses read at gameplay distance.
- Low-poly canyon/mesa backdrops: hard low-poly edges with banded colour do the work; strata come from a painted band texture, not geometry ([80.lv: creating visual interest in low-poly artworks](https://80.lv/articles/creating-visual-interest-in-low-poly-artworks), [Unity Asset Store: stylized canyon rocks](https://assetstore.unity.com/packages/slug/128814), looked at, not used). → new `strata` generator (`stone_mesa`).
- Fighting-stage readability: backdrop flair without competing with the fighters; the play area must be unmistakable ([Destructoid: what makes an exciting fighting game stage](https://www.destructoid.com/what-makes-an-exciting-fighting-game-stage-lets-dive-in/), [Zeitgeist devlog: fighting game readability](https://moldy-skull-games.itch.io/zeitgeist/devlog/577786/3-fighting-game-readability-and-you)). → calm cool floor, slate border band framing the floor, detail rising toward the walls, busy seating kept pale and far.

## Art pass 1 (stages 5-7, 2026-12-11, approved and integrated)
- Textures (`textures.py` → `assets/materials/textures/stone_arena/`): `stone_floor` (cool buff flagstones, calm), `stone_sandstone` (ashlar), `stone_slate` (faceted), `stone_seat`, `stone_jade`, `stone_bronze`, `stone_mesa` (strata). Sheets `build/stone_arena/textures/`.
- Art (`build_stone_art.py`, reuses the dojo kit's `Piece` builder): floor with slate border band; per-face retaining wall (slate plinth, sandstone courses, slate coping), terrace paving and kerb, back wall with niches, three seating tiers; corner piers; parapet runs on the greybox segments; gate stairs and ramps as steps over the hidden slopes with sloped balustrades; gateways with a jade peak emblem (our own design); four elemental obelisks with glowing crystals (Fire, Water, Earth, Air, where the legacy shrines stood in spirit); bronze braziers by each gate (`LIGHT_Brazier_##`); low walls; four chiselled standing stones as separate `ART_Monolith_##` objects (so they can rise with the breakable block); two seated guardian statues carved from mesa rock behind the E/W seating; 14 backdrop mesas and a desert floor. ~12.5k tris placed. Validation clean. Renders `build/stone_arena/art_v1/`. Exported to `assets/environments/stone_arena/stone_art.glb` (`--export`).
- Known rough spots: the statues are blocky (no face detail); the seating reads as dense stripes from the floor; no banners in the back-wall niches yet.

## Sky (2026-12-11, D35)
Owner asked for a suitable sky from online. Chosen: Screaming Brain Studios *Cloudy Skyboxes* panorama 07 (CC0, OpenGameArt), a soft lavender dusk with pink painterly clouds: cool against the warm sandstone and clear of Fire's orange. Saved as `assets/environments/skies/sky_stone.png` (all map skies live there now, see [[Maps]]); `stone_environment.tscn` uses it as a `PanoramaSkyMaterial` (energy 0.9, ambient sky contribution 0.35). All 25 candidates: `build/stone_arena/sky_candidates.png`; in-game shots `build/stone_arena/ingame_sky/`. The sky is rotated so its sun sits on the Sun light's bearing (`sky_rotation.y` 0.8727).

## Integration (stage 9-10, 2026-12-11)
- `StoneArenaBuilder` loads the hidden greybox and the art through `GreyboxArenaBuilder._load_art_scene` (shared with the dojo: ToonStyle, painted textures by material name `Stone_*` → `stone_*.png`, trimesh collision on `ART_DecoSolid*` piers, braziers and obelisks), warm omni lights at `LIGHT_Brazier_##`, coloured glows at `LIGHT_Crystal_<Element>`.
- Each breakable `GB_Break_Monolith_##` is tied to `ART_Monolith_##`: the art hides on break and rises with the block on regrow (`DojoBreakable` raises `prop` and `art` together).
- Emissives toned down (coals 0.45, crystals 0.6-0.8) and the environment's glow threshold raised 0.95 → 1.5 so braziers read as warm glows, not flares.
- Map card `assets/ui/maps/map_1.png` re-captured from the new arena.
- `stone_test` adds: art loaded, greybox hidden, decoration collision, four lit braziers, stone art hides and rises back. In-game shots `build/stone_arena/ingame_art/`, card view `build/stone_arena/map_card_full.png`.

## Build stages
Concept analysis ✔ → layout sign-off ✔ → greybox ✔ → scale/traversal test (`stone_test`) ✔ → kit + materials + props ✔ → integration ✔ → in-game test ✔ → **hand-play + refine** → materials → props → lighting → integration → in-game test → screenshot review.

Related: [[Maps]], [[Arena Architecture]], [[Grand Dojo]].
