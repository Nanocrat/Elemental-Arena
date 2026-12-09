# Session - 2026-12-10 - UI Pass

## Objective
Phase 5 of the owner's plan: an ultimate slot that fits the HUD's theme (owner: "maybe diamond shaped"), and ability ground indicators that bend with the terrain instead of clipping.

## Investigation
- The ultimate was a round tick dial, unlike every other HUD element (diamond badges, gold-and-ink plates).
- `PlacementIndicator` was a flat quad with no depth test: it floated over slopes, didn't follow steps and drew through bodies. `Vfx.telegraph` was a flat cylinder that sank into slopes.

## Changes Made
- `MatchHud.UltimateDial` redrawn as a faceted diamond (see [[HUD and Menus]]).
- New `GroundDecal` (`scripts/vfx/ground_decal.gd`): decal markers plus a fighter render layer they skip; `PlacementIndicator` and `Vfx.telegraph` use it; `PlayerAnimationController` puts fighter models on that layer.
- Marker textures premultiplied: the first try painted whole rectangles because a decal's emission ignores alpha.

## Files Modified
`scripts/ui/match_hud.gd`, `scripts/ui/placement_indicator.gd`, `scripts/vfx/vfx.gd`, `scripts/vfx/ground_decal.gd` (new), `scripts/actors/player_animation_controller.gd`.

## Tests Performed
Screenshots `build/phase5/` (Earth's Sinkhole marker over the valley's stair steps, an orange warning ring on a slope, the diamond at 46% and ready). Full suite run (all 18) + online test at the end of the phases: see [[Testing Strategy]].

## Owner follow-ups (same day)
- Shadow surfacing from a wall now comes out sideways (head first out of the hole, then upright).
- Shadow's Fade 3 s → 2 s; his dodge has a 5 s cooldown (new per-element `dodge_cooldown`); the Alt slot shows the dodge cooldown (DODGE) and the wake-up roll while down (RECOVER). Checks added to `shadow_test`.

## Unresolved Issues
- Not hand-played. The charging fill is dark for Earth's brown (readable, low contrast).
- Other overlays still drawn as flat meshes (Shadow pools, Frost Field, Sinkhole's sand) were left alone; they could move to decals later.

## Recommended Next Steps
The parked item (2D effects / an art MCP), then the per-fighter passes from the [[Roster Design Philosophy]].
