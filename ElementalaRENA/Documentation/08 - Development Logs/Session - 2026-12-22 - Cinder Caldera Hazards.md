# Session - 2026-12-22 - Cinder Caldera Hazards

**Goal:** the approved hazards and element interactions on the new Caldera, for the owner to approve before life, light and sound.

**Changed:** new `CinderEruption`, `CinderBomb`, `CinderColumn`, `CinderVent`, `CinderElements`, `tools/blender/cinder_caldera/hazards.py`, `cinder_hazards_test`, `cinder_online_test`; `LavaChannel` rises, cools and melts; `lava` and `rock` shaders and `CalderaArt` extended. What every map's reactions share moved from `ValleyElements` to the new base `ArenaElements`; `react()` keeps its signature because `ColosseumElements` overrides it. Pictures in `build/cinder_caldera/hazards/`.

**AI:** `AIFighterBrain._punish` ran straight at a knocked-down fighter, through lava. It now follows the path map when the straight way is blocked, like the rest of its movement.

**Tests (frozen copy):** `cinder_hazards_test` 84 checks, `cinder_online_test`, `cinder_test` (all parts, with and without `--art`), `verdant_hazards_test`, `verdant_test`, `verdant_online_test`, `colosseum_test`, `ai_behaviour_test`, `duel_ai_test` all pass. GPU 9-10 ms at 1280x720 with three test runs going at the same time; not measured at 2558x1438 with hazards.

**Learned:** the first eruption (30 s in) broke `cinder_test`'s lava and walking parts, so that test now holds eruptions.

**Not done:** full suites and exe (the map isn't in the game yet), play by hand, free-for-all and teams on this map.

**Next:** owner's approval, then life, light and sound.
