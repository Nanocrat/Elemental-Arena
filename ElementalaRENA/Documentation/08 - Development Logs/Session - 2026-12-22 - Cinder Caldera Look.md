# Session - 2026-12-22 - Cinder Caldera Look

**Goal:** the Caldera's finished look, for the owner to approve before hazards.

**Changed:** new `tools/blender/cinder_caldera/textures.py` and `art.py`, `shaders/caldera/`, `CalderaArt`, `cinder_art_environment.tscn`, `duel_cinder_art.tscn`; `show_art` in `CinderCalderaBuilder`; `--art` in `cinder_test`. Pictures in `build/cinder_caldera/look/`.

**Tests:** `cinder_test` passes in all 4 parts, with and without `--art`. GPU 7-10 ms at 2558x1438, below the valley. Full suites and exe not run: the map isn't in the game yet.

**Learned:** automatic LODs strip the vertex paint from flat meshes (details in [[Cinder Caldera]]). `verdant_art.glb` is still imported with LODs, so the valley's flat water may be losing its flow paint; not checked. `--fixed-fps 60` runs `cinder_test` in 27 s instead of 71 s with matching results.

**Also:** free-for-all spawns numbered in opposite pairs (1-4 were all on the west half; found by the Harbour subagent). [[Frostbound Harbour]]'s greybox was built by that subagent and rechecked here: `frostbound_test` passes, 216 checks.

**Open:** `AIFighterBrain._punish` runs straight at a knocked-down fighter and ignores the path map, so under a ledge the AI can press against the wall until they are up (reported by the subagent; the code does steer straight at them, not reproduced here). Check it against the lava at the hazard stage.

**Next:** owner's approval of the Caldera's look and the Harbour's greybox, then Caldera hazards and the Harbour's look.
