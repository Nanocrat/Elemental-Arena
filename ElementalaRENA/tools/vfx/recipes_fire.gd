extends RefCounted
## Fire, painted (2D rework): a white heart tearing into orange filaments and deep red edges,
## tapered tongues, ember slivers and soft grey smoke. Each recipe is authored at a 1 m body or
## radius and played at the ability's hitbox size; BODY layers are measured by what is drawn.
## Forward is -Z.

const B := preload("res://tools/vfx/recipe_builder.gd")
const R := VfxLayer.Role
const WARM := Color(1.0, 0.55, 0.2)
const COLD := Color(0.6, 0.8, 1.0)
const MARK: String = "res://assets/vfx/marks/fire_mark.png"
const STEADY: Array = [[0.0, 1.0], [1.0, 1.0]]

static var m: Dictionary = {}

static func build() -> void:
	for tone: String in ["fire", "charged"]:
		var p := "fire_" if tone == "fire" else "fire_hot_"
		m[p + "ball"] = B.paint("paint_%sball" % p, "ball", tone, {"fps": 24.0, "soft_distance": 0.15, "clear_view": 0.0, "pull": 0.7, "heat_shift": -0.2})   # a ball stays whole in front of anyone
		# At full charge it swallows the whole body (ultimates), so it opens and its fighter shows inside.
		m[p + "orb"] = B.paint("paint_%sorb" % p, "ball", tone, {"fps": 24.0, "soft_distance": 0.15, "heat_shift": -0.2, "clear_view": 0.75, "clear_margin": -0.3, "clear_self_margin": -0.3})
		m[p + "comet"] = B.paint("paint_%scomet" % p, "comet", tone, {"fps": 24.0, "along_flow": true, "billboard_mode": 0, "soft_distance": 0.15, "clear_view": 0.0, "pull": 0.3})
		m[p + "flame"] = B.paint("paint_%sflame" % p, "flame", tone, {"fps": 20.0, "billboard_mode": 2, "soft_distance": 0.1})
		m[p + "flame_fleck"] = B.paint("paint_%sflame_fleck" % p, "flame", tone, {"fps": 20.0, "is_particle": true, "billboard_mode": 1})
		m[p + "blast"] = B.paint("paint_%sblast" % p, "blast", tone, {"soft_distance": 0.2, "lens_clear": B.BURST_LENS})
		m[p + "blast_b"] = B.paint("paint_%sblast_b" % p, "blast_b", tone, {"soft_distance": 0.2, "lens_clear": B.BURST_LENS})
		m[p + "blast_fleck"] = B.paint("paint_%sblast_fleck" % p, "blast_b", tone, {"is_particle": true})
		m[p + "ember"] = B.sliver("paint_%sember" % p, tone)
	m["smoke"] = B.paint("paint_smoke", "smoke", "smoke", {"edge_soft": 0.16, "opacity": 0.8, "soft_distance": 0.6})
	m["smoke_fleck"] = B.paint("paint_smoke_fleck", "smoke", "smoke", {"edge_soft": 0.16, "opacity": 0.7, "is_particle": true, "soft_distance": 0.6})
	m["cone"] = B.paint("paint_fire_cone", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 5.0, "fps": 26.0, "soft_distance": 0.25, "clear_margin": 0.25})
	m["cone_in"] = B.paint("paint_fire_cone_in", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 4.0, "fps": 30.0, "heat_shift": 0.18, "soft_distance": 0.25, "clear_margin": 0.25})
	m["wrap"] = B.paint("paint_fire_wrap", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 4.0, "fps": 26.0})
	m["wall"] = B.paint("paint_fire_wall", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 22.0, "near_clear": 0.75, "fps": 20.0, "soft_distance": 0.1})
	m["wall_back"] = B.paint("paint_fire_wall_back", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 15.0, "near_clear": 1.0, "fps": 16.0, "heat_shift": -0.12, "opacity": 0.55, "halo_strength": 0.8})
	m["ring_wall"] = B.paint("paint_fire_ring_wall", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 20.0, "fps": 24.0, "soft_distance": 0.05})
	m["tornado"] = B.paint("paint_fire_tornado", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 6.0, "fps": 24.0, "clear_margin": 0.4, "clear_self_margin": 0.3, "near_clear": 0.55, "lens_clear": B.BURST_LENS})
	m["tornado_open"] = B.paint("paint_fire_tornado_open", "flame_band", "fire", {"mapping": 1, "billboard_mode": 0, "repeat_around": 6.0, "fps": 24.0, "near_clear": 0.9})
	B.paint("fire_grass_flame", "flame", "fire")
	# The bed of a burning patch of ground and the scorch it leaves (GrassFire lays them flat).
	B.paint("fire_ember_bed", "ink_pool", "fire", {"billboard_mode": 0, "heat_shift": 0.12, "opacity": 0.75})
	B.paint("fire_scorch", "ink_pool", "soot_ground", {"billboard_mode": 0, "looping": false, "fps": 0.0, "opacity": 0.85})
	m["ribbon"] = B.paint("paint_fire_ribbon", "flame_band", "fire", {"mapping": 3, "billboard_mode": 0, "repeat_around": 4.0, "fps": 26.0, "end_fade": 0.2, "heat_shift": 0.15})
	m["shock"] = B.arc("paint_fire_shock", "fire", {"thickness": 0.34, "grow_time": 0.55, "start_reach": 0.2, "torn": 0.7, "tile": Vector2(4, 1)})
	m["rim"] = B.arc("paint_fire_rim", "fire", {"thickness": 0.07, "torn": 0.8, "tile": Vector2(9, 1), "looping": true, "flow": 0.5})
	m["gather"] = B.arc("paint_fire_gather", "fire", {"thickness": 0.12, "grow_time": 0.95, "start_reach": 1.0, "reach": 0.25, "torn": 0.9, "tile": Vector2(6, 1)})
	m["slash"] = B.arc("paint_fire_slash", "fire", {"sweep": 0.55, "thickness": 0.42, "draw_time": 0.5, "torn": 0.8})
	_shots()
	_breath()
	_patches()
	_dash()
	_vortex()
	_vent()
	_kindle()
	_orb()
	_crucible()
	_status()
	# The ultimate's gathering: heat is dragged in along the ground and climbs him, then he lets go.
	B.save("fire/ultimate", [
		B.ground_arc(m["gather"], R.BODY, 0.0, 0.5, 4.5, [], 0.06),
		_wall(m["tornado"], R.EDGE, 0.0, 0.62, 0.8, 2.8, [[0.0, 1.6], [0.8, 0.8], [1.0, 0.8]], [[0.0, 0.5], [0.3, 0.0], [0.8, 0.1], [1.0, 1.0]], 420.0),
		_embers(30, 0.5, 0.0, B.process(Vector3.ZERO, 180.0, Vector2(-8.0, -6.0), Vector3(0, 1.0, 0), Vector2(0.2, 0.42),
			{"radius": 3.4, "align": true, "erode_from": 0.7})),
		B.light(WARM, 6.0, 8.0, 0.0, 0.6, [[0.0, 0.2], [0.8, 1.0], [1.0, 0.0]]),
	])
	B.save("fire/ultimate_release", [
		B.card("blast", m["fire_blast"], R.CORE, 0.0, 0.6, 4.6, [], [], Vector3(0, 1.1, 0), false, true),
		B.ground_arc(m["shock"], R.BODY, 0.0, 0.6, 5.0, [[0.0, 0.0], [0.45, 0.05], [1.0, 1.0]], 0.08),
		_embers(30, 0.9, 0.0, B.process(Vector3.UP, 75.0, Vector2(5.0, 12.0), Vector3(0, -6.0, 0), Vector2(0.2, 0.45),
			{"radius": 0.6, "align": true, "damping": 2.0, "erode_from": 0.4})),
	])
	B.save("fire/hit_accent", [
		B.card("blast_b", m["fire_blast_b"], R.BODY, 0.0, 0.34, 1.35, [], [], Vector3(0, 0, -0.1), false, true),
		_embers(9, 0.45, 0.0, B.process(Vector3(0, 0.3, -1), 55.0, Vector2(3.0, 7.0), Vector3(0, -2, 0), Vector2(0.16, 0.34),
			{"align": true, "damping": 3.0, "erode_from": 0.4})),
	])
	B.save("fire/cast", [
		B.ground_arc(m["slash"], R.BODY, 0.0, 0.32, 0.75, [[0.0, 0.0], [0.6, 0.1], [1.0, 1.0]], 0.95, false, Vector3(18, 0, 12)),
		_embers(8, 0.45, 0.0, B.process(Vector3.UP, 30.0, Vector2(1.0, 2.8), Vector3(0, 1, 0), Vector2(0.1, 0.2), {"ring": 0.45, "align": true, "erode_from": 0.4})),
	])
	B.save("fire/windup", [
		B.card("ball", m["fire_ball"], R.BODY, 0.0, 0.4, 0.28, [[0.0, 0.85], [0.5, 1.15], [1.0, 0.85]], [], Vector3.ZERO, true),
		_embers(8, 0.35, 0.0, B.process(Vector3.ZERO, 180.0, Vector2(-1.4, -0.9), Vector3.ZERO, Vector2(0.07, 0.14), {"radius": 0.42, "align": true, "erode_from": 0.7}), true),
	], 0.4, true)

static func _mark(radius: float, life: float, loop: bool = false) -> VfxLayer:
	var layer := B.decal(load(MARK), radius, Color(1, 1, 1, 0.9), 0.0, life, [] if loop else [[0.0, 0.0], [0.6, 0.1], [1.0, 1.0]])
	layer.loop = loop
	return layer

static func _embers(amount: int, life: float, start: float, process: ParticleProcessMaterial, loop: bool = false, tone: String = "fire_") -> VfxLayer:
	return B.flecks(m[tone + "ember"], B.specks(amount), life, start, process, 0.0 if loop else 1.0, loop)

static func _wall(material: Material, role: VfxLayer.Role, start: float, life: float, radius: float, height: float,
		scale_points: Array, erosion_points: Array, spin: float = 0.0, loop: bool = false) -> VfxLayer:
	var layer := B.mesh(&"Column_Open", material, role, start, life, scale_points, erosion_points,
		Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), Vector3.ZERO), Vector3(0, spin, 0), loop)
	return layer

static func _shots() -> void:
	B.save("fire/fireball", [
		B.card("ball", m["fire_ball"], R.BODY, 0.0, 0.5, 1.0, [[0.0, 1.0], [0.5, 1.05], [1.0, 1.0]], [], Vector3.ZERO, true),
		B.card("comet", m["fire_comet"], R.EDGE, 0.0, 0.5, 3.1, [], [], Vector3(0, 0, 1.05), true),
		_embers(12, 0.45, 0.0, B.process(Vector3(0, 0.15, 1), 30.0, Vector2(1.0, 3.5), Vector3(0, 1.2, 0), Vector2(0.18, 0.4),
			{"radius": 0.4, "align": true, "damping": 1.0, "erode_from": 0.35}), true),
		B.light(WARM, 2.2, 3.5, 0.0, 1.0, STEADY),
	], 0.5, true)
	B.save("fire/fireball_impact", [
		B.card("blast", m["fire_blast"], R.BODY, 0.0, 0.42, 2.5, [], [], Vector3.ZERO, false, true),
		B.card("smoke", m["smoke"], R.UNDERLAY, 0.1, 0.7, 1.3, [[0.0, 0.8], [1.0, 1.25]], [], Vector3(0, 0.25, 0.1), false, false),
		_embers(14, 0.5, 0.0, B.process(Vector3(0, 0.4, 0), 180.0, Vector2(3, 9), Vector3(0, -3, 0), Vector2(0.18, 0.42),
			{"damping": 4.0, "align": true, "erode_from": 0.35})),
	])
	var small: Array[VfxLayer] = [
		B.card("blast_b", m["fire_blast_b"], R.BODY, 0.0, 0.26, 0.85, [], [], Vector3(0, 0, -0.12), false, true),
		_embers(6, 0.28, 0.0, B.process(Vector3(0, 0.1, -1), 45.0, Vector2(3, 6), Vector3(0, 1, 0), Vector2(0.12, 0.24),
			{"damping": 4.0, "align": true, "erode_from": 0.35})),
	]
	B.save("fire/fist_burst", small)
	var heavy: Array[VfxLayer] = [
		B.card("blast_b", m["fire_blast_b"], R.BODY, 0.0, 0.3, 1.15, [], [], Vector3(0, 0, -0.12), false, true),
		B.ground_arc(m["slash"], R.ACCENT, 0.0, 0.3, 0.95, [[0.0, 0.0], [0.6, 0.1], [1.0, 1.0]], 0.0, false, Vector3(0, 0, 62)),
		B.ground_arc(m["slash"], R.ACCENT, 0.04, 0.3, 0.75, [[0.0, 0.0], [0.6, 0.1], [1.0, 1.0]], 0.0, false, Vector3(0, 0, -48)),
		_embers(10, 0.35, 0.0, B.process(Vector3(0, 0.1, -1), 60.0, Vector2(3, 7), Vector3(0, 1, 0), Vector2(0.14, 0.28),
			{"damping": 4.0, "align": true, "erode_from": 0.35})),
	]
	B.save("fire/fist_burst_heavy", heavy)

## The stream is the unit cone (apex at the origin, 1 m long): the executor stretches it to the
## hitbox. Tongues tear along it to its far end. `breath_flames` rides unscaled at the mouth.
static func _breath() -> void:
	# It reaches right up to whoever it burns, so its flames open closer to them than other fire does.
	var fleck := B.paint("paint_fire_breath_fleck", "blast_b", "fire", {"is_particle": true, "clear_margin": 0.25})
	var soot := B.paint("paint_fire_breath_soot", "smoke", "smoke", {"edge_soft": 0.16, "opacity": 0.7, "is_particle": true, "soft_distance": 0.6, "clear_margin": 0.25})
	B.save("fire/breath_stream", [
		B.mesh(&"Cone_Open", m["cone"], R.BODY, 0.0, 0.5, [], [], Transform3D.IDENTITY, Vector3(0, 0, 120), true),
		B.mesh(&"Cone_Open", m["cone_in"], R.CORE, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3(0.6, 0.6, 0.82)), Vector3.ZERO), Vector3(0, 0, -170), true),
	], 0.5, true)
	B.save("fire/breath_flames", [
		B.flecks(fleck, 14, 0.45, 0.0, B.process(Vector3(0, 0, -1), 9.0, Vector2(13, 17), Vector3(0, 1.5, 0), Vector2(1.0, 1.5),
			{"radius": 0.1, "damping": 6.0, "spin": 60.0, "erode_from": 0.8, "grow": [[0.0, 0.35], [1.0, 1.6]]}), 0.0, true),
		_embers(18, 0.5, 0.0, B.process(Vector3(0, 0, -1), 14.0, Vector2(12, 20), Vector3(0, 1.5, 0), Vector2(0.25, 0.5),
			{"radius": 0.1, "align": true, "damping": 3.0, "erode_from": 0.4}), true),
		B.flecks(soot, 5, 0.8, 0.0, B.process(Vector3(0, 0.12, -1), 12.0, Vector2(9, 12), Vector3(0, 2.0, 0), Vector2(0.8, 1.2),
			{"radius": 0.2, "damping": 5.0, "erode_from": 0.6, "grow": [[0.0, 0.4], [1.0, 1.8]]}), 0.0, true),
		B.light(WARM, 3.0, 7.0, 0.0, 1.0, STEADY),
	], 0.5, true)

## Flames standing on a patch: a few upright cards at different depths, each on its own frame.
static func _standing(count: int, spread: float, width: float, tone: String = "fire_", role: VfxLayer.Role = R.BODY) -> Array[VfxLayer]:
	var layers: Array[VfxLayer] = []
	var info := B.sheet("flame")
	for index in range(count):
		var angle := TAU * index / count + 0.6
		var wide := width * (1.0 - 0.18 * (index % 3))
		var tall := wide / float(info["w"])
		layers.append(B.card("flame", m[tone + "flame"], role, 0.0, 0.6, wide, [[0.0, 1.0], [0.5, 1.06], [1.0, 1.0]], [],
			Vector3(cos(angle) * spread, tall * 0.46, sin(angle) * spread), true))
	return layers

static func _patches() -> void:
	var scorch: Array[VfxLayer] = [_mark(0.62, 1.0, true)]
	scorch.append_array(_standing(3, 0.24, 0.5))
	scorch.append(_embers(6, 0.8, 0.0, B.process(Vector3.UP, 22.0, Vector2(0.8, 1.9), Vector3(0, 0.6, 0), Vector2(0.08, 0.17),
		{"radius": 0.35, "align": true, "erode_from": 0.4}), true))
	B.save("fire/scorch_patch", scorch, 0.6, true)
	for hot in [false, true]:
		var layers: Array[VfxLayer] = [_mark(0.5, 1.0, true)]
		layers.append_array(_standing(3 if hot else 2, 0.17, 0.62 if hot else 0.48))
		layers.append(_embers(8 if hot else 4, 0.7, 0.0, B.process(Vector3.UP, 22.0, Vector2(0.9, 2.2), Vector3(0, 0.6, 0), Vector2(0.08, 0.18),
			{"radius": 0.3, "align": true, "erode_from": 0.4}), true))
		B.save("fire/dash_trail_patch_hot" if hot else "fire/dash_trail_patch", layers, 0.6, true)

static func _dash() -> void:
	B.save("fire/dash_wrap", [
		B.mesh(&"Shell_Half", m["wrap"], R.BODY, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 1.7)), Vector3(0, 0, 0.1)), Vector3(0, 0, 260), true),
		B.flecks(m["fire_flame_fleck"], 16, 0.34, 0.0, B.process(Vector3(0, 0.4, 1), 30.0, Vector2(0.4, 1.2), Vector3(0, 2.5, 0), Vector2(0.55, 1.0),
			{"radius": 0.35, "erode_from": 0.3}), 0.0, true),
		_embers(14, 0.45, 0.0, B.process(Vector3(0, 0.3, 1), 50.0, Vector2(1.0, 3.0), Vector3(0, 1.5, 0), Vector2(0.1, 0.22),
			{"radius": 0.4, "align": true, "erode_from": 0.4}), true),
		B.light(WARM, 2.5, 2.6, 0.0, 1.0, STEADY),
	], 0.5, true)
	B.save("fire/dash_end", [
		B.card("blast_b", m["fire_blast_b"], R.ACCENT, 0.0, 0.3, 1.1, [], [], Vector3(0, 0.1, 0), false, true),
		B.card("smoke", m["smoke"], R.UNDERLAY, 0.04, 0.75, 1.1, [[0.0, 0.7], [1.0, 1.3]], [], Vector3(0, 0.3, 0)),
		_embers(8, 0.5, 0.0, B.process(Vector3.UP, 70.0, Vector2(2, 4), Vector3(0, -2, 0), Vector2(0.12, 0.24),
			{"radius": 0.3, "align": true, "erode_from": 0.4})),
	])

static func _vortex() -> void:
	var swirl := 1.0 / 0.345
	B.save("fire/vortex", [
		_wall(m["tornado_open"], R.BODY, 0.0, 0.5, 1.0, 1.25, [], [], 520.0, true),
		B.mesh(&"Swirl_Ribbon", m["ribbon"], R.ACCENT, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3(swirl, 1.6, swirl)), Vector3.ZERO), Vector3(0, 700, 0), true),
		B.ground_arc(m["rim"], R.GROUND, 0.0, 1.0, 1.0, [], 0.04, true),
		_mark(1.0, 1.0, true),
		_embers(18, 0.8, 0.0, B.process(Vector3.UP, 20.0, Vector2(2.0, 4.0), Vector3(0, 1.0, 0), Vector2(0.1, 0.2),
			{"ring": 0.85, "align": true, "erode_from": 0.4}), true),
		B.light(WARM, 3.0, 3.0, 0.0, 1.0, STEADY),
	], 0.5, true)
	B.save("fire/vortex_end", [
		B.ground_arc(m["shock"], R.GROUND, 0.0, 0.42, 1.6, [[0.0, 0.0], [0.45, 0.1], [1.0, 1.0]], 0.08),
		_wall(m["tornado"], R.BODY, 0.0, 0.32, 1.0, 1.7, [[0.0, 1.0], [1.0, 1.45]], [[0.0, 0.0], [0.4, 0.25], [1.0, 1.0]], 620.0),
		B.card("smoke", m["smoke"], R.UNDERLAY, 0.08, 0.8, 1.7, [[0.0, 0.8], [1.0, 1.3]], [], Vector3(0, 0.5, 0)),
		_embers(16, 0.6, 0.0, B.process(Vector3(0, 0.5, 0), 90.0, Vector2(3, 6), Vector3(0, -3, 0), Vector2(0.1, 0.22),
			{"ring": 0.8, "damping": 3.0, "align": true, "erode_from": 0.4})),
		B.light(WARM, 4.0, 3.0, 0.0, 0.25),
	])

## A blast authored for a 1 m radius: a drawn ring runs out to exactly the edge while a low wall
## of flame stands up on it.
static func _ring_blast(id: String, heart: float, smoke_life: float, life: float = 0.0) -> void:
	var low := 0.34
	var layers: Array[VfxLayer] = [
		B.ground_arc(m["shock"], R.BODY, 0.0, 0.5, 1.0, [[0.0, 0.0], [0.5, 0.05], [1.0, 1.0]], 0.02),
		_wall(m["ring_wall"], R.EDGE, 0.0, 0.5, 1.0, low, [[0.0, 0.25], [0.35, 0.96], [1.0, 1.0]], [[0.0, 0.0], [0.5, 0.05], [1.0, 1.0]]),
		B.card("blast", m["fire_blast"], R.CORE, 0.0, 0.42, heart, [], [], Vector3(0, 0.22, 0), false, true),
		B.card("smoke", m["smoke"], R.UNDERLAY, 0.15, smoke_life, 0.8, [[0.0, 0.7], [1.0, 1.35]], [], Vector3(0, 0.3, 0)),
		_mark(0.85, 1.3),
		_embers(26, 0.65, 0.04, B.process(Vector3(0, 1.0, 0), 45.0, Vector2(0.6, 1.5), Vector3(0, -1.0, 0), Vector2(0.03, 0.07),
			{"ring": 0.7, "align": true, "erode_from": 0.4})),
		B.light(WARM, 6.0, 2.0, 0.0, 0.35),
	]
	B.save(id, layers, life)

static func _vent() -> void:
	_ring_blast("fire/heat_vent", 1.25, 0.8)

static func _kindle() -> void:
	# In each hand while he breathes in: a white-blue heart with embers dragged into it...
	B.save("fire/kindle", [
		B.card("ball", m["fire_hot_ball"], R.CORE, 0.0, 0.4, 0.38, [[0.0, 0.85], [0.5, 1.15], [1.0, 0.85]], [], Vector3.ZERO, true),
		_embers(16, 0.4, 0.0, B.process(Vector3.ZERO, 180.0, Vector2(-2.2, -1.6), Vector3.ZERO, Vector2(0.12, 0.24),
			{"radius": 0.7, "align": true, "erode_from": 0.6}), true, "fire_hot_"),
		B.light(COLD, 1.4, 2.0, 0.0, 1.0, STEADY),
	], 0.4, true)
	# ...drawn up round the body from the ground...
	B.save("fire/kindle_gather", [
		_wall(m["tornado_open"], R.EDGE, 0.0, 0.5, 0.75, 1.5, [[0.0, 1.3], [1.0, 0.9]], [[0.0, 0.6], [0.3, 0.15], [1.0, 0.7]], 420.0, true),
		B.ground_arc(m["gather"], R.BODY, 0.0, 0.5, 1.6, [], 0.05, true),
	], 0.5, true)
	# ...and lit.
	B.save("fire/kindle_burst", [
		B.card("blast_b", B.paint("fire_hot_blast", "blast_b", "charged", {"pull": 0.4}), R.CORE, 0.0, 0.42, 2.0, [], [], Vector3(0, 1.1, 0), false, true),
		B.ground_arc(m["shock"], R.BODY, 0.0, 0.45, 1.8, [[0.0, 0.0], [0.45, 0.05], [1.0, 1.0]], 0.06),
		_embers(18, 0.6, 0.0, B.process(Vector3.UP, 60.0, Vector2(2.5, 6.0), Vector3(0, 1, 0), Vector2(0.14, 0.3),
			{"radius": 0.4, "align": true, "damping": 2.0, "erode_from": 0.4}), false, "fire_hot_"),
		B.light(COLD, 5.0, 5.0, 0.0, 0.3),
	])
	var buff: Array[VfxLayer] = _standing(3, 0.05, 0.42, "fire_hot_")
	buff.append(_embers(10, 0.55, 0.0, B.process(Vector3.UP, 40.0, Vector2(0.6, 1.6), Vector3(0, 0.8, 0), Vector2(0.09, 0.18),
		{"radius": 0.12, "align": true, "erode_from": 0.4}), true, "fire_hot_"))
	buff.append(B.light(COLD, 1.0, 1.6, 0.0, 1.0, STEADY))
	B.save("fire/kindle_buff", buff, 0.6, true)
	# The burning mark over a fighter's head, and the double jump's jet (1 = its size in metres).
	B.save("fire/burn_mark", _standing(2, 0.02, 0.34), 0.6, true)
	B.save("fire/flame_jump", [
		_wall(m["ring_wall"], R.BODY, 0.0, 0.4, 0.3, 0.3, [[0.0, 0.4], [0.3, 1.0], [1.0, 1.1]], [[0.0, 0.0], [0.45, 0.1], [1.0, 1.0]], 160.0),
		B.card("blast_b", m["fire_blast_b"], R.CORE, 0.0, 0.36, 0.62, [], [], Vector3(0, 0.05, 0), false, true),
		_embers(12, 0.45, 0.0, B.process(Vector3.DOWN, 45.0, Vector2(1.0, 2.6), Vector3(0, 1, 0), Vector2(0.07, 0.16),
			{"radius": 0.12, "align": true, "erode_from": 0.4})),
	])

static func _orb() -> void:
	for full in [false, true]:
		var tone := "fire_hot_" if full else "fire_"
		B.save("fire/orb_charge_full" if full else "fire/orb_charge", [
			B.card("ball", m[tone + ("orb" if full else "ball")], R.BODY, 0.0, 0.3, 1.0, [[0.0, 0.98], [0.5, 1.02], [1.0, 0.98]], [], Vector3.ZERO, true),
			_embers(14, 0.45, 0.0, B.process(Vector3.ZERO, 180.0, Vector2(-1.8, -1.2), Vector3.ZERO, Vector2(0.12, 0.26),
				{"radius": 1.2, "align": true, "erode_from": 0.6}), true, tone),
			B.light(COLD if full else WARM, 1.6, 3.0, 0.0, 1.0, STEADY),
		], 0.3, true)
	B.save("fire/orb_explosion", [
		B.card("blast", m["fire_blast"], R.BODY, 0.0, 0.55, 2.0, [], [], Vector3.ZERO, false, true),
		B.card("blast_b", m["fire_blast_b"], R.CORE, 0.05, 0.42, 1.2, [], [], Vector3(0, 0.1, 0), false, true),
		B.ground_arc(m["shock"], R.GROUND, 0.0, 0.45, 1.0, [[0.0, 0.0], [0.45, 0.05], [1.0, 1.0]], -0.28),
		B.flecks(m["smoke_fleck"], 5, 1.0, 0.12, B.process(Vector3.UP, 60.0, Vector2(0.2, 0.45), Vector3(0, 0.15, 0), Vector2(0.55, 0.9),
			{"radius": 0.5, "spin": 20.0, "erode_from": 0.6, "grow": [[0.0, 0.6], [1.0, 1.3]]})),
		_embers(26, 0.75, 0.0, B.process(Vector3.UP, 85.0, Vector2(1.5, 3.4), Vector3(0, -2.0, 0), Vector2(0.05, 0.11),
			{"radius": 0.3, "align": true, "erode_from": 0.4})),
		B.light(WARM, 7.0, 3.0, 0.0, 0.35),
	])

## Crucible. The wall is a 1 m-radius ring the executor scales to the live gameplay radius every
## frame, so what burns you is what you see. Licks stand on the rim; the eruption is a pillar.
static func _crucible() -> void:
	var sparks := _embers(30, 1.1, 0.0, B.process(Vector3.UP, 12.0, Vector2(1.6, 3.6), Vector3(0, 0.8, 0), Vector2(0.03, 0.05),
		{"ring": 0.98, "align": true, "erode_from": 0.4}), true)
	sparks.local_coords = true
	B.save("fire/crucible_wall", [
		_wall(m["wall"], R.BODY, 0.0, 0.5, 1.0, 2.2, [], [], 0.0, true),
		_wall(m["wall_back"], R.EDGE, 0.0, 0.5, 1.02, 3.2, [], [], 0.0, true),
		B.ground_arc(m["rim"], R.GROUND, 0.0, 1.0, 1.02, [], 0.05, true),
		sparks,
	], 0.5, true)
	B.save("fire/crucible_lick", _standing(1, 0.0, 1.5, "fire_", R.EDGE), 0.6, true)
	# The tell: a ring drawn on the ground at the wall's radius, embers rising along it.
	B.save("fire/crucible_warn", [
		B.ground_arc(m["rim"], R.BODY, 0.0, 0.8, 1.0, [[0.0, 0.75], [1.0, 0.0]], 0.06),
		B.ground_arc(m["gather"], R.ACCENT, 0.0, 0.8, 1.0, [[0.0, 0.0], [0.8, 0.0], [1.0, 1.0]], 0.07),
		_wall(m["ring_wall"], R.EDGE, 0.25, 0.55, 1.0, 0.09, [], [[0.0, 0.7], [1.0, 0.0]]),
	])
	B.save("fire/crucible_erupt", [
		_wall(m["tornado"], R.BODY, 0.0, 0.85, 1.0, 4.2, [[0.0, 0.55], [0.12, 1.0], [1.0, 1.02]], [[0.0, 0.0], [0.5, 0.08], [1.0, 1.0]], 240.0),
		_wall(m["tornado"], R.EDGE, 0.05, 0.8, 0.55, 5.6, [[0.0, 0.5], [0.15, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.5, 0.1], [1.0, 1.0]], -320.0),
		B.card("blast", m["fire_blast"], R.CORE, 0.0, 0.6, 3.6, [], [], Vector3(0, 0.8, 0), false, true),
		B.ground_arc(m["shock"], R.GROUND, 0.0, 0.6, 2.2, [[0.0, 0.0], [0.45, 0.05], [1.0, 1.0]], 0.06),
		_mark(1.2, 1.8),
		B.flecks(m["smoke_fleck"], 7, 1.5, 0.25, B.process(Vector3.UP, 35.0, Vector2(0.7, 1.5), Vector3(0, 0.3, 0), Vector2(0.9, 1.5),
			{"radius": 0.7, "spin": 15.0, "erode_from": 0.6, "grow": [[0.0, 0.6], [1.0, 1.4]]})),
		_embers(44, 1.2, 0.0, B.process(Vector3.UP, 50.0, Vector2(3.0, 7.0), Vector3(0, -3.0, 0), Vector2(0.09, 0.2),
			{"radius": 0.5, "align": true, "erode_from": 0.4})),
		B.light(WARM, 10.0, 6.0, 0.0, 0.7),
	])

static func _status() -> void:
	var hand: Array[VfxLayer] = _standing(2, 0.02, 0.2)
	hand.append(_embers(6, 0.6, 0.0, B.process(Vector3.UP, 35.0, Vector2(0.5, 1.4), Vector3(0, 1.0, 0), Vector2(0.05, 0.09),
		{"radius": 0.06, "align": true, "erode_from": 0.4}), true))
	B.save("fire/hand_flame", hand, 0.6, true)
	var feet: Array[VfxLayer] = _standing(3, 0.26, 0.34, "fire_", R.EDGE)
	feet.append(_embers(6, 0.8, 0.0, B.process(Vector3.UP, 25.0, Vector2(0.8, 1.6), Vector3(0, 0.8, 0), Vector2(0.05, 0.1),
		{"ring": 0.3, "align": true, "erode_from": 0.4}), true))
	B.save("fire/feet_flame", feet, 0.6, true)
	_ring_blast("fire/overheat", 1.0, 1.3, 1.5)
	var burning: Array[VfxLayer] = _standing(3, 0.2, 0.5)
	for layer in burning:
		layer.offset.origin.y -= 0.45
	burning.append(_embers(8, 0.7, 0.0, B.process(Vector3.UP, 30.0, Vector2(0.8, 1.8), Vector3(0, 1.0, 0), Vector2(0.06, 0.12),
		{"radius": 0.3, "align": true, "erode_from": 0.4}), true))
	burning.append(B.light(WARM, 0.8, 2.0, 0.0, 1.0, STEADY))
	B.save("fire/burn_status", burning, 0.6, true)
