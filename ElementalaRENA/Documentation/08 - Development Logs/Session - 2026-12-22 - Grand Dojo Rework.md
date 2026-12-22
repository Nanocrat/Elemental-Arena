# Session - 2026-12-22 - Grand Dojo Rework

## Objective
Rework the Grand Dojo: cleaner, a real grand dojo's layout, more detailed assets, Verdant Valley quality. Preview only; the live map stays until the owner approves.

## Changes Made
- New layout, textures, building, props and garden from scripts in `tools/blender/grand_dojo_v2/`; `DojoV2Builder`, `DojoArt`, `shaders/dojo/`, preview scenes and `dojo_v2_test`.
- `VerdantArt._process` split: `_follow_sun_and_fighters()` is now its own function so `DojoArt` can reuse it. No behaviour change.

## Tests Performed
`dojo_v2_test`, `dojo_test`, `verdant_test`, `verdant_life_test`, `verdant_hazards_test`, `valley_test`: pass. GPU time compared with the live dojo and Verdant Valley.

## Results
- Slightly cheaper than both maps (numbers in [[Grand Dojo]]).
- Found in captures and fixed: side halls without a roof, broken racks drawn over whole ones, floor mirroring the sky.

## Unresolved Issues
- Not hand-played; no online or team match on it. Full suites, online test and exe wait for the swap.
- Roof tiles shimmer from far above the compound, where no fighter can stand.

## Recommended Next Steps
Owner's verdict, then the swap listed in [[Grand Dojo]].
