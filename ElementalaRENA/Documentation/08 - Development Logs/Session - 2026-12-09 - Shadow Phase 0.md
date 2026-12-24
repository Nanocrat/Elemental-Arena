# Session - 2026-12-09 - Shadow Phase 0

## Objective
First phase of the owner's big feedback list (workflow agreed in chat): the Shadow and HUD fixes that need no design decisions. Later phases: developer debug mode, roster design philosophy (research), global energy/pacing, Shadow kit rework, UI (diamond ult, terrain-following indicators), art MCP.

## Investigation
- The "naked after dodging" look: `ShadowFx.fade` set every mesh's `transparency` to 0.72, so the body showed through the clothes.
- Nightfall "blinded" the caster: `NightfallEffect` dimmed the scene lights to 18% and veiled every screen the same way, the caster's included.
- The HUD's wake-up slot was labelled CTRL, but the `dodge` action is bound to physical Alt (4194328).
- Containers reset a child Control's `scale`, so a smaller HUD slot must scale itself in `_draw`.

## Changes Made
- `shadow.tres`: `damage_taken` 1.0 (no frailty), `auto_energy_cost` 0 (palms never run dry), `fade_seconds` 3.0; texts updated. Shadow Pool no longer boosts Shade regen (field, meta and text removed).
- Fade: every mesh wears one shared `ShadowFx.fade_material()` (ink, violet rim, depth pre-pass) plus a trailing smoke child (`FadeWisps`); originals restored by `ShadowFx.end_fade`; re-fading extends it. The restore timer holds a `WeakRef` so a freed fighter is safe.
- Nightfall: on the caster's own screen (camera under the caster) lights go to 60% and the veil to 0.1; enemies still get the deep night. The caster wears a `NightfallAura` (smoke, embers, violet light) that fades out after the Eclipse.
- HUD: `AbilityController.can_recast(id)`; a recastable slot pulses in the element colour and reads RECAST instead of showing a cooldown (Shadow Double, Ball Lightning). The recovery slot reads ALT, is 72% size with a RECOVER caption, and sits apart at the far left of the bar. Help text says Alt.

## Files Modified
`resources/elements/shadow.tres`, `resources/abilities/shadow_pool.tres`, `scripts/abilities/shadow_definition.gd`, `scripts/abilities/executors/shadow_pool_executor.gd`, `scripts/vfx/shadow_fx.gd`, `scripts/abilities/executors/shared/ultimate_executor.gd`, `scripts/abilities/ability_controller.gd`, `scripts/ui/match_hud.gd`, `scripts/actors/character_movement.gd` (comment), `scripts/tests/shadow_test.gd`.

## Tests Performed
`shadow_test` extended (3 s Fade with one material and restore, free palms, recast flag, caster's dusk view, aura on/off). Full run of all suites + online test. Screenshots `build/phase0/` (temp scene deleted).

## Results
All 17 suites + the online test pass; exe rebuilt (`build/ElementalArena`).

## Unresolved Issues
- 3 s of Fade on every dodge is strong (homing ignores him, AI aim error x3); revisit in the Shadow rework (e.g. break Fade on attacking).
- Shadow's damage not yet raised: waits for the global pacing pass so it isn't tuned twice.
- Not hand-played.

## Recommended Next Steps
Phase 1: developer debug/training mode on Stone Arena.
