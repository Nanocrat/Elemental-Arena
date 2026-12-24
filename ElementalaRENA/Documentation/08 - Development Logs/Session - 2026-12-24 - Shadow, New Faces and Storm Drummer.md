# Session - 2026-12-24 - Shadow, New Faces and Storm Drummer

## Objective
Owner: rebuild Shadow like Fire, with a hood that sways slightly; give Fire Shadow's face; publish both; then an original Lightning in the same method ("He doesn't need to have a cape, surprise me").

## Changes Made
- **D96** → [[Hero Models]], [[Decision Log]]. `tools/blender/shadow_meshy/` (new), `fire_meshy/face.py`, `skin.py` and `export_game()` shared.
- In the game: `player.tscn`, `ai_fighter.tscn`, `alt_palettes` of Fire and Shadow, eight splash pictures, `ClothPhysics` part `hood`, patch notes ("New Faces"), menu silhouette 14 px further left (Fire's fist slid behind the notes).
- `splash_capture.gd`: dropped Fire's `trim` entry, which named a mesh the new model no longer has.
- Published as version 5, with D94 and D95 from the other sessions.
- **Storm Drummer** (`tools/blender/lightning_storm/`, not in the game): a ring of thunder drums open at the top like a magnet, a spark across the gap; jacket off one shoulder, a glowing lightning scar on the bare arm (Never Twice); shrine rope with zigzag paper streamers that swing; copper coil bracer; tuning-fork shin guards.

- **Drawn-in shadows** (owner, later the same day: "add drawn in shadow's the models to make them look more polished"): `fire_meshy/shade.py`, on Fire, Shadow, both rivals and the Storm Drummer; splash art of Fire and Shadow redrawn. After version 5, so **not published yet**. → [[Hero Models]]

## Problems Found and Fixed
- The shadows showed spots where one layer poked through another of the same colour (Fire's scarf flap and mantle, the Drummer's chest): fixed in the meshes.
- The hood swung 46° in a run with the coat's tuning: low drag and high stiffness give a sway instead.

## Tests Performed
- See [[Testing Strategy]] → 2026-12-24 (D96). Blinking checked on all four models. The built exe was started and loaded a match before publishing.
- Shadow's silhouette overlap with the owner's screenshots: .92 to .97. Fire with the new face: .92 to .93 from the front, .87 at the back of the head.
- Storm Drummer: build checks, every move captured, hair measured (no drift or stretch, up to 46° in a run, settles).

- Drawn shadows: `cloth_physics`, `living_body`, `shadow`, `roster` and `menu_flow` pass; captured in motion on Stone Arena and in all eight colours.

## Unresolved Issues
- Not exact copies: cloth folds are simpler than Meshy's, small outline differences at Shadow's skirt tips, elbow spikes and feet.
- Storm Drummer: 17,000 triangles (Fire 13,600, Shadow 9,200); lying on his back, the ring goes into the floor.
- Nobody has hand-played the new models yet.

## Recommended Next Steps
Owner review of the Storm Drummer. If approved: alternate colours, splash art, swap into both scenes, `cloth_physics_test` for his streamers.
