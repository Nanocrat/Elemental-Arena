extends RefCounted
## Shadow, painted as wet ink (2D rework): glossy black bodies, violet only where the ink thins,
## torn splashes that neck into slivers, whips that lash out of pools. Authored at a 1 m body or
## radius and played at the ability's hitbox size. Forward is -Z.

const B := preload("res://tools/vfx/recipe_builder.gd")
const R := VfxLayer.Role
const VIOLET := Color(0.55, 0.25, 1.0)
const STEADY: Array = [[0.0, 1.0], [1.0, 1.0]]
const DRY: Array = [[0.0, 0.0], [0.55, 0.08], [1.0, 1.0]]

static var m: Dictionary = {}

static func build() -> void:
	m["splat"] = B.paint("paint_ink_splat", "ink_splat", "ink", {"soft_distance": 0.1, "clear_view": 1.0})
	m["splat_b"] = B.paint("paint_ink_splat_b", "ink_splat_b", "ink", {"soft_distance": 0.1, "clear_view": 1.0})
	m["splat_flat"] = B.paint("paint_ink_splat_flat", "ink_splat_b", "ink", {"billboard_mode": 0, "soft_distance": 0.0})
	m["splat_fleck"] = B.paint("paint_ink_splat_fleck", "ink_splat", "ink", {"is_particle": true, "soft_distance": 0.1})
	m["tendril"] = B.paint("paint_ink_tendril", "ink_tendril", "ink", {"billboard_mode": 2, "soft_distance": 0.05, "clear_view": 1.0})
	m["pool"] = B.paint("paint_ink_pool", "ink_pool", "ink", {"billboard_mode": 0, "fps": 12.0, "soft_distance": 0.0})
	m["orb"] = B.paint("paint_ink_orb", "ink_orb", "ink", {"fps": 16.0, "soft_distance": 0.1, "clear_view": 1.0})
	m["wisps"] = B.paint("paint_ink_wisps", "wisp_band", "ink", {"mapping": 1, "billboard_mode": 0, "repeat_around": 5.0, "fps": 14.0, "soft_distance": 0.05, "clear_view": 1.0, "clear_self_margin": 0.3})
	m["veil"] = B.paint("paint_ink_veil", "wisp_band", "ink", {"mapping": 1, "billboard_mode": 0, "repeat_around": 4.0, "fps": 10.0, "opacity": 0.85, "soft_distance": 0.3})
	m["veil_own"] = B.paint("paint_ink_veil_own", "wisp_band", "ink", {"mapping": 1, "billboard_mode": 0, "repeat_around": 4.0, "fps": 10.0, "opacity": 0.4, "soft_distance": 0.3, "clear_view": 1.0, "clear_margin": 0.25})
	m["mist"] = B.paint("paint_ink_mist", "smoke", "ink", {"is_particle": true, "edge_soft": 0.2, "heat_shift": -0.42, "opacity": 0.92, "halo_strength": 0.0, "soft_distance": 0.5})
	m["mist_own"] = B.paint("paint_ink_mist_own", "smoke", "ink", {"is_particle": true, "edge_soft": 0.2, "heat_shift": -0.42, "opacity": 0.35, "halo_strength": 0.0, "soft_distance": 0.5, "clear_view": 1.0, "clear_margin": 0.25})
	m["drop"] = B.sliver("paint_ink_drop", "ink", {"heat_shift": -0.55, "backing_width": 0.3})
	m["glint"] = B.sliver("paint_ink_glint", "violet")
	m["ring"] = B.arc("paint_ink_ring", "ink", {"thickness": 0.42, "grow_time": 0.5, "start_reach": 0.15, "torn": 1.1, "tile": Vector2(5, 1), "heat_shift": -0.42})
	m["edge"] = B.arc("paint_ink_edge", "violet", {"thickness": 0.05, "torn": 0.9, "tile": Vector2(8, 1), "looping": true, "flow": 0.25})
	m["edge_card"] = B.arc("paint_ink_edge_card", "ink", {"thickness": 0.36, "torn": 1.7, "tile": Vector2(5, 1), "looping": true, "flow": 0.7, "billboard_mode": 1, "wobble": 0.45, "heat_shift": -0.22, "backing_width": 0.3, "clear_view": 1.0})
	m["rim"] = B.arc("paint_ink_rim", "ink", {"thickness": 0.09, "torn": 1.8, "tile": Vector2(4, 1), "looping": true, "flow": 0.9, "billboard_mode": 1, "heat_shift": -0.2})
	m["close"] = B.arc("paint_ink_close", "violet", {"thickness": 0.10, "grow_time": 0.95, "start_reach": 1.0, "reach": 0.15, "torn": 1.0, "tile": Vector2(6, 1)})
	m["blade"] = B.arc("paint_ink_blade", "ink", {"sweep": 0.46, "thickness": 0.62, "torn": 0.7, "tile": Vector2(3, 1), "looping": true, "flow": 0.8, "heat_shift": -0.34})
	m["slash"] = B.arc("paint_ink_slash", "ink", {"sweep": 0.6, "thickness": 0.45, "draw_time": 0.5, "torn": 1.0, "heat_shift": -0.36})
	var brush := {"tiles": B.SHEETS % "tiles"}
	brush.merge(B._palette_params("ink", {}))
	B.fresh("res://shaders/vfx/vfx_brush.gdshader", "ink_brush", brush)
	_common()
	_kit()
	_masquerade()
	_tiers()

static func _drops(amount: int, life: float, process: ParticleProcessMaterial, loop: bool = false, start: float = 0.0, glint: bool = false) -> VfxLayer:
	return B.flecks(m["glint" if glint else "drop"], amount, life, start, process, 0.0 if loop else 1.0, loop)

## A flat painted card on the ground whose drawing reaches `radius` metres.
static func _flat(sheet_name: String, material: Material, role: VfxLayer.Role, start: float, life: float, radius: float,
		scale_points: Array, erosion_points: Array, height: float, loop: bool = false, turn: float = 0.0) -> VfxLayer:
	var layer := B.card(sheet_name, material, role, start, life, radius * 2.0, scale_points, erosion_points, Vector3(0, height, 0), loop)
	layer.offset.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -PI * 0.5) * layer.offset.basis
	return layer

static func _wall(material: Material, role: VfxLayer.Role, start: float, life: float, radius: float, height: float,
		scale_points: Array, erosion_points: Array, spin: float, loop: bool = false) -> VfxLayer:
	return B.mesh(&"Column_Open", material, role, start, life, scale_points, erosion_points,
		Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), Vector3.ZERO), Vector3(0, spin, 0), loop)

## Whips standing on the ground inside `radius`; the outermost reach exactly to it.
static func _whips(count: int, radius: float, width: float, start: float, life: float) -> Array[VfxLayer]:
	var layers: Array[VfxLayer] = []
	for index in range(count):
		var angle := TAU * index / count + 0.5
		var wide := width * (1.0 if index % 2 == 0 else 0.8)
		var reach := (radius - wide * 0.5) * (1.0 if index > 0 else 0.0)
		var tall := wide / float(B.sheet("ink_tendril")["w"])
		layers.append(B.card("ink_tendril", m["tendril"], R.EDGE, start + 0.025 * index, life, wide, [], [],
			Vector3(cos(angle) * reach, tall * 0.49, sin(angle) * reach)))
	return layers

static func _common() -> void:
	# Ink thrown from a body: Fade, Meld, shades popping (played bigger for bigger moments).
	B.save("shadow/puff", [
		B.card("ink_splat_b", m["splat_b"], R.BODY, 0.0, 0.5, 1.5, [], [], Vector3.ZERO, false, true),
		B.flecks(m["mist"], 4, 0.6, 0.0, B.process(Vector3.UP, 60.0, Vector2(0.4, 1.0), Vector3(0, 0.6, 0), Vector2(0.7, 1.1),
			{"radius": 0.25, "spin": 25.0, "damping": 1.0, "erode_from": 0.3, "grow": [[0.0, 0.6], [1.0, 1.3]]})),
		_drops(10, 0.55, B.process(Vector3(0, 0.6, 0), 180.0, Vector2(2.0, 5.0), Vector3(0, -9, 0), Vector2(0.14, 0.3), {"align": true, "erode_from": 0.5})),
	])
	# Where a palm, elbow or kick lands: a splash thrown along the blow.
	B.save("shadow/splash", [
		B.card("ink_splat", m["splat"], R.BODY, 0.0, 0.42, 1.35, [], [], Vector3(0, 0, -0.15), false, true),
		B.ground_arc(m["slash"], R.EDGE, 0.0, 0.34, 0.85, DRY, 0.0, false, Vector3(0, 0, 64)),
		_drops(12, 0.5, B.process(Vector3(0, 0.35, -1), 38.0, Vector2(3.5, 8.0), Vector3(0, -12, 0), Vector2(0.16, 0.34), {"align": true, "erode_from": 0.5})),
		_drops(5, 0.25, B.process(Vector3(0, 0.1, -1), 70.0, Vector2(4.0, 8.0), Vector3.ZERO, Vector2(0.14, 0.26), {"align": true, "damping": 6.0, "erode_from": 0.3}), false, 0.0, true),
	])
	B.save("shadow/fade_wisps", [
		B.flecks(m["mist"], 9, 0.7, 0.0, B.process(Vector3.UP, 25.0, Vector2(0.3, 0.8), Vector3(0, 0.6, 0), Vector2(0.55, 0.95),
			{"radius": 0.45, "spin": 20.0, "erode_from": 0.25}), 0.0, true),
		_drops(8, 0.6, B.process(Vector3.DOWN, 30.0, Vector2(0.2, 0.8), Vector3(0, -5, 0), Vector2(0.09, 0.18), {"radius": 0.4, "align": true, "erode_from": 0.6}), true),
	], 0.7, true)
	# A pool of ink on the ground (Meld's puddle, its exit pool), exactly 1 m in radius.
	B.save("shadow/pool", [
		_flat("ink_pool", m["pool"], R.BODY, 0.0, 1.0, 1.0, [], [], 0.0, true),
		_wall(m["wisps"], R.EDGE, 0.0, 1.0, 0.8, 0.28, [], [], 30.0, true),
		_drops(6, 0.7, B.process(Vector3.UP, 12.0, Vector2(0.8, 1.6), Vector3(0, -2.0, 0), Vector2(0.06, 0.12), {"ring": 0.7, "align": true, "erode_from": 0.5}), true, 0.0, true),
	], 1.0, true)
	# A shock of ink running out to exactly 1 m.
	B.save("shadow/burst", [
		B.ground_arc(m["ring"], R.BODY, 0.0, 0.5, 1.0, DRY, 0.06),
		_wall(m["wisps"], R.EDGE, 0.0, 0.45, 1.0, 0.42, [[0.0, 0.25], [0.4, 0.95], [1.0, 1.0]], DRY, 60.0),
		B.card("ink_splat_b", m["splat_b"], R.CORE, 0.0, 0.5, 1.25, [], [], Vector3(0, 0.3, 0), false, true),
		_drops(14, 0.6, B.process(Vector3.UP, 60.0, Vector2(1.4, 3.0), Vector3(0, -5, 0), Vector2(0.07, 0.15), {"radius": 0.4, "align": true, "erode_from": 0.5})),
	])

static func _kit() -> void:
	# Dusk Blades: a crescent of ink, 1 m across, dripping behind.
	var blade: Array[VfxLayer] = [
		B.ground_arc(m["blade"], R.BODY, 0.0, 0.5, 0.5, [], 0.0, true, Vector3(0, 0, 38)),
		B.ground_arc(m["blade"], R.EDGE, 0.0, 0.5, 0.46, [], 0.0, true, Vector3(0, 0, -52)),
		_drops(10, 0.35, B.process(Vector3(0, 0, 1), 20.0, Vector2(0.5, 2.0), Vector3(0, -3, 0), Vector2(0.25, 0.55), {"radius": 0.3, "align": true, "erode_from": 0.4}), true),
	]
	B.save("shadow/blade", blade, 0.5, true)
	B.save("shadow/blade_hit", [
		B.card("ink_splat", m["splat"], R.BODY, 0.0, 0.4, 1.3, [], [], Vector3.ZERO, false, true),
		B.ground_arc(m["slash"], R.ACCENT, 0.0, 0.3, 0.8, DRY, 0.0, false, Vector3(0, 0, 55)),
		_drops(9, 0.5, B.process(Vector3(0, 0.4, 0), 180.0, Vector2(3.0, 6.0), Vector3(0, -10, 0), Vector2(0.14, 0.3), {"align": true, "erode_from": 0.5})),
	])
	# Grasping Dark: ink wells up under the aim (the tell, its rim is the strike edge), then whips.
	B.save("shadow/grasp_warn", [
		_flat("ink_pool", m["pool"], R.UNDERLAY, 0.0, 0.7, 0.94, [[0.0, 0.1], [0.8, 0.95], [1.0, 1.0]], [], 0.02),
		B.ground_arc(m["edge"], R.BODY, 0.0, 0.7, 1.0, [[0.0, 0.5], [0.3, 0.0], [1.0, 0.0]], 0.05),
		B.ground_arc(m["close"], R.ACCENT, 0.0, 0.6, 1.0, [], 0.06),
	], 0.7)
	var grasp: Array[VfxLayer] = [
		_flat("ink_pool", m["pool"], R.BODY, 0.0, 1.25, 1.0, [], [[0.0, 0.0], [0.75, 0.0], [1.0, 1.0]], 0.02),
		B.card("ink_splat_b", m["splat_b"], R.CORE, 0.0, 0.45, 1.3, [], [], Vector3(0, 0.35, 0), false, true),
		B.ground_arc(m["ring"], R.ACCENT, 0.0, 0.45, 1.0, DRY, 0.07),
		_drops(14, 0.6, B.process(Vector3.UP, 45.0, Vector2(1.5, 3.2), Vector3(0, -4.5, 0), Vector2(0.06, 0.13), {"radius": 0.5, "align": true, "erode_from": 0.5})),
	]
	grasp.append_array(_whips(4, 1.0, 0.95, 0.0, 1.05))
	B.save("shadow/grasp", grasp)
	# Dread Mark's sigil over a marked fighter.
	# One Dread stack over a fighter's head.
	B.save("shadow/stack", [B.card("ink_orb", m["orb"], R.BODY, 0.0, 0.5, 0.2, [], [], Vector3.ZERO, true)], 0.5, true)
	B.save("shadow/sigil", [
		B.card("ink_orb", m["orb"], R.BODY, 0.0, 0.5, 0.34, [], [], Vector3.ZERO, true),
		B.mesh(&"Quad_Card", m["edge_card"], R.EDGE, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3.ZERO), Vector3.ZERO, true),
	], 0.5, true)
	# Hungering Dark: a black core drinking ink inward; its torn rim is the swallow radius (1 m).
	B.save("shadow/maw", [
		B.card("ink_orb", m["orb"], R.CORE, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, true),
		B.mesh(&"Quad_Card", m["edge_card"], R.EDGE, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3.ONE * 1.25), Vector3.ZERO), Vector3.ZERO, true),
		B.mesh(&"Quad_Card", m["rim"], R.BODY, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3.ONE * 2.0), Vector3.ZERO), Vector3.ZERO, true),
		_drops(18, 0.45, B.process(Vector3.ZERO, 180.0, Vector2(-2.4, -1.6), Vector3.ZERO, Vector2(0.16, 0.34), {"radius": 1.1, "align": true, "erode_from": 0.7}), true),
		_drops(3, 0.4, B.process(Vector3.ZERO, 180.0, Vector2(-2.4, -1.6), Vector3.ZERO, Vector2(0.12, 0.22), {"radius": 1.0, "align": true, "erode_from": 0.7}), true, 0.0, true),
	], 0.5, true)
	B.save("shadow/orb", [
		B.card("ink_orb", m["orb"], R.BODY, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, true),
		B.mesh(&"Quad_Card", m["edge_card"], R.EDGE, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3.ONE * 1.3), Vector3.ZERO), Vector3.ZERO, true),
		_drops(12, 0.5, B.process(Vector3.DOWN, 60.0, Vector2(0.3, 1.0), Vector3(0, -4, 0), Vector2(0.18, 0.4), {"radius": 0.4, "align": true, "erode_from": 0.5}), true),
	], 0.5, true)
	# The blinding cloud, 1 m in radius: a wall of ink curling up round thick black mist.
	# suffix "_own": what Shadow and his team see, opening round fighters.
	for suffix: String in ["", "_own"]:
		B.save("shadow/mist" + suffix, [
			_wall(m["veil" + suffix], R.BODY, 0.0, 1.0, 1.0, 0.62, [], [], 22.0, true),
			_wall(m["veil" + suffix], R.EDGE, 0.0, 1.0, 0.66, 0.78, [], [], -34.0, true),
			_flat("ink_pool", m["pool"], R.GROUND, 0.0, 1.0, 1.0, [], [], 0.01, true),
			B.flecks(m["mist" + suffix], 16, 1.5, 0.0, B.process(Vector3.UP, 180.0, Vector2(0.03, 0.1), Vector3(0, 0.05, 0), Vector2(0.55, 0.9),
				{"radius": 0.6, "spin": 12.0, "erode_from": 0.55, "grow": [[0.0, 0.5], [0.3, 1.0], [1.0, 1.15]]}), 0.0, true),
		], 1.0, true)
	# Rising out of Meld: a geyser of ink inside the uppercut's reach.
	var rise: Array[VfxLayer] = [
		B.ground_arc(m["ring"], R.BODY, 0.0, 0.5, 1.0, DRY, 0.05),
		B.card("ink_splat_b", m["splat_b"], R.CORE, 0.0, 0.5, 1.3, [], [], Vector3(0, 0.55, 0), false, true),
		B.ground_arc(m["slash"], R.ACCENT, 0.05, 0.4, 0.75, DRY, 0.45, false, Vector3(0, 0, 80)),
		_drops(18, 0.7, B.process(Vector3.UP, 22.0, Vector2(2.0, 4.2), Vector3(0, -5.0, 0), Vector2(0.08, 0.18), {"radius": 0.25, "align": true, "erode_from": 0.5})),
	]
	rise.append_array(_whips(3, 0.75, 0.6, 0.0, 0.6))
	B.save("shadow/uppercut", rise)

## Masquerade. The split drowns the ground in ink as the shades tear themselves out of it; the
## Eclipse hangs a black sun over the marked fighter, then everything under it is dragged down.
static func _masquerade() -> void:
	var split: Array[VfxLayer] = [
		_flat("ink_pool", m["pool"], R.GROUND, 0.0, 1.5, 3.4, [[0.0, 0.05], [0.25, 0.9], [1.0, 1.0]], [[0.0, 0.0], [0.6, 0.0], [1.0, 1.0]], 0.03),
		B.ground_arc(m["ring"], R.BODY, 0.0, 0.7, 4.0, DRY, 0.08),
		_wall(m["wisps"], R.EDGE, 0.05, 0.9, 3.3, 1.8, [[0.0, 0.3], [0.35, 0.95], [1.0, 1.0]], DRY, 50.0),
		B.card("ink_splat_b", m["splat_b"], R.CORE, 0.0, 0.7, 5.0, [], [], Vector3(0, 1.2, 0), false, true),
		B.card("ink_splat", m["splat"], R.CORE, 0.08, 0.6, 3.2, [], [], Vector3(0, 1.0, 0), false, true),
		_drops(34, 1.0, B.process(Vector3.UP, 55.0, Vector2(5.0, 11.0), Vector3(0, -14, 0), Vector2(0.2, 0.45), {"radius": 0.8, "align": true, "erode_from": 0.6})),
		B.light(VIOLET, 5.0, 9.0, 0.0, 0.5),
	]
	split.append_array(_whips(5, 3.2, 2.6, 0.05, 1.1))
	B.save("shadow/masquerade_split", split)
	# Authored at the Eclipse's 1 m radius (played at ult_radius).
	var eclipse: Array[VfxLayer] = [
		B.card("ink_orb", m["orb"], R.CORE, 0.0, 0.95, 0.95, [[0.0, 0.1], [0.12, 1.12], [0.3, 1.0], [0.75, 1.05], [1.0, 0.0]], [], Vector3(0, 1.35, 0)),
		B.mesh(&"Quad_Card", m["edge_card"], R.EDGE, 0.0, 0.95, [[0.0, 0.1], [0.12, 1.2], [0.3, 1.0], [0.75, 1.1], [1.0, 0.0]], [],
			Transform3D(Basis.from_scale(Vector3.ONE * 1.18), Vector3(0, 1.35, 0))),
		_flat("ink_pool", m["pool"], R.BODY, 0.0, 1.3, 1.0, [[0.0, 0.2], [0.15, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.65, 0.0], [1.0, 1.0]], 0.012),
		B.ground_arc(m["ring"], R.ACCENT, 0.0, 0.6, 1.3, DRY, 0.03),
		_wall(m["wisps"], R.EDGE, 0.0, 1.0, 0.98, 0.8, [[0.0, 0.5], [0.15, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.55, 0.1], [1.0, 1.0]], 45.0),
		B.card("ink_splat_b", m["splat_b"], R.CORE, 0.0, 0.6, 1.9, [], [], Vector3(0, 0.4, 0), false, true),
		_drops(30, 0.8, B.process(Vector3.UP, 12.0, Vector2(1.0, 2.2), Vector3(0, 0.6, 0), Vector2(0.06, 0.14), {"radius": 0.75, "align": true, "erode_from": 0.5})),
		_drops(12, 0.7, B.process(Vector3.UP, 12.0, Vector2(1.0, 2.2), Vector3(0, 0.6, 0), Vector2(0.05, 0.1), {"radius": 0.75, "align": true, "erode_from": 0.5}), false, 0.05, true),
		B.light(VIOLET, 8.0, 3.0, 0.0, 0.6),
	]
	eclipse.append_array(_whips(5, 1.0, 0.95, 0.02, 1.0))
	B.save("shadow/eclipse", eclipse)

static func _tiers() -> void:
	B.save("shadow/cast", [
		B.ground_arc(m["slash"], R.BODY, 0.0, 0.32, 0.75, DRY, 0.95, false, Vector3(18, 0, 12)),
		_flat("ink_splat_b", m["splat_flat"], R.GROUND, 0.0, 0.5, 0.7, [], [], 0.04),
		_drops(6, 0.45, B.process(Vector3.UP, 30.0, Vector2(1.0, 2.5), Vector3(0, -5, 0), Vector2(0.1, 0.2), {"ring": 0.45, "align": true, "erode_from": 0.5})),
	])
	B.save("shadow/windup", [
		B.card("ink_orb", m["orb"], R.BODY, 0.0, 0.4, 0.3, [[0.0, 0.85], [0.5, 1.15], [1.0, 0.85]], [], Vector3.ZERO, true),
		_drops(8, 0.35, B.process(Vector3.ZERO, 180.0, Vector2(-1.4, -0.9), Vector3.ZERO, Vector2(0.07, 0.14), {"radius": 0.42, "align": true, "erode_from": 0.7}), true),
	], 0.4, true)
	B.save("shadow/hit_accent", [
		B.card("ink_splat", m["splat"], R.BODY, 0.0, 0.4, 1.15, [], [], Vector3(0, 0, -0.1), false, true),
		_drops(8, 0.5, B.process(Vector3(0, 0.3, -1), 50.0, Vector2(3.0, 6.5), Vector3(0, -11, 0), Vector2(0.14, 0.28), {"align": true, "erode_from": 0.5})),
	])
	# The ultimate's gathering: ink is dragged in across the ground and climbs him.
	var gather: Array[VfxLayer] = [
		B.ground_arc(m["close"], R.BODY, 0.0, 0.42, 4.5, [], 0.06),
		_flat("ink_pool", m["pool"], R.GROUND, 0.0, 0.6, 1.7, [[0.0, 1.3], [0.7, 0.8], [1.0, 0.1]], [], 0.03),
		_wall(m["wisps"], R.EDGE, 0.0, 0.5, 0.75, 2.6, [[0.0, 1.5], [1.0, 0.7]], [[0.0, 0.5], [0.3, 0.0], [0.8, 0.1], [1.0, 1.0]], 260.0),
		_drops(26, 0.42, B.process(Vector3.ZERO, 180.0, Vector2(-9.0, -7.0), Vector3.ZERO, Vector2(0.2, 0.42), {"radius": 3.4, "align": true, "erode_from": 0.7})),
	]
	B.save("shadow/ultimate", gather)
	# Letting go (Masquerade's split plays over it).
	B.save("shadow/ultimate_release", [
		B.ground_arc(m["slash"], R.BODY, 0.0, 0.45, 2.6, DRY, 1.0, false, Vector3(10, 0, 14)),
		B.ground_arc(m["slash"], R.ACCENT, 0.06, 0.45, 2.0, DRY, 1.1, false, Vector3(-14, 180, -20)),
	])
