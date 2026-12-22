# Steel Design

The seventh fighter (D56, owner 2026-12-15; E/R/F rework D58, 2026-12-19; Sword Throw and Temper D65, 2026-12-22). Steel is built around his greatsword: he throws it and flies to it, and landing it tempers the blade for one crushing ability. Key 7. Tuning lives in `SteelDefinition`.

## Passive: Temper (D65)
Each greatsword hit (autos, Sky Cleave, Sword Throw; `AbilityDefinition.sword_move`) fills one of three segments of the HUD bar. At three the blade glows and his next other ability deals **+40 %** damage and empties it. It fades 6 s after the last sword hit. The ultimate neither spends nor gets it, a cast that fails doesn't spend it, and hits on structures don't build it. `ElementDefinition.temper_*`, `AbilityController.add_temper` / `is_tempered`, `AbilityExecutor.damage_scale` (each executor multiplies its own damage).

## Kit
| Slot | Move | What it does |
|---|---|---|
| Autos | Greatsword (D61, flow pass D63, damage D65) | Slow and a little heavier than the others: 9 / 10 / 15 (34; the rest are at most 28), landing 0.57 / 0.47 / 0.51 s after the click, 0.79 / 0.72 / 1.3 s per swing, reach 3.4 / 3.4 / 4 m, the third pushes (auto knockback 6). One continuous take cut into three: overhead diagonal, low sweep, rising diagonal; each swing carries him forward 0.8 / 1.05 / 1.3 m (stopping at half reach from the enemy) and the blade leaves a trail on the blow. Drawn, he takes Mixamo's two-handed sword stance; 3 s after the last swing he sheathes it (the pack's draw played backwards) |
| Air LMB | Sky Cleave (was Momentum Strike) | Hold to wind up, release to lunge and slash: 8, up to twice that at full charge |
| Q | Shrapnel Fan | 5 blades in a 40° fan (6 each); they plant where they stop for 6 s |
| E | Wrecking Swing | A 0.35 s rolling dash (18 m/s) as a spinning steel ball: anyone within 1.7 m while he moves ≥9 m/s takes 8 and is knocked along his path, once per cast. CD 8 |
| R | Razor Orbit | 4 blades circle him (r 1.8 m) for 4 s: 5 per cut, each enemy at most every 0.5 s; each blade stops one enemy projectile; his planted blades within 6 m join (max 8). Press again: launch the rest at the aim (piercing, 6 each). CD 10 |
| F | Anvil Drop | Placed (18 m): 0.6 s marker, then an anvil slams down (18, r 2.5 m, knockdown) and stands 5 s as solid cover and a Tether anchor. From the air he rides it down: dive at 32 m/s, the anvil lands beside him. CD 9 |
| C | Tether | Fire a cable (45 m/s, dodgeable) at an enemy: tied to the nearest wall/pillar/anvil (or a stake) for 4 s, cable at most 5 m (6). Steel passing through the cable at ≥10 m/s clotheslines them into the anchor (10) |
| RMB | Sword Throw (D65) | 0.25 s wind-up, then the greatsword flies at the crosshair (45 m/s, 25 m, 8). It drops at the feet of the first enemy hit, or sticks where it lands, for 3 s. **Press again** (also while it flies) to fly to it at 30 m/s; **left click** calls it back to his hand before the blow; left alone it returns. A stagger ends the pull. The throw interrupts a swing. CD 7 |
| X | The Forge Wheel | Placeholder until Hammer Throw (then a Steel Web version) is tried: 12 blades ring the target and close in over 4 s; touching one 30 and thrown out, inside at the end 80; hits knock blades out |

## Counterplay
- The Tether cable is a visible projectile: dodge it. The leash lasts 4 s.
- The thrown sword is a visible projectile and glows where it sticks: that is where he will be. A hit that staggers him stops the pull.
- Wrecking Swing is a short straight roll: step out of its line.
- Razor Orbit is short range and each projectile eats a blade: shoot it down, then close in.
- Anvil Drop has a 0.6 s marker: step out. The anvil is cover for you too.
- Temper shows on his blade: when it glows, save your dodge for the next ability, or stay away for 6 s.

## Implementation map
- Executors: `scripts/abilities/executors/{shrapnel_fan,wrecking_swing,razor_orbit,anvil_drop,tether,sword_throw,sky_cleave,forge_wheel}_executor.gd`, helpers `steel_moves.gd`.
- Greatsword: `SteelGreatsword` (`scripts/vfx/steel_greatsword.gd`), added by `PlayerAnimationController` next to `HeatAura`. It shows the "Greatsword" of `steel_props.glb` slung on `spine_03`, or held rigidly in the right fist of the visible model (`PlayerAnimationController.get_model_skeleton()`, not the hidden animation source), placed on every `skeleton_updated`. `GRIP_AXIS` is the X Bot's own left-to-right fist line from the raw Mixamo data, averaged over all eight greatsword clips and mapped into Steel's hand frame; it matches Mixamo's own preview renders of the pack. `GreatswordGripIK` (a `SkeletonModifier3D` on the model skeleton) puts his left fist on the grip with two-bone IK; it fades in with the draw and out as the sheath starts. While drawn it draws a blade trail whenever the tip moves faster than 24 m/s (only the blows). It is drawn by `ability_started` of any `sword_move`, so online puppets draw it too. `set_thrown` hides it while `SwordThrowExecutor` flies its own copy; `set_glow` is Temper's glow on either. While drawn, `PlayerAnimationController.set_sword_stance` swaps in `mixamo/GS_Idle` and `run/Sword_Jog_Fwd` / `run/Sword_Sprint` (D72: the shared run with the idle's sword arms). Sheathing plays `mixamo/GS_Sheath` (the pack's draw reversed). Swings (D63) are the pack's long "great sword slash" take baked as `mixamo/GS_Combo1` / `2` / `3` (frames 4-44 / 36-70 / 62-107, played at 1.35× / 1.2× / 1.15×). Each clip runs 8 frames past the next hit's start, and `attack_durations` fire a chained hit on exactly that frame, so the crossfade joins identical poses. The take's ~3 m of footwork comes back as `MeleeAttackDefinition.swing_travel` (`CharacterMovement.carry`). The autos use `EffectStyle.WEAPON` (no generic arc). The earlier `GS_SlashQuick` / `GS_Attack` / `GS_SlashWide` / `GS_SlashStep` / `GS_HighSpin` are still baked, unused.
- Anvil art: object `Anvil` in `steel_props.glb` (154 tris, approved 2026-12-19), built by `tools/blender/build_steel_props.py` (`--anvil` renders its preview); dark `AnvilIron` body, toon-shaded without rim light (`SteelShard.make_prop(name, rim)`) so its flat faces don't wash white. Solid box 2 × 1.3 × 1 m.
- Movement: `leash_to` / `release_leash` / `get_leash_anchor`, `request_zip` / `stop_zip`. `NET_TEMPERED` streams the glow to online rivals.
- Planted blades: `SteelShard.planted_for()` (`scripts/combat/steel_shard.gd`).
- Look: `steel_fighter_proto.glb` (player) / `steel_rival_proto.glb` (AI) ([[Hero Models]]); splash art (D62): lounging on his planted greatsword, the kasa hiding his face (`tools/splash_capture`, Mixamo "Male Sitting Pose" baked as `mixamo/Pose_Lounge`).
- Removed in D65: Grapple and all rope swinging (`attach_rope`, `is_roped`), Momentum, `keep_air_momentum`, `refill_on_landing`. Still in git (`d826dbd`).
- Removed in D58: Reel, Polarity, Crash Down (and `SteelMoves.yank` / `polarity_hit`, the `steel_tether` meta).
- Removed in D57: Magnetized (Magnet stacks), the Forged Blade sword stance and its five sword moves, Rail Ride, Recall. The stance mechanism (`AbilityDefinition.form`) stays in the code, unused ([[Technical Debt]]).

## Status
Prototype; the D56 kit was hand-played by the owner (2026-12-17: "stale", grapple the best part). The owner then found Momentum didn't work in play (2026-12-22), hence D65. D65 passes `steel_test` and the online duel test but is not hand-played yet; its numbers are starting points. See [[Elements]].
