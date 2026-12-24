# Match Flow

`ArenaMatch` (`scripts/arena/shared/arena_match.gd`): countdown → fight → slow-motion K.O. → round result → match end (Victory/Defeat, Rematch, Main Menu); pause menu on Esc. Rounds reload the scene (behind the `LoadingScreen` autoload, D55); score lives in MatchSettings. Online: round-ready handshake and rematch votes via Network.
Menu options (`MatchSettings`): game mode, player element, rival element (or random), difficulty (Easy/Normal/Hard), map, rounds to win, mid-fight element switching.

## Game modes (2026-12-10, D30)
`MatchSettings.GameMode`: **Duel** (1v1, any map), **Free-for-all** (`FFA_FIGHTERS` 4), **2 vs 2**, **3 vs 3**. Offline only (online and training are always duels: `active_mode()`); the extra seats are AI bots. Every map works (D32): the Grand Dojo opens its FULL area and uses its authored spawns; other maps get computed spawns (`ArenaMatch._computed_spawn`: a ring for FFA, two facing lines for teams, sized from the duel spawns, moved out of lava/water).
- `ArenaMatch._setup_multi_fighter`: instantiates `ai_fighter.tscn` bots as children of ArenaMatch (the arena root is still readying its children; bots are `PROCESS_MODE_PAUSABLE`), random elements, the chosen difficulty. `fighters` lists everyone (player, rival, bots).
- Teams: `HealthComponent.team_id` 1 (you + first bots) vs 2 (rival + rest); FFA leaves everyone at 0 (hostile to all). `DamageService.can_damage` and `AIFighterBrain._find_target` already respect teams. Bots wear a `TeamMarker` diamond (blue ally, red enemy).
- Spawns: dojo markers `SPAWN_FFA_01..08` (`DojoBuilder.ffa_spawn`) and `SPAWN_TEAM_A/B_01..03` (`team_spawn`), facing the map centre.
- Rounds: `_on_fighter_down` ends the round when your side (you alone in FFA) or every enemy is out; result text per mode. Score and match end as in duels.
- HUD (2026-12-11, D43; look and plates replaced by the ink HUD, D77, see [[HUD and Menus]]): no single "RIVAL" in these modes. `MatchHud.use_squads` hides the rival plate; `SquadPlates` (`scripts/ui/squad_plates.gd`) gives every enemy an equal compact plate stacked top right (team stripe, emblem tile, element name, health bar with damage trail, "OUT" when down; captioned ENEMY, or FOE in free-for-all) and stacks your allies under your plate (ALLY); the controls hint moves below them. Every fighter's ultimate shows the banner, captioned by side. `RosterPanel` removed. Verified by `modes_test`; screenshots `build/feel_preview/squad_hud_3v3.png`, `squad_hud_ffa.png`.
- Match setup: MODE picker first (offline); any map.
- Knocked out while teammates fight on: `SpectatorCamera` follows a living teammate. `OverheadBars` draws a health bar over every other fighter and a red chevron over bots targeting you.
- Round 1 opens with a `VersusBanner` (both sides' emblems, 1.7 s, own clamped clock because the first frames after loading have huge deltas). Verified by `modes_test` + `menu_flow_test`; screenshots `build/refine/modes_*.png`; not hand-played.
Verified by: `match_flow_test`, `duel_ai_test`, `modes_test`, online test.

## 1v1 variants (2026-12-11, D41)
- **King of the Hill:** `HillZone` (`scripts/arena/shared/hill_zone.gd`) at the ground point between the duel spawns: radius 4 m, ±2.5 m height. Alone on it fills your meter (18 s to full); two fighters = contested, no fill; meters never drain. Full meter → `ArenaMatch._on_knockout(winner, "SHRINE TAKEN")`; K.O.s still win rounds. `HillMeter` draws both meters under the score. Progress only while `active` (set with the fighters).
- **Element Draft:** `start_new_match` shuffles a deck per side; `player_round_element()` / `get_rival_element()` pick by round; `element_switching_allowed()` is false; versus banner every round.
- **Gauntlet:** 6 stages, one rival per element; `record_round` ends the run on the first loss or after 6 wins; health carries over (+`GAUNTLET_HEAL` 35 %, `player_carry_health`); `rival_difficulty()` climbs one step every two stages; HUD shows "Stage n of 6" (`MatchHud.set_stage`).
- Setup screen shows `MODE_HINTS` and hides Rival (Draft/Gauntlet), Length (Gauntlet) and Switching (Draft). Results add HITS and the saved record (`MatchSettings.record`, D42). Verified by `modes_test`; not hand-played.

## The Path: lessons (D92, 2026-12-23)
Main menu Training → lesson → fighter → Grand Dojo (`MatchSettings.lesson`, 0 to 5; -1 is free training). `ArenaMatch` adds `ThePath` (`scripts/training/the_path.gd`: one function per lesson, top to bottom) instead of the panels. `LessonDirector` has the pieces: `shot / close_up / wide`, `say`, `places`, `task(title, help, goals, drill)`; goals are fed by game signals, `drill` is what Master Oru does meanwhile (his AI is off except in the bout). Tab skips a scene. Finished lessons: `MatchSettings.lessons_done`. In lessons nobody runs out of health, elements can't be switched, and Oru has no stone plates until the bout. `lesson_test` plays each lesson with real key events (`-- --part=0..5 --element=0..6`).

**D94:** no "Now!" words on screen; the timing sounds and Oru's flash tell the moment ([[Audio]]). All lines and tasks are short plain sentences with fewer repeats; `PlainMoves` (`scripts/training/plain_moves.gd`) has one plain line per ability for lesson 5. Oru walks back to the middle when knocked more than 9 m away.

**D93:** Oru flashes 0.42 s before he strikes; lesson 1 asks for an answer after a perfect dodge, lesson 2 for the chase and the air string; he stands with his hands behind his back (`own_idle`). An Earth player gets a joke about sharing his face (`_same_face`).

## Training mode (developer, 2026-12-09, D21)
Main menu **TRAINING** → element select → straight into Stone Arena (`MatchSettings.training_mode`; `get_map_scene()` returns `MAP_SCENES[TRAINING_MAP]`; reset when the main menu loads). `ArenaMatch` (offline only) skips the countdown and adds `TrainingPanel` (`scripts/ui/training_panel.gd`); a knockout flashes K.O., refills both fighters and revives the fallen one's rig (`PlayerAnimationController.revive`) without scoring.
- Always on: damage readout top-right (last hit, combo hits/damage with a 1.6 s gap, DPS over 5 s, total; flags for active cheats).
- **Trials** (D42, `TrialsPanel`): per-element checklist on the left (dodge ×3, full combo, every ability, a 6-hit string, ultimate, 400 damage), resets on element switch, completion saved in `MatchSettings.trials_done`; hidden while F1 is open. Verified by `training_test`.
- **F1** dev panel (frees the mouse, pauses `PlayerInput`): rival element and behaviour (Fight Easy/Normal/Hard, Stand still), HP buttons for both (`HealthComponent.set_health`), refill rival HP after 3 s idle (default on), god mode, no cooldowns + full energy, infinite ultimate, fill ultimate, spawn extra AI fighters (rival team, removed 2 s after a K.O.) and training dummies, clear, speed 1x/0.5x/0.25x (`Engine.time_scale`, reset on exit), reset positions, reset stats. Player element: keys 1-6.
Verified by `training_test`; screenshots `build/phase1/`; not hand-played.
