# Session - 2026-12-09 - Balance Batch Two

## Objective
Owner's second batch: anti-spam (knockdown cap, auto energy), kit reworks, wall movement, UI scaling.

## Decisions (owner)
- Empty auto energy locks autos out until refilled; Water E = Frost Field; ability cuts proposed first, not applied; wall-run clips may be fetched online (owner approved the uisco download).
- Fire autos build Heat; overheat stuns 2 s and deals 25.

## Changes Made
- `CharacterMovement`: `knockdown_hit_limit`, `register_down_hit`, `is_down_protected`, wake-up roll (`wakeup_roll_cooldown` 20 s), `is_frozen` guard kept, wall kick (`_try_wall_kick`, `_last_kick_normal`), 4-ray wall detection, `get_wall_run_normal`.
- `DamageService.resolve_hit` drops hits on protected downed fighters and counts down-hits.
- `AbilityController` auto energy (`try_spend_auto_energy`, `is_winded`); `BasicAttackComboController` rejects autos while winded.
- `SinkholeDefinition` gained `freeze_after_seconds` / `swirl_speed` (Frost Field); `HealExecutor` stops on damage; `BlinkExecutor` orb dash; `ChargeShotExecutor` icicle growth + frost; `ElementDefinition.overheat_stun_seconds`.
- HUD: stacked energy bars, CTRL wake-up slot, slots hide for missing abilities. `project.godot`: canvas_items stretch, expand aspect.
- Wall-run clips: downloaded uisco FBXs, `tools/blender/retarget_wall_run.py` (rest-delta retarget onto UAL1), `assets/animations/wall_run/wall_run.glb`, loaded as library "wallrun".

## Tests Performed
All 16 suites + online test. Tests updated for new tuning (combo timings, Earth damage, heal amount, Blink travel time) and Air's held jump in `valley_test`.

## Unresolved Issues
Ability cut list awaits approval; wall-run pack licence unconfirmed; nothing hand-played. See [[Technical Debt]].

## Follow-up: cuts and Mixamo moves
- Owner: keep Lightning and Air whole, Earth loses only Landslide; Fire Blaze Jump and Water Frostbind cut as proposed.
- Downloaded 8 Mixamo clips with the owner signed in (Front Flip, Roundhouse Kick, Hurricane Kick, Mma Spinning Back Kick, Jab, Cross Punch, Hook Punch, Uppercut); `tools/blender/retarget_mixamo.py` bakes them onto the UAL1 rig with a Mixamo-to-UE bone map, strips horizontal root travel. Screenshot check: `build/batch_preview/mixamo_moves.png`.
- Owner feedback: Fire punches looked off, roundhouse too long. Added Meia Lua De Compasso and MMA High Kick; `retarget_mixamo.py` can trim a clip around its strike (highest foot). Fire hit 3 = MMA High Kick, Air hit 1 = trimmed Roundhouse, Air hit 3 = Meia Lua. Side-by-side rendered with `--write-movie --fixed-fps 30`.
- Per-element idles: 5 Mixamo idles baked into `combat_moves.glb` (`Idle_<element>`, looped); `PlayerAnimationController._idle_for` picks one, falls back to UAL "Idle". Mixamo exports run one at a time per character (parallel requests returned the same file).
- Earth idle: owner disliked the Orc idle; three candidates rendered side by side (`build/batch_preview/earth_idle_options.gif`), owner picked "Ready Pose To Adjusting Stance".
