# VFX Revamp — Design

_2026-12-22. Owner-requested. Status: draft for owner approval._

## 1. Intent

The owner finds every effect "too cartoonish… flat and 2D animated". They want **AAA, Arcane / Riot-style effects**: a mixed-media look (3D mesh effects carrying painterly hand-painted textures, plus crisp 2D hand-drawn accents) that gives Elemental Arena its own identity. Every ability of every element gets its own fully polished, well-animated effect that **matches its hitbox and its animation**. Examples the owner gave:
- Shadow E (Meld) reads as an empty hole; it should show a faint smoky shadow aura.
- The fireball looks cartoonish and 2D in flight.
- Water whips look weird and don't follow the animation.

"Refine it to perfection": replace **every single effect** — no current effect survives as-is. References are inspiration only; every effect is our own.

## 2. Goals, non-goals, anti-goals

**Goals**
- G1. One shared VFX toolkit (shaders, meshes, textures, helpers) every element builds on, so the seven elements read as one game.
- G2. Every effect listed in §7 replaced: autos 1-3, all slotted abilities (Q/E/R/F/C/RMB, air variants), ultimate, passives/statuses, plus shared layers (cast, wind-up, hit, mark, movement FX: dodge, double jump, wall run, landing).
- G3. Visual = gameplay: the effect's body is the hitbox size/shape; it appears at the bone that performs the move (hand/foot/weapon), on the strike frame; it shows direction; it never promises more reach than it has (Riot "Clarity" rules).
- G4. Mixed 2D + 3D look (§4).
- G5. Hit feel: per-hit impact layered by strength; a fair hit freeze (§6); one-frame impact flash on heavies.
- G6. Online: every peer sees the same effects, including hit effects (today clients miss most).

**Non-goals**
- No gameplay/balance changes, except where the visual and hitbox disagree and the owner picks which wins (see §5 rule 3) and the hit freeze.
- No character model, animation-clip or movement/camera changes (another agent owns movement/camera).
- No new abilities.

**Anti-goals (failure even if it "works")**
- Effects that look flat, sprite-like, or "Flash-cartoon".
- Visual clutter that hides fighters or telegraphs; bloom that washes the toon characters.
- Effects drifting from the hand or firing before the arm moves.
- Frame drops in 2v2/3v3 with six fighters.
- A hit freeze that lets attackers chain freely or feels sluggish (the reason D40 removed hitstop).

## 3. Constraints

- Godot 4.4 Forward+, GDScript, static typing, `##` docs; data in `.tres`, behaviour in executors (Coding Standards).
- **All visible geometry made in Blender** (exported GLB, rebuildable from a committed script under `tools/blender/` or committed `.blend`). No Godot primitive meshes for visible effects. Quads/particle billboards that only carry a texture are allowed as particle draw passes but their mesh should still come from the Blender effect-mesh library where practical.
- Textures: our own painted/generated ones (Blender renders + scripts). **Owner exception 2026-12-22:** licensed third-party VFX textures (CC0 / CC-BY with credit) are allowed when they help; record source + licence in `assets/vfx/CREDITS.md`. No unverified third-party tools.
- Owner sees **previews before art goes in** (timed captures / sheets), and approves the style on Fire before the rollout.
- Commit only when the owner says "commit". Rebuild the exe at the end.
- Another agent is editing `character_movement.gd`, `player_animation_controller.gd`, `player_input.gd`, `third_person_camera.gd`, `basic_attack_combo_controller.gd`. The VFX work does not edit these until that agent is done; the hit freeze waits for that (my call, §8).
- Tests that reference effect node names/APIs (`feel_test`, `lightning_test`, `elemental_abilities_test`, `new_moves_test`, `water_melee_combo_test`, `shadow_test`, `steel_test`, `roster_test`) are updated alongside, never deleted to pass.

## 4. The look: mixed 2D + 3D

Every effect is a stack of layers (recipe from Riot/80.lv research):

| Layer | What | Medium |
|---|---|---|
| Underlay | dark smoke / soot / ink behind the glow so bright reads bright | painted erosion texture on Blender puff/ribbon mesh, `blend_mix` |
| Core | small, near-white, HDR emissive (only cores exceed glow threshold) | 3D mesh, steady |
| Body | the silhouette; **equals the hitbox** | Blender mesh (shell, cone, arc, ribbon, ring, column) with two panning painted noise textures, alpha erosion, gradient-map ramp, optional vertex wobble |
| Edge | fresnel or erosion "burn" rim in the element's dark hue | shader on body |
| 2D accents | hand-drawn flipbooks on **held frames (12 fps, stepped)**: sparks, stars, smears, impact shapes, small puffs | GPUParticles3D with flipbook, sharp shapes |
| Particles | embers/droplets/grit/shards that follow the motion and linger after the body | GPUParticles3D (Blender mesh draw passes for 3D debris) |
| Distortion | heat haze, water refraction, shockwave | screen-texture shader on a Blender ring/sphere, max ~2 alive |
| Light | short OmniLight3D at cast and impact | |
| Ground | decal (scorch, wet, crack, ink) fading 1-3 s; telegraphs drawn at exact hit radius | Decal |

### Owner references (`references/vfx/`, 2026-12-22) — the target look
Stylized anime/painterly, richly layered, never flat:
- **Value contrast:** white-hot core → saturated orange → deep red / near-black edge.
- **Dark elements inside bright ones:** charcoal flakes in the fireball, grey toon smoke behind fire rings, rock chunks in impacts.
- **Constant internal flow:** flame ribbons swirling through the body; references run ~20-33 fps, smooth, not choppy.
- **Long stretched streaks:** sparks and embers as velocity-aligned thin lines; long trailing tails.
- **3D shell with an eroded painted surface:** the fireball is a half-dome eaten into cell-like holes, with a flowing red streaked tail (`fire/4a713bf4…jpg`).
- **Cel-shaded smoke:** grey smoke with flat light/shadow bands, matching `ToonStyle`.
- **Hit impacts:** sharp white shard starbursts with one long spike and thin dark lines; pop in ~0.1 s, scatter and fade by ~0.6 s (`general/`). The `hit impact2.gif` is watermarked — reference only, nothing copied.

- **Anime combat burst language** (YouTube "Combat VFX Pack" by LX Studios, `krxuAB4NCoE`, 64 s, all frames studied; contact sheets kept in `references/vfx/general/lx_combat_pack_frames/`): hard-edged faceted **3D shard meshes** rather than soft sprites; one saturated colour per move over a near-white emissive core; every hit layered as (1) contact flash/star, (2) radial shards/spikes, (3) thin streak sparks, (4) dark debris chunks that fall and linger, (5) optional ground crack/decal; impacts pop 0.3-0.6 s, debris a little longer. Useful archetypes: crescent slash with white edge (Steel autos), slash wave with crackling arc (Lightning), crossing flurry lines (Air), glowing-edged faceted rock burst (Earth heavy hits), spike ring slam (Water/ice), fissure with fire, smoke and ember cracks (Fire), crystal launcher spike (Earth/Updraft), violet ink smear dash with dark petals (Shadow dash/Meld), thin spear line + hit flash (Lightning autos), white-gold clash star (Counter Surge, parries), swirling ground ring + tendrils (ultimates). Looping ambients (bonfire, lava vent, storm cloud, rift tear, smoke pillar) inform status auras. Style reference only: no effects, names or assets copied.
- **Fire moveset** (YouTube "Fire Moveset Showcase" by Pew, `wauPbM7qSWE`, 73 s; sheets in `references/vfx/fire/pew_fire_moveset_frames/`): warm, narrow palette (white-hot / pale-yellow core → amber → orange edge; deep red only in trailing tails; black smoke as accents) so fire reads "hot", not "red"; curling flame tongues and crescent licks with a bright white rim; every impact = white star glint → crescent arcs wrapping the burst → ember streaks → a few dark debris chunks → a lingering smoke puff that wisps away; burning ground patches linger for seconds; autos show a small quick flame burst at the fist on each punch (third hit: crescent-arc burst); a ground fire ring for vents; a billowing hand-drawn fireball with white-hot core and white rims for finishers. A blue-white flame shift marks a charged/empowered state: used for Blazing Orb at full charge and Kindle's buff (my call).
- **Steel greatsword slash** (owner: "something like this when he swings, angled properly… not the same colour"; YouTube "How to Make Slash VFX" by Twist VFX, `zlKdwujvP2A`, first 12 s; frames in `references/vfx/steel/twist_slash_frames/`): per swing, ~0.2 s wind-up where the blade glows with 2-3 thin ribbons off the tip → on the blow a big crescent fan (~2.5-3× body width) of layered ribbon strands, white-hot leading edge, pale steel-blue body, dark gunmetal/navy strands inside for depth, brief white flash → the arc keeps rotating in the swing direction and splits into 3-5 thin strands with a bright head and fading tail (~0.2 s) → fades to one or two faint arcs (total ~0.5 s); light grey wind ring on the ground (~1 s), star sparkles in the arc, metal flecks (not leaves). The arc follows each swing's **actual blade plane and direction** (sampled from the blade's base/tip motion), alternating sides through the combo; auto 3 gets the largest arc. Existing blade trail stays as the thin inner core. Arc reach matches the hit range (3.4 / 3.4 / 4.0 m). Part 2, Steel.
- **Shadow is inky** (owner): liquid ink that spreads, drips, splatters and bleeds into smoke; glossy black-violet body with thin bright violet/crimson edges; ink tendrils and splat decals; Shadow Meld's aura is ink-smoke rising off a spreading ink pool.

The 2D/3D contrast is deliberate: 3D bodies and painted flows move smoothly at full frame rate; snappy 2D frames (≈20-24 fps) are used only for impact shards/sparks; smoke is painted and cel-shaded (not photoreal) and erodes out. Colour by value hierarchy: white core → saturated mid → dark hue-shifted edge, via one ramp per element.

Timing for every move: **anticipation** (gather on the hand, 2-4 frames or the clip's wind-up) → **cast/release** on the strike frame → **travel/active** (body visible exactly while the hitbox is live) → **impact** (~0.1 s flash and burst) → **dissipation** (erode out 0.3-0.8 s, secondary bits last).

### Toolkit (G1) — the builder decides internal structure
- Shaders: `vfx_erosion` (erosion + panning noise + ramp + fresnel + vertex wobble + soft depth fade + blend mode variants), `vfx_flipbook` (stepped frames, erosion), `vfx_distort`, `vfx_ink` (Shadow), shared uniform conventions so a `.tres` material preset per layer per element is just parameters.
- Blender effect-mesh library (one script, one GLB): shells, cones, half-domes, slash crescents (several arcs/thicknesses), swirl ribbons, rings, shockwaves, beams, columns, spikes/shards, rock chunks, smoke puffs, whip/tendril segment strip.
- Texture set: erosion/noise sheets, painted smoke and flame sheets, 2D accent flipbooks (sparks, stars, smears, droplets, embers, ink splats, metal glints), per-element gradient ramps.
- Runtime: a pooled effect spawner (effects defined as data — a `.tres` "VfxRecipe" or `PackedScene` per effect, builder's call), bone-attached trails (hand/foot/weapon sockets via BoneAttachment3D), a hit-impact system scaled by hit strength, glow tuned so only cores bloom.
- Every hit, including <6 damage, gets an impact (scaled small → large); Steel gets one.

## 5. Gameplay-accuracy rules (G3)

1. Spawn from the bone that performs the move (hand_l/r, foot_l/r, weapon tip), sampled on the strike frame — never a fixed offset from the origin when a bone exists.
2. Projectile/area body size = collider/hit radius; cone visuals cover exactly range × half-angle; telegraphs = exact radius; active visuals live exactly as long as the hit window.
3. Where today's visual and hitbox disagree, the **visual is changed to match the hitbox**. If a hitbox itself is clearly wrong for its animation (e.g. Water sweep direction opposite the arm, Riptide Lash from the wrong hand/before the arm moves, Earth rocks never touching the hand, kicks emitting chest-height balls), the hitbox's origin/timing/direction is fixed to follow the animation with damage, size and range unchanged, and the change is listed in the element's preview (owner answer 2, §9a).
4. Water whips are driven from the hand bone each frame and timed to the clip (cock → snap → retract), drawn at hit thickness.
5. Shadow Meld: a faint, sustained, upward-eroding smoky aura + soft ink pool (no hard disc), readable as "a shadow is here".
6. Effects that suggest an area must hit that area (or be redrawn): Lightning Rod marker, Overcharge ground blast, Forge Wheel decal/crush ring.

## 6. Hit feel (G5)

- **Impact tiers** by damage (light / medium / heavy / ultimate) scale burst size, sparks, light, shake, decal.
- **Hit freeze (fair hitstop)**, reverses part of D40 at owner's request ("make it fair and balanced and not unfun"):
  - Light autos ~3 frames (50 ms), heavies / combo enders ~6-7 frames (~110 ms), ultimates/finishers ~10 frames (≤ 170 ms); tuned in data.
  - Melee: attacker and victim freeze equally. Projectiles: victim (and the projectile) freeze, never the caster.
  - Per-fighter freeze, not `Engine.time_scale`. Frozen fighters' ability timers, cooldowns, wind-ups, status deadlines and animation pause together; inputs pressed during the freeze are kept (press memory extended by the freeze). Victim mesh shakes ~0.05 m.
  - Online: freeze is triggered by the authoritative hit and replicated so puppets freeze too.
  - A `feel_test`-style check proves both parties' remaining cooldowns are unchanged relative to each other by a freeze.
- **One-frame impact flash** on heavies/finishers only (victim white/inverted frame), local-player hits only; a "reduce flashes" setting.
- Camera shake stays in `GameFeel` (trauma-style), local-player hits only.

## 7. Scope — every effect replaced

Per element, every entry in its loadout plus passives. (Names from the 2026-12-22 code inventory.)
- **Fire:** autos 1-3 (fireball punches/kick), Dragon's Breath, Flame Dash (+ hot trail), Inferno Vortex, Heat Vent, Kindle, Blazing Orb, Crucible, Heat aura / overheat / burn.
- **Water:** Whip Crack, Sweep, Tidal Crash, Riptide Lash, Tidal Surf, Frostbind, Geyser, Tidal Mend, Ice Snipe, High Tide, Wet / Freeze (ice block) statuses.
- **Earth:** rock autos 1-3, Stone Wall, Pillar Leap, Sinkhole, Seismic Slam, Stone Command, Boulder Shield, Fault Line.
- **Air:** autos 1-3 (kick air bullets), Gale Burst, Gust Dash, Cyclone, Updraft, Wind Barrier, Vacuum, Typhoon.
- **Lightning:** autos 1-3, Ball Lightning, Blink (+ afterimage), Thunderclap, Counter Surge, Overcharge, Rail Shot, Lightning Rod, Static / Charge.
- **Shadow:** autos 1-3 (ink trails), Dusk Blades, Shadow Meld, Grasping Dark, Dread Mark, Shadow Double (+ mist), Hungering Dark, Masquerade, Fade / Dread / Night-blind.
- **Steel:** greatsword autos 1-3 (+ blade trail), Sky Cleave, Shrapnel Fan, Wrecking Swing, Razor Orbit, Anvil Drop, Tether, Sword Throw, Forge Wheel, Temper glow.
- **Shared:** cast flare, wind-up glow, hit impacts (all elements), ground marks, ultimate moment, per-element dodge / double jump / wall run / landing FX, status indicators.

Element languages (shape + motion + 2D accents):
- **Fire** — licking, rising, sharp-tipped tongues; volumetric layered fireball (core + two counter-rotating noise shells + tube trail + embers + haze); 2D flame licks and ember stars; soot underlay; scorch decals.
- **Water** — fluid ribbons with caustic panning, fresnel rim, white foam edge, droplets and spray flipbooks; refraction; ice = faceted Blender crystal meshes with frost rim.
- **Earth** — heavy faceted Blender rock chunks and debris with dust clouds (painted, eroding); ground cracks; small 2D grit/impact stars; weight via slow rise, fast slam.
- **Air** — near-white swirls and speed-line ribbons, pale blue edges, 2D wind-streak flipbooks; mostly distortion and motion; never solid spheres.
- **Lightning** — jagged branching bolts (mesh strips with flicker), violet-white core, 2D crackle flipbooks on held frames, sharp light pops.
- **Shadow** — ink and smoke: painted wisps eroding upward, deep violet-black underlay, thin crimson/violet fresnel edges, ink splat flipbooks; soft, never hard-edged discs.
- **Steel** — sharp crescents for sword arcs at real reach, sparks and metal-glint 2D stars, heat-orange edge on Temper, clean metallic shards with trails.

## 8. Approaches (chosen: A)

- **A. Toolkit → Fire slice → parallel rollout (chosen by owner).** Build the toolkit, redo Fire completely, owner approves the look on Fire, then 3 agents roll out the other six (two elements each) on the same toolkit; then online fix, hit freeze, flash, full verification. Consistent look; owner judges style early on a real element.
- B. Seven agents, one per element, from the start — rejected: seven inconsistent toolkits, shared-file conflicts.
- C. Shared layers for all first, then elements one by one — rejected: style judged on generic effects only.

Phases (each ends with affected suites + previews):
1. Toolkit + shared layers (hit impacts incl. Steel, cast, wind-up, marks, movement FX) + preview sheet.
2. Fire, every effect → owner preview gate (style approval).
3. Rollout in parallel: Water + Air / Earth + Steel / Lightning + Shadow (agents edit only their elements' executors, assets and recipes; shared toolkit changes go through the lead).
4. Online hit-effect fix; hit freeze + one-frame flash (after the movement agent finishes); perf check with six fighters; all suites + online test; exe rebuild; vault docs (Decision Log entry reversing D40's hitstop part; VFX notes).

## 9a. Owner answers (2026-12-22)
1. **Online hit freeze: visual only.** Offline (and for AI fighters) the full fair freeze of §6 applies. Online, every screen shows both fighters frozen (puppets and the local model pause visually), but a player's own controls and locally owned simulation never lock. Cooldown pausing still applies offline; online it is skipped so no peer's timers drift.
2. **Hitbox/animation mismatches: fix them to follow the animation**, keeping damage, size and range unchanged (spawn at the hand/foot, fire on the strike frame, sweep in the arm's direction). Each change is listed in that element's preview so the owner can undo it.
3. **Previews:** owner approves the style on Fire; after that, elements go in as finished, with one preview sheet per element pair. No stall waiting for sign-off; the owner can still ask for changes.

## 9. Decided calls (mine, owner may override)
- Hit freeze is built last, after the movement agent is done.
- Visual follows hitbox; hitbox changes only with owner approval (§5.3).
- Performance budget: target 144 fps-class frame time unchanged within ~10% in a 3v3 bot match; effect pooling; ≤ 2 distortion effects alive; GPUParticles3D replaces CPUParticles3D.
- Accessibility: "reduce flashes" setting.
- Projectile hits: the victim and projectile freeze; the caster keeps moving but the caster's cooldowns and ability timers pause for the same duration, so a projectile freeze gives no chaining advantage (D40's concern).
- Effects find sockets through a mapping layer (logical socket → bone per rig), since fighters are being moved to v2 rigs one at a time (D68).

## 10. Left to the builder
Exact shader code, recipe resource format, pool design, texture resolutions, how Blender renders painted textures, per-effect timing numbers within the rules above, test design.
