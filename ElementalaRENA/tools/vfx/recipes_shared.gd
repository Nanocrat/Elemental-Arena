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
		B.particles(&"Quad_Card", spark_white, 6, 0.3, 0.0,
			B.process(Vector3(0, 0, -1), 70.0, Vector2(4, 8), Vector3(0, -6, 0), Vector2(0.14, 0.24),
				{"damping": 6.0, "align": true, "erode_from": 0.3})),
	])
	B.save("shared/hit_medium", [
		B.mesh(&"Quad_Card", flash, VfxLayer.Role.ACCENT, 0.0, 0.6, [[0.0, 1.6], [1.0, 1.6]]),
		B.particles(&"Quad_Card", spark_white, 12, 0.35, 0.0,
			B.process(Vector3(0, 0, -1), 70.0, Vector2(6, 11), Vector3(0, -6, 0), Vector2(0.18, 0.32),
				{"damping": 6.0, "align": true, "erode_from": 0.3})),
		B.particles(&"Rock_Chunk_A", debris, 5, 0.9, 0.02,
			B.process(Vector3(0, 0.6, -1), 75.0, Vector2(3, 6), Vector3(0, -14, 0), Vector2(0.06, 0.13),
				{"spin": 400.0, "erode_from": 0.75})),
	])
	B.save("shared/hit_heavy", _heavy(flash, spark_white, debris, smoke, shock_white, 1.0))
	B.save("shared/hit_ultimate", _heavy(flash, spark_white, debris, smoke, shock_white, 1.45))

static func _heavy(flash: Material, spark: Material, debris: Material, smoke: Material, shock: Material, k: float) -> Array[VfxLayer]:
	return [
		B.mesh(&"Quad_Card", flash, VfxLayer.Role.ACCENT, 0.0, 0.6, [[0.0, 2.2 * k], [1.0, 2.2 * k]]),
		B.ground_arc(shock, VfxLayer.Role.ACCENT, 0.0, 0.28, 1.3 * k, [[0.0, 0.0], [0.4, 0.1], [1.0, 1.0]], 0.0, false, Vector3(90, 0, 0)),
		B.particles(&"Quad_Card", spark, int(18 * k), 0.4, 0.0,
			B.process(Vector3(0, 0, -1), 75.0, Vector2(8, 14), Vector3(0, -6, 0), Vector2(0.2, 0.38),
				{"damping": 6.0, "align": true, "erode_from": 0.3})),
		B.particles(&"Rock_Chunk_A", debris, int(9 * k), 1.0, 0.02,
			B.process(Vector3(0, 0.7, -1), 80.0, Vector2(3.5, 7), Vector3(0, -14, 0), Vector2(0.07, 0.16),
				{"spin": 450.0, "erode_from": 0.75})),
		B.particles(&"Quad_Card", smoke, int(3 * k), 0.65, 0.06,
			B.process(Vector3(0, 1, 0.3), 50.0, Vector2(0.8, 1.6), Vector3(0, 0.6, 0), Vector2(0.45 * k, 0.7 * k),
				{"radius": 0.35, "erode_from": 0.05, "grow": [[0.0, 0.5], [1.0, 1.3]]})),
		B.light(Color(1.0, 0.95, 0.85), 3.0, 4.0 * k, 0.0, 0.15),
	]
