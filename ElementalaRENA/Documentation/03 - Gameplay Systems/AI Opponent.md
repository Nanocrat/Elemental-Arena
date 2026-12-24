# AI Opponent

`scripts/ai/ai_fighter_brain.gd` + `scripts/ai/ai_aim_provider.gd`. Uses the player APIs. `_try_ability` picks abilities whose `ai_*` band fits the distance, scaled by difficulty aggression; dodges projectiles/telegraphs; chases via navmesh (waits for `navigation_ready`) or runs straight when clear; treats `terrain_hazards` as blocking.
Since 2026-12-22:
- **Heat:** Normal and Hard Fire skip any auto or move that would pass 92 % heat, use Heat Vent when hot, and hold only one channelled or charged move at a time (`_use`, `_update_held`). Charged shots are let go when full.
- **Openings** (`_target_opening`): knocked down, launched, frozen, rooted, or stunned with 0.4 s or more left. A ready ultimate waits `ultimate_patience` (0 / 2 / 4 s) for one, then goes anyway.
- **Melee swings:** dodged or guarded with `melee_reaction_chance` (0.03 / 0.15 / 0.35). Hard's projectile reaction is 0.65 (was 0.85).
- **Range:** bolts are fired from within 65 % of their flight. A bot's Lightning Rod turns after its target at `BOT_TURN_SPEED`.
- Open: Fire's autos still land only about 14-21 %.

**The duel (D88):** bots catch, throw heavies, finish a broken enemy, chase launches and break free, by difficulty.

**Signature moves (D89):** cast by range band like other abilities; `_follow_signature` makes the second press when the move's `follow_up()` says it pays. `_try_guard` uses Walk the Circle against incoming blows for Air.
Verified by: `ai_behaviour_test`, `duel_ai_test` (see [[Known Bugs]] for one unexplained failure).

**The D90 kits:** same range bands and `follow_up()`. An overheated Fire bot vents with Backdraft (`_cool_down`).

**Combat update (D93):** bots answer a stilled attacker, use the air string after a chase and cast the air ultimate when off the ground.

**Guard (D91):** bots raise a guard against a blow they won't parry (`guard_chance` 0.08 / 0.25 / 0.4 by difficulty). Overheating is gone, so `_cool_down` no longer triggers.
