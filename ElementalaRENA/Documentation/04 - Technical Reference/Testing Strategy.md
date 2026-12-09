# Testing Strategy

Headless test scenes: `scenes/tests/<name>.tscn` + `scripts/tests/<name>.gd`; each prints `ok:` lines, a pass line, and exits 0 on success.

- **Automated suites (16):** ai_behaviour, air_basic_attack, basic_attack_combo, caldera, duel_ai, earth_eruption, elemental_abilities, harbor, lightning, match_flow, menu_flow, movement_rework, new_moves, ultimate, valley, water_melee_combo (`_test`).
- **Online:** `bash tools/run_online_test.sh <godot console exe>` (host + client processes).
- **Manual/visual:** `*_basic_attack_visual_test`, `wall_parkour_*_preview`.

```bash
GV=/c/Users/celci/Desktop/Godot_v4.4-stable_win64_console.exe
for t in ai_behaviour_test basic_attack_combo_test duel_ai_test earth_eruption_test elemental_abilities_test lightning_test match_flow_test movement_rework_test new_moves_test ultimate_test valley_test caldera_test harbor_test water_melee_combo_test air_basic_attack_test menu_flow_test; do $GV --headless --path . res://scenes/tests/$t.tscn; done
bash tools/run_online_test.sh $GV
```
Rules: run the relevant suites after a change; run everything (plus online) before calling work done. Visual work → [[Preview Screenshots]]. `menu_flow_test` covers the front-end flow (focus, Esc back, settings written); no HUD test.

## Latest run
2026-12-09 (balance batch two, uncommitted): **all 16 suites passed** (exit 0) and the **online test passed**.
2026-12-09 (balance batch, uncommitted): **all 16 suites passed** (exit 0) and the **online test passed**.
2026-12-09 (menu UI rebuild, uncommitted): **all 16 suites passed** (exit 0, incl. new `menu_flow_test`) and the **online test passed**.
2026-12-09 (new Air fighter, commit `7d970d0`): **all 15 suites passed** (exit 0) and the **online test passed**. Non-fatal noise: "resources still in use at exit", RID leaks in `movement_rework_test`, one `!is_inside_tree()` engine error in `lightning_test`.
On 2026-12-07 `duel_ai_test` failed once in a full run, then passed on reruns (see [[Known Bugs]]).
