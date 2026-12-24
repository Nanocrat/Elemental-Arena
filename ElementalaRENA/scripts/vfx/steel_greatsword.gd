class_name SteelGreatsword
extends Node3D
## Steel's greatsword (the "Greatsword" of steel_props.glb), wielded the way Mixamo's Great Sword
## Pack moves (D61):
##  - Sheathed: slung down his back from behind the right shoulder (where the pack's draw grabs it).
##  - Drawn by his sword moves (AbilityDefinition.sword_move: autos, Sky Cleave, Sword Throw): the rig switches to the pack's
##    two-handed sword stance (idle + run), and the sword is held rigidly in his right fist along the
##    stance's hilt line (see GRIP_*), so it follows the clip's swings exactly.
##  - After HOLD_SECONDS without a swing he sheathes it: the pack's draw played backwards
##    (`mixamo/GS_Sheath`); the sword moves to his back on the frame his hand reaches the shoulder.
##  - Thrown (Sword Throw): hidden while SwordThrowExecutor flies its own copy, back in hand after.
##  - It glows while Temper is full.
## Driven only by `ability_started` (fires for online puppets too) and local timers, so every peer
## shows the same thing without extra network traffic.

var abilities: AbilityController
var rig: PlayerAnimationController

## Out of combat this long after the last swing, he puts the sword away.
const HOLD_SECONDS: float = 3.0
const SHEATH_CLIP: StringName = &"mixamo/GS_Sheath"
const SHEATH_SPEED: float = 1.3
## GS_Sheath is 40 frames at 30 fps; the hand lets go behind the shoulder at frame 24.
const SHEATH_LENGTH: float = 40.0 / 30.0
const SHEATH_RELEASE: float = 24.0 / 30.0
## Hand-offs glide instead of jumping: back -> hands over DRAW_GLIDE seconds when drawn; hands ->
## back over the last SHEATH_GLIDE (clip seconds) before the sheath's release frame.
const DRAW_GLIDE: float = 0.15
const SHEATH_GLIDE: float = 0.3
## The left hand lets go of the grip over this long (clip seconds) at the start of the sheath.
const SHEATH_LET_GO: float = 0.25

## Grip in the right hand (hand_r space of the visible model). GRIP_AXIS is the blade direction: the
## hilt line from the left fist through the right one, measured on the original Mixamo X Bot data
## (where the hands aren't distorted by retargeting), averaged over all eight greatsword clips (they
## agree within ~8 deg), and carried into Steel's hand frame by matching his hand rotations to the
## X Bot's frame by frame. It reproduces the sword in Mixamo's own previews of the pack. GRIP_FIST
## is the right fist's centre on Steel's model; the fist sits GRIP_ALONG above the middle of the
## grip, next to the guard. The sword is rigid in that hand (in the pack the left hand slides along
## the hilt, so aiming between both fists made it wobble).
const GRIP_FIST: Vector3 = Vector3(-0.03, 0.10, 0.0)
const GRIP_AXIS: Vector3 = Vector3(-0.193, 0.657, 0.729)
const GRIP_ALONG: float = 0.06
var hand_transform: Transform3D = _grip()
## On the back (spine_03 space: +X = his left, +Y = up, -Z = behind him): hilt behind the right
## shoulder, blade steep down the back (tip behind the left calf), held clear of the back and the
## kasa's brim.
var back_transform: Transform3D = _back_slung(Vector3(0.32, -0.95, 0.0), Vector3(-0.17, 0.3, -0.3))

## Blade trail: the band swept between these two points along the blade (sword space, metres from
## the grip) over the last TRAIL_SECONDS (by time, so it looks the same at any frame rate). It
## only shows while the tip moves faster than
## TRAIL_SPEED.x (full at .y, m/s): the clips' strikes run 35-50 m/s, their wind-ups under 25, so
## only the blows leave a trail.
const TRAIL_SECONDS: float = 0.14
## Pieces drawn between two samples.
const TRAIL_SMOOTH: int = 5
const TRAIL_BASE: float = 0.45
const TRAIL_TIP: float = 1.6
const TRAIL_SPEED: Vector2 = Vector2(24.0, 38.0)
const TRAIL_COLOR: Color = Color(0.86, 0.95, 1.0)

enum State { SHEATHED, DRAWN, SHEATHING }
var _state: State = State.SHEATHED
var _skeleton: Skeleton3D
var _back: BoneAttachment3D
var _bone_r: int = -1
var _sword: Node3D
var _held_left: float = 0.0
## Out of his hands: SwordThrowExecutor is flying it.
var _thrown: bool = false
## The current sword move is a swing: a throw's wind-up draws no blade trail.
var _swinging: bool = false
var _sheath_time: float = 0.0
var _draw_from: Transform3D
var _draw_left: float = 0.0
## Trail samples, newest last: [blade base, tip, strength 0-1, time (s)].
var _trail: Array = []
var _trail_tip: Vector3
var _trail_mesh: ImmediateMesh
var _trail_clock: float = 0.0
## Seconds since the trail last took a sample; 0 = already done this frame.
var _trail_due: float = 0.0
## Keeps his left fist on the grip while the sword is in his hands (see GreatswordGripIK).
var _grip_ik: GreatswordGripIK

func _ready() -> void:
	if abilities != null:
		abilities.ability_started.connect(_on_ability_started)

func _process(delta: float) -> void:
	if not _is_steel():
		if _sword != null and is_instance_valid(_sword):
			_sword.visible = false
		if _trail_mesh != null:
			_trail_mesh.clear_surfaces()
		if _grip_ik != null and is_instance_valid(_grip_ik):
			_grip_ik.influence = 0.0
		_state = State.SHEATHED
		if rig != null and rig.is_sword_stance():
			rig.set_sword_stance(false)   # swapped off Steel mid-hold
		return
	_ensure_attachments()
	if _sword == null:
		return
	_sword.visible = not _thrown
	if _thrown:
		if _trail_mesh != null:
			_trail_mesh.clear_surfaces()
		_trail_due = 0.0
		_trail.clear()
		_grip_ik.influence = 0.0
		return
	set_glow(_sword, abilities != null and abilities.is_blade_hot())
	# Drawn once the sword has followed this frame's pose (_follow_hands), else here a frame on.
	if _trail_due > 0.0:
		_update_trail(_trail_due)
	_trail_due = delta
	_draw_left = maxf(_draw_left - delta, 0.0)
	if _grip_ik != null and is_instance_valid(_grip_ik):
		var hold := _left_hand_weight() if rig == null or rig.has_both_hands_on_sword() else 0.0
		_grip_ik.influence = move_toward(_grip_ik.influence, hold, delta / GRIP_SECONDS)
	match _state:
		State.DRAWN:
			_held_left -= delta
			if _held_left <= 0.0:
				_start_sheath()
		State.SHEATHING:
			_sheath_time += delta * SHEATH_SPEED
			if is_drawn() and _sheath_time >= SHEATH_RELEASE:
				_put_on_back()
			if _sheath_time >= SHEATH_LENGTH:
				_state = State.SHEATHED
				rig.set_sword_stance(false)

## The left hand takes this long to leave the grip or come back to it.
const GRIP_SECONDS: float = 0.12

## How firmly the left hand is on the grip: fades in with the draw glide, out as the sheath starts.
func _left_hand_weight() -> float:
	match _state:
		State.DRAWN:
			return 1.0 - _draw_left / DRAW_GLIDE
		State.SHEATHING:
			return clampf(1.0 - _sheath_time / SHEATH_LET_GO, 0.0, 1.0)
	return 0.0

## True while the sword is in his hands (drawn, or sheathing before the hand lets go).
func is_drawn() -> bool:
	return _sword != null and is_instance_valid(_sword) and _sword.get_parent() == self

func is_sheathing() -> bool:
	return _state == State.SHEATHING

## The sword leaves his hands (empty-handed stance) or is back in them, drawn.
func set_thrown(on: bool) -> void:
	_thrown = on
	if rig == null or not _is_steel():
		return
	rig.set_sword_stance(not on)
	if not on:
		_state = State.DRAWN
		_held_left = HOLD_SECONDS
		_draw_left = 0.0

func is_thrown() -> bool:
	return _thrown

## Temper's glow on a greatsword prop: a bright shell and a light along the blade.
static func set_glow(sword: Node3D, on: bool) -> void:
	var light := sword.get_node_or_null(^"TemperGlow") as OmniLight3D
	if on == (light != null):
		return
	if on:
		light = OmniLight3D.new()
		light.name = "TemperGlow"
		light.light_color = TRAIL_COLOR
		light.light_energy = 1.6
		light.omni_range = 2.5
		light.shadow_enabled = false
		light.position = Vector3(0.0, 0.9, 0.0)
		sword.add_child(light)
	else:
		sword.remove_child(light)
		light.queue_free()
	var shell := Vfx.glow_material(Color(0.62, 0.8, 1.0, 0.45), 2.0) if on else null
	for node in sword.find_children("*", "MeshInstance3D", true, false) + [sword]:
		if node is MeshInstance3D:
			(node as MeshInstance3D).material_overlay = shell

func _is_steel() -> bool:
	return rig != null and rig.get_model_element() == &"steel"

func _on_ability_started(ability: AbilityDefinition) -> void:
	# Every fighter carries this node; only Steel draws (other elements' autos used to leave them
	# in the greatsword stance).
	if ability == null or not _is_steel() or not (ability.sword_move or ability is TechniqueDefinition and (ability as TechniqueDefinition).wields):
		return
	draw_sword(not ability is SteelDefinition)

## Takes the sword in hand (a swing, or a guard behind the flat of it).
func draw_sword(swinging: bool) -> void:
	if not _is_steel():
		return
	_swinging = swinging
	_held_left = HOLD_SECONDS
	_state = State.DRAWN
	if rig != null:
		rig.set_sword_stance(true)
	if _sword != null and is_instance_valid(_sword) and not is_drawn():
		_draw_from = _sword.global_transform
		_draw_left = DRAW_GLIDE
		_sword.reparent(self, false)
		_follow_hands()

func _start_sheath() -> void:
	_state = State.SHEATHING
	_sheath_time = 0.0
	if rig == null or not rig.play_action(SHEATH_CLIP, SHEATH_SPEED, false):
		_put_on_back()   # no clip: just put it away
		_state = State.SHEATHED
		if rig != null:
			rig.set_sword_stance(false)

func _put_on_back() -> void:
	_sword.reparent(_back, false)
	_sword.transform = back_transform

## Drawn: placed from the hand bones on every pose update (a child of this node, not of a bone
## attachment, so nothing overwrites it afterwards).
var _length: float = 1.0
var _grow_to: float = 1.0
var _grow_left: float = 0.0

## The blade is `by` times as long for `seconds` (Long Blade).
func grow(by: float, seconds: float) -> void:
	_grow_to = by
	_grow_left = seconds

func _follow_hands() -> void:
	if not is_drawn() or _skeleton == null or not is_instance_valid(_skeleton):
		return
	var target := sword_in_hands()
	if _state == State.SHEATHING:
		var toward_back := clampf((_sheath_time - (SHEATH_RELEASE - SHEATH_GLIDE)) / SHEATH_GLIDE, 0.0, 1.0)
		target = target.interpolate_with(_back.global_transform * back_transform, toward_back)
	elif _draw_left > 0.0:
		target = _draw_from.interpolate_with(target, 1.0 - _draw_left / DRAW_GLIDE)
	_grow_left -= get_process_delta_time()
	_length = move_toward(_length, _grow_to if _grow_left > 0.0 else 1.0, get_process_delta_time() * 14.0)
	_sword.global_transform = target.scaled_local(Vector3(lerpf(1.0, _length, 0.35), _length, lerpf(1.0, _length, 0.35)))
	if _trail_due > 0.0:
		_update_trail(_trail_due)
		_trail_due = 0.0

## Where the sword sits for the current pose of his right hand.
func sword_in_hands() -> Transform3D:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone_r) * hand_transform

## Samples the blade each frame and rebuilds the trail ribbon (thin, faded tail; bright at the blade).
func _update_trail(delta: float) -> void:
	if _trail_mesh == null:
		_trail_mesh = ImmediateMesh.new()
		var instance := MeshInstance3D.new()
		instance.name = "BladeTrail"
		instance.top_level = true
		instance.mesh = _trail_mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.material_override = load("res://resources/vfx/materials/steel_brush.tres") as Material
		instance.layers = VfxPlayer.RENDER_LAYER
		instance.set_instance_shader_parameter(&"dressing", 0.7)   # fuller than a limb's: it's where the blade cuts
		add_child(instance)
		instance.global_transform = Transform3D.IDENTITY
	var blade := _sword.global_transform
	var tip := blade * Vector3(0.0, TRAIL_TIP, 0.0)
	var speed := tip.distance_to(_trail_tip) / maxf(delta, 0.001)
	_trail_tip = tip
	_trail_clock += delta
	if _swinging and is_drawn() and _state == State.DRAWN and _draw_left <= 0.0:
		_trail.append([blade * Vector3(0.0, TRAIL_BASE, 0.0), tip, clampf(inverse_lerp(TRAIL_SPEED.x, TRAIL_SPEED.y, speed), 0.0, 1.0), _trail_clock])
	while not _trail.is_empty() and _trail_clock - float(_trail[0][3]) > TRAIL_SECONDS:
		_trail.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Curved through the samples, so a fast swing is an arc and not a fan of straight pieces.
	var last := _trail.size() - 1
	var steps := last * TRAIL_SMOOTH
	var rows: Array[Array] = []
	for step in range(steps + 1):
		var at := mini(step / TRAIL_SMOOTH, last - 1)
		var part := float(step) / TRAIL_SMOOTH - at
		var a: Array = _trail[at]
		var b: Array = _trail[at + 1]
		var before: Array = _trail[maxi(at - 1, 0)]
		var after: Array = _trail[mini(at + 2, last)]
		var age := (_trail_clock - lerpf(a[3], b[3], part)) / TRAIL_SECONDS
		rows.append([(a[0] as Vector3).cubic_interpolate(b[0], before[0], after[0], part), (a[1] as Vector3).cubic_interpolate(b[1], before[1], after[1], part),
			lerpf(a[2], b[2], part) * (1.0 - age * age)])
	for step in range(steps):
		for corner: Array in [[step, 0], [step, 1], [step + 1, 1], [step, 0], [step + 1, 1], [step + 1, 0]]:
			var row: Array = rows[corner[0]]
			_trail_mesh.surface_set_color(Color(1.0, 1.0, 1.0, clampf(row[2], 0.0, 1.0)))
			_trail_mesh.surface_set_uv(Vector2(float(corner[0]) / float(steps), 0.12 + 0.88 * float(corner[1])))
			_trail_mesh.surface_add_vertex(row[corner[1]])
	_trail_mesh.surface_end()

## The sword rides the bones of whichever model is showing (models swap on element change).
func _ensure_attachments() -> void:
	if _skeleton != null and is_instance_valid(_skeleton) and is_instance_valid(_sword):
		return
	_skeleton = null
	# The visible model's skeleton, not the hidden animation source: their hands sit ~7 cm apart.
	var skeleton := rig.get_model_skeleton()
	if skeleton == null or skeleton.find_bone("hand_r") < 0 or skeleton.find_bone("spine_03") < 0:
		return
	_skeleton = skeleton
	_bone_r = skeleton.find_bone("hand_r")
	_back = _attach(&"spine_03")
	skeleton.skeleton_updated.connect(_follow_hands)
	_grip_ik = GreatswordGripIK.new()
	_grip_ik.name = "GreatswordGripIK"
	_grip_ik.sword = self
	_grip_ik.influence = 0.0
	skeleton.add_child(_grip_ik)
	_sword = SteelShard.make_prop("Greatsword")
	if _sword == null:
		return
	_sword.name = "Greatsword"
	_state = State.SHEATHED
	_back.add_child(_sword)
	_sword.transform = back_transform

## GRIP_* as a transform: blade (+Y) along the hilt line, edge (+X) facing where the fingers point.
static func _grip() -> Transform3D:
	var blade := GRIP_AXIS.normalized()
	var edge := (Vector3.UP - blade * blade.dot(Vector3.UP)).normalized()
	return Transform3D(Basis(edge, blade, edge.cross(blade)), GRIP_FIST - blade * GRIP_ALONG)

static func _back_slung(blade: Vector3, grip: Vector3) -> Transform3D:
	var along := blade.normalized()
	var width := along.cross(Vector3.BACK).normalized()
	return Transform3D(Basis(width, along, width.cross(along)), grip)

func _attach(bone: StringName) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = "Greatsword_" + bone
	attachment.bone_name = bone
	_skeleton.add_child(attachment)
	return attachment
