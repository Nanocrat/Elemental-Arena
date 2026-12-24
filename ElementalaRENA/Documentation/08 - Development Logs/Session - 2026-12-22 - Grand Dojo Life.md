# Session - 2026-12-22 - Grand Dojo Life

## Objective
The life, light and sound pass plus a visual-quality pass for the Grand Dojo, as a v3 preview beside the live v2 map. Details: [[Grand Dojo]].

## Changes Made
New v3 scene, art, life, sun, shaders, textures, sounds and Blender scripts (all `dojo_v3_*` / `grand_dojo_v3`). Nothing the live map uses was changed.

## Tests Performed
- `dojo_v3_test`: central 55, full 41, life 93 checks pass. `dojo_test` (live v2): 92 pass, untouched map. `vfx_kit_test` passes (v3 is not in its list yet).
- GPU, three interleaved rounds, medians, GPU throttled by other work (960 MHz, so compare rather than read as absolute): valley 20.4-24.3 ms, v2 19.4-21.3 ms, v3 20.2-21.9 ms. Life, sun and art scripts about 0.1 ms per frame.

## Results
- Found on the way: textures without mipmaps make v2's roof shimmer and load slowly; per-vertex swing tempo sheared the banners; one launch rendered black polished surfaces because light shafts read the depth texture inside a reflection-probe capture. All fixed in v3. Forcing the fault reproduced black surfaces, and the fix kept them clean; 12 of 12 later launches were clean.

## Unresolved Issues
- v2 (`DojoArt`) has the same probe setup, so the live map may show black surfaces on a rare launch. Not seen, not changed.
- Not hand-played; sounds not heard; the full suites and the online test were not run. Sun pools have slightly stepped edges close up, as in v2.

## Recommended Next Steps
Owner looks at `build/grand_dojo_rework/v3_final/final_preview.jpg`, then the swap steps in [[Grand Dojo]].
