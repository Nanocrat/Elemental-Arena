# Testing Strategy

Headless test scenes: `scenes/tests/<name>.tscn` + `scripts/tests/<name>.gd`; each prints `ok:` lines, a pass line, and exits 0 on success.

- **Automated suites (22):** ai_behaviour, air_basic_attack, basic_attack_combo, caldera, duel_ai, earth_eruption, elemental_abilities, harbor, lightning, match_flow, menu_flow, movement_rework, new_moves, shadow, ultimate, valley, water_melee_combo, training, roster, dojo, modes, stone (`_test`).
- **Online:** `bash tools/run_online_test.sh <godot console exe>` (host + client processes).
- **Manual/visual:** `*_basic_attack_visual_test`, `wall_parkour_*_preview`.

```bash
GV=/c/Users/celci/Desktop/Godot_v4.4-stable_win64_console.exe
for t in ai_behaviour_test basic_attack_combo_test duel_ai_test earth_eruption_test elemental_abilities_test lightning_test match_flow_test movement_rework_test new_moves_test ultimate_test valley_test caldera_test harbor_test water_melee_combo_test air_basic_attack_test menu_flow_test shadow_test training_test roster_test dojo_test modes_test stone_test; do $GV --headless --path . res://scenes/tests/$t.tscn; done

**Pacing simulation (tuning tool, not a pass/fail suite):** `$GV --headless --fixed-fps 60 --path . res://scenes/tests/pacing_sim.tscn -- --rounds=2` plays every element pairing on Stone Arena with two Hard AIs (about 7 min) and prints round length, winner, damage and ultimates, then a per-element summary. `--only=<element>` plays just that element's pairings; env `SIM_BREAKDOWN=1` prints each fighter's damage per move (credited to the move started last), `SIM_TRACE=1` prints positions every 5 s. Judge pacing on **decided** rounds: some AI pairings never close in (timeouts at 180 s are AI passivity, not balance). It relies on `GameClock`, so every gameplay timer must use it (see [[System Architecture]]).
bash tools/run_online_test.sh $GV
```
Rules: run the relevant suites after a change; run everything (plus online) before calling work done. Visual work → [[Preview Screenshots]]. `menu_flow_test` covers the front-end flow (focus, Esc back, settings written); no HUD test.

## Latest run
2026-12-11 (Stone Arena art integrated as map 1, uncommitted): 20/22 suites passed on the first full run and the **online test passed**. `ai_behaviour_test` bolt trial failed on the new map: the non-reacting control AI's approach strafe drifted it out of the bolt's line (it only passed on the old map by RNG luck) → the control AI now stands still, like the Geyser trial's; passes. `basic_attack_combo_test` failed once, then passed 5/5 (timing flake, see [[Known Bugs]]). Exe rebuilt.
2026-12-11 (map skies D35 + Stone Arena greybox/breakables/side rails + `GreyboxArenaBuilder`, uncommitted): **all 22 suites passed** (exit 0, incl. new `stone_test`) and the **online test passed**; exe rebuilt.
2026-12-11 (Stone Arena breakable standing stones + stair/ramp side rails, uncommitted): `stone_test` passes 4/4 runs (adds break/regrow checks; before the rails a walk snagged on a ramp side about one run in three); `dojo_test` passes (shared `DojoBreakable`). Full suite + online run not done for this phase.
2026-12-11 (Stone Arena rework stage 3-4, uncommitted): new `stone_test` passes (markers, boundary, one jump onto the terrace, walks to every terrace face, AI closes in, 2v2 at the gates); `dojo_test`, `modes_test`, `match_flow_test` pass after the `GreyboxArenaBuilder` refactor. Full suite + online run not done for this phase (the new map isn't registered yet).
2026-12-11 (D34 refinement batch, uncommitted): **all 21 suites passed** and the **online test passed**; `elemental_abilities_test` Stone Skin now 5 %, `training_test` readout check scales by the random extra fighter's damage_taken; exe rebuilt.
2026-12-11 (D33 export slimming + AI fixes, uncommitted): **all 21 suites passed** and the **online test passed**; exe rebuilt (pack 121 MB).
2026-12-11 (polish batch D32, uncommitted): **all 21 suites passed** and the **online test passed** (new stone-smash phase); `match_flow_test` now waits for the versus intro and checks the recoloured Air rival; exe rebuilt. Pacing sim: 31/42 decided, mean 100.8 s.
2026-12-11 (hand-play fixes, D36, uncommitted): 21/22 suites passed and the **online test passed**; `ai_behaviour_test` failed its bolt-dodge check once, then passed 4 reruns ([[Known Bugs]]); exe rebuilt.

2026-12-10 (movement/Stone Command/Shadow/graphics/map cards/game modes, D29-D31, uncommitted): **all 21 suites passed** (new `modes_test`; `elemental_abilities_test` skips Stone Command, covered by `roster_test`; `shadow_test` wall-meld pitch now sampled as he surfaces, it raced its tween) and the **online test passed**; exe rebuilt.
2026-12-10 (Grand Dojo art pass 2 + layout v3 integrated, uncommitted): **all 20 suites passed** (`dojo_test` walks through the courtyard gate to the overlook, checks decoration collision) and the **online test passed**; exe rebuilt.
2026-12-10 (Grand Dojo art integration, uncommitted): **all 20 suites passed** (exit 0; `dojo_test` adds art loaded, greybox hidden, rack art swap; dojo builds in ~0.7 s) and the **online test passed**; exe rebuilt.
2026-12-10 (Grand Dojo hazard behaviour, D28, uncommitted): **all 20 suites passed** (exit 0; `dojo_test` now also covers braziers, breakable racks and the gong) and the **online test passed**. The online test doesn't hit racks or the gong (host-authoritative break/ring paths are untested online).
2026-12-10 (roster passes + minimal UI, D24, uncommitted): **all 19 suites passed** (incl. new `roster_test`) and the **online test passed**. `pacing_sim` (42 rounds): decided rounds mean 94.8 s / median 93.2 s (AI play, slightly above the 60-90 s target), 0.87 ultimates per decided round, no script errors after fixing a Shadow orb that outlived its caster (re-ran `shadow_test`).
2026-12-11 (lightning hit, D37): **21 of 22 suites pass** and the **online test passes**. `ai_behaviour_test` fails on "an alert AI dodges an incoming bolt that a non-reacting AI eats": the fire bolt misses even the non-reacting AI. It fails the same way with the D37 hit-path change undone, so it was already broken in the working tree (probably the D36 strike-frame delay; not investigated). `lightning_test` gained 9 hit-effect checks; `lightning_hit_visual_test` is a rendered (not headless) capture.

2026-12-10 (end of the owner-feedback Phases 0-5, uncommitted): **all 18 suites passed** (exit 0, incl. `training_test`) and the **online test passed**; the dodge-cooldown / wall-exit follow-up then re-ran `shadow_test`, `movement_rework_test`, `lightning_test`, `new_moves_test`, `match_flow_test`, `duel_ai_test` (pass). The online test doesn't exercise Shadow Meld, the orb or wall cling.
2026-12-09 (Shadow Phase 0, D20, uncommitted): **all 17 suites passed** (exit 0; `shadow_test`/`match_flow_test` re-run on the final HUD code) and the **online test passed**.
2026-12-09 (Shadow fighter, uncommitted): **all 17 suites passed** (exit 0, incl. new `shadow_test`; `menu_flow_test` re-run after the six-fighter menu fixes) and the **online test passed**. Shadow moves are not exercised by the online test.
2026-12-09 (balance batch two, uncommitted): **all 16 suites passed** (exit 0) and the **online test passed**.
2026-12-09 (balance batch, uncommitted): **all 16 suites passed** (exit 0) and the **online test passed**.
2026-12-09 (menu UI rebuild, uncommitted): **all 16 suites passed** (exit 0, incl. new `menu_flow_test`) and the **online test passed**.
2026-12-09 (new Air fighter, commit `7d970d0`): **all 15 suites passed** (exit 0) and the **online test passed**. Non-fatal noise: "resources still in use at exit", RID leaks in `movement_rework_test`, one `!is_inside_tree()` engine error in `lightning_test`.
On 2026-12-07 `duel_ai_test` failed once in a full run, then passed on reruns (see [[Known Bugs]]).
