# Session - 2026-12-19 - Bug Fixes and Steel ERF Rework

## Objective
1. Owner: Steel's right click still doesn't zip where he aims; Rock's pillar floats; ultimates sometimes stick at 99 %. Fix them (no build: the owner is still on the shared online build).
2. Owner: rework Steel's R, F and E; picked the proposal ("build all three").

## Investigation
- **Grapple tap**: pressed on the ground, `attach_rope` fired at once and hopped him up toward the anchor (+8 m/s up, then the pendulum), so a real click (a few frames) launched him upward before the tap's zip. The test released on the press frame, so it never saw it. With nothing in reach under the crosshair, a tap also went to the swing anchor (up).
- **Pillar Leap**: the pillar was raised at the caster's feet, so cast mid-air it hung in the air.
- **Ultimate 99 %**: `AbilityController.set_ultimate_charge` returned early on `is_equal_approx(value, ultimate_charge)`; within ~0.001 of 100 every top-up (clamped to 100) was "equal" and dropped, forever (even `set_ultimate_charge(100)`). Reproduced in `ultimate_test`. Online, the host sends the meter only on changes ≥ 0.5, so the last step to 100 could also never reach the client.
- Found on the way: Stone Command threw a typed-array script error whenever a moving wall passed a pillar (wall-into-pillar crashes skipped); Tether's `get_meta(&"steel_tether", null)` logged errors.

## Changes Made
- Grapple: from the ground the rope attaches only once the press outlasts `tap_seconds`; a tap with nothing in reach zips `reach` metres along the aim. Air swings still attach at once.
- Pillar Leap: the pillar stands on `CombatQuery.ground_below` the caster; none over a pit.
- Ultimate: exact compare in `set_ultimate_charge`; the host always sends a full/empty meter, and `_charge` is reliable.
- Stone Command typed-array fix; `SteelShard._trim_planted` guards a freed owner.
- Steel D58: E **Wrecking Swing**, R **Razor Orbit**, F **Anvil Drop** (see [[Steel Design]]); Reel, Polarity, Crash Down removed; AI rules rewritten; HUD glyphs (roller / swirl / rock). Anvil model added to `build_steel_props.py`; owner approved the preview, exported into `steel_props.glb`. First in-game shot washed white: darker `AnvilIron` albedo and no rim light for it (`make_prop(name, rim)`).

## Files Modified
`scripts/abilities/executors/{grapple,launch,stone_command,tether,steel_moves}_executor.gd` (steel_moves.gd), `scripts/abilities/ability_controller.gd`, `scripts/net/network_fighter_sync.gd`, `scripts/abilities/steel_definition.gd`, `scripts/combat/steel_shard.gd`, `scripts/ai/ai_fighter_brain.gd`, `scripts/ui/ui_kit.gd`, `resources/elements/steel.tres`, `tools/blender/build_steel_props.py`; tests `steel_test`, `roster_test`, `ultimate_test`. New: `scripts/abilities/executors/{wrecking_swing,razor_orbit,anvil_drop}_executor.gd` + scenes, `resources/abilities/steel_{wrecking_swing,razor_orbit,anvil_drop}.tres`. Removed: Reel / Polarity / Crash Down executors, scenes, resources. Vault: Steel Design, Elements, Decision Log (D58).

## Tests Performed
`steel_test`, `roster_test`, `ultimate_test` (new checks: realistic tap, mid-air pillar, meter from a hair under full, all three new moves, AI uses them), then all 25 suites + online duel + online multi (teams 4, ffa 3, Steel ult).

## Results
All passed. Not hand-played. Not built.

## Unresolved Issues
- Wrecking Swing has no dedicated animation (roll dash on the ground, floating pose on the rope).

## Recommended Next Steps
- Owner hand-play Steel's new E/R/F; build when the friends' online session is done.
