---
name: godot-environment
description: Integrating Elemental Arena environment assets into Godot 4.4 - importing map GLBs, ArenaBuilder subclasses, ToonStyle material swap, collision, spawns, lighting/WorldEnvironment, map registration, map tests and in-game screenshots. Use when bringing a greybox, kit or props into the game, setting up a map's lighting, or testing a map in-game.
argument-hint: "[map and integration step]"
---

# Godot environment integration

Read first: `Documentation/02 - Architecture/Arena Architecture.md`, `04 - Technical Reference/Workflows/Add an Arena.md` (the registration checklist), `Blender Workflow.md` §5, §8. Exporter flags and collision naming: `godot-export` skill. Code style: `Coding Standards.md` (static typing, `##` docs).

## Import
1. Export from Blender as GLB into `assets/environments/<map>/` (+Y up, modifiers applied, transforms applied, textures embedded; Godot extracts them next to the GLB as `<glb>_<Material>.png`, like `castle_kit_*`).
2. `$GV --headless --path . --import` after new files or a new `class_name`.
3. Check the import: scale (1 unit = 1 m; a 1.8 m reference capsule next to a door), orientation, normals, material names intact.

## Build the map in code (existing pattern)
- `scripts/arena/<map>/<map>_builder.gd` extends `ArenaBuilder`: loads the kit GLB, instances pieces by name at grid positions (follow `ValleyBuilder._load_models` and how `castle_builder.gd` places kit pieces), swaps materials by name to `ToonStyle.world(false, false, softness, texture)`, adds collision, boundary (`_build_box_boundary` / `_build_ring_boundary`) and the nav bake.
- Collision is built in Godot, simple and gameplay-shaped: `BoxShape3D` for floors, walls, balconies; hidden slope colliders over stairs; convex shapes for props (`Mesh.create_convex_shape()`, cached). Not trimesh of the visual mesh unless it's a static piece with no simpler fit.
- Spawns: read `SPAWN_*` empties from the greybox/kit GLB, or define them as constants in the builder; register them the way `OnlineDuel.SPAWNS` expects. Multi-player spawn sets wait for the FFA/team mode code.
- Hazards join `terrain_hazards` with `crosses()`.
- No visible Godot-primitive geometry (CLAUDE.md). Invisible colliders, markers and nav are fine.

## Lighting and atmosphere
- `scenes/arenas/<map>_environment.tscn`: WorldEnvironment, Sun, SkyFill, builder. Follow an existing environment scene for tonemap, glow and fog settings; interiors use volumetric fog for light shafts.
- Practical lights (lanterns/braziers) as OmniLight3D with a small range and few shadow casters; keep the count bounded (budget about 16 lights with shadows off, a few with shadows). Emission on `*_Glow` materials does most of the look.
- Keep the fighting floor the brightest calm area; check that elemental VFX still stand out.

## Register and test
- Append to `MatchSettings.MAP_NAMES/MAP_SCENES` and `OnlineDuel.ENVIRONMENTS/SPAWNS` (append only; the online test uses index 1).
- Write `<map>_test` (grounding at every spawn, nav paths spawn→centre and to every balcony/hall, hazards, boundary) and add it to `Testing Strategy.md`.
- Screenshots per `Preview Screenshots.md` into `build/<map>/`: gameplay camera at floor, balcony and hall; one with two fighters in frame. Look at them against the `environment-art` review checklist.
- Before calling it done: the full suites + `bash tools/run_online_test.sh $GV` (CLAUDE.md), then rebuild the exe (Owner Preferences).
