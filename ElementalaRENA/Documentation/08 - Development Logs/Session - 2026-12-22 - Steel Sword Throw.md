# Session - 2026-12-22 - Steel Sword Throw

## Objective
Owner: Steel's combos should hit only slightly harder than the others, and his right click and passive should change because Momentum "doesn't seem to be working". From three directions the owner picked "Build Sword Throw" (D65).

## Investigation
Momentum's full bonus needed 24 m/s; sprint is 10 m/s and each swing slows him to 35 %, so it added about 1 damage to a 13-damage hit. His combo did 52 against 18-25 for the others.

## Changes Made
- Sword Throw (RMB), Temper (passive), autos 9 / 10 / 15. See [[Steel Design]].
- Wrecking Swing is always the roll; Anvil Drop has no speed bonus; Momentum Strike is now Sky Cleave.
- Rope swinging, `keep_air_momentum` and `refill_on_landing` removed.
- The AI throws, flies to the sword and spends Temper by playing normally.
- Riding the anvil down onto someone's head now slams at once instead of sliding off first.
- HUD: Temper bar with notches; a recast on the RMB tile reads RECAST so it doesn't run into the next label.

## Files Modified
`sword_throw_executor.gd`, `sky_cleave_*`, `steel_definition.gd`, `ability_controller.gd`, `damage_service.gd`, `character_movement.gd`, `steel_greatsword.gd`, the other Steel executors, `ai_fighter_brain.gd`, `match_hud.gd`, `steel*.tres`, and the steel, new_moves and online duel tests.

## Tests Performed
All 25 suites, online duel, online `ult 2 6`; in-game captures in `build/sword_throw_preview/`.

## Results
All pass (details and order in [[Testing Strategy]]). The online duel test found that a throw could hit an enemy right behind him; fixed.
The old flaky ride-down check also required Steel to be on the floor; he can come down on the rival, so it now checks only the damage.

## Unresolved Issues
Not hand-played; every number is a starting point. No own throw animation.

## Recommended Next Steps
Hand-play Steel against each element, then tune throw damage, cooldown and the Temper bonus.
