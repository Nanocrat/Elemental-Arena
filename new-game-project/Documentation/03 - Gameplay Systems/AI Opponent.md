# AI Opponent

`scripts/ai/ai_fighter_brain.gd` + `scripts/ai/ai_aim_provider.gd`. Uses the player APIs. `_try_ability` picks abilities whose `ai_*` band fits the distance, scaled by difficulty aggression; dodges projectiles/telegraphs; chases via navmesh (waits for `navigation_ready`) or runs straight when clear; treats `terrain_hazards` as blocking.
**Never used by the AI** (verified: `ai_max_range = 0`): Counter Surge, Tide Guard, Blink.
Verified by: `ai_behaviour_test`, `duel_ai_test` (see [[Known Bugs]] for one unexplained failure).
