# Known Bugs

| Issue | Evidence | Status |
|---|---|---|
| `steel_test` "the ride-down slam hits the enemy below" failed 5 runs in a row alone, then passed in the full run (Steel ends 1.6 m up, sliding off something, not on the floor) | test runs, 2026-12-19 (playtest batch) | Flaky. Also failed with the new altitude cap disabled and the batch doesn't touch Anvil Drop, so it came from earlier uncommitted work. Not investigated |
| `duel_ai_test` failed once in a full run, then passed twice | test runs, 2026-12-07 | Cause unknown (AI-vs-AI randomness suspected, unconfirmed) |
| `basic_attack_combo_test` "long wait permits a new combo" failed once in a full run, then passed 5/5 alone | test runs, 2026-12-11 | The test mixes hand-advanced combo time with real-time waits (0.4 s for the strike-frame release); likely a timing race under load. Map-independent (loads only the player) |
| `ai_behaviour_test` "alert AI dodges an incoming bolt" failed once in the 2026-12-11 full run (after autos moved to strike-frame release), then passed 4 reruns | test runs, 2026-12-11 | Cause unknown (AI dodge randomness suspected; the bolt now leaves ~0.36 s after the cast). 2026-12-12: one cause found (with homing autos, the AI's 25% double-jump evade got followed); the AI now rolls from homing shots, 6/6 passes |
| Owner (2026-12-11): REMATCH sometimes can't be clicked after a match | Not reproduced: a real-window repro (best of 3 with scene reloads, mouse click pushed on REMATCH) pressed it every time | Likely cause fixed: a pause menu open at match end (online it doesn't pause the game) covered the end screen and Resume captured the mouse with Esc then locked. The end screen now closes the pause menu, Resume never captures after the match, and the end screen keeps the cursor free. Watch for reports |
| Online: the host leaving ends the match (no host migration) and a dropped player can't rejoin mid-match (D49: clients leaving no longer end it); on a client, Lightning Rod's return and Typhoon's escape treat any damage to the caster as the victim's (can misfire in free-for-all) | D47, 2026-12-12 | Not tested over a real internet connection, only localhost processes |

Add entries with evidence; remove only when a fix is verified.
