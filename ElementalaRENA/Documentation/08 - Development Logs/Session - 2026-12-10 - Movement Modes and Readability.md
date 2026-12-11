# Session - 2026-12-10 - Movement, Modes and Readability

## Objective
Owner batch: double jump for every fighter with its own animation, higher jumps; Earth C to push/pull his rocks; Air Updraft knocks adjacent enemies away; Shadow dodge on a normal cooldown with Fade every 8 s, Nightfall 5 s and nearly blinding; dojo hard to see; fix the map select menu; then game modes with multiple players (owner chose AI bots first, Grand Dojo only).

## Changes Made
- **Double jumps** (D29): `air_jumps` 1 for all six elements; five keyed clips `bend/dj_*` in `tools/blender/build_bending_anims.py` (rebuilt `bending_moves.glb`); `PlayerAnimationController.DOUBLE_JUMP_CLIPS` + `_double_jump_effect`. `jump_velocity` 10.3 → 12, `air_jump_velocity` 9 → 10.5 (~3.0 m jump). AI evade-hop stays Air-only.
- **Stone Command** (Earth C): `stone_command_definition.gd`, `executors/stone_command_executor.gd`, scene, `earth_stone_command.tres`, icon; `StoneWall` helpers (`is_movable`, `footprint_points`, `move_to`...).
- **Updraft**: knockback 2 → 15, knock-up 13 → 5, radius 3 → 3.5.
- **Shadow**: `dodge_cooldown` removed (normal 1.25 s); `ElementDefinition.fade_cooldown` 8 s gates the Fade (`AbilityController.is_fade_ready`). Nightfall 5 s, enemy view dim 0.08 + vignette veil shader (72% centre / 97% edges).
- **Graphics** (D31): MSAA 4x + 16x anisotropic in `project.godot`; dojo lighting brightened (`dojo_environment.tscn`, `DojoBuilder` floor fills).
- **Map select**: cards crop instead of squash, bigger names that shrink to fit, hover/focus highlight, focusing a card selects it, fresh Grand Dojo card.
- **Game modes** (D30): `MatchSettings.GameMode` + `active_mode/fighter_count/is_team_mode`; MODE picker; `ArenaMatch` bots/teams/spawns/round logic; `RosterPanel`; `DojoBuilder.ffa_spawn/team_spawn` and FULL area for multi modes.

## Tests Performed
- New checks in `roster_test` (double jumps, jump height, Stone Command push/pull/cover/wall-crash, Updraft blast), `shadow_test` (Fade cooldown, Nightfall 5 s), `menu_flow_test` (mode picker locks the map); new suite `modes_test` (FFA, 2v2, 3v3). Full run: see [[Testing Strategy]].
- Screenshots `build/refine/`: double-jump poses, dojo before/after, AA comparison, map select before/after, 3v3 HUD and fight.

## Unresolved Issues
- Nothing hand-played. Double-jump clips were judged from single-frame previews only.
- Stone Command: AI doesn't use it; walls only (not Pillar Leap pillars); online the wall moves on both peers from the replicated press/release but crash damage on the client follows the existing StoneWall shortcut.
- Modes: online stays 1v1; when you are out in a team match the camera stays on you (no spectator cam); bots don't fight over the courtyard specifically, they converge on the nearest enemy.
- No in-game graphics-quality setting (MSAA always on).
