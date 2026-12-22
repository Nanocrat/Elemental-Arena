class_name HeatAura
extends Node3D
## Shows how hot a Heat fighter is running, built on VFX recipes:
##  hand flames (fire/hand_flame on hand_l and hand_r) whose intensity and size follow Heat:
##   faint wisps when cold, full licking flames with embers and soot when hot
##  > 65%  flames lick at the feet (fire/feet_flame) and flares burst off the shoulders
##  a warm glow that grows with Heat
##  overheated: the flames gutter out (the venting blast and its smoke are fire/overheat).

var abilities: AbilityController
var rig: Node3D

## The two hand flames (hand_l, hand_r); rebuilt when the model swaps.
var _hands: Array[VfxPlayer] = []
var _feet: VfxPlayer
var _light: OmniLight3D
var _flare_left: float = 0.0
var _time: float = 0.0
var _shown: float = 0.0

const FLAME: Color = Color(1.0, 0.42, 0.08)

func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = FLAME
	_light.omni_range = 4.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.position = Vector3.UP * 1.2
	add_child(_light)

func _process(delta: float) -> void:
	_time += delta
	var active := abilities != null and abilities.uses_heat()
	var heat := abilities.get_heat_fraction() if active else 0.0
	var overheated := active and abilities.is_overheated()
	# Ease the visuals so they swell and settle instead of snapping.
	_shown = move_toward(_shown, heat, delta * 1.5)
	var burning := active and not overheated
	if active:
		_ensure_effects()
	for flame in _hands:
		if is_instance_valid(flame):
			flame.visible = burning
			flame.set_intensity(_shown if burning else 0.0)
			flame.set_size(lerpf(0.6, 1.5, _shown))
	if is_instance_valid(_feet):
		var hot := inverse_lerp(0.65, 1.0, _shown)
		_feet.visible = burning and hot > 0.0
		_feet.set_intensity(clampf(hot, 0.0, 1.0))
	var flicker := 0.8 + 0.2 * sin(_time * 19.0) + 0.1 * sin(_time * 31.0)
	_light.light_energy = (smoothstep(0.3, 1.0, _shown) * 2.6 * flicker if burning else 0.0) + (0.6 * flicker if overheated else 0.0)
	_light.light_color = FLAME if not overheated else Color(0.6, 0.25, 0.1)
	# Flares off the shoulders, more often the hotter it runs.
	if burning and _shown > 0.65:
		_flare_left -= delta
		if _flare_left <= 0.0:
			_flare_left = lerpf(0.9, 0.18, inverse_lerp(0.65, 1.0, _shown))
			var side := 1.0 if randf() < 0.5 else -1.0
			var shoulder := global_position + Vector3.UP * 1.45 + global_basis.x * 0.25 * side
			VfxSpawner.play_at("fire/fist_burst", shoulder, lerpf(0.45, 0.75, _shown), Vector3.UP + global_basis.x * 0.4 * side)

## Flames ride the hand bones of whichever model is showing (models swap on element change).
func _ensure_effects() -> void:
	var fighter := get_parent() as Node3D
	if fighter == null:
		return
	if _hands.size() != 2 or not is_instance_valid(_hands[0]) or not is_instance_valid(_hands[1]):
		for flame in _hands:
			if is_instance_valid(flame):
				flame.queue_free()
		_hands.clear()
		for socket: StringName in [&"hand_l", &"hand_r"]:
			var flame := VfxSpawner.play_on(VfxSpawner.load_recipe("fire/hand_flame"), fighter, socket)
			if flame != null:
				flame.set_intensity(0.0)
				_hands.append(flame)
	if not is_instance_valid(_feet):
		_feet = VfxSpawner.play(VfxSpawner.load_recipe("fire/feet_flame"), Transform3D.IDENTITY, 1.0, self)
		if _feet != null:
			_feet.visible = false
