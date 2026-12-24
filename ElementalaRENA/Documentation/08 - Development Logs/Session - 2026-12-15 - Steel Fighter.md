# Session - 2026-12-15 - Steel Fighter

## Objective
Add the seventh fighter, Steel (D56). Owner picked steel over plant, changed RMB to a Spider-Man style grapple swing and C to summoning a sword that changes his other abilities, and asked to "build everything".

## Investigation
- Shadow (D19) was the template: element plug-in points in `MatchSettings`/`UiKit` registries, `element_<id>` input, `PlayerInput`, `AIFighterBrain.ElementChoice`, `element_models`, `MainMenu.CAST_SOUNDS`, `ShowcaseStage.STAGES`, `UiKit.MENU_ACCENTS`, `ElementFx`/`DamageService` per-element tables.
- Slots resolve by `ability_id` in `AbilityController._find_ability`, and autos are abilities too, so a stance can be done by marking alternate versions of a slot instead of swapping loadouts.
- `GAUNTLET_STAGES` was hard-coded to 6 (one per element).

## Changes Made
- Stance system: `AbilityDefinition.form`, `AbilityController.form` / `set_form` / `set_cooldown` / `form_changed`, per-version cooldown keys; select screen kit row shows base moves only. See [[Ability Architecture]] → Stances.
- Steel kit (11 executors + `SteelMoves` helpers), `SteelDefinition`, `SteelShard` (flying / planted / returning blades), Magnet passive (`ElementDefinition.magnet_*`, `StatusEffects`, `DamageService`, status-indicator diamonds), 18 ability resources, two combos, element and loadout. Full kit: [[Steel Design]].
- Movement: rope swing (`attach_rope`, `release_rope`, `is_roped`; jump lets go, a stagger cuts it) and a 3D zip dash (`request_zip`, `stop_zip`).
- Art: `tools/blender/build_steel_props.py` → `assets/vfx/steel/steel_props.glb` (thrown Shard, Forged Blade greatsword), preview `build/steel_preview/props.png`. Steel uses the Earth model as a stand-in.
- Ground mark: `steel_mark.png` (blade gouges) from `tools/generate_world_marks.py`.
- Sounds: `blade_ring`, `metal_impact` added to `tools/generate_placeholder_sfx.py` (existing sounds regenerate identically).
- Registration: key 7, menus (emblem, accents, cast sound, showcase stage), AI tactics (sword up close, Polarity pull, Recall, Rail Ride), Gauntlet 7 stages, splash art tolerates a missing portrait.

## Files Modified
New: `scripts/abilities/steel_definition.gd`, `scripts/abilities/executors/{shrapnel_fan,rail_ride,polarity,recall,forged_blade,grapple,blade_wave,magnet_lunge,iron_vortex,reforge,forge_wheel}_executor.gd` (+ scenes), `scripts/abilities/executors/steel/steel_moves.gd`, `scripts/combat/steel_shard.gd`, `resources/abilities/steel_*.tres`, `resources/elements/steel.tres`, `resources/actors/steel_loadout.tres`, `assets/vfx/steel/steel_props.glb`, `tools/blender/build_steel_props.py`, `assets/audio/generated/{blade_ring,metal_impact}_*.wav`, `scripts/tests/steel_test.gd` (+ scene).
Changed: `ability_definition.gd`, `ability_controller.gd`, `element_definition.gd`, `character_movement.gd`, `status_effects.gd`, `damage_service.gd`, `status_indicator.gd`, `ai_fighter_brain.gd`, `player_input.gd`, `player_animation_controller.gd`, `match_settings.gd`, `ui_kit.gd`, `main_menu.gd`, `element_select_screen.gd`, `splash_art.gd`, `showcase_stage.gd`, `element_fx.gd`, `player.tscn`, `ai_fighter.tscn`, `project.godot`, `tools/generate_placeholder_sfx.py`.

## Tests Performed
New `steel_test` (kit, Magnet, every move, stance swap/end/cooldowns, rope, Forge Wheel, AI playing Steel). All suites + online tests: see [[Testing Strategy]] → Latest run. In-game captures `build/steel_preview/` (sword in hand, planted blades, rope, Forge Wheel).

## Results
All 25 suites and the online tests pass; exe rebuilt. Not hand-played.

## Unresolved Issues
[[Technical Debt]] → Steel (stand-in model, no splash/icons/flipbook, no rope animation, online blade state per machine).

## Recommended Next Steps
Owner approves a Steel look (concept → model per [[Hero Models]]); hand-play the rope and the stance; tune with `pacing_sim --only=steel`.

## Follow-up 2026-12-17: Steel model
Owner: finish the model, no tests, then play-test. `tools/blender/build_steel_fighter.py` builds `steel_fighter.blend` from the Earth file (restyle + blade bandolier); exported player and rust-red AI variants, wired into `player.tscn` / `ai_fighter.tscn`, exe pack rebuilt. No tests run after this change (owner's call); renders `build/steel_preview/model_sheet.png`.

## Follow-up 2026-12-17: swing rework (D57)
Owner play-test: kit "stale", Magnet too similar to others, C boring, grapple the best part but should swing like Spider-Man. Changes: Grapple rewritten (hold to swing / release to fling / tap to zip, self-picked anchors, magnetic spike in the open, pendulum physics, 3 charges refilled on landing, floating pose + wind loop); Momentum passive (replaces Magnet, code removed) with a SPEED gauge readout; new Tether, Reel, Crash Down; sword stance, Rail Ride and Recall removed. `steel_test` rewritten (passes); touched suites re-run (see [[Testing Strategy]]). Ultimate still The Forge Wheel; Hammer Throw next, then a Steel Web version.

## Follow-up 2026-12-19: precise tap
Owner: right click always went up. Hold still swings from the self-picked anchor above; a tap now zips to the exact crosshair point (any surface, any height). `steel_test` checks a tap at the floor goes to that spot, not the anchor. Shareable online zip built with `tools/build_windows.sh`.
