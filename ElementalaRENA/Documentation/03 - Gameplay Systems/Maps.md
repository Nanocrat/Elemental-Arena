# Maps

Registered in `MatchSettings.MAP_NAMES/MAP_SCENES` and `OnlineDuel.ENVIRONMENTS/SPAWNS`. Keep indices aligned and **append** new maps (online test uses index 1).

| # | Map | Built by | Highlights | Test |
|---|---|---|---|---|
| 0 | Verdant Valley | `VerdantValleyBuilder` + `VerdantArt` (`verdant_art_environment.tscn`), Blender art over a greybox (`tools/blender/verdant_valley/`) | cliff-ringed meadow, river with ford and waterfall, great oak with a platform; flash floods, boulders you can knock loose, a fallen log, ice on the river, spreading grass fire; birds, fish, moving sun; duel/FFA/team spawn markers. See [[Verdant Valley]] | `verdant_test`, `verdant_hazards_test`, `verdant_life_test`, `verdant_online_test`, `modes_test` |
| 1 | Stone Arena (hollow colosseum, 2026-12-22) | `ColosseumBuilder` + `ColosseumArt` (`colosseum_art_environment.tscn`), `tools/blender/hollow_colosseum/` | arena in a hollow mesa, four giants, a floor that changes layout, falling braziers, element reactions; also the training map. See [[Stone Arena]] | `colosseum_test` (by part), `colosseum_online_test` |
| 2 | Cinder Caldera | `caldera_builder.gd`, `lava_zone.gd` | lava river (Fire takes half), 2 bridges + stepping stones, basalt cover, fire shrines | `caldera_test` |
| 3 | Frostbound Harbour (reworked 2026-12-23) | `FrostboundHarbourBuilder` + `FrostboundArt` (`frostbound_art_environment.tscn`), `tools/blender/frostbound_harbour/` | sundered ship, glacier walls, thin ice, whale breach, squall, swinging anchors. See [[Frostbound Harbour]] | `frostbound_test`, `frostbound_hazards_test`, `frostbound_online_test` |

| 4 | Grand Dojo (v3 look and life 2026-12-22 over the D79 layout: `dojo_v3_builder.gd`, `dojo_v3_test`) | `dojo_v2_builder.gd` (extends `dojo_builder.gd`), `dojo_art.gd`; GLBs in `grand_dojo_v2/` | flat floor, one gallery at +4.5 with two stairs, tatami aisles, kamiza with gong and guardians, 6 brazier fire zones; training halls (breakable racks), garden courtyard with wading pond, gate and overlook open in FULL only (1v1 plays the central hall); FFA/team spawn markers | `dojo_test` |

## Skies and lighting (2026-12-11, D35)
Every map's environment scene uses a CC0 panorama sky from `assets/environments/skies/` (`PanoramaSkyMaterial`) instead of a procedural gradient. `sky_rotation.y` turns each sky so its painted sun sits on the map's `Sun` light's compass bearing: valley -2.0441, caldera 0.9104, harbour 2.4127, dojo 0.9920, Stone Arena (legacy and new) 0.8727. Rule: rotation = atan2(sun.x, sun.z) of the light's +Z basis minus the sky sun's angle; every sky in the pack has its sun at u ≈ 0.75, which is -X in Godot. Sun colour, fog colour and ambient sky share were nudged toward each sky (valley and harbour suns are already low like their skies; caldera, dojo and Stone keep a higher sun for readable shadows, so only the bearing matches). Screenshots `build/skies/`.

First map for FFA / 2v2 / 3v3 → [[Grand Dojo]].

Architecture → [[Arena Architecture]].
