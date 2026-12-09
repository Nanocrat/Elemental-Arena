# Session - 2026-12-09 - Lightning Cloth Texture

## Objective
Put the owner's ChatGPT-made faceted texture (navy/indigo with gold and lavender triangles) on the Lightning fighter's clothes.

## Investigation
- A Meshy "Lightning Vanguard" model was tried as the playable Lightning and fully reverted at the owner's request (looked off); modelling is paused.
- Blender previews of the texture at x1, x2 and with the gold triangles recoloured navy: gold landed as random blocks because the Smart UV islands cut the pattern. Owner chose the navy version (C).

## Changes Made
- `tools/blender/source/textures/lightning_cloth_facets.png`: the owner's texture with gold pixels recoloured navy.
- `lightning_fighter.blend`: new `lf_tex.py` Text block links the image into `LF_Cloth_Indigo` and `LF_Cloth_Navy` (top, trousers, tabard, gauntlet cloth).
- Re-exported `lightning_fighter_proto.glb`; Godot extracted `lightning_fighter_proto_lightning_cloth_facets.png` on import.
- [[Hero Models]] Lightning entry.

## Tests Performed
In-game screenshots from five angles (duel arena). All 15 suites + online test: pass (exit 0).

## Results
Cloth reads as faceted navy under the toon shader; gold only on trims.

## Unresolved Issues
- Indigo top and navy trousers now share one texture, so the top/bottom colour split is gone.
- A few lavender triangles from the source still show as lighter patches on the back.

## Recommended Next Steps
Owner hand-plays Lightning; further textures for other fighters follow the same pattern (seamless, no bold accents).
