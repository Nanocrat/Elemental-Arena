# Known Bugs

| Issue | Evidence | Status |
|---|---|---|
| `duel_ai_test` failed once in a full run, then passed twice | test runs, 2026-12-07 | Cause unknown (AI-vs-AI randomness suspected, unconfirmed) |
| `basic_attack_combo_test` "long wait permits a new combo" failed once in a full run, then passed 5/5 alone | test runs, 2026-12-11 | The test mixes hand-advanced combo time with real-time waits (0.4 s for the strike-frame release); likely a timing race under load. Map-independent (loads only the player) |
| `ai_behaviour_test` "alert AI dodges an incoming bolt" failed once in the 2026-12-11 full run (after autos moved to strike-frame release), then passed 4 reruns | test runs, 2026-12-11 | Cause unknown (AI dodge randomness suspected; the bolt now leaves ~0.36 s after the cast) |

Add entries with evidence; remove only when a fix is verified.
