# Asset Inventory (`assets/`)

| Folder | Contents | Made by / source |
|---|---|---|
| `animations/` (~142 MB) | Universal Animation Library 1 & 2 (Standard), `bending/`, `Wall_Parkour/` | UAL: Quaternius (licences inside); `bending/`: `tools/blender/build_bending_anims.py` |
| `characters/` (~130 MB) | `Universal Base Characters[Standard]` (CC0, Quaternius; skeleton source), `heroes/` 10 GLBs (+ `heroes/prototypes/{fire,water,earth,lightning}_fighter_proto.glb`, the player's models since D14–D16) | heroes: `tools/blender/build_heroes.py`; remade fighters: `tools/blender/source/<element>_fighter.blend` → `export_fighter_proto.py` ([[Hero Models]]) |
| `environments/autumn_set.glb` | autumn set from the concept sheet: 4 trees (Broadleaf_Red, Broadleaf_Red_Small, Pine_Dark, Tall_Golden), crates, barrel, cart, lantern post, broken pillar | `tools/blender/build_props.py` |
| `environments/castle_kit.glb` + extracted `castle_kit_*.png` | gothic castle kit (60 pieces incl. 10 ruin pieces `Ruin_*`, `Lake_Bridge`, textured rocks, `Reeds`, `Giant_Statue`; textures incl. mossy stone and cobble: towers, walls, hall walls/gable/roof, archway, spire, bridge, stairs, balcony, platform, railing, statue, banners, throne, interior props, decor) with painted tileable textures | `tools/blender/build_castle_kit.py` (textures: `tools/blender/painted_textures.py`) |
| `environments/grand_dojo/dojo_greybox.glb` | **Unused since D79.** Old Grand Dojo blockout: 117 `GB_*` blocks, marker empties (`SPAWN_*`, `HAZARD_*`, `INTERACT_*`, `VIEW_*`) | `tools/blender/grand_dojo/greybox.py` |
| `environments/grand_dojo/dojo_art.glb` | **Unused since D79.** Old Grand Dojo visible map: merged `ART_*` meshes (kit + props on the greybox layout, ~264k tris) and breakable rack art; no embedded images (textures attached by material name) | `tools/blender/grand_dojo/assemble_dojo.py` |
| `environments/grand_dojo_v2/`, `materials/textures/grand_dojo_v2/` | Grand Dojo (map 4, D79): `dojo_greybox.glb` (collision, markers), `dojo_art.glb` (building, props), `dojo_garden.glb` (maples, rocks, mountain, plant spots), painted `dojo_*.png` | `tools/blender/grand_dojo_v2/` (`layout.py`, `build.py`, `garden.py`, `textures.py`) |
| `ui/fonts/` | HUD (D77): Protest Revolution (headlines), Yusei Magic (small text), Yuji Boku (element characters); menus: Cinzel. All SIL OFL, licences beside them | Google Fonts |
| `ui/maps/map_4.png` | Grand Dojo map card (new hall, 2026-12-22) | in-game capture |
| `ui/maps/map_0.png` | Verdant Valley map card (new valley, 2026-12-22) | in-game capture |
| `ui/icons/earth/earth_stone_command.png` | Stone Command icon (`tools/generate_ability_icons.py`) | generated |
| `animations/bending/bending_moves.glb` | + double-jump clips `dj_water/earth/air/lightning/shadow` (2026-12-10) | `tools/blender/build_bending_anims.py` |
| `environments/terrain/` | `grass.png`, `dirt.png`, `rock.png` (1024², tileable) for the terrain/mountain shader | `tools/blender/build_valley_textures.py` |
| `audio/` | placeholder sounds | `tools/generate_placeholder_sfx.py` |
| `ui/icons/<element>/` | 51 ability icons, 256 px (Steel's seven added 2026-12-22, uncommitted) | `tools/generate_ability_icons.py` |
| `materials/textures/grand_dojo/` | **Unused since D79.** Old Grand Dojo painted tileables: `dojo_lacquer_wood`, `dojo_timber` (512²), `dojo_floor_planks`, `dojo_stone`, `dojo_roof_tile` (1024²), `dojo_paper`, `dojo_glow` (512²), unique-UV banners `dojo_banner_<element>` (512×1024, six elements); used by the dojo art (DojoBuilder attaches them by material name) | `tools/blender/grand_dojo/textures.py` |
| `materials/textures/stone_arena/` | Stone Arena painted tileables: `stone_floor`, `stone_sandstone`, `stone_slate`, `stone_seat`, `stone_mesa` (1024²), `stone_jade`, `stone_bronze` (512²) | `tools/blender/stone_arena/textures.py` |
| `environments/stone_arena/` | `stone_greybox.glb` (collision + markers, hidden), `stone_art.glb` (visible kit + props, ~12.5k tris) | `tools/blender/stone_arena/greybox.py`, `build_stone_art.py --export` |
| `environments/skies/` | Map skies, 2048×1024 panoramas — **third-party, CC0**: Screaming Brain Studios, *Cloudy Skyboxes* ([OpenGameArt](https://opengameart.org/node/177127)), credit not required (D35). `sky_valley` = Panorama_Sky_17 (purple dusk), `sky_stone` = 07 (lavender dusk; legacy and new Stone Arena), `sky_caldera` = 22 (smoky red dusk), `sky_harbor` = 25 (cold overcast), `sky_dojo` = 02 (golden afternoon) | downloaded 2026-12-11; the other 20 skies of the pack are not in the project |

Shaders: `shaders/`. Effect sheets: `assets/vfx/paint/` → [[Painted VFX]]. Old hit flipbooks (unused since D76): `assets/vfx/<element>/` (lightning drawn in PhotoCraft, D37) → [[VFX Flipbooks]].
