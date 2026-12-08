# Arena Architecture

- **ArenaBuilder** (`scripts/arena/arena_builder.gd`): base for generated arenas. `_begin(half)`, override `height_at()` / `terrain_color()`, `_build_terrain()` (toon mesh + `HeightMapShape3D`), helpers `_toon`, `_block`, `_column`, `_particles`, `_build_ring_boundary` / `_build_box_boundary`, background `_bake_navigation(aabb)` (adds group `navigation_ready`). Used by `CalderaBuilder`, `HarborBuilder`.
- **ValleyBuilder** (`scripts/arena/valley_builder.gd`): older standalone builder + `CastleBuilder` + `ValleyDressing`. Trees, rocks and props are instances of `autumn_set.glb` (`ValleyBuilder.model()` / `model_shape()`).
- **CastleBuilder** (`scripts/arena/castle_builder.gd`): assembles the castle from `castle_kit.glb` pieces with `_piece(kind, at, yaw, scale)`; `CastleBuilder.place()` is the shared static version (valley ruins use it); collision per piece type in `COLLISION` (box / convex / trimesh / none); stairs are visual kit steps over an invisible ramp (`_stairs`, `_ramp`). Floors: hall (0), terrace `TERRACE_HEIGHT` (+3 m), galleries `GALLERY_HEIGHT` (+6 m). Kit materials become `ToonStyle` toon + outline; `Glass` and `Glow` stay unshaded.
- **Zones**: `WaterZone` (wading; Water benders stand on collision layer 2 surfaces), `LavaZone` (damage, burn, hop; group `terrain_hazards` with `crosses()` so the AI routes over bridges).
- Stone Arena: hand-built `arena_environment.tscn` + `toon_world.gd`.

Learned gotchas: CharacterBody won't step up more than ~0.3 m (use hidden slope colliders); banks steeper than 40° split the navmesh (used to force bridge crossings); duplicate sibling names get renamed (index them); new `class_name`s need an import pass.
Per-map details → [[Maps]]. How-to → [[Add an Arena]].
