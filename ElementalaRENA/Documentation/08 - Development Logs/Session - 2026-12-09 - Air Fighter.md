# Session - 2026-12-09 - Air Fighter

## Objective
Remake Air, the last old player model, to the [[Character Art Direction]]: same principles as the other fighters, long hair tied in a ponytail.

## Investigation
- Started from `lightning_fighter.blend` (lean male body, same skeleton); hair method from Water (`wf_hair.py`).
- The UI's Air colour is pale sky white (`ELEMENT_COLORS`), so the palette moved from the old saffron to ivory / sky blue / slate.
- Owner feedback rounds: white hair, a robe instead of a wrap top, legs looked chunky (baggy trousers ~20% wider than Lightning's at thigh/knee, skirt flared like a bell), feet must match Lightning's (0.326 m).
- Live Blender MCP used for the iterations, with Lightning's meshes in the file as `REF_Lightning`.
- A blanket `lf_` → `af_` rename turned `calf_` into `caaf_` in the test poses; fixed (check for this when copying a fighter).

## Changes Made
- `tools/blender/source/air_fighter.blend` (scripts `af_anatomy/head/hair/clothing/armor/uv/rig/review.py`).
- `assets/characters/heroes/prototypes/air_fighter_proto.glb`; `player.tscn` Air slot → it.
- `match_flow_test` checks the player's Air is the remade model (`AF_Body`).
- [[Hero Models]], [[Decision Log]] D17, [[Current State]], [[Technical Debt]].

- Follow-up: in game the thighs cut through the wide front robe panels when running (panels blended pelvis→thigh only gradually). Front panels now follow their thigh almost fully below the sash (`af_rig.py`); verified with running/sprinting captures.

## Tests Performed
Blender review renders (idle, kick pose, head close-ups, side by side with Lightning); in-game screenshots from five angles; all 15 suites + online test (see [[Testing Strategy]]).

## Results
Air in game with white ponytail and robe; reads well under the toon shader.

## Unresolved Issues
- High kicks pass through the front robe panel (no cloth sim); small armpit skin gap.
- AI Air still the old rival model.

## Recommended Next Steps
Owner hand-plays all five remade fighters; then rival variants for the AI.
