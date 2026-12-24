extends RefCounted
## Shared recipes: the four hit-impact tiers every element plays (HitFx), after the owner's
## references: a white shard-star flash at contact, thin streak sparks flying along the hit,
## dark debris chunks that fall and linger, and on heavy hits a shock ring, toon smoke and a light.

const B := preload("res://tools/vfx/recipe_builder.gd")

static func build() -> void:
	var spark_white := B.variant("fire_spark", "spark_white", "air")
	var shock_white: Material = B.arc("hit_ring", "steel", {"thickness": 0.08, "grow_time": 0.6, "start_reach": 0.2, "torn": 0.9, "tile": Vector2(6, 1), "heat_shift": 0.6})
	B.variant("smoke_grey", "smoke_soot", "", {
		"shadow_color": Color(0.07, 0.05, 0.05), "mid_color": Color(0.15, 0.11, 0.1), "lit_color": Color(0.28, 0.23, 0.2), "opacity": 0.8})
	var flash := B.mat("shard_white")
	var debris := B.mat("debris_dark")
	var smoke := B.variant("smoke_grey", "smoke_light", "", {"opacity": 0.55,
		"shadow_color": Color(0.42, 0.4, 0.42), "mid_color": Color(0.62, 0.6, 0.6), "lit_color": Color(0.85, 0.83, 0.8)})

	B.save("shared/hit_light", [
		B.mesh(&"Quad_Card", flash, VfxLayer.Role.ACCENT, 0.0, 0.4, [[0.0, 1.0], [1.0, 1.0]]),
		B.particles(&"Quad_Card", spark_white, 3, 0.3, 0.0,
			B.process(Vector3(0, 0, -1), 70.0, Vector2(4, 8), Vector3(0, -6, 0), Vector2(0.14, 0.24),
				{"damping": 6.0, "align": true, "erode_from": 0.3})),
	])
	B.save("shared/hit_medium", [
		B.mesh(&"Quad_Card", flash, VfxLayer.Role.ACCENT, 0.0, 0.6, [[0.0, 1.6], [1.0, 1.6]]),
		B.particles(&"Quad_Card", spark_white, 5, 0.35, 0.0,
			B.process(Vector3(0, 0, -1), 70.0, Vector2(6, 11), Vector3(0, -6, 0), Vector2(0.18, 0.32),
				{"damping": 6.0, "align": true, "erode_from": 0.3})),
		B.particles(&"Rock_Chunk_A", debris, 3, 0.7, 0.02,
			B.process(Vector3(0, 0.6, -1), 75.0, Vector2(3, 6), Vector3(0, -14, 0), Vector2(0.06, 0.13),
				{"spin": 400.0, "erode_from": 0.75})),
	])
	# The duel's own two (D88): the brushed circle a catch opens with, and the red glint of a heavy on its way.
	var ink_ring: Material = B.arc("catch_ink", "ink", {"thickness": 0.12, "grow_time": 0.35, "start_reach": 0.35, "torn": 0.75, "tile": Vector2(5, 1)})
	var red_ring: Material = B.arc("heavy_red", "fire", {"thickness": 0.07, "grow_time": 0.5, "start_reach": 1.6, "torn": 0.85, "tile": Vector2(6, 1), "heat_shift": -0.3})
	B.save("shared/catch_ring", [
		B.ground_arc(ink_ring, VfxLayer.Role.BODY, 0.0, 0.34, 1.0, [[0.0, 0.0], [0.45, 0.1], [1.0, 1.0]], 0.0, false, Vector3(90, 0, 0)),
	])
	# The brush each element's limbs paint with (InkTrail); water, steel and shadow's ink have theirs.
	for story: Array in [["fire", "fire", 1.6], ["earth", "earth", 1.0], ["air", "air", 1.2], ["lightning", "bolt", 1.8]]:
		B.brush("%s_brush" % story[0], story[1], {"heat_base": 0.42, "hot_boost": story[2]})
	# Steel's thrown-back cut: a crescent of light, 1 m across.
	var crescent: Material = B.arc("steel_crescent", "steel", {"sweep": 0.46, "thickness": 0.5, "torn": 0.55, "tile": Vector2(3, 1), "looping": true, "flow": 0.8})
	B.save("steel/crescent", [
		B.ground_arc(crescent, VfxLayer.Role.BODY, 0.0, 0.5, 0.5, [], 0.0, true, Vector3(0, 0, 38)),
		B.ground_arc(crescent, VfxLayer.Role.EDGE, 0.0, 0.5, 0.46, [], 0.0, true, Vector3(0, 0, -52)),
	], 0.5, true)
	B.save("shared/heavy_glint", [
		B.mesh(&"Quad_Card", B.variant("shard_white", "shard_red", "fire", {}), VfxLayer.Role.ACCENT, 0.0, 0.3, [[0.0, 1.3], [1.0, 0.5]]),
		B.ground_arc(red_ring, VfxLayer.Role.ACCENT, 0.0, 0.3, 1.0, [[0.0, 0.0], [0.5, 0.2], [1.0, 1.0]], 0.0, false, Vector3(90, 0, 0)),
		B.light(Color(1.0, 0.25, 0.15), 2.5, 3.5, 0.0, 0.2),
	])
	B.save("shared/hit_heavy", _heavy(flash, spark_white, debris, smoke, shock_white, 1.0))
	B.save("shared/hit_ultimate", _heavy(flash, spark_white, debris, smoke, shock_white, 1.45))

static func _heavy(flash: Material, spark: Material, debris: Material, smoke: Material, shock: Material, k: float) -> Array[VfxLayer]:
	return [
		B.mesh(&"Quad_Card", flash, VfxLayer.Role.ACCENT, 0.0, 0.6, [[0.0, 2.2 * k], [1.0, 2.2 * k]]),
		B.ground_arc(shock, VfxLayer.Role.ACCENT, 0.0, 0.28, 1.3 * k, [[0.0, 0.0], [0.4, 0.1], [1.0, 1.0]], 0.0, false, Vector3(90, 0, 0)),
		B.particles(&"Quad_Card", spark, int(8 * k), 0.4, 0.0,
			B.process(Vector3(0, 0, -1), 75.0, Vector2(8, 14), Vector3(0, -6, 0), Vector2(0.2, 0.38),
				{"damping": 6.0, "align": true, "erode_from": 0.3})),
		B.particles(&"Rock_Chunk_A", debris, int(5 * k), 0.8, 0.02,
			B.process(Vector3(0, 0.7, -1), 80.0, Vector2(3.5, 7), Vector3(0, -14, 0), Vector2(0.07, 0.16),
				{"spin": 450.0, "erode_from": 0.75})),
		B.particles(&"Quad_Card", smoke, 2, 0.5, 0.06,
			B.process(Vector3(0, 1, 0.3), 50.0, Vector2(0.8, 1.6), Vector3(0, 0.6, 0), Vector2(0.45 * k, 0.7 * k),
				{"radius": 0.35, "erode_from": 0.05, "grow": [[0.0, 0.5], [1.0, 1.3]]})),
		B.light(Color(1.0, 0.95, 0.85), 3.0, 4.0 * k, 0.0, 0.15),
	]
