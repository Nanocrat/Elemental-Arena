class_name TechniqueBuff
extends Node
## A short boost from a technique (D90): speed, attack rate, damage dealt. One at a time; it cleans up after itself.

var _body: CharacterMovement
var _left: float = 0.0
var _aura: VfxPlayer

static func give(body: CharacterMovement, beat: Dictionary, _tint: Color) -> void:
	var old := body.get_node_or_null("TechniqueBuff") as TechniqueBuff
	if old != null:
		old._stop()
	var buff := TechniqueBuff.new()
	buff.name = "TechniqueBuff"
	buff._body = body
	buff._left = float(beat.get("secs", 3.0))
	body.add_child(buff)
	buff._set_all(float(beat.get("speed", 1.0)), float(beat.get("rate", 1.0)), float(beat.get("dealt", 1.0)))
	if beat.has("aura"):
		buff._aura = VfxSpawner.play_on(VfxSpawner.load_recipe(String(beat.aura)), body, &"chest", float(beat.get("size", 1.2)))

func _set_all(speed: float, rate: float, dealt: float) -> void:
	_body.buff_speed_multiplier = speed
	var combo := _body.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null:
		combo.speed_scale = rate
	_body.set_meta(&"damage_dealt_bonus", dealt)

func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_stop()

func _stop() -> void:
	if is_queued_for_deletion():
		return
	name = "TechniqueBuffOld"
	_set_all(1.0, 1.0, 1.0)
	if is_instance_valid(_aura):
		_aura.stop(0.2)
	queue_free()
