# Testing Strategy

Headless test scenes: `scenes/tests/<name>.tscn` + `scripts/tests/<name>.gd`; each prints `ok:` lines, a pass line, and exits 0 on success.

- **Automated suites (17):** ai_behaviour, air_basic_attack, basic_attack_combo, caldera, duel_ai, earth_eruption, elemental_abilities, harbor, lightning, match_flow, menu_flow, movement_rework, new_moves, shadow, ultimate, valley, water_melee_combo (`_test`).
- **Online:** `bash tools/run_online_test.sh <godot console exe>` (host + client processes).
- **Manual/visual:** `*_basic_attack_visual_test`, `wall_parkour_*_preview`.

```bash
GV=/c/Users/celci/Desktop/Godot_v4.4-stable_win64_console.exe
for t in ai_behaviour_test basic_attack_combo_test duel_ai_test earth_eruption_test elemental_abilities_test lightning_test match_flow_test movement_rework_test new_moves_test ultimate_test valley_test caldera_test harbor_test water_melee_combo_test air_basic_attack_test menu_flow_test shadow_test training_test roster_test; do $GV --headless --path . res://scenes/tests/$t.tscn; done

**Pacing simulation (tuning tool, not a pass/fail suite):** `$GV --headless --fixed-fps 60 --path . res://scenes/tests/pacing_sim.tscn -- --rounds=2` plays every element pairing on Stone Arena with two Hard AIs (about 7 min) and prints round length, winner, damage and ultimates, then a per-element summary. Judge pacing on **decided** rounds: some AI pairings never close in (timeouts at 180 s are AI passivity, not balance). It relies on `GameClock`, so every gameplay timer must use it (see [[System Architecture]]).
bash tools/run_online_test.sh $GV
```
Rules: run the relevant suites after a change; run everything (plus online) before calling work done. Visual work → [[Preview Screenshots]]. `menu_flow_test` covers the front-end flow (focus, Esc back, settings written); no HUD test.

## Latest run
2026-12-10 (roster passes + minimal UI, D24, uncommitted): **all 19 suites passed** (incl. new `roster_test`) and the **online test passed**. `pacing_sim` (42 rounds): decided rounds mean 94.8 s / median 93.2 s (AI play, slightly above the 60-90 s target), 0.87 ultimates per decided round, no script errors after fixing a Shadow orb that outlived its caster (re-ran `shadow_test`).
2026-12-10 (end of the owner-feedback Phases 0-5, uncommitted): **all 18 suites passed** (exit 0, incl. `training_test`) and the **online test passed**; the dodge-cooldown / wall-exit follow-up then re-ran `shadow_test`, `movement_rework_test`, `lightning_test`, `new_moves_test`, `match_flow_test`, `duel_ai_test` (pass). The online test doesn't exercise Shadow Meld, the orb or wall cling.
2026-12-09 (Shadow Phase 0, D20, uncommitted): **all 17 suites passed** (exit 0; `shadow_test`/`match_flow_test` re-run on the final HUD code) and the **online test passed**.
2026-12-09 (Shadow fighter, uncommitted): **all 17 suites passed** (exit 0, incl. new `shadow_test`; `menu_flow_test` re-run after the six-fighter menu fixes) and the **online test passed**. Shadow moves are not exercised by the online test.
2026-12-09 (balance batch two, uncommitted): **all 16 suites passed** (exit 0) and the **online test passed**.
2026-12-09 (balance batch, uncommitted): **all 16 suites passed** (exit 0) and the **online test passed**.
2026-12-09 (menu UI rebuild, uncommitted): **all 16 suites passed** (exit 0, incl. new `menu_flow_test`) and the **online test passed**.
2026-12-09 (new Air fighter, commit `7d970d0`): **all 15 suites passed** (exit 0) and the **online test passed**. Non-fatal noise: "resources still in use at exit", RID leaks in `movement_rework_test`, one `!is_inside_tree()` engine error in `lightning_test`.
On 2026-12-07 `duel_ai_test` failed once in a full run, then passed on reruns (see [[Known Bugs]]).
