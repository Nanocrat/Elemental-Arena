# Scene Architecture

- Main scene: `scenes/ui/main_menu.tscn` (title + character select over a live Valley backdrop).
- Fighters: `scenes/actors/player/player.tscn`, `scenes/actors/enemies/ai_fighter.tscn` (same parts, AI adds `AIFighterBrain`), `training_dummy.tscn`.
- Duels: `scenes/arenas/duel_<map>.tscn` = `<map>_environment.tscn` + Player + AIFighter + `ArenaMatch`. Valley/Caldera/Harbour environments hold a builder that generates the level in `_ready`; Stone Arena (`arena_environment.tscn`) is hand-made.
- Online: `scenes/arenas/online_duel.tscn` (`OnlineDuel` picks environment by map index, spawns `Fighter_<peer id>`).
- Training room: `scenes/arenas/test_arena.tscn` (used only by `*_visual_test` scenes). The player-facing training mode is Stone Arena + `TrainingPanel` ([[Match Flow]]).
- Abilities: `scenes/abilities/executors/`, `melee/`, `earth/`, `projectiles/`.
- Tests: `scenes/tests/` → [[Testing Strategy]].

Rounds reload the current scene (`ArenaMatch._reload_arena`); the score persists in MatchSettings.
