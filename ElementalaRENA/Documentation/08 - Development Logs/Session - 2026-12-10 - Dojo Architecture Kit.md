# Session - 2026-12-10 - Dojo Architecture Kit

## Objective
Stage 5 of the Grand Dojo rebuild ([[Grand Dojo]]): build the major architecture kit in Blender through BlendRelay (D27), using the owner's concept art as references, and stop at the owner preview gate.

## Investigation
- BlendRelay: one live session (owner's unsaved scene: Cube, Light, Camera). Registered `grand_dojo_interior.webp` (hall composition, pillar/railing/wall proportions, palette) and `grand_dojo_exterior.webp` (roof sweep, hip corners, bracket stacks, gate, kit sheet).
- Kit sizes taken from `tools/blender/grand_dojo/greybox.py`: railings 6 m runs with 2 m gaps, 1 m tall; stairs on the greybox ramp footprints; balcony depth 6 m at +4.5; hall walls 16 m; doors 4 × 3.5 m.

## Changes Made
- New `tools/blender/grand_dojo/build_dojo_kit.py`: 25 pieces (pillars, beams, bracket stack, wall bays, railings, stairs, balcony slab/landing, roof family), flat palette materials named for the ToonStyle swap, metric box-projected `UVMap`, scripted validation, two assembly vignettes (interior balcony bay; exterior pavilion + gate) and preview renders.
- Ran it live via BlendRelay into `DOJO_Kit`, `DOJO_Kit_VigInterior`, `DOJO_Kit_VigPavilion` (checkpoint taken first; owner objects untouched).
- Fixed during review: rook-shaped pillar capital → tapered arms + bearing plate; bracket tops piercing the eave (eave raised, no stacks on corner pillars); overlapping gate beams; door-bay transom built from an inverted box (box helper now rejects inverted boxes); stale world matrices in the row framing.

## Files Modified
`tools/blender/grand_dojo/build_dojo_kit.py` (new), `tools/blender/grand_dojo/README.md`, `Documentation/03 - Gameplay Systems/Grand Dojo.md`.

## Tests Performed
Headless build + validation (no problems, 4,882 tris); live BlendRelay build (same report); renders in `build/grand_dojo/kit/`, inspected by eye; one BlendRelay Eevee capture.

## Results
Kit is ready for the owner preview. Nothing in the game changed (map 4 still loads `dojo_greybox.glb`); no Godot suites were run because no game files changed.

## Unresolved Issues
- Door bay is 4.6 m wide (frame outside the 4 m greybox opening); hall shell assembly needs a layout pass.
- The stair stringers read as solid side panels from the side.
- Corner pillars under hip corners have no bracket stack (arms would pierce the hip).

## Recommended Next Steps
Owner reviews the previews → stage 6 textures (`low-poly-texturing`) → props → lighting → integration (assemble from the kit in `DojoBuilder`, keep greybox collision and markers).

## Follow-up: textures (stage 6)
- Owner on the kit previews: "looking good so far, continue". Props (statues, lanterns, braziers, banners, gong, dummies, racks) stay planned for stage 7.
- New `tools/blender/grand_dojo/textures.py`: 7 painted tileables from the theme-sheet colours (reusing `painted_textures.py` planks/blocks, plus new `paper` and `roof_tiles`), written to `assets/materials/textures/grand_dojo/`, with 3×3 seam sheets in `build/grand_dojo/textures/`. First roof version read as cobbles and then as a fine grid; it was reworked into wide down-slope rows with 5 courses.
- Kit: materials renamed to the texturing skill's contract (`Dojo_LacquerWood`, `Dojo_Timber`, `Dojo_FloorPlanks`, `Dojo_Glow`, …) and textured; UVs are scaled per texture (256 px/m); wood grain follows the long axis; roof rows run down the slope.
- Verified: headless build clean (4,882 tris, no problems); live BlendRelay rebuild (checkpoint 016103f1…), every material bound to its PNG; renders in `build/grand_dojo/kit_textured/`, looked at. Not verified: the look in Godot under ToonStyle (integration stage).

## Follow-up: props (stage 7)
- Owner approved the textures ("Approve, do props").
- New `tools/blender/grand_dojo/build_dojo_props.py` (reuses the kit builder: added `extrude_xz`, `prism_axis`, unique-UV materials, shared `setup_workbench`): 19 props incl. the guardian statues, gong, altar, braziers, three lantern types, six element banners, dummy, rack + broken rack, drum, crate, barrel; an altar-end vignette at greybox positions.
- `textures.py`: six banner textures with original element emblems (Fire reshaped after review; emblem aspect corrected for the 1.4 × 3.95 m cloth).
- Review fixes: wall bays in the vignette were turned away from the hall; altar overlapped the gong feet (narrowed to 2.3 m); gong face read black (bronze face, dark rim); banners hidden by pillars (re-spaced); rack staffs looked like a fence (varied).
- Verified: headless + live builds clean (4,184 tris); renders `build/grand_dojo/props/` looked at; Godot import of the banner PNGs. Not done: prop behaviour (fire zones, breakable racks, gong), map-wide placement, Godot look.

## Follow-up: hazard behaviour on the greybox (D28)
- Owner: build the brazier / rack / gong behaviour now ("if you can do it yes").
- New `scripts/arena/grand_dojo/dojo_brazier.gd` (fire zone, LavaZone pattern, AI `crosses`), `dojo_breakable.gd` (HealthComponent + host-authoritative break RPC), `dojo_gong.gd` (strike → shockwave, 10 s rest); `DojoBuilder._add_interactives()` places them from the GLB markers; `DamageService` treats group `structures` as props (no ultimate/gauge charge, no statuses/knockback/counters; still routed to the host online).
- First run found the AI calling `crosses()` on every `terrain_hazards` node; added it to the brazier.
- `dojo_test` extended (burn + push, rack break without ultimate charge, gong shockwave spares the striker, cooldown).
- Verified: all 20 suites + online test pass; exe rebuilt (build/ElementalArena). Not verified: online rack/gong (no online test covers them), hand-play feel.

## Follow-up: integration (stage 9)
- Owner: "Integrate the art".
- New `tools/blender/grand_dojo/assemble_dojo.py`: places kit + props on the greybox layout (imports `greybox.py` constants), merges per group, exports `dojo_art.glb` (no embedded images). Kit changes: `wall_bay(width, height, detail)` for door-fitted and cheap far bays; `Piece.chamfer_scale`; Glow/Coals emission is a flat colour (ToonStyle reads the colour only). Glow texture renamed `dojo_glow.png`.
- `DojoBuilder`: loads the art, hides the greybox (collision/markers/nav unchanged), attaches PNGs by material name, roof without shadows, rack art + broken art wired into `DojoBreakable`.
- Review fixes: stale view-layer refs in the join; bracket tops through the eaves (lowered); textures duplicated by Godot's GLB import (export without images); walls 196k → 149k tris; plain facades → skirt roof.
- In-game screenshots `build/grand_dojo/ingame_art/` (temp screenshot scene deleted). Not done: lighting pass, backdrop, floor inlay, map card swap (awaits owner OK).
- Verified: all 20 suites + online test pass; exe rebuilt.

## Follow-up: art pass 2 (owner: floor + decoration, bigger courtyard with an exit, "make a lot")
- Layout v2 in `greybox.py` (courtyard 60×36, rear gate → path → overlook, boundary walls, cover for pond/posts/trunks); rendered to scratch, game GLB untouched pending approval.
- 13 new textures, ~25 new props, assembly rewritten for decoration, two-tier roof with clerestory, courtyard v2, mesa/valley/peaks/waterfalls. Built headless and live via BlendRelay (one retry: live scene had props of the same names → props keyed by base name).
- Review fixes: mountains floated (mesa + valley floor, ring-cone peaks, lowered), waterfall cliffs too close and totem-like (moved out, broader), plank strip in the courtyard (→ practice platform with emblem), bare wing backs (→ far wall bays). An edit deleted five props (restored from the original text).
- Not yet: Godot integration (layout v2 export, DecoSolid collision, dojo_test for the gate/overlook, FULL bounds to z 96), lighting pass.
- Stacked roofs (owner): massing blocked out live through BlendRelay (two variants; v2 kept: ring pitch 0.55, insets 8/17 m, crown pitch 0.75), then implemented in `assemble_dojo.py` (`TIERS`, `eave_ring`, `square_rect`). Live rebuild needed a retry: the art collections were hidden by the massing step, so the join couldn't select them.
- Exterior walls: plaster/grey-base bays with timber bands (textures dojo_plaster, dojo_plaster_grey), symmetric window placement, vertically centred windows, dark exterior frames, red facade columns. Renders build/grand_dojo/art_v4/.
- Pass 5: facade storeys all with grey base + timber bands, facade columns removed, skirt roof down the sides (symmetric), inner tier walls removed + coffered ceiling, open stairs with railings everywhere (DecoSolid), layout v3 (dais walkway instead of north ramp, 4 m side ramps). Renders build/grand_dojo/art_v5/.
- Pass 6: pebble beds, trees off the walls, irregular walkable pond, bushes by trees, platform toward entrance with matched emblem and corner lanterns, window rules (none beside openings, uniform lattice), full skirt ring, wings joined to the hall with pillars to the eaves (wing eave offset bug fixed), rocks sunk, waterfall cliffs as peaks. Renders build/grand_dojo/art_v6/.
- Pebble beds: closed kerb (26 overlapping stones) and grass tufts growing in the pebbles (8 per tree).
- Grass tufts: broader blades with their own flat materials (Dojo_GrassBlade 5E9A38, Dojo_GrassBladeLit 86BE4E); the old thin blades in textured Dojo_Grass read grey in Solid view.
- Courtyard paving extended 10.5 m each side under the wing verandas (the outer grass showed as a green strip at the veranda edge).

## Follow-up: integration of art pass 2 (owner: "Yes, integrate")
- Exported greybox v3 and the art GLB to assets; `DojoBuilder` FULL bounds to the overlook and DecoSolid trimesh collision; `dojo_test` walks through the gate to the overlook (passes; dojo builds in ~1.5 s). In-game screenshots `build/grand_dojo/ingame_v2/` (temp scene deleted).
- Verified: all 20 suites + online test pass; exe rebuilt.

## Follow-up: lighting pass (owner: "Yes, do lighting")
- Light markers exported with the art; `DojoBuilder._add_lights` (lantern/brazier omnis + four floor fills); roof shadows back on; neutral ambient, lower glow, less saturation; window glow toned down; valley widened.
- Iterations: first pass left the floor dark and the walls pink → two hall fills replaced by four neutral floor fills, ambient neutralised.
- Screenshots `build/grand_dojo/ingame_light/` (temp scene deleted).
- Verified: all 20 suites + online test pass; exe rebuilt. Open: training halls dark (no lanterns), map card.
