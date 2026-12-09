# Session - 2026-12-09 - Shadow Fighter

## Objective
Add the sixth fighter: a masked shadow bender (D19). Owner chose shadow over steel (steel keeps the wall-grapple RMB idea), approved the model direction and the kit, and asked for Mixamo animations.

## Investigation
- Element plug-in points: `MatchSettings`/`UiKit` registries, `element_<id>` input, `PlayerInput`, `AIFighterBrain.ElementChoice`, `element_models` on `player.tscn`/`ai_fighter.tscn`, `MainMenu.CAST_SOUNDS` (5 entries: selecting a 6th fighter would have crashed), `UiKit.MENU_ACCENTS`.
- No lock-on exists in the game, so Night-blind = blind + cooldowns paused.
- The raw Mixamo FBXs from earlier sessions were not kept, so `retarget_mixamo.py` could not be re-run as-is.

## Changes Made
- Model: `tools/blender/source/shadow_fighter.blend` from a copy of the Air file; lower-face mask, spiky black/violet hair, black robe with ragged hem, scarf tails, gunmetal bracer; rigged, UV'd, exported to `prototypes/shadow_fighter_proto.glb` ([[Hero Models]]).
- Kit and systems as listed in [[Elements]] → "Shadow": Dread stacks + Night-blind, blind (HUD veil with fade in/out, blinded AI wanders), root, Fade, six ability executors, Nightfall ultimate.
- Animations: 3 Mixamo clips downloaded through the Mixamo UI with the owner signed in ("Illegal Elbow Punch" cross elbow, "Uppercut Jab" open-palm finisher trimmed to frames 64-94, "Fight Idle" empty stance). `retarget_mixamo.py` now keeps clips already in `combat_moves.glb` when their FBX is absent (sets 30 fps before importing so kept clips keep their length).
- Menu: six fighters centred on the meadow; Shadow accent and cast sound; `menu_flow_test` counts plates from the registry.

## Files Modified
New: `scripts/abilities/shadow_definition.gd`, `scripts/vfx/shadow_fx.gd`, `scripts/abilities/executors/{dusk_blades,shadow_pool,grasping_dark,dread_mark,shadow_double,hungering_dark}_executor.gd` (+ scenes), `scenes/abilities/projectiles/shadow_blade.tscn`, `resources/elements/shadow.tres`, `resources/actors/shadow_loadout.tres`, `resources/abilities/shadow_*.tres`, `scripts/tests/shadow_test.gd` (+ scene), `tools/blender/source/shadow_fighter.blend`, `assets/characters/heroes/prototypes/shadow_fighter_proto.glb`.
Changed: `element_definition.gd`, `status_effects.gd`, `damage_service.gd`, `ability_controller.gd`, `ultimate_definition.gd`, `ultimate_executor.gd`, `ball_lightning_executor.gd`, `lash_executor.gd`, `ai_fighter_brain.gd`, `ai_aim_provider.gd`, `match_hud.gd`, `status_indicator.gd`, `ui_kit.gd`, `main_menu.gd`, `match_settings.gd`, `player_input.gd`, `project.godot`, `player.tscn`, `ai_fighter.tscn`, `combat_moves.glb`, `retarget_mixamo.py`, `menu_flow_test.gd`.

## Tests Performed
`shadow_test` (new, 77 checks), all suites and the online test — see [[Testing Strategy]] → Latest run. In-game screenshots `build/shadow_preview/game_*.png`, menu `build/shadow_preview/menu_*.png`.

## Results
See Latest run. Not hand-played.

## Unresolved Issues
See [[Technical Debt]] → Shadow.

## Recommended Next Steps
Hand-play Shadow vs each element; paint Shadow ability icons; tune numbers; rival model variant.

## Follow-up: the to-do list
- Painted icons for all seven Shadow moves (`generate_ability_icons.py` gained a `shadow` palette, `crescent`/`figure` motifs and an element filter); the borrowed-glyph shortcut is gone. Contact sheet `build/shadow_preview/icons.png`.
- Crimson rival model for the AI (`export_shadow_rival.py`, `shadow_rival_proto.glb`).
- Shadow Double now also bursts on enemy melee, close casts and telegraphed areas (`shadow_test` checks a Water whip).
- Online test: a rematch phase where the client plays Shadow. It caught a real bug: a client's Grasping Dark never rooted anyone (the root waited for a hit that only the client's machine lands); the host now applies the root itself.
- Palm timing: strike frames measured (palm 0.075 s, elbow 0.20 s, finisher 0.26 s at play speed) and the hit windows moved to them.

