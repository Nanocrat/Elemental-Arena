# Maps

Registered in `MatchSettings.MAP_NAMES/MAP_SCENES` and `OnlineDuel.ENVIRONMENTS/SPAWNS`. Keep indices aligned and **append** new maps (online test uses index 1).

| # | Map | Built by | Highlights | Test |
|---|---|---|---|---|
| 0 | Verdant Valley | `valley_builder.gd`, `castle_builder.gd`, `valley_dressing.gd` | lake (wade/skate), three-floor gothic castle from the Blender castle kit (hall, throne terrace +3 m, side galleries +6 m), kit ruins, gothic lake bridge, painted terrain with dirt roads, toon lake with reeds, 17 m guardian statue at the south end, waterfall, wildlife, spreading grass fire | `valley_test` |
| 1 | Stone Arena | `StoneArenaBuilder` (`arena_environment.tscn`) + `stone_art.glb` (visible, `build_stone_art.py`) over hidden `stone_greybox.glb` (`greybox.py`) | quarry colosseum: octagonal floor, +2.5 m terrace ring with parapets, N/S team gates (stairs + gateways), diagonal ramps, breakable standing stones that regrow, low walls, elemental obelisks, seating, guardian statues, mesa backdrop; duel/FFA/team spawn markers | `stone_test`, online test |
| 2 | Cinder Caldera | `caldera_builder.gd`, `lava_zone.gd` | lava river (Fire takes half), 2 bridges + stepping stones, basalt cover, fire shrines | `caldera_test` |
| 3 | Frostbound Harbour | `harbor_builder.gd` | ice pools (Water skates), quay + stairs, lighthouse, frozen ships with ramps, aurora | `harbor_test` |

| 4 | Grand Dojo | `dojo_builder.gd` + `dojo_art.glb` (visible, `assemble_dojo.py`) over hidden `dojo_greybox.glb` colliders/markers (`greybox.py`) | raised central floor, U balcony +4.5 with dive gaps, +9 perch, altar with statues and gong, E/W training halls and courtyard (open in FULL only; 1v1 plays the central hall), FFA/team spawn markers, brazier fire zones, breakable racks, ringing gong; FULL adds the courtyard gate path and overlook terrace | `dojo_test` |

## Skies and lighting (2026-12-11, D35)
Every map's environment scene uses a CC0 panorama sky from `assets/environments/skies/` (`PanoramaSkyMaterial`) instead of a procedural gradient. `sky_rotation.y` turns each sky so its painted sun sits on the map's `Sun` light's compass bearing: valley -2.0441, caldera 0.9104, harbour 2.4127, dojo 0.9920, Stone Arena (legacy and new) 0.8727. Rule: rotation = atan2(sun.x, sun.z) of the light's +Z basis minus the sky sun's angle; every sky in the pack has its sun at u ≈ 0.75, which is -X in Godot. Sun colour, fog colour and ambient sky share were nudged toward each sky (valley and harbour suns are already low like their skies; caldera, dojo and Stone keep a higher sun for readable shadows, so only the bearing matches). Screenshots `build/skies/`.

First map for FFA / 2v2 / 3v3 → [[Grand Dojo]].

Architecture → [[Arena Architecture]].
