---
name: level-design
description: Gameplay layout, scale and traversal for Elemental Arena maps - combat space for 1v1, free-for-all and 2v2/3v3, sightlines, verticality, spawns, greybox blockouts and traversal tests. Use when planning a map layout, building or adjusting a greybox, placing spawns/cover/balconies/stairs, or checking that a map plays at the right scale.
argument-hint: "[map and layout question]"
---

# Level design

## Metrics: read them from code, don't guess
Get the current values from `scripts/actors/character_movement.gd` (speeds, `jump_velocity`, `gravity_strength`, `air_jump_velocity`, wall-run) and the capsule in `scenes/actors/player/player.tscn`. Jump height = v² / (2g). The values from 2026-12-10 are in the Grand Dojo brief; re-check them if movement has been tuned since.

Working rules derived from them (2026-12-10: capsule 0.42 × 1.8 m, sprint 10 m/s, jump ~2.2 m, double jump ~3.9 m):
| Element | Rule |
|---|---|
| Door / opening | ≥ 2.6 m high, ≥ 3 m wide |
| Corridor | ≥ 4 m wide (two fighters + projectiles) |
| Jumpable ledge | ≤ 2.0 m; ledges between 2.2 and 3.9 m are double-jump only, so make that a deliberate choice |
| Steps | visual steps ≤ 0.3 m; hidden slope collider over any stair (Add an Arena step 4) |
| Railing | 1.0 m; leave gaps where ramps/stairs arrive and where drop-offs are intended |
| Wall-run wall | flat, ≥ 8 m long, no protruding trim below 3 m |
| Floor crossing time | 1v1: 3–5 s at sprint; team/FFA main floor 4–5 s plus side spaces |

## Layout principles (multiplayer)
- **Loops, no dead ends.** Every space has at least two exits; every balcony at least two ways up.
- **Height = range trade.** Low = close quarters, high = sightlines; high perches stay open on ≥ 2 sides and are reachable from two routes so they can't be camped.
- **Size comes from structure, not empty floor.** Add side halls, corridors and balconies before enlarging the central floor (melee and ranged kits must both work; arenas that grew too large favoured ranged).
- **Readable landmarks** per zone (altar, statues, gate, training hall) so callouts are possible in team play.
- **Spawns:** FFA gets ≥ players + 2 points, no two within 15 m line of sight; team spawns are mirrored and equidistant from the centre (measure path length, not straight-line distance).
- **Symmetry:** team maps mirror on one axis; FFA may be rotationally symmetric.
- **Cover** breaks sightlines without boxing fighters in: waist-high (1 m) blocks projectiles at standing height in our game only if the ability's height says so. Check the ability `.tres` before relying on it.
- **Elements:** check how each element interacts with the map (Water pools/skating, Earth wall-splat surfaces, Shadow Meld walls, Air juggles near ledges, Fire ground trails). Note in the brief what the map deliberately supports.

## Greybox
1. Build it in Blender (`blender-modeling`): flat-shaded, one neutral material per surface role (`GB_Floor`, `GB_Wall`, `GB_Stair`, `GB_Cover`, `GB_OOB`), real dimensions, origin at map centre floor level. Script: `tools/blender/<map>/greybox.py`.
2. Add empties named `SPAWN_FFA_01…`, `SPAWN_TEAM_A_01…`, `SPAWN_TEAM_B_01…` (Godot reads them as markers; no visible geometry for spawns).
3. Render top-down orthographic + eye-level (1.6 m) shots into `build/<map>/greybox/` and look at them.
4. Integrate as a temporary arena (`godot-environment`), then test: every spawn grounded; nav path from each spawn to centre; each balcony and hall reachable by walking; boundary holds. Write or extend the `<map>_test` suite.
5. Show the owner the top-down map and the screenshots before any art.
