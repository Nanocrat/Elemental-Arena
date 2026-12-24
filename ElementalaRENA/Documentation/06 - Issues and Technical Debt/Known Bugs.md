# Known Bugs

| Issue | Evidence | Status |
|---|---|---|
| `duel_ai_test` failed once in a full run, then passed twice | test runs, 2026-12-07 | Cause unknown (AI-vs-AI randomness suspected, unconfirmed) |
| `basic_attack_combo_test` "long wait permits a new combo" failed once in a full run, then passed 5/5 alone | test runs, 2026-12-11 | The test mixes hand-advanced combo time with real-time waits (0.4 s for the strike-frame release); likely a timing race under load. Map-independent (loads only the player) |
| `ai_behaviour_test` "alert AI dodges an incoming bolt" failed once in the 2026-12-11 full run (after autos moved to strike-frame release), then passed 4 reruns | test runs, 2026-12-11 | Cause unknown (AI dodge randomness suspected; the bolt now leaves ~0.36 s after the cast). 2026-12-12: one cause found (with homing autos, the AI's 25% double-jump evade got followed); the AI now rolls from homing shots, 6/6 passes |
| Owner (2026-12-11): REMATCH sometimes can't be clicked after a match | Not reproduced: a real-window repro (best of 3 with scene reloads, mouse click pushed on REMATCH) pressed it every time | Likely cause fixed: a pause menu open at match end (online it doesn't pause the game) covered the end screen and Resume captured the mouse with Esc then locked. The end screen now closes the pause menu, Resume never captures after the match, and the end screen keeps the cursor free. Watch for reports |
| Online: the host leaving ends the match (no host migration) and a dropped player can't rejoin mid-match (D49: clients leaving no longer end it); on a client, Lightning Rod's return and Typhoon's escape treat any damage to the caster as the victim's (can misfire in free-for-all) | D47, 2026-12-12 | Not tested over a real internet connection, only localhost processes |
| `caldera_test` "the AI crosses without stepping in the lava" failed once in a full run (D72), then passed 14/14 | test runs, 2026-12-22 | Cause unknown. The movement from before D72 passed 14/14 too, but both versions sometimes lose 15-17 HP on the way over, so the AI probably clips the lava between the test's 0.25 s samples |
| Online, 4 players on one busy computer: a player can be thrown out of a match while an arena loads, and a run of `online_multi_test` can hang | 2026-12-22: `teams 4` failed in several runs and hung once, `ffa 4` hung once (then 9/9 passes); commit `d826dbd` also failed once in 3 under added load | Cause not confirmed. In the logged case the host took about 10 s longer to load round 2 and the early clients lost their match scene, which fits a connection timeout. Not seen with one player per computer, which is untested |

Add entries with evidence; remove only when a fix is verified.

## 2026-12-22, from the bot fights and online work
- Fixed 2026-12-23 (D91): heavies and lights could swing past an enemy standing right in front, when the crosshair's spot lay to the side ([[Combat Architecture]], aim up close). Found by `lesson_test`, which plays with real keys.
- Fixed 2026-12-23 (D90): random crash (signal 11) when a fight closed during a move with a ground warning; a lambda in `TechniqueExecutor._warn` outlived its executor. 5 crashes in 55 short runs before, 0 in 112 after. Not reproduced in isolation, so the evidence is statistical.
- Fixed: Masquerade stepped Shadow through a wall and out of the map (`move_and_collide` now; `shadow_test`).
- Fixed 2026-12-22, AI: Fire overheated itself, frozen targets were never punished, channels were held to the end. Still open: Fire's autos land only 14-21 %, and Water's bot wins about 1 fight in 6.
- Open: bot fights average 36-39 s against the 60-90 s target.
- Open, online: a guard raised at the very last moment can still miss a host hit under lag; a remote flame stream is drawn level.
