# Match Flow

`ArenaMatch` (`scripts/arena/arena_match.gd`): countdown → fight → slow-motion K.O. → round result → match end (Victory/Defeat, Rematch, Main Menu); pause menu on Esc. Rounds reload the scene; score lives in MatchSettings. Online: round-ready handshake and rematch votes via Network.
Menu options (`MatchSettings`): player element, rival element (or random), difficulty (Easy/Normal/Hard), map, rounds to win, mid-fight element switching.
Verified by: `match_flow_test`, `duel_ai_test`, online test.

## Training mode (developer, 2026-12-09, D21)
Main menu **TRAINING** → element select → straight into Stone Arena (`MatchSettings.training_mode`; `get_map_scene()` returns `MAP_SCENES[TRAINING_MAP]`; reset when the main menu loads). `ArenaMatch` (offline only) skips the countdown and adds `TrainingPanel` (`scripts/ui/training_panel.gd`); a knockout flashes K.O., refills both fighters and revives the fallen one's rig (`PlayerAnimationController.revive`) without scoring.
- Always on: damage readout top-right (last hit, combo hits/damage with a 1.6 s gap, DPS over 5 s, total; flags for active cheats).
- **F1** dev panel (frees the mouse, pauses `PlayerInput`): rival element and behaviour (Fight Easy/Normal/Hard, Stand still), HP buttons for both (`HealthComponent.set_health`), refill rival HP after 3 s idle (default on), god mode, no cooldowns + full energy, infinite ultimate, fill ultimate, spawn extra AI fighters (rival team, removed 2 s after a K.O.) and training dummies, clear, speed 1x/0.5x/0.25x (`Engine.time_scale`, reset on exit), reset positions, reset stats. Player element: keys 1-6.
Verified by `training_test`; screenshots `build/phase1/`; not hand-played.
