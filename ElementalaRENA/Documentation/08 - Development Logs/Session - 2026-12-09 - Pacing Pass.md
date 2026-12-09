# Session - 2026-12-09 - Pacing Pass

## Objective
Phase 3 of the owner's plan: apply the approved [[Roster Design Philosophy]] (D22) game-wide. Free autos, slower rounds, rarer but stronger ultimates, auto cadence, Lightning's escapes, measured with a simulation instead of guesses.

## Investigation
- Autos dominated damage: a full 3-hit did 33-51 against 200 HP (Fire 50, Water 51, Earth 45 via `earth_rock_*`, which is the real Earth combo).
- Ultimate charge (0.5/dealt + 0.3/taken + 0.6/s) filled from one knockout's worth of damage; several ultimates did ≤ 55.
- **Bug found:** gameplay timers (blind, Night-blind cooldown pause, attack slow, Fade, AI evade/jump timing, knock blending, Training readout) used the wall clock (`Time.get_ticks_msec`). So they ignored hit-stop, slow motion, pause and Training's speed setting, and broke the fixed-fps simulation (a blind lasted ~8x longer in game time).
- Latent bug: `StoneWall.smash` typed a freed caster from metadata (script error when the caster was gone).

## Changes Made
- New autoload `GameClock` (`scripts/game/game_clock.gd`): game-time ms; gameplay timers switched to it (status effects, combo attack slow, Shadow Fade, AI brain, animation knock timing, Training panel). Visual pulses and sound throttling keep the wall clock.
- Fighters 200 → **280 HP**.
- Autos free for everyone (`auto_energy_cost` 0). Combo totals: Fire 28, Earth 28, Water 24, Lightning 19, Shadow 19, Air 15. Cadence: first two hits +10%, finisher +0.3 s recovery.
- Ultimate charge **0.5/s + 0.2 per damage dealt + 0.15 per damage taken** (first try, 0.4/0.15/0.1, gave 0.04 ults/round in the sim, so it was recalibrated).
- Ultimates: Sunfall 90, Tidal Wave 75, Fault Line 75, Eclipse 80 (25 without 4 Dread), Thunderstorm 16/strike, Eye of the Storm 30 final (Typhoon rework later).
- Lightning: 1 dodge charge.
- `StoneWall.smash` checks the raw metadata before typing it.
- New tool `pacing_sim` (`scenes/tests/pacing_sim.tscn`).

## Files Modified
`project.godot`, `scripts/game/game_clock.gd` (new), `scripts/abilities/ability_controller.gd`, `scripts/combat/status_effects.gd`, `scripts/actors/basic_attack_combo_controller.gd`, `scripts/actors/player_animation_controller.gd`, `scripts/ai/ai_fighter_brain.gd`, `scripts/vfx/shadow_fx.gd`, `scripts/ui/training_panel.gd`, `scripts/combat/stone_wall.gd`, `scenes/actors/player/player.tscn`, `scenes/actors/enemies/ai_fighter.tscn`, element `.tres` (earth, air, lightning, shadow), basic attack and combo `.tres` for all six, five ultimate `.tres`; tests `new_moves_test` (new pacing-rule checks), `basic_attack_combo_test`, `air_basic_attack_test`, `lightning_test`, `ultimate_test`, `duel_ai_test`, `elemental_abilities_test`; `scripts/tests/pacing_sim.gd` + scene (new).

## Tests Performed
Touched suites (14 of 18) pass. `pacing_sim` 42 rounds before and after:
| | Before | After |
|---|---|---|
| Decided rounds, mean / median | 42.6 / 37.3 s | **77.1 / 75.7 s** |
| Ultimates per decided round (both fighters) | 0.53 | 0.81 (first ult ~50-90 s) |
| Timeouts (AI passivity) | 12 | 16 |

## Results
Rounds are in the 60-90 s target in AI play. Exe rebuilt.

## Unresolved Issues
- AI-vs-AI win rates aren't meaningful yet: some pairings stay passive, and the Air and Lightning AIs won 0 of 14 after the change (Water 71%). Hand-play and the Training readout must confirm per-fighter balance; the per-fighter passes adjust each kit.
- Ability (non-auto, non-ult) damage is unchanged; it's relatively ~30% weaker because of the higher HP. Revisit per fighter.
- Signature gauges (Fortitude, Breath, Charge, Umbra) not built yet; the old Auto Energy fields are unused.
- Full suite run (valley, caldera, harbor, menu) + online test pending until the phases end.
- Not hand-played.

## Recommended Next Steps
Phase 4: Shadow rework (Meld + Umbra, RMB charge orb, the Double mirroring everything, martial-arts combo with animation previews).
