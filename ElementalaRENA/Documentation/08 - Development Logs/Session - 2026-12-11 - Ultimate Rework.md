# Session - 2026-12-11 - Ultimate Rework

## Objective
Owner: rework the ultimates so each is unique, does something beyond a big chunk of damage, and has counterplay. Proposals approved in chat; prototype them all at once (owner tests them together). Make High Tide's waders visibly sink into the water. Nerf Lightning's Charge refill (it refilled too fast for the damage it adds).

## Changes Made (D44)
`UltimateDefinition.Style` slots were repurposed in place (stored ints unchanged): SUNFALL → **CRUCIBLE**, TIDAL_WAVE → **HIGH_TIDE**, THUNDERSTORM → **LIGHTNING_ROD**, NIGHTFALL → **MASQUERADE**. Resource files renamed (`fire_crucible`, `water_high_tide`, `lightning_rod`, `shadow_masquerade`); element `.tres` repointed. New fields: `ult_minor_damage`, `ult_end_radius`, `ult_caster_buff`, `copy_count` (the `night_*` fields are gone).
- **Fire — Crucible** (`CrucibleEffect`): 0.8 s glowing circle (r 9) around Fire, then a ring of `flame_patch` flipbooks. Standing in the flames: 25 + thrown outward (once per second). Fire inside: cooldowns x1.6. The ring shrinks to 2.5 m over 6 s and erupts for 45 on whoever is inside. Answer: dash out during the glow, or pay 25 to cross.
- **Water — High Tide** (`HighTideEffect`): a flood plane (r 13, 0.5 m deep, toon ripple shader like the Harbour pools) rises around Water. Enemies whose feet are under the surface wade via the existing `CharacterMovement.water_surface_y` slow, stay Wet, and their model sinks 0.32 m (`CharacterMovement.set_visual_offset` → `PlayerAnimationController._visual_y`). Water surfs: x1.35 speed, model lifted onto the water, `surf_wake`. For the last 1.5 s frost spreads (shader `frost`, `frost_crust`, cracks; a danger zone for the AI), then everyone grounded in it is frozen 1.8 s and takes 45. Answer: be airborne or on higher ground (terraces, Earth pillars).
- **Earth — Fault Line**: spires are now `StaticBody3D`s with a cylinder collider and stand 6 s (was 2.5), so knocked-back fighters splat on them.
- **Air — Typhoon**: `CycloneDefinition.form_seconds` (0.8 s, no pull, edge ring) and `hold_aloft`: caught enemies are held 2.4 m up by `CharacterMovement.hold_aloft` (not staggered, so they can attack), a hit on Air releases them (`Cyclone._on_source_damaged`) and they miss the slam; Air gets air jumps back inside (flies); the slam goes the way Air faces (aim it at a wall for a splat).
- **Lightning — Lightning Rod** (`LightningRodBolt`, `LightningRodMark`): a 38 m/s bolt (walls stop it) marks the enemy (8 dmg). A storm cloud grows over them for 3 s, crackling faster, then strikes for 85. A hit on Lightning sends it back (half damage, at least 1.2 s left, once). Under a roof the strike hits the roof instead.
- **Shadow — Masquerade** (`MasqueradeEffect`): smoke, Shadow steps into one of four formation slots (slot from the replicated aim), three copies of his skinned model (own materials, no shadow) move and animate with him. The real Shadow is the only one with a ground shadow. Enemy swings / projectiles / telegraphed areas pop copies; any hit on Shadow ends it with no Eclipse. After 5 s the copies rush the nearest enemy and the Eclipse spends Dread (80 at 4+, else 25). The AI commits to one guess (`AIFighterBrain._see_through_masquerade`) and re-guesses when that copy pops. Nightfall's darkening and buffs are gone.
- **Lightning Charge**: `gauge_rate` 22 → 8 per second of running (full in 12.5 s, was 4.5 s); Rail Shot (5 s cooldown) no longer doubles every shot.

## Tests Performed
`ultimate_test` rewritten (Crucible boost/eruption/crossing, High Tide wading/sink/Wet/surf/freeze, Fault Line spires stand, Typhoon forming/hold/not stunned/release/no slam), `lightning_test` (Lightning Rod mark, strike, return at half, Charge rate), `shadow_test` (Masquerade copies, no copy shadows, formation, pop, ended by a hit, Eclipse), `new_moves_test` (damage bands). Full run: see [[Testing Strategy]].

## Unresolved Issues
- Not hand-played; balance numbers are first guesses. No screenshots of the new visuals yet.
- Online: effects run on every peer, damage on the host. Lightning Rod's bolt and Masquerade's copy pops are decided per peer, so a near-miss can differ between machines; on clients the "hit Lightning / hit Air" release relies on the damage arriving (source unknown there). Not covered by the online test.
- Lightning Rod's roof check isn't tested (the duel arena has no roof). AI doesn't seek cover or jump for High Tide on purpose (it only flees the frost danger zone).
- High Tide's flood plane is flat: on sloped ground it can clip the terrain.
- Masquerade can't be ended early by Shadow (no recast).

## Follow-up 2026-12-12 (D45): homing autos, bigger autos, Masquerade shades, trials text
Owner: autos are hard to land; Fire/Lightning/Air autos look like small balls; every attack should home but a dodge should make it miss; Masquerade's copies should act on their own at much lower damage until the Eclipse crash; the trials say Shift for dodge (it's Alt).
- `AutoAim` (new, `scripts/combat/auto_aim.gd`): `BasicAttackComboController` passes every auto's aim through `AutoAim.assist` — an enemy within 25° of the aim and in reach (projectiles 26 m, melee `attack_range` + 1.5, Earth `target_range`) becomes the aim point (chest). Dodging fighters (`movement_mode` DASH, or untargetable: Shadow's Fade/Meld) are never picked.
- Projectile autos home: `AbilityDefinition.homing_turn_degrees` (120°/s on Air/Fire/Lightning autos); `ProjectileAbilityExecutor` locks the aimed enemy (`ElementalProjectile.home_on`); `_steer` turns velocity toward their chest and drops the lock for good once they dodge, go untargetable or are passed; `deflect` clears it.
- Bigger autos: `projectile_scale` x~1.4 (Air 1.05/1.25/1.6, Fire 1.2/1.3/1.5, Lightning 1.35/1.35/1.8); drawn flipbook, Air's sphere and the hitbox grow together.
- Masquerade: copies are `MasqueradeShade`s with their own retargeted model and AnimationPlayer (`PlayerAnimationController.make_animated_copy`, sharing the rig's clip libraries). Each runs at the nearest enemy, takes its own side, and throws Shadow's palm/elbow/kick string at 20% damage, no stun (`DamageService.apply_hit`, source Shadow, so they add Dread). Pop/end/Eclipse rules unchanged; at the end they crash into the enemy.
- Trials: "Dodge (Alt) 3 times".
Tests: `new_moves_test` (+assist picks/ignores, homing lands 12° off, a dodge breaks the lock and the shot misses, autos bigger), `shadow_test` (shades chase on their own, low damage, build Dread, own AnimationPlayer). Not hand-played; online, shades are simulated per peer (positions can differ); Water's whip and Earth's eruption only get the aim nudge (no in-flight homing).

## Follow-up 2026-12-12: Shadow's autos land and hit harder
Owner: Shadow's autos sometimes don't seem to hit and feel weak.
- Reach: palms/elbow 2.6 → 3.2 m, kick 3.0 → 3.4 m; `hit_radius` 0.5 → 0.8; palm/elbow cone 35° → 50°.
- Step-in (`MeleeAbilityExecutor._step_in/_update_step`, only basic melee autos = Shadow): when AutoAim locked an enemy 1.5 m to reach + 2 m away, Shadow steps toward them at 8 m/s for up to 0.22 s and the blow is held until they're in reach (a lunge); stops if they dodge or he's hit.
- Impact: `hit_feel` 1.8 / 2.0 / 3.0 (camera shake scales with it; the kick now plays the heavy hit sound), `hit_flipbook_scale` 1.4 / 1.4 / 1.6, Shadow element `hit_shake_scale` 1.3 and `hit_flash` 0.15 (like Lightning's). No hitstop (D40).
- `shadow_test`: reach/feel values, a palm at a rival 4.2 m away steps in and connects.

## Follow-up 2026-12-12 (D46): light ranged assist, Shadow hitstun, Shadow frailty
Owner: homing lands every shot; ranged autos should only be nudged (look at how other games do it). Shadow's melee should have some hitstun (not too much), the third hit a small knockback, and Shadow should take ~40% extra damage.
- Research: Halo's auto-aim ("magnetism") bends shots toward an enemy only inside a reticle radius and a "red reticle range"; Destiny 2's bullet magnetism uses a cone (aim assist stat = angle, range stat = depth) with distance falloff; Witchfire's write-up pulls the impact point toward the target only partway, so a shot can still miss. None publish angles, so the numbers are ours.
- `AutoAim` ranged path (`_ranged_assist`): projectile autos only get help for an enemy within **8°** of the aim, full strength to **12 m** fading to 0 at **20 m** (`ranged_strength`), and the launch is bent **half** the way (`RANGED_BEND`). In flight they curve at **35°/s** (was 120) x that strength, and only after an enemy in the same cone. Melee assist (Shadow, Water whip, Earth) unchanged (25°).
- Shadow hitstun: `AbilityDefinition.auto_knockback` / `auto_hitstun_seconds` let a basic attack opt out of D36's damage-only rule (`DamageService.apply_ability_hit`). Palm/elbow: 0.8 push, **0.45 s** stun — the gap between his blows landing is ~0.41 s (combo 0.33 s − palm impact 0.06 + elbow impact 0.14), so an on-time string is a true combo but a late press lets them out. Kick: **5.0** knockback, 0.3 s stun (~1 m shove, no knockdown), leaving the exchange about even.
- Shadow `damage_taken` 1.0 → **1.4**.
Tests: `new_moves_test` (5° off bent partway, 15° no help, falloff, 5° shot lands, 20° shot misses, dodge breaks the lock), `shadow_test` (stun vs gap, palm stuns then wears off, kick shoves ~1 m without knockdown, damage taken 1.4).
