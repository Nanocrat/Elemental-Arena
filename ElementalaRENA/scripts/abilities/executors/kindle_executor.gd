class_name KindleExecutor
extends AbilityExecutor
## Kindle (Fire C): a glow that builds for warmup_seconds (he can still move and fight), then the
## buff: no heat from anything he casts or lands (AbilityController.heat_free) and harder hits
## (the "damage_dealt_bonus" meta DamageService.resolve_hit reads on the attacker's machine).

var _kindle: KindleDefinition
var _warmup_left: float = 0.0
var _buff_left: float = 0.0
var _buffing: bool = false
## The gather glow at both hands (fire/kindle) during the warm-up, then the forearm flames
## (fire/kindle_buff) for the buff.
var _glow: Array[VfxPlayer] = []
## Heat climbing the body while he breathes in (fire/kindle_gather).
var _gather: VfxPlayer

func activate(_aim: AimContext) -> bool:
	_kindle = definition as KindleDefinition
	if _kindle == null or user == null:
		return false
	_warmup_left = _kindle.warmup_seconds
	_play_on_hands("fire/kindle")
	_gather = VfxSpawner.play(VfxSpawner.load_recipe("fire/kindle_gather"), Transform3D.IDENTITY, 1.0, user)
	Sound.play(&"fire_kindle", user.global_position, -5.0)
	return true

func _apply(on: bool) -> void:
	_buffing = on
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities != null:
		abilities.heat_free = on
	if on:
		user.set_meta(&"damage_dealt_bonus", _kindle.damage_bonus)
	elif user.has_meta(&"damage_dealt_bonus"):
		user.remove_meta(&"damage_dealt_bonus")

func is_buffing() -> bool:
	return _buffing

func _physics_process(delta: float) -> void:
	if _kindle == null or not is_instance_valid(user):
		return
	if _warmup_left > 0.0:
		_warmup_left -= delta
		var built := 1.0 - clampf(_warmup_left / maxf(_kindle.warmup_seconds, 0.01), 0.0, 1.0)
		for player in _glow:
			if is_instance_valid(player):
				player.set_intensity(lerpf(0.4, 1.4, built))
		if _warmup_left <= 0.0:
			_apply(true)
			_buff_left = _kindle.buff_seconds
			_play_on_hands("fire/kindle_buff")
			VfxSpawner.play_at("fire/kindle_burst", user.global_position, 1.0)
			Sound.play(&"fire_kindle_burst", user.global_position, -2.0)
		return
	_buff_left -= delta
	if _buff_left <= 0.0:
		_end()

## Swaps whatever burns on the hands for `recipe_id` on hand_l and hand_r.
func _play_on_hands(recipe_id: String) -> void:
	_stop_glow()
	for socket: StringName in [&"hand_l", &"hand_r"]:
		var player := VfxSpawner.play_on(VfxSpawner.load_recipe(recipe_id), user, socket)
		if player != null:
			_glow.append(player)

func _stop_glow() -> void:
	for player in _glow:
		if is_instance_valid(player):
			player.stop(0.15)
	_glow.clear()
	if is_instance_valid(_gather):
		_gather.stop(0.12)
	_gather = null

func _end() -> void:
	_apply(false)
	_stop_glow()
	_kindle = null
	finish()

func cancel() -> void:
	if _kindle != null:
		_end()
	else:
		super.cancel()
