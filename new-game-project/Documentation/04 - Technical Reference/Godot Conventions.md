# Godot Conventions

- Godot 4.4, Forward+, 1280×720 viewport; no named physics layers (layer 2 = water-bender surfaces, set in code).
- `res://` paths are referenced from scenes/resources — renaming files needs every reference updated.
- `.godot/` is ignored; after new `class_name`s or assets, run an import ([[Development Environment]]).
- Group contracts: `fighters`, `navigation_ready`, `terrain_hazards` (`crosses()`), `flammable_terrain` (`is_flammable()`).
- Procedural levels build in `_ready`; navigation bakes in the background.
- Godot renames duplicate sibling names — give generated nodes unique names.
