extends Node3D
## Headless checks for the shared VFX toolkit (VFX revamp part 1): the Blender effect-mesh
## library, textures and ramps, shader presets, the recipe player, sockets, glow and hit impacts.

const MESH_GLB: String = "res://assets/vfx/shared/vfx_meshes.glb"
## Every mesh the library must hold, with its triangle budget.
const MESH_BUDGETS: Dictionary = {
	&"Shell_Half": 600, &"Shell_Full": 600, &"Cone_Open": 600, &"Cone_Long": 600,
	&"Crescent_Thin": 600, &"Crescent_Wide": 600, &"Crescent_Full": 600, &"Swirl_Ribbon": 600,
	&"Ring_Flat": 600, &"Ring_Shock": 600, &"Beam_Tube": 600, &"Column_Open": 600,
	&"Spike_Shard": 600, &"Shard_Cluster": 1200, &"Rock_Chunk_A": 600, &"Rock_Chunk_B": 600,
	&"Rock_Chunk_C": 600, &"Smoke_Puff": 600, &"Ink_Tendril": 600, &"Tongue_Flame": 600,
	&"Strip_Segment": 600, &"Quad_Card": 600,
}

const TEX_DIR: String = "res://assets/vfx/shared/tex/"
## Tileable 512 px noise textures (seamless).
const TILEABLES: Array[String] = ["erode_cells", "erode_wisps", "noise_flow_a", "noise_flow_b"]
## 4x4 flipbook sheets, 1024 px.
const SHEETS: Array[String] = ["flame_licks", "smoke_toon", "ink_splat", "shard_star"]
## Small single sprites.
const SPRITES: Array[String] = ["streak", "ember", "soft_dot"]
const RAMP_DIR: String = "res://assets/vfx/shared/ramps/"
const RAMPS: Array[String] = ["fire", "fire_tail", "fire_charged", "water", "earth", "air", "lightning", "shadow", "steel"]

const MATERIAL_DIR: String = "res://resources/vfx/materials/"
const MATERIALS: Array[String] = ["fire_core", "fire_body", "fire_edge", "fire_soot", "fire_flame_card",
	"fire_spark", "fire_haze", "shard_white", "debris_dark", "smoke_grey"]

var _failures: int = 0

func _ready() -> void:
	await _run()
	if _failures == 0:
		print("VFX kit tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	_test_mesh_library()
	_test_textures()
	_test_materials()
	await _test_play_and_free()
	await _test_drawn_radius()
	_test_body_extent()
	_test_socket_fallback()
	await _test_parent_freed()
	await _test_cap()
	await _test_socket_follows_hand()
	_test_glow()
	_test_hit_tiers()
	_test_hit_warm()
	_test_every_element_hits()

func _check(condition: bool, message: String) -> void:
	if condition:
		print("ok: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
		print("FAIL: ", message)

## Every library mesh exists, stays inside its triangle budget and is unit-sized (longest axis ~1 m).
func _test_mesh_library() -> void:
	_check(ResourceLoader.exists(MESH_GLB), "the effect-mesh library GLB exists")
	if not ResourceLoader.exists(MESH_GLB):
		return
	var scene := (load(MESH_GLB) as PackedScene).instantiate()
	add_child(scene)
	for mesh_name: StringName in MESH_BUDGETS:
		var node := scene.find_child(String(mesh_name), true, false) as MeshInstance3D
		_check(node != null, "library has %s" % mesh_name)
		if node == null:
			continue
		var tris := node.mesh.get_faces().size() / 3
		_check(tris <= int(MESH_BUDGETS[mesh_name]), "%s within budget (%d tris)" % [mesh_name, tris])
		var size := node.mesh.get_aabb().size
		var longest := maxf(size.x, maxf(size.y, size.z))
		_check(longest >= 0.9 and longest <= 1.1, "%s is unit-sized (longest %.2f m)" % [mesh_name, longest])
	scene.queue_free()

## The painted texture set and the per-element ramps (white core at 1, dark edge at 0).
func _test_textures() -> void:
	for name in TILEABLES + SHEETS + SPRITES:
		_check(ResourceLoader.exists(TEX_DIR + name + ".png"), "texture %s exists" % name)
	for name in SHEETS:
		var path := TEX_DIR + name + ".png"
		if ResourceLoader.exists(path):
			var image := (load(path) as Texture2D).get_image()
			_check(image.get_width() == 1024 and image.get_height() == 1024, "%s is a 1024 px sheet" % name)
	for name in TILEABLES:
		var path := TEX_DIR + name + ".png"
		if not ResourceLoader.exists(path):
			continue
		var image := (load(path) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		_check(image.get_width() == 512 and image.get_height() == 512, "%s is 512 px" % name)
		_check(_seam_difference(image) < 0.04, "%s tiles seamlessly (edge diff %.3f)" % [name, _seam_difference(image)])
	for name in RAMPS:
		var path := RAMP_DIR + name + ".tres"
		_check(ResourceLoader.exists(path), "ramp %s exists" % name)
		if not ResourceLoader.exists(path):
			continue
		var ramp := load(path) as GradientTexture1D
		_check(ramp != null and ramp.gradient != null, "ramp %s is a GradientTexture1D" % name)
		if ramp == null or ramp.gradient == null:
			continue
		_check(ramp.gradient.sample(0.0).v < 0.45, "ramp %s starts dark (v %.2f)" % [name, ramp.gradient.sample(0.0).v])
		_check(ramp.gradient.sample(1.0).v > 0.9, "ramp %s ends bright (v %.2f)" % [name, ramp.gradient.sample(1.0).v])

## Mean difference between the left and right edge columns and the top and bottom rows.
func _seam_difference(image: Image) -> float:
	var w := image.get_width()
	var h := image.get_height()
	var total := 0.0
	for i in range(h):
		total += absf(image.get_pixel(0, i).r - image.get_pixel(w - 1, i).r)
	for i in range(w):
		total += absf(image.get_pixel(i, 0).r - image.get_pixel(i, h - 1).r)
	return total / float(w + h)

## Shader presets: every one dissolves through `erosion`; only cores glow past the bloom threshold;
## soot is drawn with the mix (darkening) shader.
func _test_materials() -> void:
	for name in MATERIALS:
		var path := MATERIAL_DIR + name + ".tres"
		_check(ResourceLoader.exists(path), "material %s exists" % name)
		if not ResourceLoader.exists(path):
			continue
		var material := load(path) as ShaderMaterial
		_check(material != null and material.shader != null, "%s is a ShaderMaterial" % name)
		if material == null or material.shader == null:
			continue
		var names: Array[String] = []
		for uniform: Dictionary in material.shader.get_shader_uniform_list():
			names.append(String(uniform["name"]))
		_check("erosion" in names, "%s dissolves through erosion" % name)
		var boost: Variant = material.get_shader_parameter("emission_boost")
		var boost_value := float(boost) if boost != null else 1.0
		if name == "fire_core":
			_check(boost_value > 1.0, "the fire core glows past the bloom threshold (%.2f)" % boost_value)
		else:
			_check(boost_value <= 1.0, "%s stays under the bloom threshold (%.2f)" % [name, boost_value])
	var soot := load(MATERIAL_DIR + "fire_soot.tres") as ShaderMaterial if ResourceLoader.exists(MATERIAL_DIR + "fire_soot.tres") else null
	_check(soot != null and soot.shader.resource_path.ends_with("_mix.gdshader"), "soot darkens (mix shader)")

## A one-layer recipe built in code: a Shell_Full body with the fire body material.
func _shell_recipe(id: StringName, life: float, loop: bool = false) -> VfxRecipe:
	var layer := VfxLayer.new()
	layer.kind = VfxLayer.Kind.MESH
	layer.role = VfxLayer.Role.BODY
	layer.mesh_name = &"Shell_Full"
	layer.material = load(MATERIAL_DIR + "fire_body.tres")
	layer.life = life
	layer.loop = loop
	var recipe := VfxRecipe.new()
	recipe.id = id
	recipe.layers = [layer]
	recipe.life = life
	recipe.loop = loop
	return recipe

func _test_play_and_free() -> void:
	VfxSpawner.clear()
	var recipe := _shell_recipe(&"test/shell", 0.3)
	var counts_before := int(VfxSpawner.play_counts.get(&"test/shell", 0))
	var player := VfxSpawner.play(recipe, Transform3D(Basis(), Vector3(0, 1, 0)))
	_check(player != null and player.is_inside_tree(), "play() puts a VfxPlayer in the scene")
	_check(VfxSpawner.live_count() == 1, "one effect is live (%d)" % VfxSpawner.live_count())
	_check(int(VfxSpawner.play_counts.get(&"test/shell", 0)) == counts_before + 1, "play_counts counts the recipe")
	await get_tree().create_timer(0.5).timeout
	_check(is_instance_valid(player) and not player.is_inside_tree(), "a finished one-shot leaves the scene for the pool")
	_check(VfxSpawner.live_count() == 0, "and nothing is live afterwards (%d)" % VfxSpawner.live_count())
	var again := VfxSpawner.play(recipe, Transform3D(Basis(), Vector3(1, 1, 0)), 2.0)
	_check(again == player and again.visible and again.is_inside_tree(), "the next play reuses it")
	_check(again.global_position.is_equal_approx(Vector3(1, 1, 0)) and absf(again.body_extent().x - 2.0) < 0.2, "at its new place and size")
	await get_tree().create_timer(0.5).timeout
	VfxSpawner.drain_pool()
	_check(not is_instance_valid(player), "draining the pool frees it")
	var held := VfxSpawner.play(_shell_recipe(&"test/held", 0.2), Transform3D.IDENTITY, 1.0, self)
	await get_tree().create_timer(0.4).timeout
	_check(not is_instance_valid(held), "an effect attached to something frees itself after its life")

## Area effects are played at their hitbox radius, so each one's body must be drawn 1 m in radius.
const RADIUS_RECIPES: Array[String] = ["fire/crucible_warn", "shadow/grasp_warn", "shadow/grasp", "shadow/burst",
	"shadow/uppercut", "shadow/pool", "shadow/mist", "shadow/mist_own", "shadow/maw", "shadow/eclipse",
	"fire/overheat", "water/ring", "ice/ring", "earth/ring", "air/ring", "lightning/ring", "steel/ring",
	"water/warn", "earth/warn", "air/warn", "lightning/warn", "steel/warn",
	"water/geyser_bubbles", "water/geyser_column", "water/guard", "water/flood_wave", "water/ice_finale",
	"ice/field", "ice/shatter", "earth/quake", "earth/sinkhole", "air/cyclone", "air/typhoon", "air/barrier",
	"air/vacuum", "air/gale", "lightning/thunderclap_ground", "lightning/storm_marker", "steel/slam", "steel/crush"]

func _test_drawn_radius() -> void:
	for id in RADIUS_RECIPES:
		var recipe := VfxSpawner.load_recipe(id)
		_check(recipe != null, "%s exists" % id)
		if recipe == null:
			continue
		# At its widest over its life: shockwaves only reach the edge as they end.
		var player := VfxSpawner.play(recipe, Transform3D.IDENTITY, 2.0)
		var radius := 0.0
		var until := minf(recipe.duration() * 0.92, 0.9)
		while until > 0.0 and is_instance_valid(player):
			await get_tree().process_frame
			until -= get_process_delta_time()
			radius = maxf(radius, player.body_extent().x * 0.5)
		_check(absf(radius - 2.0) <= 0.2, "%s is drawn as wide as its hitbox (%.2f of 2.00 m)" % [id, radius])
	VfxSpawner.clear()
	await get_tree().process_frame

func _test_body_extent() -> void:
	var player := VfxSpawner.play(_shell_recipe(&"test/shell", 1.0), Transform3D(Basis(), Vector3(0, 1, 0)), 2.0)
	var extent := player.body_extent()
	_check(absf(extent.x - 2.0) < 0.2 and absf(extent.y - 2.0) < 0.2 and absf(extent.z - 2.0) < 0.2,
			"size 2 makes a 2 m body (%s)" % extent)
	player.queue_free()
	# A spinning body is still the same size (its turn mustn't inflate the measure).
	var spinning := _shell_recipe(&"test/spin", 1.0)
	spinning.layers[0].offset = Transform3D(Basis.from_euler(Vector3(0.0, 0.0, PI / 4.0)), Vector3.ZERO)
	var turned := VfxSpawner.play(spinning, Transform3D(Basis(), Vector3(0, 1, 0)), 2.0)
	var turned_extent := turned.body_extent()
	_check(absf(turned_extent.x - 2.0) < 0.2, "a turned body still measures 2 m (%s)" % turned_extent)
	turned.queue_free()

func _test_socket_fallback() -> void:
	var bare := Node3D.new()
	add_child(bare)
	var socket := VfxSockets.resolve(bare, &"hand_r")
	_check(socket != null and socket.position.distance_to(Vector3(0.3, 1.35, -0.3)) < 0.01,
			"a rig without a skeleton falls back to the documented hand offset")
	bare.queue_free()

func _test_parent_freed() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var player := VfxSpawner.play_on(_shell_recipe(&"test/loop", 1.0, true), holder, &"hand_r")
	_check(is_instance_valid(player) and holder.is_ancestor_of(player), "play_on attaches the effect to the fighter")
	holder.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not is_instance_valid(player), "freeing the fighter frees its attached effects")
	_check(VfxSpawner.live_count() == 0, "and the live count drops back to 0")

func _test_cap() -> void:
	# A loop belongs to whoever started it (a status, a projectile): only one-shots are culled.
	var loop := VfxSpawner.play(_shell_recipe(&"test/loop", 1.0, true), Transform3D.IDENTITY)
	var recipe := _shell_recipe(&"test/one_shot", 1.0)
	var first: VfxPlayer = null
	for i in range(200):
		var player := VfxSpawner.play(recipe, Transform3D(Basis(), Vector3(i * 0.01, 0, 0)))
		if i == 0:
			first = player
	_check(VfxSpawner.live_count() <= VfxSpawner.MAX_LIVE, "live effects are capped (%d)" % VfxSpawner.live_count())
	await get_tree().process_frame
	_check(not is_instance_valid(first), "the oldest one-shot is culled first")
	_check(is_instance_valid(loop) and loop.visible, "a running loop is never culled")
	VfxSpawner.clear()
	await get_tree().process_frame
	_check(VfxSpawner.live_count() == 0, "clear() removes every effect")

func _test_socket_follows_hand() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.map_index = 1
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().create_timer(0.6).timeout
	var player := arena.get_node("Player") as Node3D
	var effect := VfxSpawner.play_on(_shell_recipe(&"test/loop", 1.0, true), player, &"hand_r")
	await get_tree().process_frame
	await get_tree().process_frame
	var skeleton := player.get_node("VisualRig").find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bone := skeleton.find_bone("hand_r")
	var hand := (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
	_check(effect.global_position.distance_to(hand) < 0.02,
			"an effect on the hand_r socket sits on the hand bone (%.3f m off)" % effect.global_position.distance_to(hand))
	arena.queue_free()
	await get_tree().process_frame

## Every map's environment glows only past the HDR threshold (effect cores), with no whole-scene
## bloom, so the toon fighters never glow.
func _test_glow() -> void:
	for map in ["arena", "colosseum_art", "caldera", "dojo_v3", "harbor", "frostbound_art", "verdant_art"]:
		var path := "res://scenes/arenas/%s_environment.tscn" % map
		var scene := (load(path) as PackedScene).instantiate()
		var world := scene as WorldEnvironment if scene is WorldEnvironment else scene.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment
		var env := world.environment
		_check(env.glow_enabled, "%s glows" % map)
		_check(env.glow_hdr_threshold >= 1.0, "%s glow threshold >= 1 (%.2f)" % [map, env.glow_hdr_threshold])
		_check(is_zero_approx(env.glow_bloom), "%s has no whole-scene bloom (%.2f)" % [map, env.glow_bloom])
		_check(env.glow_intensity >= 0.6 and env.glow_intensity <= 1.2, "%s glow intensity in range (%.2f)" % [map, env.glow_intensity])
		scene.free()

## Hits are sorted into four strength tiers.
func _test_hit_tiers() -> void:
	_check(HitFx.tier_of(5.0) == 0, "5 damage is a light hit")
	_check(HitFx.tier_of(10.0) == 1, "10 damage is a medium hit")
	_check(HitFx.tier_of(20.0) == 2, "20 damage is a heavy hit")
	_check(HitFx.tier_of(40.0) == 3, "40 damage is an ultimate-size hit")

## Every element (Steel included) plays the shared impact plus its own accent.
func _test_every_element_hits() -> void:
	for element in MatchSettings.ELEMENT_IDS:
		var shared_before := int(VfxSpawner.play_counts.get(&"shared/hit_medium", 0))
		var accent_id := StringName("%s/hit_accent" % element)
		var accent_before := int(VfxSpawner.play_counts.get(accent_id, 0))
		HitFx.play(element, Vector3(0, 0, -2), 10.0, Vector3.FORWARD)
		_check(int(VfxSpawner.play_counts.get(&"shared/hit_medium", 0)) == shared_before + 1, "%s plays the shared medium impact" % element)
		_check(int(VfxSpawner.play_counts.get(accent_id, 0)) == accent_before + 1, "%s plays its own hit accent" % element)
	VfxSpawner.clear()

## Matches warm the hit effects up front so the first hit of a round doesn't hitch on loading.
func _test_hit_warm() -> void:
	VfxSpawner.forget_cache()
	_check(not VfxSpawner.is_cached("shared/hit_heavy"), "the recipe cache starts cold")
	HitFx.warm()
	_check(VfxSpawner.is_cached("shared/hit_heavy") and VfxSpawner.is_cached("shadow/hit_accent"), "warming loads the tiers and every element accent")
