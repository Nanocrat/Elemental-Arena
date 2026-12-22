extends RefCounted
## Every element's painted family (2D rework). The shared helpers (Vfx.burst, ring, telegraph,
## column) and the ElementFx tiers play these by name, so all seven elements answer the same calls
## in their own drawing. "ice" is Water's frozen half.
##   pop     thrown every way from a point, 1 m reach     spray  thrown along -Z, 1 m reach
##   ring    a shock running out to exactly 1 m           warn   a loop whose edge is 1 m
##   column  a pillar 1 m in radius and 1 m tall          flick  a tiny accent
## Forward is -Z. Sizes are metres at size 1.

const B := preload("res://tools/vfx/recipe_builder.gd")
const R := VfxLayer.Role
const DRY: Array = [[0.0, 0.0], [0.5, 0.08], [1.0, 1.0]]
const STEADY: Array = [[0.0, 1.0], [1.0, 1.0]]

## palette, the painted burst (sheet, palette), the wall that tiles round a tube, spark palette and
## how sparks fall.
const LOOK: Dictionary = {
	"fire": {"ink": "fire", "burst": ["blast_b", "fire"], "wall": "flame_band", "spark": "fire", "fall": 1.0, "light": Color(1.0, 0.55, 0.2)},
	"water": {"ink": "water", "burst": ["splash", "water"], "wall": "surge_band", "spark": "water", "fall": -9.0, "light": Color(0.35, 0.7, 1.0)},
	"ice": {"ink": "ice", "burst": ["crystals", "ice"], "wall": "", "spark": "ice", "fall": -8.0, "light": Color(0.6, 0.85, 1.0)},
	"earth": {"ink": "earth", "burst": ["smoke", "dust"], "wall": "", "spark": "earth", "fall": -11.0, "light": Color(1.0, 0.8, 0.55)},
	"air": {"ink": "air", "burst": ["gust", "air"], "wall": "wind_band", "spark": "air", "fall": 0.0, "light": Color(0.8, 1.0, 0.92)},
	"lightning": {"ink": "bolt", "burst": ["zap", "bolt"], "wall": "bolt", "spark": "bolt", "fall": -2.0, "light": Color(0.55, 0.5, 1.0)},
	"shadow": {"ink": "ink", "burst": ["ink_splat_b", "ink"], "wall": "wisp_band", "spark": "ink", "fall": -9.0, "light": Color(0.55, 0.25, 1.0)},
	"steel": {"ink": "steel", "burst": ["shards", "steel"], "wall": "", "spark": "sparks", "fall": -7.0, "light": Color(0.7, 0.85, 1.0)},
}
static var m: Dictionary = {}

static func build() -> void:
	for element: String in LOOK:
		_family(element)
	_water()
	_earth()
	_air()
	_lightning()
	_steel()

static func _mats(element: String) -> void:
	var look: Dictionary = LOOK[element]
	var ink: String = look["ink"]
	var shift := -0.34 if element == "shadow" else 0.0
	# Bursts and columns thick enough to hide a fighter open round them (vfx_clear_view.gdshaderinc).
	# Fire already does by its palette.
	var opens := 1.0 if element in ["fire", "water", "ice", "lightning"] else 0.0
	m = {
		"burst": B.paint("el_%s_burst" % element, look["burst"][0], look["burst"][1], {"soft_distance": 0.1, "pull": 0.4, "clear_view": opens}),
		"spark": B.sliver("el_%s_spark" % element, look["spark"], {"heat_shift": -0.4 if element == "shadow" else 0.0,
			"sliver_width": {"air": 0.2, "lightning": 0.4, "steel": 0.35, "water": 0.7, "ice": 0.7}.get(element, 1.0)}),
		"ring": B.arc("el_%s_ring" % element, ink, {"thickness": 0.10 if element in ["air", "steel"] else 0.24, "grow_time": 0.55, "start_reach": 0.2,
			"torn": 0.9, "tile": Vector2(6, 1), "heat_shift": shift}),
		"edge": B.arc("el_%s_edge" % element, "violet" if element == "shadow" else ink, {"thickness": 0.05, "torn": 0.7, "tile": Vector2(8, 1), "looping": true, "flow": 0.3}),
		"close": B.arc("el_%s_close" % element, "violet" if element == "shadow" else ink, {"thickness": 0.10, "grow_time": 0.95, "start_reach": 1.0, "reach": 0.15,
			"torn": 1.0, "tile": Vector2(6, 1)}),
		"slash": B.arc("el_%s_slash" % element, ink, {"sweep": 0.6, "thickness": 0.16 if element == "air" else 0.34, "draw_time": 0.5, "torn": 0.8, "heat_shift": shift}),
	}
	if look["wall"] != "":
		m["wall"] = B.paint("el_%s_wall" % element, look["wall"], ink, {"mapping": 1, "billboard_mode": 0, "looping": true,
			"repeat_around": 4.0 if look["wall"] != "bolt" else 3.0, "fps": 20.0 if look["wall"] != "bolt" else 15.0, "soft_distance": 0.05,
			"clear_view": 1.0 if element in ["fire", "water"] else 0.0, "clear_self_margin": 0.3 if element == "water" else 0.7})
	# An ultimate going off bursts right on the caster, so theirs opens round their own body too.
	m["release"] = m["burst"]
	if element in ["water", "lightning"]:
		m["release"] = B.paint("el_%s_release" % element, look["burst"][0], look["burst"][1], {"soft_distance": 0.1, "pull": 0.4, "clear_view": 1.0, "clear_self_margin": -0.2})
	if element == "earth":
		m["stone"] = B.paint("el_stone", "rocks", "earth", {"is_particle": true, "looping": true, "fps": 0.0, "soft_distance": 0.0, "backing_width": 0.3})
		m["dust"] = B.paint("el_dust", "smoke", "dust", {"is_particle": true, "edge_soft": 0.06, "soft_distance": 0.25, "lens_clear": 5.0, "clear_view": 1.0})
		m["cracks"] = B.paint("el_cracks", "cracks", "earth", {"billboard_mode": 0, "soft_distance": 0.0})

static func _sparks(amount: int, life: float, process: ParticleProcessMaterial, loop: bool = false, start: float = 0.0) -> VfxLayer:
	return B.flecks(m["spark"], amount, life, start, process, 0.0 if loop else 1.0, loop)

static func _stones(amount: int, life: float, direction: Vector3, spread: float, speed: Vector2, size: Vector2, radius: float = 0.15) -> VfxLayer:
	return B.flecks(m["stone"], amount, life, 0.0, B.process(direction, spread, speed, Vector3(0, -9, 0), size, {"radius": radius, "spin": 320.0, "erode_from": 0.8}))

static func _dust(amount: int, life: float, direction: Vector3, spread: float, speed: Vector2, size: Vector2, radius: float = 0.2, ring: float = 0.0) -> VfxLayer:
	var opts := {"radius": radius, "spin": 20.0, "damping": 2.0, "erode_from": 0.25, "grow": [[0.0, 0.5], [1.0, 1.3]]}
	if ring > 0.0:
		opts.erase("radius")
		opts["ring"] = ring
	return B.flecks(m["dust"], amount, life, 0.0, B.process(direction, spread, speed, Vector3(0, 0.3, 0), size, opts))

static func _flat(sheet_name: String, material: Material, role: VfxLayer.Role, start: float, life: float, radius: float,
		scale_points: Array, erosion_points: Array, height: float, loop: bool = false, turn: float = 0.0) -> VfxLayer:
	var layer := B.card(sheet_name, material, role, start, life, radius * 2.0, scale_points, erosion_points, Vector3(0, height, 0), loop)
	layer.offset.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -PI * 0.5) * layer.offset.basis
	return layer

static func _wall(material: Material, role: VfxLayer.Role, start: float, life: float, radius: float, height: float,
		scale_points: Array, erosion_points: Array, spin: float, loop: bool = false, lift: float = 0.0) -> VfxLayer:
	return B.mesh(&"Column_Open", material, role, start, life, scale_points, erosion_points,
		Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), Vector3(0, lift, 0)), Vector3(0, spin, 0), loop)

## A card lying along the effect's flow axis, `length` long (centred `middle` metres ahead), `width` wide.
static func _beam(sheet_name: String, material: Material, role: VfxLayer.Role, start: float, life: float, width: float, length: float,
		middle: float = 0.0, erosion_points: Array = [], loop: bool = false) -> VfxLayer:
	var info := B.sheet(sheet_name)
	return B.mesh(&"Quad_Card", material, role, start, life, [], erosion_points,
		Transform3D(Basis.from_scale(Vector3(width / float(info["h"]), 1.0, length / float(info["w"]))), Vector3(0, 0, -middle)), Vector3.ZERO, loop)

static func _family(element: String) -> void:
	_mats(element)
	var look: Dictionary = LOOK[element]
	var burst: String = look["burst"][0]
	var fall := Vector3(0, float(look["fall"]) * 0.5, 0)
	var stony := element == "earth"
	var pop: Array[VfxLayer] = []
	var spray: Array[VfxLayer] = []
	if stony:
		pop = [_dust(6, 0.7, Vector3.UP, 80.0, Vector2(0.8, 2.2), Vector2(0.6, 1.0)), _stones(8, 0.65, Vector3.UP, 75.0, Vector2(2.0, 4.2), Vector2(0.12, 0.3))]
		spray = [_dust(5, 0.6, Vector3(0, 0.1, -1), 28.0, Vector2(1.2, 2.8), Vector2(0.45, 0.8)), _stones(7, 0.6, Vector3(0, 0.35, -1), 26.0, Vector2(2.4, 5.0), Vector2(0.10, 0.24))]
	else:
		pop = [B.card(burst, m["burst"], R.BODY, 0.0, 0.42, 1.7, [], [], Vector3.ZERO, false, true),
			_sparks(9, 0.42, B.process(Vector3(0, 0.3, 0), 180.0, Vector2(1.8, 3.6), fall, Vector2(0.10, 0.24), {"align": true, "damping": 2.0, "erode_from": 0.45}))]
		spray = [B.card(burst, m["burst"], R.BODY, 0.0, 0.34, 0.95, [], [], Vector3(0, 0, -0.2), false, true),
			_sparks(12, 0.4, B.process(Vector3(0, 0.15, -1), 26.0, Vector2(2.0, 5.0), fall, Vector2(0.12, 0.3), {"align": true, "damping": 3.0, "erode_from": 0.45}))]
	B.save(element + "/pop", pop)
	B.save(element + "/spray", spray)
	B.save(element + "/flick", [_sparks(4, 0.28, B.process(Vector3(0, 0.3, 0), 180.0, Vector2(1.0, 2.6), fall, Vector2(0.14, 0.3), {"align": true, "erode_from": 0.4}))])
	var ring: Array[VfxLayer] = [B.ground_arc(m["ring"], R.BODY, 0.0, 0.45, 1.0, DRY, 0.0)]
	if stony:
		ring.append(_dust(12, 0.7, Vector3.UP, 40.0, Vector2(0.2, 0.6), Vector2(0.28, 0.45), 0.2, 0.8))
	else:
		ring.append(_sparks(10, 0.4, B.process(Vector3.UP, 25.0, Vector2(0.4, 1.1), fall * 0.2, Vector2(0.05, 0.11), {"ring": 0.85, "align": true, "erode_from": 0.4})))
	B.save(element + "/ring", ring)
	B.save(element + "/warn", [
		B.ground_arc(m["edge"], R.BODY, 0.0, 0.6, 1.0, [], 0.05, true),
		B.ground_arc(m["close"], R.ACCENT, 0.0, 0.6, 1.0, [[0.0, 0.0], [0.8, 0.0], [1.0, 1.0]], 0.06, true),
	], 0.6, true)
	# Pillars: played on a holder scaled to (radius, height, radius), so meshes only.
	var pillar: Array[VfxLayer] = []
	if look["wall"] != "":
		pillar = [_wall(m["wall"], R.BODY, 0.0, 0.7, 1.0, 1.0, [[0.0, 0.4], [0.2, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.45, 0.1], [1.0, 1.0]], 160.0),
			_wall(m["wall"], R.EDGE, 0.03, 0.6, 0.6, 1.2, [[0.0, 0.4], [0.2, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.45, 0.15], [1.0, 1.0]], -240.0)]
	else:
		pillar = [B.ground_arc(m["ring"], R.BODY, 0.0, 0.5, 1.0, DRY, 0.05)]
	B.save(element + "/column", pillar)
	if element in ["fire", "shadow"]:
		return   # their own modules draw the tiers
	if element == "ice":
		return
	_tiers(element, burst, fall, stony)

static func _tiers(element: String, burst: String, fall: Vector3, stony: bool) -> void:
	var light: Color = LOOK[element]["light"]
	# The hit accent sits under the white shard burst every hit keeps.
	var accent: Array[VfxLayer] = []
	if stony:
		accent = [_dust(4, 0.5, Vector3(0, 0.3, -1), 60.0, Vector2(1.0, 2.4), Vector2(0.45, 0.8)), _stones(8, 0.7, Vector3(0, 0.6, -1), 60.0, Vector2(2.5, 5.5), Vector2(0.10, 0.24))]
	else:
		accent = [B.card(burst, m["burst"], R.BODY, 0.0, 0.36, 1.3, [], [], Vector3(0, 0, -0.1), false, true),
			_sparks(9, 0.45, B.process(Vector3(0, 0.3, -1), 55.0, Vector2(3.0, 7.0), fall, Vector2(0.14, 0.32), {"align": true, "damping": 3.0, "erode_from": 0.4}))]
	if element in ["air", "steel"]:
		accent.append(B.ground_arc(m["slash"], R.ACCENT, 0.0, 0.28, 0.85, DRY, 0.0, false, Vector3(0, 0, 58)))
	B.save(element + "/hit_accent", accent)
	var cast: Array[VfxLayer] = [B.ground_arc(m["slash"], R.BODY, 0.0, 0.32, 0.75, DRY, 0.95, false, Vector3(18, 0, 12))]
	if stony:
		cast.append(_dust(5, 0.55, Vector3.UP, 60.0, Vector2(0.3, 0.8), Vector2(0.4, 0.65), 0.2, 0.5))
		cast.append(_stones(5, 0.5, Vector3.UP, 25.0, Vector2(1.6, 3.0), Vector2(0.07, 0.15), 0.4))
	else:
		cast.append(_sparks(7, 0.45, B.process(Vector3.UP, 30.0, Vector2(1.0, 2.6), fall * 0.6, Vector2(0.10, 0.2), {"ring": 0.45, "align": true, "erode_from": 0.4})))
	B.save(element + "/cast", cast)
	var orb: VfxLayer
	match element:
		"water":
			orb = B.card("water_orb", B.paint("el_water_orb", "water_orb", "water"), R.BODY, 0.0, 0.4, 0.30, [[0.0, 0.85], [0.5, 1.15], [1.0, 0.85]], [], Vector3.ZERO, true)
		"lightning":
			orb = B.card("spark_ball", B.paint("el_spark_ball", "spark_ball", "bolt", {"fps": 24.0}), R.BODY, 0.0, 0.4, 0.55, [[0.0, 0.85], [0.5, 1.15], [1.0, 0.85]], [], Vector3.ZERO, true)
		_:
			orb = B.card(burst, m["burst"], R.BODY, 0.0, 0.4, 0.5, [], [], Vector3.ZERO, true, true)
	B.save(element + "/windup", [orb,
		_sparks(8, 0.35, B.process(Vector3.ZERO, 180.0, Vector2(-1.4, -0.9), Vector3.ZERO, Vector2(0.07, 0.14), {"radius": 0.42, "align": true, "erode_from": 0.7}), true),
	], 0.4, true)
	# The ultimate gathers: power drags in along the ground and climbs the caster...
	var gather: Array[VfxLayer] = [
		B.ground_arc(m["close"], R.BODY, 0.0, 0.5, 4.5, [], 0.06),
		B.light(light, 6.0, 8.0, 0.0, 0.6, [[0.0, 0.2], [0.8, 1.0], [1.0, 0.0]]),
		_sparks(30, 0.45, B.process(Vector3.ZERO, 180.0, Vector2(-8.5, -6.5), Vector3.ZERO, Vector2(0.2, 0.42), {"radius": 3.4, "align": true, "erode_from": 0.7})),
	]
	if m.has("wall"):
		gather.append(_wall(m["wall"], R.EDGE, 0.0, 0.6, 0.8, 2.8, [[0.0, 1.6], [0.8, 0.8], [1.0, 0.8]], [[0.0, 0.5], [0.3, 0.0], [0.8, 0.1], [1.0, 1.0]], 420.0))
	else:
		for index in range(3):
			gather.append(B.ground_arc(m["slash"], R.EDGE, 0.08 * index, 0.42, 1.3 - 0.2 * index, DRY, 0.5 + 0.6 * index, false, Vector3(12 * (index - 1), 120 * index, 10)))
	if stony:
		gather.append(_stones(18, 0.6, Vector3.UP, 15.0, Vector2(2.0, 4.5), Vector2(0.12, 0.34), 1.4))
		gather.append(_flat("cracks", m["cracks"], R.GROUND, 0.0, 0.7, 2.2, [], DRY, 0.03))
	B.save(element + "/ultimate", gather)
	# ...and is let go.
	var release: Array[VfxLayer] = [
		B.ground_arc(m["ring"], R.BODY, 0.0, 0.6, 5.0, [[0.0, 0.0], [0.45, 0.05], [1.0, 1.0]], 0.08),
		B.light(light, 9.0, 11.0, 0.0, 0.35),
	]
	if stony:
		release.append(_dust(12, 1.0, Vector3.UP, 85.0, Vector2(2.0, 5.0), Vector2(1.4, 2.4), 0.6))
		release.append(_stones(22, 1.0, Vector3.UP, 65.0, Vector2(5.0, 10.0), Vector2(0.2, 0.55), 0.6))
		release.append(_flat("cracks", m["cracks"], R.GROUND, 0.0, 1.6, 3.6, [], [[0.0, 0.0], [0.7, 0.0], [1.0, 1.0]], 0.04))
	else:
		release.append(B.card(burst, m["release"], R.CORE, 0.0, 0.6, 4.6, [], [], Vector3(0, 1.1, 0), false, true))
		release.append(B.card(burst, m["release"], R.CORE, 0.07, 0.5, 3.0, [], [], Vector3(0, 1.3, 0), false, true))
		release.append(_sparks(32, 0.85, B.process(Vector3.UP, 80.0, Vector2(5.0, 12.0), fall, Vector2(0.2, 0.45), {"radius": 0.6, "align": true, "damping": 1.5, "erode_from": 0.4})))
	B.save(element + "/ultimate_release", release)

# ------------------------------------------------------------------------------ Water and ice

static func _water() -> void:
	_mats("ice")
	var ice := m.duplicate()
	var shard_fleck := B.paint("el_ice_fleck", "crystals", "ice", {"is_particle": true, "soft_distance": 0.0})
	var frost_mist := B.paint("el_frost_mist", "smoke", "ice", {"is_particle": true, "edge_soft": 0.2, "opacity": 0.45, "heat_shift": 0.2, "soft_distance": 0.4})
	_mats("water")
	var orb := B.paint("el_water_orb", "water_orb", "water")
	var pool := B.paint("el_water_pool", "water_pool", "water", {"billboard_mode": 0, "fps": 12.0, "soft_distance": 0.0, "opacity": 0.9})
	var wall := B.paint("el_water_surge", "surge_band", "water", {"mapping": 1, "billboard_mode": 0, "repeat_around": 4.0, "fps": 18.0, "soft_distance": 0.05})
	# The same water standing tall enough to hide a fighter: it opens round them.
	var tall_wall := B.paint("el_water_geyser", "surge_band", "water", {"mapping": 1, "billboard_mode": 0, "repeat_around": 4.0, "fps": 18.0, "soft_distance": 0.05, "clear_view": 1.0, "clear_self_margin": 0.3})
	var brush := {"tiles": B.SHEETS % "tiles", "heat_base": 0.24}
	brush.merge(B._palette_params("water", {}))
	B.fresh("res://shaders/vfx/vfx_brush.gdshader", "water_brush", brush)
	var drops := func(amount: int, life: float, direction: Vector3, spread: float, speed: Vector2, size: Vector2, radius: float = 0.2) -> VfxLayer:
		return _sparks(amount, life, B.process(direction, spread, speed, Vector3(0, -5, 0), size, {"radius": radius, "align": true, "erode_from": 0.6}))
	B.save("water/splash_hit", [
		B.card("splash", m["burst"], R.BODY, 0.0, 0.42, 1.0, [], [], Vector3.ZERO, false, true),
		drops.call(10, 0.45, Vector3(0, 0.5, 0), 180.0, Vector2(1.0, 2.6), Vector2(0.07, 0.15)),
	])
	B.save("water/whip_spray", [
		B.card("splash", m["burst"], R.BODY, 0.0, 0.3, 0.8, [], [], Vector3.ZERO, false, true),
		drops.call(6, 0.35, Vector3.UP, 180.0, Vector2(0.8, 2.0), Vector2(0.08, 0.16)),
	])
	# A crash 1 m across: the splash, a crown standing up round it and a ring on the ground.
	B.save("water/tidal_crash", [
		_wall(tall_wall, R.BODY, 0.0, 0.5, 0.5, 0.34, [[0.0, 0.35], [0.35, 0.95], [1.0, 1.0]], DRY, 80.0, false, -0.2),
		B.card("splash", m["burst"], R.CORE, 0.0, 0.5, 0.95, [], [], Vector3(0, 0.05, 0), false, true),
		B.ground_arc(m["ring"], R.GROUND, 0.0, 0.45, 0.5, DRY, -0.17),
		drops.call(16, 0.6, Vector3.UP, 55.0, Vector2(1.0, 2.2), Vector2(0.04, 0.09), 0.2),
	])
	# Geyser: 1 m in radius (the hit), a column of water with foam ropes racing up it.
	B.save("water/geyser_column", [
		_wall(tall_wall, R.BODY, 0.0, 0.8, 0.98, 2.7, [[0.0, 0.3], [0.16, 1.0], [1.0, 1.02]], [[0.0, 0.0], [0.5, 0.06], [1.0, 1.0]], 120.0),
		_wall(tall_wall, R.EDGE, 0.03, 0.75, 0.62, 3.4, [[0.0, 0.3], [0.16, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.5, 0.1], [1.0, 1.0]], -200.0),
		B.card("splash", m["burst"], R.CORE, 0.04, 0.55, 2.8, [], [], Vector3(0, 2.6, 0), false, true),
		_flat("water_pool", pool, R.GROUND, 0.0, 1.1, 1.0, [[0.0, 0.4], [0.15, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.6, 0.0], [1.0, 1.0]], 0.03),
		B.ground_arc(m["ring"], R.GROUND, 0.0, 0.5, 1.0, DRY, 0.06),
		drops.call(30, 1.0, Vector3.UP, 28.0, Vector2(2.8, 5.0), Vector2(0.08, 0.18), 0.5),
	])
	B.save("water/geyser_bubbles", [
		_flat("water_pool", pool, R.BODY, 0.0, 0.8, 1.0, [], [], 0.03, true),
		B.ground_arc(m["edge"], R.EDGE, 0.0, 0.8, 1.0, [], 0.06, true),
		_sparks(12, 0.4, B.process(Vector3.UP, 12.0, Vector2(0.6, 1.5), Vector3(0, -3, 0), Vector2(0.05, 0.11), {"radius": 0.6, "align": true, "erode_from": 0.6}), true),
	], 0.8, true)
	# Healing water winding round the body (1 m tall, centred).
	B.save("water/heal_swirl", [
		B.mesh(&"Swirl_Ribbon", B.paint("el_water_ribbon", "surge_band", "water", {"mapping": 3, "billboard_mode": 0, "repeat_around": 3.0, "end_fade": 0.2, "fps": 18.0}),
			R.BODY, 0.0, 0.8, [], [], Transform3D(Basis.from_scale(Vector3(0.95, 0.85, 0.95)), Vector3(0, -0.42, 0)), Vector3(0, -420, 0), true),
		B.ground_arc(m["edge"], R.GROUND, 0.0, 0.8, 0.42, [], -0.40, true),
		_sparks(12, 0.8, B.process(Vector3.UP, 8.0, Vector2(0.5, 1.0), Vector3.ZERO, Vector2(0.05, 0.10), {"ring": 0.34, "align": true, "erode_from": 0.5}), true, 0.0),
	], 0.8, true)
	# The wake at a surfer's feet (1 = the wave's width), thrown up behind him.
	B.save("water/surf_wake", [
		_wall(wall, R.BODY, 0.0, 0.5, 0.36, 0.30, [], [], 240.0, true),
		_flat("water_pool", pool, R.GROUND, 0.0, 0.5, 0.46, [], [], 0.03, true),
		B.flecks(B.paint("el_splash_fleck", "splash", "water", {"is_particle": true}), 8, 0.4, 0.0,
			B.process(Vector3(0, 0.6, 1), 35.0, Vector2(0.8, 1.8), Vector3(0, -2, 0), Vector2(0.35, 0.6), {"radius": 0.16, "spin": 30.0, "erode_from": 0.6}), 0.0, true),
		_sparks(12, 0.45, B.process(Vector3(0, 0.7, 1), 35.0, Vector2(1.2, 2.6), Vector3(0, -5, 0), Vector2(0.05, 0.12), {"radius": 0.25, "align": true, "erode_from": 0.6}), true),
	], 0.5, true)
	var drip := _sparks(9, 0.6, B.process(Vector3.DOWN, 10.0, Vector2(0.1, 0.4), Vector3(0, -2.6, 0), Vector2(0.04, 0.09), {"radius": 0.24, "align": true, "erode_from": 0.7}), true)
	drip.offset.origin = Vector3(0, 0.55, 0)
	B.save("water/wet_drips", [drip,
		_flat("water_pool", pool, R.GROUND, 0.0, 0.8, 0.2, [], [], 0.02, true),
	], 0.8, true)
	B.save("water/water_jump", [
		_wall(wall, R.BODY, 0.0, 0.42, 0.3, 0.42, [[0.0, 0.4], [0.3, 1.0], [1.0, 1.1]], DRY, 120.0, false, -0.05),
		B.card("splash", m["burst"], R.CORE, 0.0, 0.38, 0.7, [], [], Vector3(0, 0.05, 0), false, true),
		B.ground_arc(m["ring"], R.GROUND, 0.0, 0.4, 0.5, DRY, 0.0),
	])
	# Tide Guard's shield: a round wall of water, 1 m in radius, facing -Z.
	var disc := _flat("water_pool", pool, R.BODY, 0.0, 0.8, 1.0, [], [], 0.0, true)
	disc.offset.basis = Basis(Vector3.RIGHT, PI * 0.5) * disc.offset.basis
	var lip := B.ground_arc(B.arc("el_water_lip", "water", {"thickness": 0.14, "torn": 0.9, "tile": Vector2(6, 1), "looping": true, "flow": 0.8, "heat_shift": 0.35}),
		R.EDGE, 0.0, 0.8, 1.04, [], 0.0, true, Vector3(90, 0, 0))
	B.save("water/guard", [disc, lip,
		_sparks(10, 0.5, B.process(Vector3.UP, 180.0, Vector2(0.3, 1.0), Vector3(0, -3, 0), Vector2(0.06, 0.14), {"radius": 0.8, "align": true, "erode_from": 0.6}), true)], 0.8, true)
	B.save("water/orb", [
		B.card("water_orb", orb, R.BODY, 0.0, 0.6, 1.0, [], [], Vector3.ZERO, true),
		_sparks(8, 0.4, B.process(Vector3(0, 0, 1), 40.0, Vector2(0.8, 2.0), Vector3(0, -3, 0), Vector2(0.14, 0.34), {"radius": 0.3, "align": true, "erode_from": 0.5}), true),
	], 0.6, true)
	B.save("water/trail", [
		B.flecks(B.paint("el_splash_fleck", "splash", "water", {"is_particle": true}), 12, 0.4, 0.0,
			B.process(Vector3.UP, 80.0, Vector2(0.2, 0.9), Vector3(0, -2, 0), Vector2(0.6, 1.1), {"radius": 0.4, "spin": 30.0, "erode_from": 0.5}), 0.0, true),
		_sparks(14, 0.5, B.process(Vector3.UP, 70.0, Vector2(0.8, 2.2), Vector3(0, -7, 0), Vector2(0.1, 0.24), {"radius": 0.4, "align": true, "erode_from": 0.6}), true),
	], 0.5, true)
	# --- ice
	B.save("water/ice_burst", [
		B.card("crystals", ice["burst"], R.BODY, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, false, true),
		B.card("crystals", ice["burst"], R.EDGE, 0.03, 0.42, 0.65, [], [], Vector3(0, 0.05, 0), false, true),
		B.flecks(frost_mist, 4, 0.7, 0.0, B.process(Vector3.UP, 180.0, Vector2(0.2, 0.5), Vector3.ZERO, Vector2(0.4, 0.7), {"radius": 0.15, "spin": 15.0, "erode_from": 0.2})),
		B.flecks(ice["spark"], 12, 0.5, 0.0, B.process(Vector3(0, 0.4, 0), 180.0, Vector2(1.0, 2.4), Vector3(0, -4, 0), Vector2(0.05, 0.13), {"align": true, "erode_from": 0.6})),
	])
	B.save("water/icicle_frost", [
		B.flecks(shard_fleck, 7, 0.45, 0.0, B.process(Vector3.ZERO, 180.0, Vector2(-0.8, -0.5), Vector3.ZERO, Vector2(0.12, 0.24), {"radius": 0.45, "spin": 60.0, "erode_from": 0.7}), 0.0, true),
		B.flecks(ice["spark"], 14, 0.4, 0.0, B.process(Vector3.ZERO, 180.0, Vector2(-1.2, -0.8), Vector3.ZERO, Vector2(0.06, 0.13), {"radius": 0.5, "align": true, "erode_from": 0.7}), 0.0, true),
	], 0.5, true)
	# Frost gripping something from the ground up (1 m tall).
	var crust: Array[VfxLayer] = [B.flecks(frost_mist, 5, 1.0, 0.0, B.process(Vector3.UP, 60.0, Vector2(0.05, 0.2), Vector3.ZERO, Vector2(0.3, 0.5), {"radius": 0.2, "spin": 10.0, "erode_from": 0.3}), 0.0, true),
		B.flecks(ice["spark"], 8, 0.8, 0.0, B.process(Vector3.UP, 30.0, Vector2(0.1, 0.4), Vector3(0, -0.4, 0), Vector2(0.03, 0.07), {"ring": 0.24, "align": true, "erode_from": 0.5}), 0.0, true)]
	var spike := B.paint("el_ice_lance_up", "ice_lance", "ice", {"along_flow": true, "billboard_mode": 0, "looping": true, "fps": 12.0})
	for index in range(6):
		var angle := TAU * index / 6.0 + 0.3
		var tall := 0.34 + 0.16 * float((index * 7) % 3) / 2.0
		var tilt := Basis(Vector3(sin(angle), 0, -cos(angle)), -0.45) * Basis(Vector3.RIGHT, PI * 0.5)
		var blade := _beam("ice_lance", spike, R.EDGE, 0.0, 0.8, 0.13, tall, 0.0, [], true)
		blade.offset = Transform3D(tilt * blade.offset.basis, Vector3(cos(angle) * 0.22, tall * 0.38, sin(angle) * 0.22))
		crust.append(blade)
	B.save("water/frost_crust", crust, 0.8, true)
	# The flying lance: 1 long; FlipbookFx stretches it to its length and width.
	var lance := B.paint("el_ice_lance", "ice_lance", "ice", {"along_flow": true, "billboard_mode": 0, "looping": true, "fps": 16.0})
	B.save("water/frost_bolt", [_beam("ice_lance", lance, R.BODY, 0.0, 0.6, 1.0, 1.0, 0.0, [], true)], 0.6, true)
	# In flight: a lance as thick as the hitbox (1 = its diameter), its cold streaming behind.
	B.save("water/ice_spear", [
		_beam("ice_lance", lance, R.BODY, 0.0, 0.6, 1.0, 3.4, -0.5, [], true),
		B.flecks(ice["spark"], 14, 0.35, 0.0, B.process(Vector3(0, 0, 1), 25.0, Vector2(1.0, 3.0), Vector3.ZERO, Vector2(0.18, 0.42), {"radius": 0.4, "align": true, "erode_from": 0.4}), 0.0, true),
		B.flecks(frost_mist, 6, 0.45, 0.0, B.process(Vector3(0, 0, 1), 40.0, Vector2(0.2, 0.8), Vector3.ZERO, Vector2(0.7, 1.2), {"radius": 0.3, "spin": 15.0, "erode_from": 0.2}), 0.0, true),
		B.light(Color(0.6, 0.85, 1.0), 1.2, 4.0, 0.0, 1.0, STEADY),
	], 0.6, true)
	B.save("water/ice_hit", [
		B.card("crystals", ice["burst"], R.BODY, 0.0, 0.5, 1.7, [], [], Vector3.ZERO, false, true),
		B.flecks(ice["spark"], 14, 0.5, 0.0, B.process(Vector3(0, 0.4, 0), 180.0, Vector2(2.0, 5.0), Vector3(0, -6, 0), Vector2(0.1, 0.25), {"align": true, "erode_from": 0.6})),
	])
	B.save("ice/trail", [
		B.flecks(frost_mist, 8, 0.5, 0.0, B.process(Vector3.UP, 180.0, Vector2(0.1, 0.4), Vector3.ZERO, Vector2(0.5, 0.9), {"radius": 0.2, "spin": 15.0, "erode_from": 0.2}), 0.0, true),
		B.flecks(ice["spark"], 14, 0.5, 0.0, B.process(Vector3.UP, 180.0, Vector2(0.3, 1.2), Vector3(0, -3, 0), Vector2(0.12, 0.28), {"radius": 0.35, "align": true, "erode_from": 0.6}), 0.0, true),
	], 0.5, true)
	# Frozen ground, 1 m in radius.
	var frozen := B.paint("el_ice_ground", "water_pool", "ice", {"billboard_mode": 0, "fps": 0.0, "soft_distance": 0.0, "opacity": 0.92, "heat_shift": 0.12})
	var ground_cracks := B.paint("el_ice_cracks", "cracks", "ice", {"billboard_mode": 0, "soft_distance": 0.0, "heat_shift": 0.5, "halo_strength": 0.0, "backing_width": 0.0})
	var field: Array[VfxLayer] = [_flat("water_pool", frozen, R.BODY, 0.0, 1.0, 1.0, [], [], 0.03, true),
		B.ground_arc(ice["edge"], R.EDGE, 0.0, 1.0, 1.0, [], 0.06, true),
		B.flecks(frost_mist, 9, 1.4, 0.0, B.process(Vector3.UP, 70.0, Vector2(0.05, 0.15), Vector3.ZERO, Vector2(0.35, 0.6), {"ring": 0.7, "spin": 10.0, "erode_from": 0.3}), 0.0, true)]
	B.save("ice/field", field, 1.0, true)
	B.save("ice/patch", [_flat("water_pool", frozen, R.BODY, 0.0, 1.0, 1.0, [[0.0, 0.5], [0.06, 1.0], [1.0, 1.0]], [[0.0, 0.0], [0.75, 0.0], [1.0, 1.0]], 0.0)])
	# High Tide: the wave that runs out as the arena floods, and the ice that ends it (1 m radius).
	B.save("water/flood_wave", [
		_wall(B.paint("el_flood_wave", "surge_band", "water", {"mapping": 1, "billboard_mode": 0, "repeat_around": 14.0, "fps": 18.0, "near_clear": 0.4, "soft_distance": 0.1, "clear_view": 1.0}),
			R.BODY, 0.0, 0.8, 1.0, 0.24, [[0.0, 0.08], [0.75, 0.96], [1.0, 1.0]], [[0.0, 0.0], [0.6, 0.0], [1.0, 1.0]], 30.0),
		B.ground_arc(m["ring"], R.GROUND, 0.0, 0.9, 1.0, DRY, 0.06),
	])
	B.toon_ice()  # for scripts/combat/ice_track.gd, which loads it by path
	var finale: Array[VfxLayer] = [B.ground_arc(ice["ring"], R.BODY, 0.0, 0.7, 1.0, DRY, 0.03), B.light(Color(0.7, 0.92, 1.0), 9.0, 1.2, 0.0, 0.5)]
	for index in range(22):
		var turn := index * 2.399963
		var reach := sqrt((index + 0.5) / 22.0) * 0.88
		var tall := 0.20 + 0.12 * float((index * 5) % 4) / 3.0
		var spear := B.mesh(&"Spike_Shard", B.toon_ice_clear(), R.CORE, 0.012 * index, 1.35, [[0.0, 0.05], [0.09, 1.08], [0.14, 1.0], [0.86, 1.0], [1.0, 0.02]], [],
			Transform3D(Basis(Vector3(sin(turn), 0, -cos(turn)), -0.35) * Basis.from_scale(Vector3(0.42, tall, 0.42)), Vector3(cos(turn) * reach, -0.01, sin(turn) * reach)))
		finale.append(spear)
	B.save("water/ice_finale", finale)
	var blast: Array[VfxLayer] = [_flat("cracks", ground_cracks, R.GROUND, 0.0, 0.9, 1.0, [], [[0.0, 0.0], [0.6, 0.0], [1.0, 1.0]], 0.05),
		B.ground_arc(ice["ring"], R.BODY, 0.0, 0.5, 1.0, DRY, 0.07),
		B.flecks(ice["spark"], 26, 0.7, 0.0, B.process(Vector3.UP, 50.0, Vector2(1.0, 2.6), Vector3(0, -3.5, 0), Vector2(0.04, 0.10), {"radius": 0.7, "align": true, "erode_from": 0.6}))]
	for index in range(9):
		var angle := TAU * index / 9.0
		var reach := 0.78 if index % 2 == 0 else 0.42
		blast.append(B.card("crystals", ice["burst"], R.CORE, 0.02 * index, 0.65, 0.62 if index % 2 == 0 else 0.8, [], [], Vector3(cos(angle) * reach * 0.8, 0.12, sin(angle) * reach * 0.8), false, true))
	B.save("ice/shatter", blast)

# -------------------------------------------------------------------------------------- Earth

static func _earth() -> void:
	_mats("earth")
	var pool := B.paint("el_sand_pool", "ink_pool", "dust", {"billboard_mode": 0, "fps": 14.0, "soft_distance": 0.0, "heat_shift": 0.18})
	# Ground breaking open under a hit, 1 m in radius.
	B.save("earth/quake", [
		_flat("cracks", m["cracks"], R.BODY, 0.0, 1.5, 1.0, [], [[0.0, 0.0], [0.65, 0.0], [1.0, 1.0]], 0.04),
		B.ground_arc(m["ring"], R.GROUND, 0.0, 0.5, 1.0, DRY, 0.06),
		_dust(14, 0.9, Vector3.UP, 35.0, Vector2(0.25, 0.7), Vector2(0.35, 0.6), 0.2, 0.75),
		_stones(18, 0.8, Vector3.UP, 45.0, Vector2(1.4, 3.2), Vector2(0.06, 0.16), 0.5),
	])
	B.save("earth/sinkhole", [
		_flat("ink_pool", pool, R.BODY, 0.0, 1.0, 1.0, [], [], 0.03, true),
		B.ground_arc(m["edge"], R.EDGE, 0.0, 1.0, 1.0, [], 0.05, true),
		B.flecks(m["dust"], 10, 0.8, 0.0, B.process(Vector3.UP, 30.0, Vector2(0.1, 0.3), Vector3.ZERO, Vector2(0.25, 0.42), {"ring": 0.85, "spin": 20.0, "erode_from": 0.3}), 0.0, true),
	], 1.0, true)
	B.save("earth/rock_trail", [
		B.flecks(m["dust"], 8, 0.4, 0.0, B.process(Vector3(0, 0, 1), 30.0, Vector2(0.2, 0.8), Vector3(0, 0.3, 0), Vector2(0.6, 1.0), {"radius": 0.25, "spin": 20.0, "erode_from": 0.3}), 0.0, true),
		B.flecks(m["stone"], 6, 0.4, 0.0, B.process(Vector3(0, 0, 1), 40.0, Vector2(0.4, 1.6), Vector3(0, -7, 0), Vector2(0.12, 0.26), {"radius": 0.3, "spin": 300.0, "erode_from": 0.8}), 0.0, true),
	], 0.4, true)
	B.save("earth/rock_hit", [
		_dust(6, 0.65, Vector3.UP, 85.0, Vector2(1.0, 2.6), Vector2(0.6, 1.1)),
		_stones(14, 0.75, Vector3.UP, 80.0, Vector2(2.5, 6.0), Vector2(0.12, 0.34)),
		B.card("shards", B.paint("el_earth_hit", "shards", "dust", {"pull": 0.4}), R.BODY, 0.0, 0.26, 1.3, [], [], Vector3.ZERO, false, true),
	])
	B.save("earth/trail", [
		B.flecks(m["dust"], 10, 0.6, 0.0, B.process(Vector3.UP, 60.0, Vector2(0.2, 0.7), Vector3(0, 0.4, 0), Vector2(0.6, 1.0), {"radius": 0.35, "spin": 20.0, "erode_from": 0.3}), 0.0, true),
		B.flecks(m["stone"], 8, 0.5, 0.0, B.process(Vector3.UP, 60.0, Vector2(1.0, 2.6), Vector3(0, -9, 0), Vector2(0.08, 0.18), {"radius": 0.3, "spin": 300.0, "erode_from": 0.8}), 0.0, true),
	], 0.6, true)

# ---------------------------------------------------------------------------------------- Air

static func _air() -> void:
	_mats("air")
	var lines := func(save_as: String, around: float, extra: Dictionary = {}) -> Material:
		var params := {"mapping": 1, "billboard_mode": 0, "repeat_around": around, "fps": 26.0, "soft_distance": 0.1}
		params.merge(extra, true)
		return B.paint(save_as, "wind_band", "air", params)
	var band: Material = lines.call("el_wind_band", 2.0)
	var wide: Material = lines.call("el_wind_wide", 3.0, {"opacity": 0.75, "near_clear": 0.35})
	var loop_arc := B.arc("el_air_crescent", "air", {"sweep": 0.55, "thickness": 0.16, "torn": 0.8, "looping": true, "flow": 1.2})
	var tight := B.arc("el_air_rim", "air", {"thickness": 0.05, "torn": 1.4, "tile": Vector2(4, 1), "looping": true, "flow": 1.2, "billboard_mode": 1})
	# The autos' air blade: crescents 1 m across flying edge-on, thin lines streaming behind.
	B.save("air/bullet", [
		B.card("gust", B.paint("el_gust_loop", "gust", "air", {}), R.BODY, 0.0, 0.34, 1.0, [[0.0, 0.85], [0.5, 1.0], [1.0, 0.85]], [], Vector3.ZERO, true, true),
		B.ground_arc(m["slash"], R.EDGE, 0.0, 0.34, 0.6, [], 0.0, true, Vector3(0, 0, 25)),
		B.ground_arc(m["slash"], R.EDGE, 0.0, 0.34, 0.55, [], 0.0, true, Vector3(0, 0, -65)),
		_sparks(10, 0.3, B.process(Vector3(0, 0, 1), 8.0, Vector2(1.0, 3.0), Vector3.ZERO, Vector2(0.35, 0.8), {"radius": 0.3, "align": true, "erode_from": 0.3}), true),
	], 0.5, true)
	B.save("air/bullet_hit", [
		B.card("gust", m["burst"], R.BODY, 0.0, 0.4, 1.4, [], [], Vector3.ZERO, false, true),
		B.ground_arc(m["slash"], R.ACCENT, 0.0, 0.3, 0.75, DRY, 0.0, false, Vector3(0, 0, 55)),
		_sparks(8, 0.35, B.process(Vector3(0, 0.2, -1), 65.0, Vector2(2.0, 5.0), Vector3.ZERO, Vector2(0.15, 0.4), {"align": true, "damping": 4.0, "erode_from": 0.3})),
	])
	# A cyclone 1 m in radius at its widest: stacked wind walls, wider with height.
	var cyclone: Array[VfxLayer] = [_wall(band, R.BODY, 0.0, 1.0, 0.98, 0.75, [], [], -520.0, true, 0.75),
		_wall(band, R.EDGE, 0.0, 1.0, 0.72, 0.7, [], [], -640.0, true, 0.35), _wall(band, R.EDGE, 0.0, 1.0, 0.42, 0.7, [], [], -760.0, true, 0.0),
		B.ground_arc(m["edge"], R.GROUND, 0.0, 1.0, 1.0, [], 0.05, true),
		_sparks(16, 0.7, B.process(Vector3.UP, 15.0, Vector2(0.8, 2.0), Vector3.ZERO, Vector2(0.08, 0.2), {"ring": 0.6, "align": true, "erode_from": 0.4}), true)]
	for index in range(3):
		var crescent := B.ground_arc(loop_arc, R.ACCENT, 0.0, 1.0, 0.55 + 0.2 * index, [], 0.35 + 0.4 * index, true, Vector3(7 * (index - 1), 0, 6))
		crescent.spin_degrees_per_second = Vector3(0, 0, 500 - 90 * index)
		cyclone.append(crescent)
	B.save("air/cyclone", cyclone, 1.0, true)
	# Typhoon, the ultimate, 1 m in radius: the same storm towering over the arena, with dust and a
	# bright eye wall. Its near side thins above the ground so the fight shows.
	var storm: Array[VfxLayer] = [_wall(wide, R.BODY, 0.0, 1.0, 1.0, 1.1, [], [], -260.0, true, 0.0),
		_wall(wide, R.EDGE, 0.0, 1.0, 1.12, 1.1, [], [], -200.0, true, 0.95), _wall(wide, R.EDGE, 0.0, 1.0, 1.3, 1.0, [], [], -160.0, true, 1.85),
		_wall(band, R.EDGE, 0.0, 1.0, 0.4, 2.4, [], [], -480.0, true, 0.0),
		B.ground_arc(m["edge"], R.GROUND, 0.0, 1.0, 1.0, [], 0.02, true),
		_sparks(50, 1.1, B.process(Vector3.UP, 12.0, Vector2(0.6, 1.8), Vector3.ZERO, Vector2(0.05, 0.13), {"ring": 0.9, "align": true, "erode_from": 0.5}), true)]
	for index in range(5):
		var crescent := B.ground_arc(loop_arc, R.ACCENT, 0.0, 1.0, 0.7 + 0.14 * index, [], 0.1 + 0.42 * index, true, Vector3(5 * (index % 3 - 1), 0, 5))
		crescent.spin_degrees_per_second = Vector3(0, 0, 330 - 40 * index)
		storm.append(crescent)
	B.save("air/typhoon", storm, 1.0, true)
	B.save("air/barrier", [
		B.mesh(&"Quad_Card", tight, R.BODY, 0.0, 0.8, [], [], Transform3D(Basis.from_scale(Vector3.ONE * 2.0), Vector3.ZERO), Vector3.ZERO, true),
		_wall(band, R.EDGE, 0.0, 0.8, 0.9, 0.8, [], [], -420.0, true, -0.4),
		B.ground_arc(loop_arc, R.ACCENT, 0.0, 0.8, 0.96, [], 0.1, true, Vector3(25, 0, 20)),
		B.ground_arc(loop_arc, R.ACCENT, 0.0, 0.8, 0.96, [], -0.1, true, Vector3(-35, 150, -15)),
	], 0.8, true)
	# Vacuum, 1 m = its pull radius: air rushing in to a tight core.
	B.save("air/vacuum", [
		B.ground_arc(m["close"], R.BODY, 0.0, 0.5, 1.0, [[0.0, 0.0], [0.8, 0.0], [1.0, 1.0]], 0.0, true),
		B.card("gust", B.paint("el_gust_loop", "gust", "air", {}), R.CORE, 0.0, 0.45, 0.5, [[0.0, 1.5], [1.0, 0.3]], [], Vector3.ZERO, true, true),
		B.mesh(&"Quad_Card", tight, R.EDGE, 0.0, 0.5, [], [], Transform3D(Basis.from_scale(Vector3.ONE * 0.3), Vector3.ZERO), Vector3.ZERO, true),
		_sparks(26, 0.45, B.process(Vector3.ZERO, 180.0, Vector2(-2.2, -1.6), Vector3.ZERO, Vector2(0.08, 0.22), {"radius": 1.0, "align": true, "erode_from": 0.7}), true),
	], 0.5, true)
	# Gale Burst: a cone of wind 1 m long; its end is 1 m in radius times the cone's slope.
	var cone: Material = lines.call("el_wind_cone", 2.0, {"end_fade": 0.35})
	B.save("air/gale", [
		B.mesh(&"Cone_Open", cone, R.BODY, 0.0, 0.42, [[0.0, 0.3], [0.45, 1.0], [1.0, 1.05]], [[0.0, 0.0], [0.5, 0.1], [1.0, 1.0]], Transform3D(Basis.from_scale(Vector3(1.0 / 0.48, 1.0 / 0.48, 1.0)), Vector3.ZERO), Vector3(0, 0, 620)),
		B.mesh(&"Cone_Open", cone, R.EDGE, 0.03, 0.40, [[0.0, 0.3], [0.45, 1.0], [1.0, 1.05]], [[0.0, 0.0], [0.5, 0.15], [1.0, 1.0]], Transform3D(Basis.from_scale(Vector3(0.6 / 0.48, 0.6 / 0.48, 1.0)), Vector3.ZERO), Vector3(0, 0, -800)),
	])
	B.save("air/trail", [
		_sparks(16, 0.4, B.process(Vector3.UP, 180.0, Vector2(0.1, 0.5), Vector3.ZERO, Vector2(0.35, 0.8), {"radius": 0.5, "align": true, "erode_from": 0.3}), true),
		B.flecks(B.paint("el_gust_fleck", "gust", "air", {"is_particle": true}), 6, 0.45, 0.0,
			B.process(Vector3.UP, 180.0, Vector2(0.1, 0.4), Vector3.ZERO, Vector2(0.8, 1.4), {"radius": 0.3, "spin": 60.0, "erode_from": 0.4}), 0.0, true),
	], 0.45, true)

# ---------------------------------------------------------------------------------- Lightning

static func _lightning() -> void:
	_mats("lightning")
	var bolt := B.paint("el_bolt", "bolt", "bolt", {"along_flow": true, "billboard_mode": 0, "looping": true, "fps": 18.0})
	var heavy := B.paint("el_bolt_heavy", "bolt", "bolt", {"along_flow": true, "billboard_mode": 0, "looping": true, "fps": 14.0, "backing_width": 0.3, "hot_boost": 2.4})
	var upright := B.paint("el_bolt_ring", "bolt", "bolt", {"mapping": 1, "billboard_mode": 0, "looping": true, "fps": 15.0, "repeat_around": 3.0})
	var ball := B.paint("el_spark_ball", "spark_ball", "bolt", {"fps": 24.0})
	var flat_zap := B.paint("el_zap_flat", "zap", "bolt", {"billboard_mode": 0, "soft_distance": 0.0})
	var flat_loop := B.paint("el_ball_flat", "spark_ball", "bolt", {"billboard_mode": 0, "soft_distance": 0.0, "fps": 20.0})
	var cloud := B.paint("el_storm_cloud", "smoke", "smoke", {"clear_view": 0.0, "is_particle": true, "edge_soft": 0.16, "heat_shift": 0.05, "soft_distance": 0.5})
	var fast := func(amount: int, speed: Vector2, size: Vector2, life: float = 0.35) -> VfxLayer:
		return _sparks(amount, life, B.process(Vector3(0, 0.2, 0), 180.0, speed, Vector3(0, -3, 0), size, {"align": true, "damping": 3.0, "erode_from": 0.4}))
	# One stroke between two points: 1 long, 1 wide (FlipbookFx stretches it).
	B.save("lightning/zap_arc", [_beam("bolt", bolt, R.BODY, 0.0, 0.18, 1.0, 1.0, 0.0, [[0.0, 0.0], [0.6, 0.0], [1.0, 0.8]])])
	var beam: Array[VfxLayer] = []
	for index in range(3):
		beam.append(_beam("bolt", heavy, R.BODY, 0.0, 0.3, 1.0, 0.3334, (index - 1) * 0.3333, [], true))
	beam.append(_beam("bolt", heavy, R.CORE, 0.0, 0.3, 0.6, 1.0, 0.0, [], true))
	B.save("lightning/rail_beam", beam, 0.3, true)
	B.save("lightning/spark_bolt", [
		B.card("spark_ball", ball, R.BODY, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, true, true),
		_beam("bolt", bolt, R.EDGE, 0.0, 0.5, 0.5, 1.3, -0.5, [], true),
	], 0.5, true)
	B.save("lightning/bolt_hit", [
		B.card("zap", m["burst"], R.BODY, 0.0, 0.34, 1.9, [], [], Vector3.ZERO, false, true),
		fast.call(10, Vector2(2.0, 5.0), Vector2(0.12, 0.28)),
	])
	B.save("lightning/stack", [B.card("spark_ball", ball, R.BODY, 0.0, 0.4, 0.21, [], [], Vector3.ZERO, true, true)], 0.4, true)
	B.save("lightning/jump_zap", [
		_flat("zap", flat_zap, R.GROUND, 0.0, 0.35, 0.42, [], [], 0.02),
		B.card("zap", m["burst"], R.BODY, 0.0, 0.32, 0.7, [], [], Vector3(0, 0.08, 0), false, true),
		fast.call(6, Vector2(0.6, 1.6), Vector2(0.06, 0.13)),
	])
	B.save("lightning/spark_snap", [
		B.card("zap", m["burst"], R.BODY, 0.0, 0.3, 1.0, [], [], Vector3.ZERO, false, true),
		fast.call(8, Vector2(1.0, 2.6), Vector2(0.08, 0.18)),
	])
	B.save("lightning/ball_orb", [
		B.card("spark_ball", ball, R.BODY, 0.0, 0.6, 1.0, [], [], Vector3.ZERO, true, true),
		_sparks(6, 0.3, B.process(Vector3.UP, 180.0, Vector2(0.5, 1.4), Vector3.ZERO, Vector2(0.06, 0.14), {"radius": 0.2, "align": true, "erode_from": 0.4}), true),
	], 0.6, true)
	# Reaches the floor when it bursts at chest height, so it melts into it instead of being cut off.
	var bursting := B.paint("el_bolt_detonate", "zap", "bolt", {"soft_distance": 0.9})
	B.save("lightning/ball_detonate", [
		B.card("zap", bursting, R.BODY, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, false, true),
		B.card("zap", m["burst"], R.EDGE, 0.05, 0.4, 0.7, [], [], Vector3.ZERO, false, true),
		_wall(upright, R.EDGE, 0.0, 0.35, 0.5, 0.18, [[0.0, 0.4], [0.5, 1.0], [1.0, 1.0]], DRY, 0.0, false, -0.09),
		fast.call(16, Vector2(1.0, 2.4), Vector2(0.05, 0.11), 0.45),
	])
	var strike := func(tall: float) -> VfxLayer:
		var stroke := _beam("bolt", heavy, R.BODY, 0.0, 0.32, tall * 0.42, tall, 0.0, [[0.0, 0.0], [0.55, 0.0], [1.0, 1.0]])
		stroke.offset = Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * stroke.offset.basis, Vector3(0, tall * 0.5, 0))
		return stroke
	B.save("lightning/blink_strike", [strike.call(1.0),
		_flat("zap", flat_zap, R.GROUND, 0.0, 0.4, 0.42, [], [], 0.02), fast.call(8, Vector2(0.6, 1.6), Vector2(0.04, 0.10))])
	B.save("lightning/blink_arrive", [
		B.card("zap", m["burst"], R.BODY, 0.0, 0.35, 1.0, [], [], Vector3.ZERO, false, true),
		_wall(upright, R.EDGE, 0.0, 0.3, 0.32, 0.4, [[0.0, 1.3], [1.0, 0.8]], DRY, 0.0, false, -0.2),
	])
	B.save("lightning/afterimage_crackle", [
		_wall(upright, R.EDGE, 0.0, 0.5, 0.2, 0.4, [], [], 0.0, true, -0.45), _wall(upright, R.EDGE, 0.0, 0.5, 0.22, 0.4, [], [], 90.0, true, 0.05),
		_sparks(8, 0.3, B.process(Vector3.UP, 180.0, Vector2(0.3, 0.9), Vector3.ZERO, Vector2(0.04, 0.10), {"radius": 0.3, "align": true, "erode_from": 0.4}), true),
	], 0.5, true)
	# Thunderclap's ground discharge, 1 m in radius.
	B.save("lightning/thunderclap_ground", [
		_flat("zap", flat_zap, R.CORE, 0.0, 0.5, 1.0, [], [], 0.05), _flat("zap", flat_zap, R.EDGE, 0.06, 0.45, 0.8, [], [], 0.07, false, 1.3),
		B.ground_arc(m["ring"], R.BODY, 0.0, 0.42, 1.0, DRY, 0.06),
		_wall(upright, R.EDGE, 0.0, 0.4, 0.98, 0.32, [[0.0, 0.3], [0.45, 1.0], [1.0, 1.0]], DRY, 0.0),
		_sparks(20, 0.5, B.process(Vector3.UP, 40.0, Vector2(0.8, 2.2), Vector3(0, -4, 0), Vector2(0.05, 0.11), {"radius": 0.7, "align": true, "erode_from": 0.5})),
	])
	B.save("lightning/counter_guard", [
		B.mesh(&"Quad_Card", B.arc("el_bolt_rim", "bolt", {"thickness": 0.07, "torn": 1.6, "tile": Vector2(5, 1), "looping": true, "flow": 1.6, "billboard_mode": 1}),
			R.BODY, 0.0, 0.4, [], [], Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3.ZERO, true),
		_wall(upright, R.EDGE, 0.0, 0.4, 0.46, 0.4, [], [], 60.0, true, -0.2),
		_sparks(8, 0.25, B.process(Vector3.UP, 180.0, Vector2(0.4, 1.0), Vector3.ZERO, Vector2(0.05, 0.11), {"radius": 0.45, "align": true, "erode_from": 0.4}), true),
	], 0.4, true)
	var cross: Array[VfxLayer] = [B.card("zap", m["burst"], R.BODY, 0.0, 0.4, 0.95, [], [], Vector3.ZERO, false, true), fast.call(12, Vector2(1.2, 2.6), Vector2(0.06, 0.14))]
	for tilt: float in [42.0, -42.0]:
		cross.append(B.ground_arc(m["slash"], R.EDGE, 0.0, 0.34, 0.6, DRY, 0.0, false, Vector3(0, 0, tilt)))
	B.save("lightning/counter_cross", cross)
	B.save("lightning/overcharge_sparks", [
		_wall(upright, R.EDGE, 0.0, 0.5, 0.22, 0.36, [], [], 80.0, true, -0.40), _wall(upright, R.EDGE, 0.0, 0.5, 0.24, 0.36, [], [], -110.0, true, 0.0),
		_sparks(10, 0.3, B.process(Vector3.UP, 180.0, Vector2(0.4, 1.1), Vector3.ZERO, Vector2(0.05, 0.12), {"radius": 0.3, "align": true, "erode_from": 0.4}), true),
	], 0.5, true)
	B.save("lightning/rail_charge", [
		B.card("spark_ball", ball, R.BODY, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, true, true),
		_sparks(14, 0.3, B.process(Vector3.ZERO, 180.0, Vector2(-2.4, -1.6), Vector3.ZERO, Vector2(0.12, 0.28), {"radius": 0.7, "align": true, "erode_from": 0.7}), true),
	], 0.5, true)
	B.save("lightning/rail_muzzle", [
		_flat("zap", B.paint("el_zap", "zap", "bolt"), R.BODY, 0.0, 0.25, 0.5, [], [], 0.0)])
	# The storm over a marked fighter (1 = its width), and the strike it lets go (1 tall).
	B.save("lightning/storm_cloud", [
		B.flecks(cloud, 12, 1.3, 0.0, B.process(Vector3.UP, 180.0, Vector2(0.01, 0.04), Vector3.ZERO, Vector2(0.34, 0.5), {"radius": 0.22, "spin": 8.0, "erode_from": 0.6}), 0.0, true),
		B.card("spark_ball", ball, R.CORE, 0.0, 0.6, 0.42, [], [], Vector3(0, -0.03, 0), true, true),
		_wall(upright, R.EDGE, 0.0, 0.6, 0.3, 0.12, [], [], 70.0, true, -0.1),
	], 1.0, true)
	B.save("lightning/storm_strike", [strike.call(1.0), strike.call(0.98),
		_flat("zap", flat_zap, R.GROUND, 0.0, 0.55, 0.34, [], [], 0.02),
		B.card("zap", m["burst"], R.CORE, 0.0, 0.42, 0.55, [], [], Vector3(0, 0.08, 0), false, true),
		B.light(Color(0.6, 0.55, 1.0), 12.0, 2.0, 0.0, 0.3),
		fast.call(20, Vector2(0.8, 2.0), Vector2(0.03, 0.07), 0.6)])
	B.save("lightning/storm_marker", [
		B.ground_arc(m["edge"], R.BODY, 0.0, 0.8, 1.0, [], 0.05, true),
		B.ground_arc(m["close"], R.ACCENT, 0.0, 0.8, 1.0, [[0.0, 0.0], [0.8, 0.0], [1.0, 1.0]], 0.06, true),
		_flat("spark_ball", flat_loop, R.CORE, 0.0, 0.8, 0.8, [], [], 0.04, true),
	], 0.8, true)
	B.save("lightning/static_discharge", [
		B.card("zap", m["burst"], R.BODY, 0.0, 0.5, 1.0, [], [], Vector3.ZERO, false, true),
		_wall(upright, R.EDGE, 0.0, 0.5, 0.25, 0.4, [], DRY, 0.0, false, -0.4), _wall(upright, R.EDGE, 0.0, 0.5, 0.27, 0.4, [], DRY, 120.0, false, 0.0),
		fast.call(14, Vector2(0.8, 2.0), Vector2(0.05, 0.12), 0.5),
	])
	B.save("lightning/trail", [
		B.flecks(B.paint("el_zap_fleck", "zap", "bolt", {"is_particle": true}), 8, 0.25, 0.0, B.process(Vector3.UP, 180.0, Vector2(0.1, 0.3), Vector3.ZERO, Vector2(0.6, 1.1), {"radius": 0.4, "spin": 90.0, "erode_from": 0.6}), 0.0, true),
		_sparks(14, 0.3, B.process(Vector3.UP, 180.0, Vector2(0.6, 1.8), Vector3.ZERO, Vector2(0.14, 0.32), {"radius": 0.4, "align": true, "erode_from": 0.4}), true),
	], 0.3, true)

# -------------------------------------------------------------------------------------- Steel

static func _steel() -> void:
	_mats("steel")
	var brush := {"tiles": B.SHEETS % "tiles", "heat_base": 0.42}
	brush.merge(B._palette_params("steel", {"hot_boost": 1.6}))
	B.fresh("res://shaders/vfx/vfx_brush.gdshader", "steel_brush", brush)
	var stroke := {"tiles": B.SHEETS % "tiles", "heat_base": 0.55, "straight": true}
	stroke.merge(B._palette_params("steel", {"hot_boost": 1.8}))
	var streak := B.fresh("res://shaders/vfx/vfx_brush.gdshader", "steel_streak", stroke)
	for id: Array in [["steel/streak", false], ["steel/cable", true]]:
		var layer := B.mesh(&"Quad_Card", streak, R.BODY, 0.0, 0.2, [], [] if id[1] else [[0.0, 0.0], [0.3, 0.1], [1.0, 1.0]], Transform3D.IDENTITY, Vector3.ZERO, id[1])
		B.save(id[0], [layer], 0.2, id[1])
	B.save("steel/clash", [
		B.card("shards", m["burst"], R.BODY, 0.0, 0.34, 1.0, [], [], Vector3.ZERO, false, true),
		B.ground_arc(m["slash"], R.EDGE, 0.0, 0.3, 0.6, DRY, 0.0, false, Vector3(0, 0, 40)),
		_sparks(16, 0.45, B.process(Vector3(0, 0.3, 0), 180.0, Vector2(1.5, 4.0), Vector3(0, -7, 0), Vector2(0.08, 0.2), {"align": true, "damping": 2.0, "erode_from": 0.5})),
	])
	# A heavy blow into the ground, 1 m in radius: cracks, a blade-thin ring, sparks.
	B.save("steel/slam", [
		_flat("cracks", B.paint("el_steel_cracks", "cracks", "steel", {"billboard_mode": 0, "soft_distance": 0.0, "heat_shift": -0.1}), R.GROUND, 0.0, 1.1, 1.0, [], [[0.0, 0.0], [0.6, 0.0], [1.0, 1.0]], 0.04),
		B.ground_arc(m["ring"], R.BODY, 0.0, 0.45, 1.0, DRY, 0.07),
		B.card("shards", m["burst"], R.CORE, 0.0, 0.4, 1.5, [], [], Vector3(0, 0.35, 0), false, true),
		_sparks(26, 0.6, B.process(Vector3.UP, 65.0, Vector2(1.5, 3.6), Vector3(0, -5, 0), Vector2(0.05, 0.13), {"radius": 0.3, "align": true, "erode_from": 0.5})),
	])
	# Forge Wheel closing: blades of light sweep in and meet (1 m = the crush radius).
	var crush: Array[VfxLayer] = [B.ground_arc(m["ring"], R.BODY, 0.0, 0.5, 1.0, DRY, 0.06),
		B.card("shards", m["burst"], R.CORE, 0.0, 0.5, 2.4, [], [], Vector3(0, 0.5, 0), false, true),
		_sparks(44, 0.9, B.process(Vector3.UP, 70.0, Vector2(2.0, 5.0), Vector3(0, -5, 0), Vector2(0.06, 0.16), {"radius": 0.4, "align": true, "erode_from": 0.5})),
		B.light(Color(0.75, 0.88, 1.0), 9.0, 4.0, 0.0, 0.4)]
	for index in range(5):
		crush.append(B.ground_arc(m["slash"], R.EDGE, 0.03 * index, 0.42, 1.0, DRY, 0.25 + 0.16 * index, false, Vector3(18 * (index % 3 - 1), 72 * index, 14)))
	B.save("steel/crush", crush)
	B.save("steel/trail", [
		_sparks(16, 0.35, B.process(Vector3.UP, 180.0, Vector2(0.4, 1.6), Vector3(0, -4, 0), Vector2(0.12, 0.3), {"radius": 0.3, "align": true, "erode_from": 0.4}), true),
	], 0.35, true)
