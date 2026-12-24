# Lightning v2 Implementation Plan

**Goal:** a separate Lightning v2 "storm runner" model with moving cloth and hair, ready for the owner to judge. **Spec:** `Documentation/10 - Plans and Specs/specs/2026-12-22-lightning-v2-design.md`

**Global constraints:** never overwrite `lightning_fighter.blend`, `lightning_*_proto.glb` or any Fire model; no commit until the owner says so; 65 body bones unchanged; `LF_*` material names unchanged; the game keeps the current Lightning until the owner approves.

**Review focus:** legs through the skirt in kicks and dashes, streamers through the back or the shoulder armour, streamers streaking after a blink (`ClothPhysics.reset`), alternate colours and the rival palette still applying, Fire unchanged by the shared kit.

- [ ] 1. `tools/blender/fighter_v2_kit.py`: the parts of `build_fire_v2.py` any fighter needs (body tables, hands, gloves, cloth panels, ribbons, hair locks, chains, weights, checks), run into the build script's globals like the hairstyle tables. `build_fire_v2.py` uses it. Check: Fire built before and after has identical vertices, faces, materials, weights and bones.
- [ ] 2. `tools/blender/build_lightning_v2.py` + `lightning_hair_styles.py`: reads `lightning_fighter.blend`, saves `source/lightning_fighter_v2.blend`. Check: the kit's asserts (every vertex weighted, at most 4 bones, 65 body bones).
- [ ] 3. `fire_faces.py` takes `--fighter=lightning` and gets Lightning's faces; Fire's output unchanged.
- [ ] 4. `tools/fighter_capture` takes `--element=`, so he plays his own idle and combo. Capture stills and motion; measure cloth points inside legs and torso, current against v2.
- [ ] 5. Owner preview in `build/lightning_v2/`: before/after, hairstyles, faces, motion clip.
- [ ] 6. **After approval:** model, rival, splash art, affected suites, exe, docs.
