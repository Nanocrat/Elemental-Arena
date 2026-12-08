# Asset Inventory (`assets/`)

| Folder | Contents | Made by / source |
|---|---|---|
| `animations/` (~142 MB) | Universal Animation Library 1 & 2 (Standard), `bending/`, `Wall_Parkour/` | UAL: Quaternius (licences inside); `bending/`: `tools/blender/build_bending_anims.py` |
| `characters/` (~130 MB) | `Universal Base Characters[Standard]` (CC0, Quaternius; skeleton source), `heroes/` 10 GLBs (+ `heroes/prototypes/fire_fighter_proto.glb` and `water_fighter_proto.glb`, the player's Fire and Water since D14/D15) | heroes: `tools/blender/build_heroes.py`; Fire/Water fighters: `tools/blender/source/<element>_fighter.blend` → `export_<element>_proto.py` ([[Hero Models]]) |
| `environments/autumn_set.glb` | autumn set from the concept sheet: 4 trees (Broadleaf_Red, Broadleaf_Red_Small, Pine_Dark, Tall_Golden), crates, barrel, cart, lantern post, broken pillar | `tools/blender/build_props.py` |
| `environments/castle_kit.glb` + extracted `castle_kit_*.png` | gothic castle kit (60 pieces incl. 10 ruin pieces `Ruin_*`, `Lake_Bridge`, textured rocks, `Reeds`, `Giant_Statue`; textures incl. mossy stone and cobble: towers, walls, hall walls/gable/roof, archway, spire, bridge, stairs, balcony, platform, railing, statue, banners, throne, interior props, decor) with painted tileable textures | `tools/blender/build_castle_kit.py` (textures: `tools/blender/painted_textures.py`) |
| `environments/terrain/` | `grass.png`, `dirt.png`, `rock.png` (1024², tileable) for the terrain/mountain shader | `tools/blender/build_valley_textures.py` |
| `audio/` | placeholder sounds | `tools/generate_placeholder_sfx.py` |
| `ui/icons/` | 35 ability icons, 256 px (uncommitted) | `tools/generate_ability_icons.py` |
| `materials/` | empty | — |

Shaders: `shaders/`. Fire flipbook not added yet ([[VFX Flipbooks]]).
