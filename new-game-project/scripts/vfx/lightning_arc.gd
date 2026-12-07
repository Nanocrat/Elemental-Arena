class_name LightningArc
extends Node3D
## A jagged bolt of lightning between two points that flickers (re-jags every frame) and fades.

var _from: Vector3
var _to: Vector3
var _color: Color
var _life: float
var _age: float = 0.0
var _jag: float
var _visual: WaterWhipVisual
var _core: WaterWhipVisual

## Spawns a bolt in the current scene. Returns it (it frees itself).
static func strike(from: Vector3, to: Vector3, color: Color = Color(0.7, 0.62, 1.0), life: float = 0.18, thickness: float = 0.05) -> LightningArc:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var arc := LightningArc.new()
	arc._from = from
	arc._to = to
	arc._color = color
	arc._life = life
	arc._jag = clampf(from.distance_to(to) * 0.06, 0.12, 0.9)
	arc._visual = WaterWhipVisual.new(color, thickness)
	arc._core = WaterWhipVisual.new(Color(1.0, 1.0, 1.0), thickness * 0.45)
	arc.add_child(arc._visual)
	arc.add_child(arc._core)
	root.add_child(arc)
	arc._redraw()
	return arc

func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		return
	# Each frame re-jags the bolt (the flicker), a little calmer as it dies out.
	_jag *= 0.9
	_redraw()

func _redraw() -> void:
	var points := PackedVector3Array()
	var steps := maxi(6, int(_from.distance_to(_to) / 0.6))
	var direction := _to - _from
	var side := direction.cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	var up := side.cross(direction).normalized()
	for index in range(steps + 1):
		var t := float(index) / float(steps)
		var point := _from.lerp(_to, t)
		if index > 0 and index < steps:
			point += side * randf_range(-_jag, _jag) + up * randf_range(-_jag, _jag)
		points.append(point)
	_visual.draw(points)
	_core.draw(points)
