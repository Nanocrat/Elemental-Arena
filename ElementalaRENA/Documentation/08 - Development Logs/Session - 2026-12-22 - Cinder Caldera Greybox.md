# Session - 2026-12-22 - Cinder Caldera Greybox

**Goal:** design the reworked Caldera, get the layout approved, build and test its greybox. Frostbound Harbour's design was made alongside by a subagent.

**Changed:** new `tools/blender/cinder_caldera/greybox.py`, `CinderCalderaBuilder`, `LavaChannel`, `cinder_environment.tscn`, `duel_cinder.tscn`, `cinder_test`. `LavaZone` split into shape and behaviour (`_over`, `_push`). The cliff boundary moved from the valley's builder to `GreyboxArenaBuilder`.

**Tests:** `cinder_test` (4 parts), `caldera_test`, `verdant_test` (greybox, and the ground half with `--art`), `dojo_test`, `stone_test`: pass. Full suites and exe not run: the map isn't in the game yet.

**Learned:** the first `cinder_test` passed while its lava list was empty, so it checked nothing; it now fails without two channels. Once it ran, it found a real trap under the arch.

**Next:** look preview of the Caldera; owner's answer on the Harbour layout. Notes: [[Cinder Caldera]], [[Frostbound Harbour]].
