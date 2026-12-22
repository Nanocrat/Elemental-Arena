extends RefCounted
## Each element's hit accent, played over the shared impact by HitFx. Fire is the polished one
## (owner's fire references: crescent arcs wrapping the burst, flame licks, ember streaks, a soot
## puff); the other six are a first pass in their own colours and shapes, polished in part 2.

const B := preload("res://tools/vfx/recipe_builder.gd")
const TEX: String = "res://assets/vfx/shared/tex/%s.png"
const RAMP: String = "res://assets/vfx/shared/ramps/%s.tres"

static func build() -> void:
	_fire()
	for element in ["water", "earth", "air", "lightning", "shadow", "steel"]:
		_first_pass(element)

static func _fire() -> void:
	var arc := B.variant("fire_body", "fire_arc", "fire", {"fade_v": 0.3, "value_bias": 0.18,
		"mask_tex": TEX % "erode_wisps", "wobble_amount": 0.0, "burn_width": 0.08})
	B.save("fire/hit_accent", [
		B.mesh(&"Crescent_Wide", arc, VfxLayer.Role.ACCENT, 0.0, 0.3, [[0.0, 0.6], [1.0, 1.45]],
			[[0.0, 0.0], [0.3, 0.12], [1.0, 1.0]], B.at(Vector3.ZERO, Vector3(70, 20, 0)), Vector3(0, 900, 0)),
		B.mesh(&"Crescent_Wide", arc, VfxLayer.Role.ACCENT, 0.03, 0.3, [[0.0, 0.5], [1.0, 1.2]],
			[[0.0, 0.0], [0.3, 0.12], [1.0, 1.0]], B.at(Vector3.ZERO, Vector3(-60, -30, 0)), Vector3(0, -720, 0)),
		B.particles(&"Quad_Card", B.mat("fire_flame_card"), 5, 0.45, 0.0,
			B.process(Vector3(0, 1, -0.6), 50.0, Vector2(1.5, 3.2), Vector3(0, 2, 0), Vector2(0.45, 0.85),
				{"radius": 0.15, "erode_from": 0.4})),
		B.particles(&"Quad_Card", B.mat("fire_spark"), 14, 0.55, 0.0,
			B.process(Vector3(0, 0.4, -1), 75.0, Vector2(5, 10), Vector3(0, 3, 0), Vector2(0.1, 0.2),
				{"damping": 4.0, "align": true, "erode_from": 0.4})),
		B.particles(&"Quad_Card", B.mat("smoke_soot"), 2, 0.6, 0.08,
			B.process(Vector3(0, 1, 0), 40.0, Vector2(0.8, 1.5), Vector3(0, 0.8, 0), Vector2(0.35, 0.55),
				{"radius": 0.2, "erode_from": 0.05, "grow": [[0.0, 0.6], [1.0, 1.3]]})),
		B.light(Color(1.0, 0.6, 0.25), 2.5, 4.5, 0.0, 0.2),
	])

## Element colours for lights.
const LIGHT: Dictionary = {"water": Color(0.4, 0.75, 1.0), "earth": Color(1.0, 0.8, 0.55), "air": Color(0.85, 0.97, 1.0),
	"lightning": Color(0.6, 0.55, 1.0), "shadow": Color(0.6, 0.3, 1.0), "steel": Color(0.75, 0.88, 1.0)}

static func _first_pass(element: String) -> void:
	var spark := B.variant("fire_spark", element + "_spark", element)
	var arc := B.variant("fire_body", element + "_arc", element, {"fade_v": 0.3, "value_bias": 0.2,
		"mask_tex": TEX % "erode_wisps", "wobble_amount": 0.0})
	var layers: Array[VfxLayer] = [
		B.particles(&"Quad_Card", spark, 14, 0.45, 0.0,
			B.process(Vector3(0, 0.3, -1), 75.0, Vector2(5, 10), Vector3(0, -4, 0), Vector2(0.1, 0.22),
				{"damping": 5.0, "align": true, "erode_from": 0.35})),
		B.light(LIGHT[element], 2.0, 4.0, 0.0, 0.18),
	]
	match element:
		"water":
			layers.append(B.mesh(&"Ring_Shock", arc, VfxLayer.Role.ACCENT, 0.0, 0.3, [[0.0, 0.4], [1.0, 1.8]],
				[[0.0, 0.0], [0.4, 0.15], [1.0, 1.0]], B.at(Vector3.ZERO, Vector3(90, 0, 0))))
		"earth":
			var rock := B.variant("debris_dark", "earth_rock", "earth", {"value_scale": 0.6, "value_bias": 0.1})
			var dust := B.variant("smoke_grey", "smoke_dust", "", {"shadow_color": Color(0.35, 0.27, 0.19),
				"mid_color": Color(0.55, 0.45, 0.33), "lit_color": Color(0.76, 0.66, 0.5)})
			layers.append(B.particles(&"Rock_Chunk_B", rock, 6, 0.9, 0.0,
				B.process(Vector3(0, 0.8, -1), 70.0, Vector2(3, 6), Vector3(0, -14, 0), Vector2(0.1, 0.2),
					{"spin": 400.0, "erode_from": 0.75})))
			layers.append(B.particles(&"Quad_Card", dust, 3, 0.7, 0.0,
				B.process(Vector3(0, 1, 0), 60.0, Vector2(0.8, 1.6), Vector3(0, 0.3, 0), Vector2(0.4, 0.7),
					{"radius": 0.3, "erode_from": 0.05, "grow": [[0.0, 0.6], [1.0, 1.3]]})))
		"air", "steel", "lightning":
			layers.append(B.mesh(&"Crescent_Thin" if element != "air" else &"Crescent_Wide", arc, VfxLayer.Role.ACCENT,
				0.0, 0.25, [[0.0, 0.6], [1.0, 1.5]], [[0.0, 0.0], [0.3, 0.1], [1.0, 1.0]],
				B.at(Vector3.ZERO, Vector3(75, 15, 0)), Vector3(0, 1000, 0)))
		"shadow":
			var ink := B.fresh("res://shaders/vfx/vfx_flipbook_mix.gdshader", "shadow_ink_card", {
				"sheet": TEX % "ink_splat", "ramp": RAMP % "shadow", "billboard_mode": 1, "held_frames": false,
				"emission_boost": 1.0})
			layers.append(B.particles(&"Quad_Card", ink, 3, 0.6, 0.0,
				B.process(Vector3(0, 0.2, -1), 60.0, Vector2(0.5, 1.5), Vector3.ZERO, Vector2(0.7, 1.1),
					{"radius": 0.2, "erode_from": 0.6})))
	B.save(element + "/hit_accent", layers)
