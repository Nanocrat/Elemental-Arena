# Session - 2026-12-11 - Stone Arena Greybox

## Objective
Rework the legacy Stone Arena using the Grand Dojo's environment pipeline, look good, and support 2v2. This session covered stages 1-4 (analysis, layout, greybox, scale/traversal test).

## Investigation
Map 1 was a 48 m walled square made from Godot primitives; team modes used computed spawns. It is depended on by the online test (index 1, spawns z ±9), training mode and Earth's showcase stage.

## Changes Made
- Brief [[Stone Arena]]: quarry-colosseum theme, palette kept cooler than Earth's ochre VFX, layout (octagon floor, terrace ring, N/S team gates, diagonal ramps, monolith and low-wall cover). The owner approved the layout.
- `tools/blender/stone_arena/greybox.py` → `stone_greybox.glb` with duel/FFA/team spawn and VIEW markers.
- Terrace lowered from 3.0 m to 2.5 m: the test showed a single jump peaks at ~3.1 m and can't clear 3 m.
- `GreyboxArenaBuilder` extracted from `DojoBuilder` (greybox loading, markers, spawns); `ArenaMatch` uses it for any marker map.
- `StoneArenaBuilder`, `stone_environment.tscn`, `duel_stone.tscn` (not registered in `MatchSettings` yet).
- `stone_test` (new suite).

- Follow-up (owner: "standing stones should break and regrow"): `DojoBreakable` gained `regrow_seconds` (rise back after a delay, waits until no fighter is in the spot, host-authoritative RPC) and per-prop debris colours; the four standing stones (`GB_Break_Monolith_##`) are breakable (90 HP, 12 s regrow).
- 1 m side rails on stairs and ramps after `stone_test` caught an intermittent snag on a ramp's knee-high side.

- Art pass 1 (stages 5-7 preview): online research for principles only (no downloads, per Owner Preferences; recorded in [[Stone Arena]]), painted textures `tools/blender/stone_arena/textures.py` (new `strata` generator), art assembly `tools/blender/stone_arena/build_stone_art.py`; renders `build/stone_arena/art_v1/`. Waiting for owner approval before GLB export and integration.

- Integration (owner: "Approve, integrate"): art exported; `GreyboxArenaBuilder._load_art_scene` shared with the dojo; standing stones' art rises with their blocks; `arena_environment.tscn` replaced by the new arena (legacy walled square removed; `duel_stone.tscn` / `stone_environment.tscn` folded back into `duel_arena.tscn` / `arena_environment.tscn`); new map card; glow threshold 1.5.

## Files Modified
`scripts/arena/shared/greybox_arena_builder.gd` (new), `scripts/arena/older_maps/stone_arena_builder.gd` (new), `scripts/arena/grand_dojo/dojo_builder.gd`, `scripts/arena/grand_dojo/dojo_breakable.gd`, `scripts/arena/shared/arena_match.gd`, `scenes/arenas/stone_environment.tscn` (new), `scenes/arenas/duel_stone.tscn` (new), `scripts/tests/stone_test.gd` + `scenes/tests/stone_test.tscn` (new), `tools/blender/stone_arena/greybox.py` (new), `assets/environments/stone_arena/stone_greybox.glb` (new); docs: Stone Arena, Maps, Arena Architecture, Testing Strategy, Current State.

## Tests Performed
`stone_test`, `dojo_test`, `modes_test`, `match_flow_test`: all pass. Full suites + online test not run for this phase.

## Results
Greybox renders `build/stone_arena/greybox/`, in-game screenshots `build/stone_arena/ingame_greybox/`.

## Unresolved Issues
The map name wasn't answered (keeps "Stone Arena"). Regrow is untested online. At the art stage the stones' visible art must rise with them (today only the greybox mesh moves). Not hand-played.

## Recommended Next Steps
Stage 5: architecture kit (sandstone retaining-wall blocks, slate caps, gateway, parapet, obelisk, seating tiers, statues) with an owner preview; then textures, props, lighting, and integration at index 1.
