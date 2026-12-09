# Coding Standards

Observed in `scripts/` — follow them:
- One `class_name` per reusable script; files `snake_case.gd`, classes `PascalCase`.
- Static typing throughout (`var x := …`, return types, typed arrays, typed loop variables).
- `##` doc comment under the class header; `##` on non-obvious members; comments say *why*.
- Private members `_prefixed`; constants `UPPER_SNAKE`.
- Tuning is `@export` on Resources (grouped with `@export_group`); behaviour lives in executors/nodes.
- Input and AI never own gameplay rules ([[System Architecture]]).
- Smallest change that does the job; preserve existing behaviour; no speculative abstractions.
- GDScript warnings use Godot defaults (no overrides in `project.godot`).
