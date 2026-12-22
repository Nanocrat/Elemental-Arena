extends RefCounted
## The shared ElementFx tiers per element: CAST (energy gathers in a swirl around the hands, a
## ring snaps out at the feet), WIND-UP (a core grows on the casting hand until the move lands;
## loops, stopped by ElementFx) and ULTIMATE (an element pillar, a swirling ground ring and rising
## streaks). Fire is the polished one; the others take the same shapes in their own ramps and are
## finished in part 2. Played at the caster's feet (cast, ultimate) or on the hand socket (wind-up).

const B := preload("res://tools/vfx/recipe_builder.gd")
const TEX: String = "res://assets/vfx/shared/tex/%s.png"

const LIGHT: Dictionary = {"fire": Color(1.0, 0.6, 0.25), "water": Color(0.4, 0.75, 1.0), "earth": Color(1.0, 0.8, 0.55),
	"air": Color(0.85, 0.97, 1.0), "lightning": Color(0.6, 0.55, 1.0), "shadow": Color(0.6, 0.3, 1.0), "steel": Color(0.75, 0.88, 1.0)}

static func build() -> void:
	for element: String in LIGHT:
		var fire := element == "fire"
		var body: Material = B.mat("fire_body") if fire else B.variant("fire_body", element + "_body", element)
		var core: Material = B.mat("fire_core") if fire else B.variant("fire_core", element + "_core", element)
		var swirl: Material = B.variant("fire_body", element + "_swirl", element, {"fade_v": 0.25, "value_bias": 0.12,
			"mask_tex": TEX % "erode_wisps", "wobble_amount": 0.0, "fade_u_start": 0.55})
		var ring: Material = B.variant("fire_body", element + "_ring", element, {"fade_v": 0.5, "value_bias": 0.15,
			"mask_tex": TEX % "erode_wisps", "wobble_amount": 0.0})
		var pillar: Material = B.variant("fire_body", element + "_pillar", element, {"value_scale": 0.85, "value_bias": -0.18,
			"fade_u_start": 0.3, "mask_tex": TEX % "erode_cells", "wobble_amount": 0.1, "burn_width": 0.08,
			"fresnel_alpha": 0.65, "fresnel_value": 0.35})
		var spark: Material = B.mat("fire_spark") if fire else B.mat(element + "_spark")
		var card: Material = B.mat("fire_flame_card") if fire else spark
		_cast(element, swirl, ring, spark)
		_windup(element, core, card)
		_ultimate(element, pillar, swirl, ring, spark, card, fire)

static func _cast(element: String, swirl: Material, ring: Material, spark: Material) -> void:
	B.save(element + "/cast", [
		# Energy pulled in: a ribbon swirl wrapping the body (0.3–1.5 m) that tightens and erodes.
		B.mesh(&"Swirl_Ribbon", swirl, VfxLayer.Role.BODY, 0.0, 0.45, [[0.0, 1.35], [1.0, 0.8]],
			[[0.0, 0.0], [0.45, 0.12], [1.0, 1.0]], B.at(Vector3(0, 0.3, 0)), Vector3(0, -720, 0)),
		# The ring at the feet snaps outward.
		B.mesh(&"Ring_Flat", ring, VfxLayer.Role.GROUND, 0.05, 0.35, [[0.0, 0.6], [1.0, 1.9]],
			[[0.0, 0.0], [0.5, 0.2], [1.0, 1.0]], B.at(Vector3(0, 0.06, 0))),
		B.particles(&"Quad_Card", spark, 10, 0.35, 0.0,
			B.process(Vector3.UP, 35.0, Vector2(2.5, 5.0), Vector3(0, -2, 0), Vector2(0.08, 0.16),
				{"ring": 0.6, "align": true, "erode_from": 0.4}), 0.8),
		B.light(LIGHT[element], 2.5, 3.5, 0.0, 0.2),
	])

static func _windup(element: String, core: Material, card: Material) -> void:
	B.save(element + "/windup", [
		# A hot core on the hand, pulsing larger as the move builds (loops until stopped).
		B.mesh(&"Shell_Full", core, VfxLayer.Role.CORE, 0.0, 0.3, [[0.0, 0.3], [0.5, 0.42], [1.0, 0.3]],
			[[0.0, 0.15], [1.0, 0.15]], Transform3D.IDENTITY, Vector3(0, 360, 0), true),
		B.particles(&"Quad_Card", card, 8, 0.35, 0.0,
			B.process(Vector3.UP, 60.0, Vector2(0.3, 0.9), Vector3(0, 1.5, 0), Vector2(0.12, 0.22),
				{"radius": 0.08, "erode_from": 0.3}), 0.0, true),
		B.light(LIGHT[element], 1.8, 2.5, 0.0, 1.0, [[0.0, 1.0], [1.0, 1.0]]),
	], 0.3, true)

static func _ultimate(element: String, pillar_material: Material, swirl: Material, ring: Material, spark: Material,
		card: Material, fire: bool) -> void:
	var pillar := B.mesh(&"Column_Open", pillar_material, VfxLayer.Role.BODY, 0.0, 0.9, [[0.0, 0.4], [0.15, 1.0], [1.0, 1.15]],
		[[0.0, 0.2], [0.5, 0.32], [1.0, 1.0]], Transform3D(Basis.from_scale(Vector3(1.3, 4.5, 1.3)), Vector3.ZERO),
		Vector3(0, 240, 0))
	var layers: Array[VfxLayer] = [
		pillar,
		B.mesh(&"Swirl_Ribbon", swirl, VfxLayer.Role.EDGE, 0.0, 0.8, [[0.0, 1.0], [1.0, 2.6]],
			[[0.0, 0.0], [0.5, 0.2], [1.0, 1.0]], B.at(Vector3(0, 0.3, 0)), Vector3(0, 600, 0)),
		B.mesh(&"Ring_Shock", ring, VfxLayer.Role.GROUND, 0.0, 0.45, [[0.0, 0.8], [1.0, 4.2]],
			[[0.0, 0.0], [0.4, 0.1], [1.0, 1.0]], B.at(Vector3(0, 0.1, 0))),
		B.particles(&"Quad_Card", spark, 28, 0.8, 0.0,
			B.process(Vector3.UP, 20.0, Vector2(6, 12), Vector3(0, -3, 0), Vector2(0.14, 0.3),
				{"ring": 1.0, "align": true, "damping": 2.0, "erode_from": 0.4}), 0.7),
		B.light(LIGHT[element], 4.0, 7.0, 0.0, 0.5),
	]
	if fire:
		# White-rim flame tongues licking up the pillar, rising flame cards and a soot crown.
		for index in range(3):
			layers.append(B.mesh(&"Tongue_Flame", B.mat("fire_body"), VfxLayer.Role.EDGE, 0.04 * index, 0.6,
				[[0.0, 0.5], [0.3, 1.3], [1.0, 1.5]], [[0.0, 0.1], [0.5, 0.3], [1.0, 1.0]],
				B.at(Vector3(0, 0.0, 0), Vector3(0, 120.0 * index, 0)), Vector3(0, 300, 0)))
		layers.append(B.particles(&"Quad_Card", card, 12, 0.7, 0.05,
			B.process(Vector3.UP, 25.0, Vector2(3, 6), Vector3(0, 1, 0), Vector2(0.6, 1.1),
				{"radius": 0.6, "erode_from": 0.4}), 0.6))
		layers.append(B.particles(&"Quad_Card", B.mat("smoke_soot"), 4, 1.1, 0.25,
			B.process(Vector3.UP, 40.0, Vector2(1.5, 3.0), Vector3(0, 0.5, 0), Vector2(0.8, 1.3),
				{"radius": 0.5, "erode_from": 0.1, "grow": [[0.0, 0.6], [1.0, 1.4]]}), 0.5))
	B.save(element + "/ultimate", layers)
