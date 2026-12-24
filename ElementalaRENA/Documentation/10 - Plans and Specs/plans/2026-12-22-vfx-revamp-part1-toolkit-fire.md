# VFX Revamp, Part 1: Toolkit, Shared Layers and Fire — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the shared AAA VFX toolkit (Blender meshes, textures, shaders, recipe player, sockets, hit impacts), reskin the shared layers, and replace every Fire effect, ending at the owner's Fire style preview.

**Architecture:** Effects are data: a `VfxRecipe` resource lists layers (Blender mesh or particle system + shader material preset + timing curves). `VfxSpawner` plays recipes as pooled `VfxPlayer` nodes at a transform or on a fighter socket (`VfxSockets` maps logical sockets to rig bones). Executors keep their gameplay and call the spawner with the hitbox size, so the body layer always equals the hitbox. Meshes and textures are produced by committed scripts (Blender headless and Python).

**Tech Stack:** Godot 4.4 Forward+, GDScript (static typing, `##` docs), Godot spatial shaders, GPUParticles3D, Blender (headless Python, `E:/SteamLibrary/steamapps/common/Blender/blender.exe -b --factory-startup --python <script> -- <args>`), Python 3.10 + Pillow 12 for texture generation.

**Spec:** `Documentation/10 - Plans and Specs/specs/2026-12-22-vfx-revamp-design.md` (read §4 references, §5 rules, §9/§9a decisions before starting).

**Later parts (planned after the owner approves the Fire look):** Part 2: the rollout of Water + Air / Earth + Steel / Lightning + Shadow, plus per-element movement FX (dodge, double jump, landing, wall run), which live in movement-owned files. Part 3: hit freeze, one-frame flash, "reduce flashes" setting, perf pass, full verification, docs.

## Global Constraints

- All visible geometry comes from Blender (GLB rebuilt by a committed script). No `SphereMesh/CylinderMesh/BoxMesh/TorusMesh/PrismMesh/CapsuleMesh/PlaneMesh.new()` for visible effects in any file this plan touches. `QuadMesh` is allowed only as a particle draw pass for a flipbook billboard.
- Textures: from our scripts. Licensed third-party CC0/CC-BY allowed if logged in `assets/vfx/CREDITS.md` (source URL, licence, file). Reference images in `references/` are never copied into assets.
- GPUParticles3D only in new code (no new CPUParticles3D).
- Only effect cores exceed the glow HDR threshold (1.0); toon characters must not bloom.
- Effect body = hitbox: radius/length/cone within ±10 % of the gameplay value; active visual lifetime = hit window ±0.05 s.
- Spawn from the performing bone via `VfxSockets` (logical sockets `hand_l`, `hand_r`, `foot_l`, `foot_r`, `chest`, `weapon_tip`); fall back to the old offset if the rig lacks the bone.
- Hitbox fixes allowed only to origin/timing/direction, with damage, size and range unchanged; each one is listed in the preview notes (`build/vfx_preview/fire/CHANGES.md`).
- Do **not** edit `scripts/actors/character_movement.gd`, `player_animation_controller.gd`, `player_input.gd`, `third_person_camera.gd`, `basic_attack_combo_controller.gd` (another agent owns them).
- **No commits** (owner rule: commit only when the owner says "commit"). Each task ends with a checkpoint instead.
- Godot console: `GV="C:/Users/celci/Desktop/Godot Engine/Godot_v4.4-stable_win64_console.exe"`; after adding a `class_name` or assets: `"$GV" --headless --path . --import`. Tests: `"$GV" --headless --path . res://scenes/tests/<name>.tscn` (exit 0, prints `ok:` lines).
- Colour hierarchy per element: white core → saturated mid → dark hue-shifted edge (Fire: white-hot `#FFFBEA` → pale yellow → amber `#FFA62B` → orange edge; deep red only in trailing tails; near-black soot as accents; blue-white when charged).

## Review Focus

1. **Effects attached to a fighter that dies, respawns, round-reloads or teleports (Blink, Flame Dash end):** attached effects stop and free with the fighter; none float at the old spot or leak. Test in Task 4 (`vfx_kit_test`: freeing the parent frees attached players; `VfxSpawner.live_count()` returns to 0 after a scene change).
2. **Spam in 4-player FFA / 3v3:** many Fire Inferno Vortex fireballs plus hits at once must not grow without bound. Test in Task 4 (cap: playing 200 recipes leaves `live_count() <= VfxSpawner.MAX_LIVE`, oldest culled first).
3. **AI rivals and old rigs with different or missing bones:** socket lookup must fall back silently. Test in Task 4 (a fighter without a Skeleton3D resolves the socket to a fallback Node3D at the documented offset, no error printed).
4. **Headless runs (all tests, the online host) use the dummy renderer:** shaders and particles must not error or block. Covered by every suite running headless; Task 3's test loads every material.
5. **Online puppets:** executors replay on every peer, so effects must spawn from the puppet's own bones, and hit impacts must show on clients. Test in Task 7 (online duel test checks a client sees a `HitFx` impact for its own hit).

---

### Task 1: Blender effect-mesh library

**Files:**
- Create: `tools/blender/build_vfx_meshes.py`
- Create (generated): `assets/vfx/shared/vfx_meshes.glb`
- Create: `scenes/tests/vfx_kit_test.tscn`, `scripts/tests/vfx_kit_test.gd`

**Interfaces:**
- Produces: GLB whose top-level mesh nodes are named exactly: `Shell_Half`, `Shell_Full`, `Cone_Open`, `Cone_Long`, `Crescent_Thin`, `Crescent_Wide`, `Crescent_Full`, `Swirl_Ribbon`, `Ring_Flat`, `Ring_Shock`, `Beam_Tube`, `Column_Open`, `Spike_Shard`, `Shard_Cluster`, `Rock_Chunk_A`, `Rock_Chunk_B`, `Rock_Chunk_C`, `Smoke_Puff`, `Ink_Tendril`, `Tongue_Flame`, `Strip_Segment`, `Quad_Card`. All unit-sized (radius or length 1.0 m, +Z forward, Y up, origin at the emit point), UVs stretched along the flow direction (U = along, V = across), faceted where solid (shards, rocks), smooth where flowing (shells, ribbons). Budget ≤ 600 tris each except `Shard_Cluster` ≤ 1200.

- [ ] **Step 1: Write the failing test** in `vfx_kit_test.gd` (structure like `feel_test.gd`: `_check(cond, msg)`, `_failures`, quit code):
  - `test_mesh_library`: loads `res://assets/vfx/shared/vfx_meshes.glb`, instantiates; for each name above asserts a `MeshInstance3D` exists, `mesh.get_faces().size() / 3 <= budget`, and its AABB longest axis is within 0.9-1.1 m.
- [ ] **Step 2: Run** `"$GV" --headless --path . res://scenes/tests/vfx_kit_test.tscn`. Expected: FAIL (GLB missing).
- [ ] **Step 3: Write `build_vfx_meshes.py`** (bmesh, `--output` arg, exports GLB with `export_apply=True`, no materials beyond one named `VFX` placeholder). Run: `"E:/SteamLibrary/steamapps/common/Blender/blender.exe" -b --factory-startup --python tools/blender/build_vfx_meshes.py -- --output assets/vfx/shared/vfx_meshes.glb`, then `"$GV" --headless --path . --import`.
- [ ] **Step 4: Run the test.** Expected: PASS for `test_mesh_library`.
- [ ] **Step 5: Checkpoint** (no commit). Render a lineup PNG of all meshes to `build/vfx_preview/kit/meshes.png` (Workbench, like `tools/blender/preview_lineup.py`).

### Task 2: Texture set and element ramps

**Files:**
- Create: `tools/generate_vfx_textures.py`
- Create (generated): `assets/vfx/shared/tex/` with `erode_cells.png` (Voronoi cell holes, like the reference fireball shell), `erode_wisps.png`, `noise_flow_a.png`, `noise_flow_b.png` (tileable), `flame_licks.png` (painted flame tongues, 4×4 flipbook), `smoke_toon.png` (cel-shaded smoke puffs, 4×4, flat light/shadow bands), `ink_splat.png` (4×4), `shard_star.png` (white shard starburst with one long spike, 4×4 at 20 fps: pop by frame 2, scatter, fade by frame 12), `streak.png`, `ember.png`, `soft_dot.png`
- Create: `assets/vfx/shared/ramps/<element>.tres` (`GradientTexture1D`, 256 px) for fire, water, earth, air, lightning, shadow, steel
- Create: `assets/vfx/CREDITS.md` (empty table, header only, unless a licensed texture is used)
- Test: `scripts/tests/vfx_kit_test.gd`

**Interfaces:**
- Produces: the paths above. Greyscale textures (value carries shape, colour comes from ramps). Flipbook sheets are 4×4, 1024 px, alpha premultiplied off.

- [ ] **Step 1: Add `test_textures`:** every file above exists and loads as `Texture2D`; sheets are 1024×1024; tileables are 512×512 and seamless (edge column mean diff < 0.04 vs opposite edge, measured on `get_image()`); each ramp's offset 0 is near-black-ish dark and offset 1 has value > 0.9.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the generator** (`python tools/generate_vfx_textures.py --out assets/vfx/shared`; Pillow + numpy, deterministic seed). Fire ramp stops (warm and narrow, reads "hot" not "red"): 0.0 `#3A1206`, 0.3 `#E8601A`, 0.6 `#FFA62B`, 0.85 `#FFE08A`, 1.0 `#FFFBEA`; plus `fire_tail.tres` for trailing tails only: `#2A0804` → `#B3200C` → `#FF8A1E`; plus `fire_charged.tres` (blue-white: `#0B2A5C` → `#3FA9FF` → `#DFF4FF`). Other ramps follow §7 languages (Shadow: black-violet `#07020C` → `#3A0F5C` → `#9C4DFF` edge, ink-like; Steel: `#1B1E24` → `#8A95A8` → `#FFD9A0` heat edge). Run it, then `--import`.
- [ ] **Step 4: Run test.** Expected: PASS.
- [ ] **Step 5: Checkpoint.** Contact sheet of all textures to `build/vfx_preview/kit/textures.png`.

### Task 3: VFX shaders

**Files:**
- Create: `shaders/vfx/vfx_erosion.gdshader`, `shaders/vfx/vfx_flipbook.gdshader`, `shaders/vfx/vfx_toon_smoke.gdshader`, `shaders/vfx/vfx_distort.gdshader`
- Create: material presets `resources/vfx/materials/<element>_<role>.tres` for Fire: `fire_core`, `fire_body`, `fire_edge`, `fire_soot`, `fire_flame_card`, `fire_spark`, `fire_haze`; shared `shard_white`, `debris_dark`, `smoke_grey`
- Test: `scripts/tests/vfx_kit_test.gd`

**Interfaces (uniforms other tasks set per instance via `instance uniform` or material duplicate):**
- `vfx_erosion`: `erosion` (0 visible → 1 gone), `edge_soft`, `burn_width`, `burn_color`, `ramp` (sampler), `mask_tex`, `flow_a`, `flow_b`, `flow_speed: vec2`, `emission_boost` (core > 1.0 only), `fresnel_power`, `wobble_amount`, `wobble_root_mask` (pins UV.x = 0), `blend` variants as separate shader files are not needed: two render-mode copies `vfx_erosion.gdshader` (add) and `vfx_erosion_mix.gdshader` (mix, for soot/ink).
- `vfx_flipbook`: `sheet`, `frames: ivec2`, `fps`, `held_frames: bool`, `ramp`, `erosion`; reads particle `INSTANCE_CUSTOM` for frame/erosion when on particles.
- `vfx_toon_smoke`: `sheet`, `bands` (3), `light_dir`, `shadow_color`, `lit_color`, `erosion`, soft depth fade.
- `vfx_distort`: `strength`, `normal_tex`, `erosion` (screen texture offset).
- All: `unshaded`, `cull_disabled`, `depth_draw_never`, soft particles via `hint_depth_texture` (fade distance uniform `soft_distance`).

- [ ] **Step 1: Add `test_materials`:** each preset loads as `ShaderMaterial`; its shader's `get_shader_uniform_list()` contains `erosion`; `fire_core` has `emission_boost > 1.0`; every other preset `<= 1.0`; `fire_soot` uses the mix shader.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Write the shaders and presets.** Erosion: `alpha = smoothstep(erosion - edge_soft, erosion + edge_soft, mask)`; burn band `burn_width` wide emits `burn_color`; colour = `texture(ramp, value)`.
- [ ] **Step 4: Run test.** Expected: PASS. Also open the arena once windowed with a test spawn to confirm compile (no shader errors in the log).
- [ ] **Step 5: Checkpoint.**

### Task 4: Recipe player, spawner and sockets

**Files:**
- Create: `scripts/vfx/vfx_layer.gd` (`class_name VfxLayer extends Resource`), `scripts/vfx/vfx_recipe.gd` (`class_name VfxRecipe extends Resource`), `scripts/vfx/vfx_player.gd` (`class_name VfxPlayer extends Node3D`), `scripts/vfx/vfx_spawner.gd` (`class_name VfxSpawner extends RefCounted`, static API), `scripts/vfx/vfx_sockets.gd` (`class_name VfxSockets extends RefCounted`)
- Test: `scripts/tests/vfx_kit_test.gd`

**Interfaces (Produces, used by every later task):**
- `VfxLayer` exports: `kind: Kind {MESH, PARTICLES, LIGHT, DECAL}`, `mesh_name: StringName` (from the Task 1 GLB), `material: Material`, `role: Role {CORE, BODY, EDGE, UNDERLAY, ACCENT, PARTICLES, DISTORT, LIGHT, GROUND}`, `offset: Transform3D`, `start: float`, `life: float`, `scale_curve: Curve`, `erosion_curve: Curve`, `spin_degrees_per_second: Vector3`, `billboard: bool`, `align_to_velocity: bool`, `particle_amount: int`, `particle_process: ParticleProcessMaterial`, `particle_draw_mesh: StringName`, `trail: bool`, `light_color: Color`, `light_energy: float`, `light_range: float`, `loop: bool`.
- `VfxRecipe` exports: `id: StringName`, `layers: Array[VfxLayer]`, `life: float` (total), `loop: bool`.
- `VfxSpawner.play(recipe: VfxRecipe, at: Transform3D, size: float = 1.0, parent: Node3D = null) -> VfxPlayer` (parent null → scene root, world space). `VfxSpawner.play_on(recipe: VfxRecipe, fighter: Node3D, socket: StringName, size: float = 1.0) -> VfxPlayer`. `VfxSpawner.load_recipe(path_id: String) -> VfxRecipe` (`"fire/fireball"` → `res://resources/vfx/fire/fireball.tres`, cached). `VfxSpawner.live_count() -> int`. `const MAX_LIVE: int = 96`. `static var play_counts: Dictionary` (recipe id → int, for tests). A recipe's `id` is its path under `resources/vfx/` without `.tres` (`"shared/hit_medium"`, `"fire/cast"`).
- `VfxPlayer`: `stop(fade_seconds: float = 0.25) -> void` (loops erode out), `set_size(size: float)`, `set_direction(dir: Vector3)`, `body_extent() -> Vector3` (world-space size of BODY-role layers' AABB, for hitbox tests), `recipe_id: StringName`. Frees itself at the end; frees with its parent.
- `VfxSockets.resolve(fighter: Node3D, socket: StringName) -> Node3D`: lazily creates and caches a `BoneAttachment3D` named `VfxSocket_<socket>` on the fighter's `Skeleton3D` under `VisualRig`; bone map `{hand_l: "hand_l", hand_r: "hand_r", foot_l: "foot_l", foot_r: "foot_r", chest: "spine_02"|first bone containing "spine" or "chest", weapon_tip: Steel greatsword tip node if present}`; fallback Node3D at offsets `hand_r (0.3,1.35,-0.3)`, `hand_l (-0.3,1.35,-0.3)`, `foot_* (±0.15,0.3,-0.3)`, `chest (0,1.3,-0.2)`.

- [ ] **Step 1: Add tests:**
  - `test_play_and_free`: a recipe built in code (one MESH body layer, life 0.3) → `play()` returns a `VfxPlayer` in the tree; `live_count() == 1`; after 0.5 s it is gone and `live_count() == 0`; `play_counts[id] == 1`.
  - `test_body_extent`: `play(recipe, xf, 2.0)` with `Shell_Full` body → `body_extent()` ≈ (2,2,2) within 10 %.
  - `test_socket_follows_hand`: spawn the Fire player fighter (as in `feel_test`), `play_on(recipe, player, &"hand_r")`; the player's global position equals the `hand_r` bone's global position (≤ 0.01 m) after one frame of animation.
  - `test_socket_fallback`: a bare `Node3D` fighter → `resolve()` returns a node at `(0.3,1.35,-0.3)` local, no errors.
  - `test_parent_freed`: free the fighter → its attached players are gone next frame.
  - `test_cap`: play 200 loop recipes → `live_count() <= 96`; the first-played are the ones culled.
- [ ] **Step 2: Run.** Expected: FAIL (classes missing).
- [ ] **Step 3: Implement** the five scripts. `VfxPlayer` drives each layer's `erosion` and scale from its curves over `start..start+life` in `_process` (use real delta; GameClock not needed for cosmetics). PARTICLES layers build `GPUParticles3D` with `one_shot` unless `loop`, draw pass from the GLB mesh or `QuadMesh` for flipbooks, `trail_enabled` when `trail`. Pool: cull oldest when over `MAX_LIVE`.
- [ ] **Step 4: Run** `--import`, then the test. Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 5: Glow so only cores bloom

**Files:**
- Modify: `scenes/arenas/arena_environment.tscn`, `caldera_environment.tscn`, `dojo_environment.tscn`, `harbor_environment.tscn` (and the valley environment if separate; grep `glow_enabled`)
- Test: `scripts/tests/vfx_kit_test.gd`

- [ ] **Step 1: Add `test_glow`:** every arena `Environment` has `glow_enabled`, `glow_hdr_threshold >= 1.0`, `glow_blend_mode == GLOW_BLEND_MODE_ADDITIVE` or `SCREEN`, intensity 0.6-1.2.
- [ ] **Step 2: Run.** Expected: FAIL where thresholds are lower.
- [ ] **Step 3: Set** `glow_hdr_threshold = 1.0`, levels 2-5 on, `glow_bloom = 0.0`. Capture each map with `tools/fighter_capture` before/after to `build/vfx_preview/kit/glow_<map>.png` to confirm fighters don't bloom.
- [ ] **Step 4: Run** `vfx_kit_test` + `match_flow_test`. Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 6: Shared hit impacts for all elements (incl. Steel)

**Files:**
- Create: `scripts/vfx/hit_fx.gd` (`class_name HitFx extends RefCounted`)
- Create: recipes `resources/vfx/shared/hit_light.tres`, `hit_medium.tres`, `hit_heavy.tres`, `hit_ultimate.tres` and per-element accent recipes `resources/vfx/<element>/hit_accent.tres` (Fire now; the other six get a first pass using their ramp so no element is left on the old burst; Part 2 polishes them)
- Modify: `scripts/combat/damage_service.gd` (the block after `feel_node.call("on_hit", ...)`, currently `Vfx.element_burst` at the `amount >= 6.0` branch)
- Modify: `scripts/tests/feel_test.gd`, `scripts/tests/lightning_test.gd` (replace `ElementBurst`/`ELEMENT_TINTS`/`FLIPBOOK_LAYERS` checks with `HitFx` checks)
- Test: `scripts/tests/vfx_kit_test.gd`

**Interfaces:**
- Produces: `HitFx.tier_of(amount: float) -> int` (0 light < 8, 1 medium < 14, 2 heavy < 30, 3 ultimate ≥ 30); `HitFx.play(element_id: StringName, position: Vector3, amount: float, direction: Vector3) -> void`. Layers by the LX/owner reference: contact flash (`shard_star` flipbook, white, 20 fps held), radial 3D shards (`Spike_Shard` particles tinted by ramp), thin streak sparks (velocity-aligned), dark debris chunks (`Rock_Chunk_*`, `debris_dark`, gravity, linger 0.8 s), element accent recipe; heavy+ adds a light and the existing `ElementFx.mark`. Pop ≤ 0.1 s, gone by 0.6 s (debris 0.9 s). Shards fly along `direction` ± 60°.
- Consumes: `VfxSpawner.play`, `VfxSpawner.load_recipe`.

- [ ] **Step 1: Tests:** in `vfx_kit_test` `test_hit_tiers` (`tier_of(5)==0`, `tier_of(10)==1`, `tier_of(20)==2`, `tier_of(40)==3`); `test_every_element_hits`: for each of `MatchSettings.ELEMENT_IDS` incl. `&"steel"`, `HitFx.play(id, p, 10, Vector3.FORWARD)` increases `play_counts` for `"shared/hit_medium"` and `"<id>/hit_accent"`. In `feel_test`: a 4-damage hit now also plays an impact (`play_counts["shared/hit_light"]` grows; old "light hits leave no mark" stays).
- [ ] **Step 2: Run** `vfx_kit_test`, `feel_test`. Expected: FAIL.
- [ ] **Step 3: Implement `HitFx`; in `damage_service.gd` replace the `Vfx.element_burst` call with `HitFx.play(...)` for every landed hit with `amount > 0` (keep `_hit_flipbook` path until Part 2 replaces Lightning's; keep screen_flash, mark, sound as they are).** Update `lightning_test` assertions to the new names.
- [ ] **Step 4: Run** `vfx_kit_test`, `feel_test`, `lightning_test`, `elemental_abilities_test`. Expected: PASS.
- [ ] **Step 5: Checkpoint.** Capture tiers × elements sheet to `build/vfx_preview/kit/hits.png`.

### Task 7: Hit effects reach online clients

**Files:**
- Modify: `scripts/combat/damage_service.gd` (the `ROUTE_SENT` / `ROUTE_DROP` early returns), `scripts/net/network_fighter_sync.gd` (where clients get `GameFeel.on_hit`, ~line 176)
- Modify: `scripts/tests/online_duel_test.gd`

**Interfaces:**
- Produces: `DamageService.play_hit_visuals(target: Node3D, source: Node, amount: float, color: Color, feel: float) -> void` (impact, element sound, mark; no damage, no flash for non-local hits). Called on the normal path and on SENT/DROP routes, and by the client when it receives a confirmed hit.

- [ ] **Step 1: Test:** in `online_duel_test`, after the client lands a basic on the host fighter, the client process's `VfxSpawner.play_counts` includes a `"shared/hit_*"` id; the host's also does for the same hit (once, not twice).
- [ ] **Step 2: Run** `bash tools/run_online_test.sh "$GV"`. Expected: FAIL on the new check.
- [ ] **Step 3: Extract `play_hit_visuals` from the end of `resolve_hit`; call it before `return true` on SENT and `return false` on DROP; make sure a hit replayed by the host plays visuals once per process.**
- [ ] **Step 4: Run** the online test + `feel_test`. Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 8: Cast, wind-up, marks and ultimate moment reskinned

**Files:**
- Modify: `scripts/vfx/element_fx.gd` (internals only; keep `cast`, `windup`, `mark`, `live_marks`, `ultimate`, `MARK_PATH`, `MAX_MARKS`, `WindupGlow` node name)
- Create: recipes `resources/vfx/<element>/cast.tres`, `windup.tres`, `ultimate.tres` (Fire polished; others first-pass from ramps)
- Modify: `tools/generate_world_marks.py` → repainted marks (Fire scorch with ember cracks; ink splat for Shadow; same files)
- Test: `feel_test` (unchanged assertions must still pass)

- [ ] **Step 1:** Add to `feel_test`: `ElementFx.cast(&"fire", player)` increments `play_counts["fire/cast"]`; windup spawns a `VfxPlayer` on the `hand_r` socket named `WindupGlow`.
- [ ] **Step 2: Run** `feel_test`. Expected: FAIL.
- [ ] **Step 3:** Replace torus/sphere internals with recipe plays (cast = gather swirl at the hands + small ground ring at the feet; windup = growing core on the performing hand; ultimate = element pillar + swirling ground ring + streaks, then the existing `GameFeel.ultimate_moment`). Regenerate marks.
- [ ] **Step 4: Run** `feel_test`, `ultimate_test`. Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 9: Projectile visuals from recipes, spawned at the bone

**Files:**
- Modify: `scripts/combat/elemental_projectile.gd` (new export `vfx_recipe: StringName`, `impact_recipe: StringName`; when set they replace `flipbook`/`impact_flipbook`; body size = collider radius × node scale)
- Modify: `scripts/abilities/ability_definition.gd` (new export `spawn_socket: StringName = &""`), `scripts/abilities/projectile_ability_executor.gd` (spawn at `VfxSockets.resolve(user, spawn_socket).global_position` on the strike frame when set; aim direction unchanged)
- Modify: `scenes/abilities/projectiles/fire_punch.tscn` (remove `FireCometVisual` node and flipbook fields; set recipes)
- Create: `resources/vfx/fire/fist_burst.tres` (small quick flame burst with white-rim licks played on the striking socket at release, every auto; the third auto uses `fire/fist_burst_heavy.tres` with crescent arcs wrapping it, per the Pew reference)
- Create: recipes `resources/vfx/fire/fireball.tres` (core `Shell_Full` HDR; body `Shell_Half` with `erode_cells` + two counter-rotating flow layers + wobble; soot underlay; `Cone_Long` streaked tail; velocity-aligned ember streaks; charcoal flakes; light), `fire/fireball_impact.tres` (flame tongues burst + soot puff + embers; plus `HitFx` handles the hit)
- Modify: `resources/abilities/fire/fire_basic_attack_1.tres`..`_3.tres` (`spawn_socket`: the striking limb per clip; find it with `tools/strike_frames`: Jab and Cross hands, MmaHighKick foot)
- Delete: `scripts/vfx/fire_comet_visual.gd` (dead per the inventory) if nothing else references it
- Create: `scenes/tests/vfx_fire_test.tscn`, `scripts/tests/vfx_fire_test.gd`

- [ ] **Step 1: Tests in `vfx_fire_test`:** for each fire auto: on release, the projectile's start position is within 0.15 m of the socket bone; its `VfxPlayer.body_extent().x` is 2 × collider radius × scale ± 10 % (0.22 × 1.2/1.3/1.5); no `Sprite3D` children; impact plays `fire/fireball_impact`.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** the exports and executor change; author both recipes. Log hitbox-origin changes in `build/vfx_preview/fire/CHANGES.md`.
- [ ] **Step 4: Run** `vfx_fire_test`, `basic_attack_combo_test`, `elemental_abilities_test` (update its fire `play_counts` expectations from `FlipbookFx` to `VfxSpawner`). Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 10: Dragon's Breath (Q)

**Files:** Modify `scripts/abilities/executors/fire/flame_stream_executor.gd`; create `resources/vfx/fire/breath_stream.tres`, `fire/scorch_patch.tres`; test in `vfx_fire_test`.

Visual: `Cone_Open` body exactly range 7.5 m × half-angle 16° (end radius 2.15 m), two panning flame flows + `flame_licks` cards along the cone, soot underlay curling off the edge, heat haze, ember streaks, light at the mouth; emitted from the `chest`→mouth socket (head bone if present). Scorch hazards: ground decal + low `Tongue_Flame` licks at r0.9.

- [ ] **Step 1: Tests:** the breath body's length 7.5 ± 0.75 m and end radius 2.15 ± 0.2 m; the stream visual lives only while the stream ticks (stops within 0.1 s of the stream ending); a target 1.0 m directly **behind** the caster takes no damage (hitbox fix: the angle test applies at every distance; document in `CHANGES.md`).
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `vfx_fire_test`, `elemental_abilities_test`. Expected: PASS.
- [ ] **Step 5: Checkpoint.**

### Task 11: Flame Dash (E) and hot trail

**Files:** Modify `scripts/abilities/executors/shared/dash_strike_executor.gd` (Fire branch only; Water's Tidal Surf uses it too, keep Water's path untouched until Part 2); create `fire/dash_wrap.tres`, `fire/dash_trail_patch.tres`, `fire/dash_trail_patch_hot.tres`.

Visual: body wrapped in a streaking flame shell (`Shell_Half` stretched along motion, radius 1.3 = strike radius), ground ribbon trail, trail patches r1.0 (hot: r1.3, brighter core, more embers, bigger haze). Start: ignition burst at the feet; end: soot puff.

- [ ] **Step 1: Tests:** wrap body radius 1.3 ± 0.13; patch decal radius 1.0 / hot 1.3 ± 10 %; hot patches play `dash_trail_patch_hot`.
- [ ] **Step 2: Run.** FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `vfx_fire_test`, `elemental_abilities_test`, `roster_test`. PASS.
- [ ] **Step 5: Checkpoint.**

### Task 12: Inferno Vortex (R)

**Files:** Modify `scripts/abilities/executors/fire/flame_spin_executor.gd`; create `fire/vortex.tres`, `fire/vortex_end.tres`; vortex fireballs reuse `fire/fireball.tres` at their collider size.

Visual: `Swirl_Ribbon` ×3 spinning flame tornado at contact radius 2.2 m, flame tongues licking up, soot ring at the base, ground scorch ring decal r2.2, embers spiralling up; end burst `vortex_end`.

- [ ] **Step 1: Tests:** vortex body radius 2.2 ± 0.22; ends within 0.1 s of the spin ending; each spawned fireball has a recipe body at its collider size.
- [ ] **Step 2-4:** FAIL → implement → `vfx_fire_test`, `elemental_abilities_test` PASS.
- [ ] **Step 5: Checkpoint.**

### Task 13: Heat Vent (F) and Kindle (C)

**Files:** Modify `scripts/abilities/executors/fire/heat_vent_executor.gd`, `kindle_executor.gd`; `resources/abilities/fire/fire_heat_vent.tres` (add `impact_seconds` on the `bend/ult_gather` release frame so the blast lands with the pose; log in `CHANGES.md`); create `fire/heat_vent.tres`, `fire/kindle.tres`, `fire/kindle_buff.tres` (looping).

Visual: Heat Vent = ground fissure cracks + `Ring_Shock` of flame to **exactly 3.6 m** (fixed; brightness, embers and soot scale with heat, not size) + distortion shock + tall `Tongue_Flame` crown. Kindle = gather at both hands (2 s warmup), then a looping buff in the blue-white `fire_charged` ramp: flame wisps on forearms (`hand_l`/`hand_r` sockets), embers trailing, a subtle heat haze; stops at buff end.

- [ ] **Step 1: Tests:** heat vent body radius 3.6 ± 0.36 at 33 % and at 100 % heat; damage occurs no earlier than `impact_delay()`; kindle buff player exists during the buff and is gone within 0.3 s after.
- [ ] **Step 2-4:** FAIL → implement → `vfx_fire_test`, `elemental_abilities_test`, `roster_test` PASS.
- [ ] **Step 5: Checkpoint.**

### Task 14: Blazing Orb (RMB)

**Files:** Modify `scripts/abilities/executors/shared/charge_shot_executor.gd` (Fire branch; Water Ice Snipe untouched until Part 2); create `fire/orb_charge.tres` (looping, grows with charge), `fire/orb_explosion.tres`; the flying orb uses `fire/fireball.tres` at its scaled collider size.

Visual: charge orb held between both hands (midpoint of `hand_l`/`hand_r` sockets, not the fixed offset) growing 0.7→2.2 scale with swirling flame shells and in-drawing embers, shifting to the blue-white `fire_charged` ramp at full charge; release keeps the same size; explosion body = **6 m diameter** at full charge (radius 3), scaled with charge exactly as the gameplay radius, with soot dome, shock ring, debris.

- [ ] **Step 1: Tests:** held orb within 0.15 m of the hands' midpoint; held orb size == released projectile body size ± 10 %; explosion body radius equals the gameplay explosion radius ± 10 % at min and full charge.
- [ ] **Step 2-4:** FAIL → implement → `vfx_fire_test`, `new_moves_test` PASS.
- [ ] **Step 5: Checkpoint.**

### Task 15: Crucible (X, ultimate)

**Files:** Modify `scripts/abilities/executors/shared/ultimate_executor.gd` (Crucible section only, ~lines 288-430); create `fire/crucible_wall.tres` (looping ring wall), `fire/crucible_erupt.tres`.

Visual: a continuous wall of fire (`Column_Open` ring with flame flows, tongues and soot, not flat cards) whose radius follows the gameplay ring 9 → 2.5 m over 6 s; ground fissures; embers; at the end a central eruption pillar with shock ring and debris. Telegraph decal radius always equals the current ring radius.

- [ ] **Step 1: Tests:** wall body radius equals the gameplay ring radius ± 10 % at t = 1 s, 3 s, 5.5 s; no `Sprite3D` cards remain; eruption plays `fire/crucible_erupt`.
- [ ] **Step 2-4:** FAIL → implement → `vfx_fire_test`, `ultimate_test` PASS.
- [ ] **Step 5: Checkpoint.**

### Task 16: Fire passives: heat aura, overheat, burn

**Files:** Modify `scripts/vfx/heat_aura.gd` (rebuild on `VfxSockets`/recipes, no CPUParticles3D, no SphereMesh smoke), `scripts/abilities/ability_controller.gd` (overheat blast ~line 288), `scripts/combat/status_effects.gd` (burn status visual only); create `fire/hand_flame.tres` (looping, intensity parameter), `fire/overheat.tres`, `fire/burn_status.tres`.
- Update `lightning_test.gd:111-122` (it inspects HeatAura `_embers`, `_light`, `_smoke`): assert instead that HeatAura has two `VfxPlayer` children on hand sockets and one light.

Visual: hand flames scale with heat (wisps → full licking flames with embers and soot), feet flame patches when hot, overheat blast ring **exactly 4 m**, burn status = small flame licks and embers on the victim's chest/limbs.

- [ ] **Step 1: Tests:** at 0 % heat hand flames have intensity ≤ 0.2, at 100 % ≥ 0.9; overheat ring body radius 4 ± 0.4; burn status visual exists while burning and frees after.
- [ ] **Step 2-4:** FAIL → implement → `vfx_fire_test`, `lightning_test`, `elemental_abilities_test` PASS.
- [ ] **Step 5: Checkpoint.**

### Task 17: Fire preview for the owner (style gate)

**Files:**
- Create: `tools/vfx_capture/vfx_capture.tscn`, `tools/vfx_capture/vfx_capture.gd` (windowed; plays one ability or recipe on the Fire fighter vs a dummy on Stone Arena; args `--element=fire --ability=<id|all> --frames=16 --fps=30`; writes frame sheets and an MP4-free GIF-like PNG sequence)
- Create: `build/vfx_preview/fire/<ability>.png` sheets, `build/vfx_preview/fire/CHANGES.md` (every hitbox origin/timing/direction fix), `build/vfx_preview/fire/README.md` (one line per ability)

- [ ] **Step 1:** Run the capture for every Fire ability, plus hits for all seven elements and the cast/ultimate moment.
- [ ] **Step 2:** View every sheet yourself; check against the spec §4 references (value contrast, dark elements, internal flow, streaks, eroded shells, cel smoke, sharp shard hits) and the anti-goals (flat sprites, clutter, character bloom, drift from the hand). Fix and re-capture until they hold.
- [ ] **Step 3:** Run all affected suites: `vfx_kit_test vfx_fire_test feel_test lightning_test elemental_abilities_test basic_attack_combo_test new_moves_test ultimate_test roster_test match_flow_test` and the online duel test. Expected: all PASS. Then frame-time check: 3v3 bots on the Grand Dojo with Fire on all six, frame time within 10 % of before (record numbers).
- [ ] **Step 4:** Rebuild the exe (`bash tools/build_windows.sh`) so the owner can play it.
- [ ] **Step 5:** Present the sheets, CHANGES.md and the frame-time numbers to the owner and **stop for the style approval**. Update vault: Decision Log (D70 VFX toolkit, recipes, HitFx; owner VFX licence exception in Owner Preferences), a `VFX Toolkit` architecture note, Current State row, session log (via the `document` skill). No commit unless the owner says "commit".
