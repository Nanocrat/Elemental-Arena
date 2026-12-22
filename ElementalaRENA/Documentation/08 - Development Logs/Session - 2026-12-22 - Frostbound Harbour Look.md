# Session - 2026-12-22 - Frostbound Harbour Look

**Goal:** the Harbour's finished look over the approved greybox, for the owner to approve before hazards.

**Changed:** new `tools/blender/frostbound_harbour/textures.py` and `art.py`, `harbour_art.glb`, `shaders/frostbound/`, `FrostboundArt`, `frostbound_art_environment.tscn`, `duel_frostbound_art.tscn`; `show_art` in `FrostboundHarbourBuilder`; `--art` in `frostbound_test`, plus checks that the pieces the hazards will move sit where the greybox has them. Pictures in `build/frostbound_harbour/look/`. Details in [[Frostbound Harbour]].

**Tests:** `frostbound_test` passes in all 4 parts, with and without `--art`. GPU 7-10 ms at 2558x1438, the valley 12-14 ms in the same run. Full suites and exe not run: the map isn't in the game yet.

**Learned:** glTF turns v into 1 - v, so UVs used as signed distances must be turned back in the shader; `pow()` of the wrong sign gave NaN, drawn as a black slab. Offsetting a wall inwards at a bend folds it over itself: leave out the columns next to the corner.

**Open:** Lightning and Water effects are weak on thin ice in the sun (contrast 1.4 and 1.7). Not played by hand, and not tried in free-for-all, teams or online.

**Next:** owner's approval, then hazards.
