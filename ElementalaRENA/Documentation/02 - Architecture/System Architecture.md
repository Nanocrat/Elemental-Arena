# System Architecture

## Autoloads (`project.godot`)
| Name | Script | Role |
|---|---|---|
| GameClock | `scripts/game/game_clock.gd` | game-time milliseconds (`GameClock.now_msec()`): follows time scale, stops when paused; **use it for gameplay timers** (status effects, Fade, AI timing), the wall clock only for visual pulses and sound throttling |
| GameFeel | `scripts/combat/game_feel.gd` | knockout slow motion, camera shake, flashes, hit feedback (no hitstop, D40) |
| MatchSettings | `scripts/game/match_settings.gd` | menu choices, element/map registries, score across round reloads, `user://settings.cfg` |
| Sfx | `scripts/audio/sfx.gd` | named sounds, variants, 3D, music, buses (use via `Sound`) |
| Network | `scripts/net/network_manager.gd` | ENet lobby, rounds, rematch, hit routing |

## Layers
- Actors: `CharacterMovement` body + capability child nodes → [[Player Architecture]]
- Abilities: `.tres` data + executor scenes → [[Ability Architecture]]
- Combat: `DamageService`, `HealthComponent`, `StatusEffects`, projectiles, hazards → [[Combat Architecture]]
- Presentation: `PlayerAnimationController`, `ToonStyle`, `Vfx`, HUD → [[Animation Architecture]], [[Art Direction]], [[HUD and Menus]]
- Arenas → [[Arena Architecture]]; rounds → [[Match Flow]]
- Online → [[Networking Architecture]]

## Core rule (README, confirmed in code)
`PlayerInput` and `AIFighterBrain` drive the **same** APIs (`CharacterMovement`, `AbilityController`). Neither owns ability rules.

## Communication
- Signals for events: `AbilityController.ability_cast/ability_released/ability_recast/ultimate_cast/loadout_changed`, `HealthComponent.damaged/depleted`, `CharacterMovement.dodged/skidded/wall_splatted/knocked_down`, `ArenaMatch.round_ended`.
- Groups as contracts: `fighters`, `navigation_ready`, `terrain_hazards` (`crosses()`), `flammable_terrain` (`is_flammable()`).
- Node metadata for transient combat state: `counter`, `guard`, `damage_taken_bonus`.

## Complexity hot spots
`scripts/actors/character_movement.gd` (~1045 lines) and `scripts/actors/player_animation_controller.gd` (~1060 lines) carry many states. Change them in small steps and run the movement suites.
