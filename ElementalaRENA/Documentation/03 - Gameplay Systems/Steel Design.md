# Steel Design

The seventh fighter (D56, owner 2026-12-15; swing rework D57, 2026-12-17; E/R/F rework D58, 2026-12-19). Steel is built around the grapple: he swings across the arena Spider-Man style, his hits scale with speed, and every move pays off the swing (Wrecking Swing hits what he swings through, Razor Orbit shreds on the way past, Anvil Drop makes cover and anchors in the open). Key 7. Tuning lives in `SteelDefinition`.

## Passive: Momentum
His hits deal up to **+50 %** damage, scaling with his speed (full at 24 m/s, roughly swing speed); standing still he hits for base damage. In the air he keeps his speed instead of slowing to run speed. The HUD's signature bar reads MOMENTUM (current speed). `ElementDefinition.momentum_*`, `keep_air_momentum`, `DamageService.momentum_scale` (applied on the attacker's machine; a hit the host replays is not scaled twice).

## Kit
| Slot | Move | What it does |
|---|---|---|
| Autos | Greatsword (D61, flow pass D63) | Slow and heavy: 13 / 15 / 24, landing 0.57 / 0.47 / 0.51 s after the click, 0.79 / 0.72 / 1.3 s per swing, reach 3.4 / 3.4 / 4 m, the third pushes (auto knockback 6). One continuous take cut into three: overhead diagonal, low sweep, rising diagonal; each swing carries him forward 0.8 / 1.05 / 1.3 m (stopping at half reach from the enemy) and the blade leaves a trail on the blow. Momentum still scales them. Drawn, he takes Mixamo's two-handed sword stance; 3 s after the last swing he sheathes it (the pack's draw played backwards) |
| Q | Shrapnel Fan | 5 blades in a 40° fan (6 each); they plant where they stop for 6 s; blades stuck high in walls are Grapple anchors |
| E | Wrecking Swing | On a rope: a spinning steel ball for the rest of the swing and 0.6 s after the fling (max 3.5 s); anyone within 1.7 m while he moves ≥9 m/s takes 8 (Momentum scales it) and is knocked along his path, once per cast. Off the rope: a 0.35 s rolling dash (18 m/s) that hits the same way. CD 8 |
| R | Razor Orbit | 4 blades circle him (r 1.8 m) for 4 s: 5 per cut, each enemy at most every 0.5 s; each blade stops one enemy projectile; his planted blades within 6 m join (max 8). Press again: launch the rest at the aim (piercing, 6 each). CD 10 |
| F | Anvil Drop | Placed (18 m): 0.6 s marker, then an anvil slams down (18, r 2.5 m, knockdown) and stands 5 s as solid cover and a Grapple anchor. From the air he rides it down: dive at 32 m/s, +0.4 × speed at the cast, the anvil lands beside him. CD 9 |
| C | Tether | Fire a cable (45 m/s, dodgeable) at an enemy: tied to the nearest wall/pillar/anvil (or a stake) for 4 s, cable at most 5 m (6). Steel passing through the cable at ≥10 m/s clotheslines them into the anchor (10) |
| RMB | Grapple | **Hold** to swing, **let go** to fling; **tap** to zip to exactly where the crosshair points (any surface, any height; with nothing in reach, 25 m along the aim). Pressed on the ground, the rope attaches only once the press outlasts the 0.2 s tap window, so a tap never hops him up first (2026-12-19). The anchor picks itself above and ahead of the aim; in the open a magnetic spike hangs in the air. Aim at an enemy to pull yourself to them (4). 3 charges, all back on landing |
| X | The Forge Wheel | Placeholder until Hammer Throw (then a Steel Web version) is tried: 12 blades ring the target and close in over 4 s; touching one 30 and thrown out, inside at the end 80; hits knock blades out |

## Swing physics
`CharacterMovement` rope mode: the rope keeps its length (no reeling), gravity is 1.35× while swinging, the stick pumps the swing (22 m/s²), speed caps at 34 m/s. Release flings: +20 % of speed forward and up by 4 + 15 % of speed; the air jump comes back. Jump also lets go; any stagger cuts the rope. Starting from the ground hops him into the first arc. Anchor search: 4 pitches × 5 yaws of rays above and ahead (plus the aim ray when aiming high), anchors must be ≥1.5 m above the hand and ≥4 m away; the highest, most forward hit wins. While roped he uses the floating pose and a wind loop.

## Counterplay
- The Tether cable is a visible projectile: dodge it. The leash lasts 4 s.
- Grapple swings are fast but readable (rope drawn to the anchor); a hit that staggers him drops him off the rope.
- Wrecking Swing glows (spinning blades) for the whole swing: get out of the arc, or stagger him off the rope.
- Razor Orbit is short range and each projectile eats a blade: shoot it down, then close in.
- Anvil Drop has a 0.6 s marker: step out. The anvil is cover for you too.
- Momentum: Steel standing still hits like anyone else; slow him or catch him on the ground.

## Implementation map
- Executors: `scripts/abilities/executors/{shrapnel_fan,wrecking_swing,razor_orbit,anvil_drop,tether,grapple,forge_wheel}_executor.gd`, helpers `steel_moves.gd`.
- Greatsword: `SteelGreatsword` (`scripts/vfx/steel_greatsword.gd`), added by `PlayerAnimationController` next to `HeatAura`. It shows the "Greatsword" of `steel_props.glb` slung on `spine_03`, or held rigidly in the right fist of the visible model (`PlayerAnimationController.get_model_skeleton()`, not the hidden animation source), placed on every `skeleton_updated`. `GRIP_AXIS` is the X Bot's own left-to-right fist line from the raw Mixamo data, averaged over all eight greatsword clips and mapped into Steel's hand frame; it matches Mixamo's own preview renders of the pack. `GreatswordGripIK` (a `SkeletonModifier3D` on the model skeleton) puts his left fist on the grip with two-bone IK; it fades in with the draw and out as the sheath starts. While drawn it draws a blade trail whenever the tip moves faster than 24 m/s (only the blows). It is drawn by `ability_started` (basic attacks and `steel_air_strike`), so online puppets draw it too. While drawn, `PlayerAnimationController.set_sword_stance` swaps in `mixamo/GS_Idle` / `GS_Run`. Sheathing plays `mixamo/GS_Sheath` (the pack's draw reversed). Swings (D63) are the pack's long "great sword slash" take baked as `mixamo/GS_Combo1` / `2` / `3` (frames 4-44 / 36-70 / 62-107, played at 1.35× / 1.2× / 1.15×). Each clip runs 8 frames past the next hit's start, and `attack_durations` fire a chained hit on exactly that frame, so the crossfade joins identical poses. The take's ~3 m of footwork comes back as `MeleeAttackDefinition.swing_travel` (`CharacterMovement.carry`). The autos use `EffectStyle.WEAPON` (no generic arc). The earlier `GS_SlashQuick` / `GS_Attack` / `GS_SlashWide` / `GS_SlashStep` / `GS_HighSpin` are still baked, unused.
- Anvil art: object `Anvil` in `steel_props.glb` (154 tris, approved 2026-12-19), built by `tools/blender/build_steel_props.py` (`--anvil` renders its preview); dark `AnvilIron` body, toon-shaded without rim light (`SteelShard.make_prop(name, rim)`) so its flat faces don't wash white. Solid box 2 × 1.3 × 1 m.
- Movement: `attach_rope` / `release_rope` / `is_roped`, `leash_to` / `release_leash` / `get_leash_anchor`, `request_zip` / `stop_zip`, `keep_air_momentum`.
- Charges back on landing: `AbilityDefinition.refill_on_landing` (AbilityController listens to `landed`).
- Planted blades: `SteelShard.planted_for()` (`scripts/combat/steel_shard.gd`).
- Look: `steel_fighter_proto.glb` (player) / `steel_rival_proto.glb` (AI) ([[Hero Models]]); splash art (D62): lounging on his planted greatsword, the kasa hiding his face (`tools/splash_capture`, Mixamo "Male Sitting Pose" baked as `mixamo/Pose_Lounge`).
- Removed in D58: Reel, Polarity, Crash Down (and `SteelMoves.yank` / `polarity_hit`, the `steel_tether` meta).
- Removed in D57: Magnetized (Magnet stacks), the Forged Blade sword stance and its five sword moves, Rail Ride, Recall. The stance mechanism (`AbilityDefinition.form`) stays in the code, unused ([[Technical Debt]]).

## Status
Prototype; the D56 kit was hand-played by the owner (2026-12-17: "stale", grapple the best part). D58 (Wrecking Swing / Razor Orbit / Anvil Drop) passes `steel_test` but is not hand-played yet. See [[Elements]].
