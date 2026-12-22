# Painted VFX
How every ability, status, movement and hit effect is drawn since 2026-12-22 (D76). Replaces the layered sheets of [[VFX Flipbooks]].

**Look:** 2D anime shapes with crisp edges, a thin dark backing and a soft glow. Fire: curling tongues. Water: ribbons with foam edges; ice: hard shards. Earth: solid rock, dust, cracks. Air: thin pale crescents and rings. Lightning: jagged bolts redrawn every few frames. Shadow: glossy black ink with violet edges. Steel: sword crescents, sparks.

## Pipeline
1. **Sheets:** `python tools/vfx/bake_sheets.py [--only a,b]` bakes `assets/vfx/paint/*.png` (R shape, edge at 0.5; G heat; B dissolve order; A halo) and `sheets.json`. New sheets need the import settings of `ball.png.import`. Look at one with `tools/vfx/preview_sheets.py out.png sheet:palette`.
2. **Recipes:** `tools/vfx/recipes_*.gd` compose sheets, meshes and particles; `"$GV" --headless --path . res://tools/vfx/build_recipes.tscn` writes `resources/vfx/<element>/*.tres` and `resources/vfx/materials/`. Never edit those by hand. Palettes: `recipe_builder.gd` `PALETTES`.
3. **Play:** `VfxSpawner.play_at(id, position, size, direction)`, `play(recipe, transform, size, parent)`, `play_on(recipe, fighter, socket)`. One-shots are pooled; `ArenaMatch` warms the elements in the fight. Over 96 live effects the oldest one-shot is dropped, never a loop.

## Rules
- **Never hide the fight (D78).** `ClearView` gives the shaders the player and up to three visible enemies each frame; materials with `clear_view` 1 (palettes in `CLEARS_VIEW`, `recipe_builder.gd`) tear open in front of them. `clear_margin` is how much nearer the camera than the enemy it must be. Check new effects with `--view=player`, not only from the side. Since the check of all seven elements (2026-12-22) Water's geyser and ultimate, Earth's dust, Lightning's bursts and Shadow's core, splats and tendrils open too; `clear_self_margin` is the same distance for the player's own body. Standing ice uses `toon_ice.gdshader`, which repeats the lighting of `toon.gdshader`: change both together. Shadow Double's mist is a smoke screen: closed for opponents, thin and open for Shadow's own side (`shadow/mist_own`, D83). Before and after: `build/vfx_preview/visibility/`.
- A held stream passes some `feel` on a regular tick (see `FlameStreamExecutor`), or it hits without impact, sound or hit marker. Sinkhole, Cyclone and Typhoon ticks pass `TICK_FEEL` 0.35.
- **Size is the hitbox.** Area recipes are authored at a 1 m radius and played with the ability's own radius. `vfx_kit_test` (`RADIUS_RECIPES`) measures 39 of them; add new ones there.
- `Vfx.burst / ring / telegraph / column` pick the element from the colour passed in (`Vfx.ANCHORS`); pass `element` when the colour is ambiguous.
- `FlipbookFx` is only a name table over recipes now (kept for its callers and `play_counts`).
- Solid stone and ice come from `StoneArt` (library rock meshes fitted to the collider).
- Ground decals skip `VfxPlayer.RENDER_LAYER`; otherwise they show the full rectangle of effect cards.

## Checking the look
`"$GV" --path . --fixed-fps 30 --resolution 1280x720 res://tools/vfx_capture/vfx_capture.tscn -- --mode=ability|basics|recipes|hits --element=water --abilities=q,x --out=<png>`. Do not run it beside test suites. Frame times: `tools/perf/fire_3v3_perf.tscn` (`--mixed` for all elements).
