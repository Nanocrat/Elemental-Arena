# Elemental Arena

Godot 4.4 third-person elemental arena fighter. Press **F5** to open the title screen. Pick an element, a rival and a match length (single round, best of 3 or best of 5), then fight an AI rival in `scenes/arenas/duel_arena.tscn`. Each round opens with a countdown and ends with a slow-motion K.O.; the match ends on a Victory or Defeat screen with a Rematch button. Each of the four elements (Fire, Water, Earth, Air) has a three-hit basic combo plus Q, E and R abilities. Hits carry knockback, hitstun, hitstop, camera shake and damage numbers. `scenes/arenas/test_arena.tscn` is kept as a training room with a dummy.

## Project organization

- `scripts/actors`: character locomotion and actor-side capabilities.
- `scripts/abilities`: resource definitions, loadouts, and per-activation executors.
- `scripts/elements`: independent element kit data.
- `scripts/combat`: aim context, health (with `team_id`), and the shared damage entry point (blocks friendly fire and self-hits).
- `scripts/ai`: AI fighter brain and aim provider; the AI drives the same movement/ability APIs as the player.
- `scripts/arena`: match flow (rounds, countdown, K.O., pause) and HUD.
- `scripts/game`: `MatchSettings` autoload (title-screen choices, score between rounds, saved settings).
- `scripts/ui`: title screen, settings panel and shared UI styling.
- `scenes/arenas/arena_environment.tscn`: arena geometry, lighting, sky, glow and fog, shared by the duel and the title screen.
- `scenes/`: reusable actor, ability, arena, and UI scenes.
- `resources/`: authored element, ability, actor, and structure resources.
- `assets/`: imported art, animation, audio, and visual effects.

Player input and AI should call `AbilityController` and `CharacterMovement`; neither should own ability rules. Ability definitions provide shared tuning and an executor scene. Executors implement their own activation lifecycle and call shared combat or movement APIs as needed. Element definitions only group a character's independent ability kit and identity.

Movement abilities use `CharacterMovement` modes and requests. Terrain abilities should instantiate bounded wall or pillar scenes with collision rather than deforming arena geometry. Elemental combinations and networking are not part of this foundation.

## Play the prototype

Open this folder in Godot 4.4 and press **F5**. `scenes/ui/main_menu.tscn` is the main scene. Running `duel_arena.tscn` directly (F6) starts a match with the default settings.

- **WASD:** move relative to the camera
- **Mouse:** rotate camera
- **Space:** jump. Air: press again to double jump, hold while falling to levitate
- **Shift:** sprint
- **Ctrl:** dodge/dash
- **Left mouse:** basic attack combo
- **Q / right mouse, E, R:** element abilities (cooldowns are per slot, so swapping elements does not reset them). Hold Q as Fire to keep breathing flame
- **Shift as Water:** ice skate; you carve turns and keep gliding after letting go
- **1-4:** switch element (Fire, Water, Earth, Air)
- **Esc:** pause menu (resume, settings, restart, main menu, quit)

Controller: left stick moves, right stick looks, A jumps, B dodges, X or RT attacks, LB/RB/Y are Q/E/R, LT sprints, the D-pad switches element and Start pauses. Mouse and stick sensitivity, invert Y and field of view live under Settings and are saved to `user://settings.cfg`.
- **Escape:** release the mouse; click the game window to capture it again

## Element kits

| Element | Basic combo | Q | E | R |
| --- | --- | --- | --- | --- |
| Fire | fire bolts | Dragon's Breath: held flamethrower that follows your aim | Flame Dash: dash that leaves burning ground | Inferno Nova: hop then a fire shockwave |
| Water | water whips | Riptide Lash: whip that hooks an enemy and reels them in | Tidal Surf: steerable surf that ends in a crashing wave | Geyser: delayed water column that launches the target |
| Earth | rocks ripped from the ground, then a boulder | Stone Wall: permanent, wall-runnable cover that blocks projectiles | Ground Shatter: rock eruption under the target | Seismic Slam: leap and slam into a ring of spikes |
| Air | air blasts | Gale Burst: cone blast that reflects projectiles; recoils you when airborne | Gust Dash: works in the air and refunds the double jump | Cyclone: travelling whirlwind that pulls, lifts and flings |

Air also gets a double jump and hold-to-levitate (`ElementDefinition.air_jumps` / `can_levitate`). Water can ice skate (`can_ice_skate`).

**Fire heat:** every Fire move adds heat (`AbilityDefinition.heat_cost`). Hotter means faster cooldowns, up to 2.5x at full heat. Reaching 100% overheats you: a vent blast hurts you and anyone nearby, and Fire attacks lock for 3 seconds while heat drains. The `Heat` group on `ElementDefinition` holds the tuning.

New abilities are data: create a resource from one of `DashStrikeDefinition`, `AreaBurstDefinition`, `CycloneDefinition`, `StoneWallDefinition`, `RockThrowDefinition`, `MeleeAttackDefinition`, `EarthAttackDefinition` or a projectile `AbilityDefinition`, then add it to an element. Its `Hit Reaction` group sets knockback, knockup, hitstun and hit feel, and its `AI` group sets the range band where the AI will use it.

## Animations

`PlayerAnimationController` retargets the Quaternius Universal Animation Library onto the character at runtime. It layers an upper-body one-shot on top of locomotion. Each `AbilityDefinition` names its clip with `cast_animation` (a UAL1 clip name, or `ual2/<clip>` for clips registered from UAL2) and its playback speed with `cast_animation_speed`. Hits play `Hit_Chest` and defeat plays `Death01`.

## Tests

Run any test scene headless, for example:

```
Godot_v4.4-stable_win64_console.exe --headless --path . res://scenes/tests/elemental_abilities_test.tscn
```
