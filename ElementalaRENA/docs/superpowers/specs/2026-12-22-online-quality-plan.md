# Online play: defects and order of work

Status: research only, 2026-12-22. No code changed. "Read" = confirmed by reading the code; nothing here has been reproduced in a running match yet.

## Defects
| # | Defect | Where | Confidence |
|---|---|---|---|
| 1 | Any peer can delete any node in the match scene: the smash message carries a node path and nothing checks it is breakable stone | `NetworkManager._smash_rpc`, `StoneWall.smash` | Read |
| 2 | Any peer can push, stun or knock down any fighter with unlimited values | `NetworkFighterSync._hit` | Read |
| 3 | A joining player's hit on a guarding or armoured target is reduced twice (theirs and the host's machine); Air's juggle bonus is likewise added twice | `DamageService.resolve_hit`: only the attacker's buff and Shatter check for a replayed hit | Read |
| 4 | Players 3 and 4 lose ultimate charge between rounds (only two are saved) | `ArenaMatch._ready`, `_on_knockout` | Read |
| 5 | A joining player's end-screen damage stats are likely empty: networked damage has no source | `HealthComponent.set_networked_health`, `ArenaMatch._track_stats` | Read, effect inferred |
| 6 | Leaving while the next round loads is not handled; a hung client blocks the round start for everyone | `OnlineDuel._ready`, `NetworkManager._on_round_ready` | Reported, not checked |
| 7 | Hit reports have no rate limit and only damage and distance are checked; replayed casts skip the ultimate-charge check | `NetworkFighterSync._report_hit`, `AbilityController.begin_remote_ability` | First part read, second reported |

## Order
1. **Lag and packet-loss test tool**, plus a failing test for each defect. No online test has any latency today.
2. **Fix defects 1 to 6.** For 3, keep the attacker's reduction and skip it on replay, as Shatter does.
3. **Host checks** (7): log first, enforce after real matches show no false alarms. Never a plain "only the host may push" rule: clients push each other legitimately.
4. **Feel under lag:** ping display, separate channels, smoother remote movement. Then whether a dodge on the victim's screen beats a hit on the attacker's (owner decision).
5. **"Host left" screen** instead of being dropped to the menu.
6. **Room codes through a relay** (owner decision: Steam account and fee, or a small server with a monthly cost).
7. **Rejoin at the next round** (after 6, which gives players a lasting identity).

Not recommended: host migration or a dedicated server. Large, and they add little to 1v1.
