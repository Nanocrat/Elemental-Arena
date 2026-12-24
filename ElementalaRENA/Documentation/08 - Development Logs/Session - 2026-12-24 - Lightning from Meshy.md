# Session - 2026-12-24 - Lightning from Meshy

## Objective
Owner turned down the Storm Drummer's modelling and sent a Meshy sculpt and concept sheet: rebuild that Lightning 1:1, with the drums, harness, rope belt, mantle, tattoos and hanging panels as separate meshes, drums fixed to a rigid harness on the upper back. Later the same day: the arm must match the sculpt's muscles, clothes must match closer, feet must not come off in the idles. Muscular arms for the other fighters: asked for, then **put off by the owner** ("let's refine this one first").

## Changes Made
- `tools/blender/lightning_meshy/` (new) → [[Hero Models]]. Cameras of the four sculpt views solved to 0.7 px.
- Six drums, as written; the sculpt shows five and an empty sixth place at the bottom. The mount (back plate, two arms, spine, straps) is ours: the sculpt's ring touches nothing.
- `ClothPhysics`: parts `robe` (skirts over wide trousers) and `cord` (thick rope ends). Only this model uses them.
- `fire_meshy/skin.py`: boot shafts follow the shin above the ankle. Fixes Fire's and Shadow's feet in the game as well; Water, Earth, Air and Steel never had it.

- The owner's second round on the arm ("the triceps don't seem to exist", "the forearm looks like a blob"): sculpted anew as a bare arm to the wrist; the cuff cut from flat facets again.
- In the game (D97): `player.tscn`, `ai_fighter.tscn`, `alt_palettes`, splash art; `cloth_physics_test` checks his 33 chains.
- Third round: sleeve meshed along its own fold lines (`SLEEVE_PTS`), a lip under each trouser puff, bloused mantle, softer shirt folds; muscle shadows painted by hand (`INK` in `arms.py`, a vertex attribute `ink` that `shade.py` adds to the drawn shadows).
- The elbow comes to a point when it bends (owner: "it should [be] pointy at the elbow"): behind the joint the bony tip stays with the upper arm (`TIP` in `arm_weights`); an even blend bends like a hose.
- `tools/set_exe_icon.py` tries again while a virus scanner holds the new exe: two builds had failed there.

## Tests Performed
- `cloth_physics`, `living_body`, `locomotion`, `smooth_motion`, `shadow`, `roster` pass. Idles of all seven fighters captured at the ankles.
- Outline overlap with the sculpt: 95% front and back, 83 to 84% from the sides (the sixth drum and the feet, about 2 cm lower, count against it).

## Unresolved Issues
- Clothes still a little simpler than the sculpt (sleeve planes, vest folds); back of the hair less spiky.
- In the deepest lunge the knee still touches the back panel; lying on his back the ring goes into the floor.
- 28,000 triangles (Fire 13,600). Two of him cost 1 to 1.7 ms a frame on an RTX 2060, at most 1 ms more than two of the old Lightning (duel arena, 1080p, no effects).

## Recommended Next Steps
Published as version 6. Owner's next round on the model.
