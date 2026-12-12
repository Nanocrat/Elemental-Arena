class_name StatusEffects
extends Node
## Per-fighter status effects (burn, freeze). Created on demand as a child of the fighter.
## Online, only the host applies statuses; it tells the other peers through the fighter's NetSync.

var burning: bool = false
var _burn_left: float = 0.0
var _burn_tick_left: float = 0.0
var _burn_damage: float = 0.0
var _burn_interval: float = 0.25
var _burn_source: Node
var _flames: CPUParticles3D
## Drawn PhotoCraft flames layered over the Burn particles.
var _flames_fx: FlipbookFx
## Drawn PhotoCraft drops layered over the Wet particles.
var _drips_fx: FlipbookFx
var frozen_left: float = 0.0
## Water's Wet: freezing hits from Water only freeze a Wet target.
var wet_left: float = 0.0
var _drips: CPUParticles3D
## Lightning's Static: stacks build per hit and fade if not refreshed.
var static_stacks: int = 0
var _static_threshold: int = 5
var _static_left: float = 0.0
var _static_sparks: CPUParticles3D
## Drawn PhotoCraft sparks layered over the Static particles, denser with more stacks.
var _static_fx: FlipbookFx
const STATIC_FADE_SECONDS: float = 4.0
## A full Static discharge also slows the target's basic attacks (combo recovery runs at this rate).
const DISCHARGE_ATTACK_SLOW_SECONDS: float = 3.0
const DISCHARGE_ATTACK_SLOW_RATE: float = 0.6
## Shadow's Dread: stacks build per hit and fade if not refreshed; reaching the threshold
## Night-blinds the target once (re-arms when the stacks are spent or fade).
var dread_stacks: int = 0
var _dread_left: float = 0.0
var _dread_threshold: int = 4
const DREAD_FADE_SECONDS: float = 5.0
var _ice_block: MeshInstance3D
## True while replaying a status the host sent us (bypasses the client-side block).
var _from_network: bool = false

static func for_target(target: Node) -> StatusEffects:
	var existing := target.get_node_or_null("StatusEffects") as StatusEffects
	if existing != null:
		return existing
	var created := StatusEffects.new()
	created.name = "StatusEffects"
	target.add_child(created)
	return created

## Sets the target alight (or refreshes the burn). Ticks deal plain damage, so they never re-apply burn.
func apply_burn(source: Node, seconds: float, tick_damage: float, interval: float) -> void:
	if not _may_apply():
		return
	_broadcast(&"burn", seconds)
	var fresh := not burning
	burning = true
	_burn_left = maxf(_burn_left, seconds)
	_burn_damage = tick_damage
	_burn_interval = maxf(interval, 0.05)
	_burn_source = source
	if fresh:
		_burn_tick_left = _burn_interval
		_set_flames(true)

## Encases the fighter in ice: they can't move or act until it shatters.
func apply_freeze(seconds: float) -> void:
	if seconds <= 0.0 or not _may_apply():
		return
	_broadcast(&"freeze", seconds)
	var body := DamageService.find_movement(get_parent())
	if body == null:
		return
	frozen_left = maxf(frozen_left, seconds)
	body.velocity = Vector3.ZERO
	body.apply_knockback(Vector3.ZERO, seconds)
	var block := MeshInstance3D.new()
	_ice_block = block
	# Drawn frost over the ice block (freed with it) and a burst of ice as it forms.
	FlipbookFx.play(&"frost_crust", Vector3.DOWN * 1.0, 2.2, block)
	FlipbookFx.play(&"ice_burst", body.global_position + Vector3.UP, 2.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 2.1, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.7, 0.92, 1.0, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.05
	material.metallic = 0.3
	material.emission_enabled = true
	material.emission = Color(0.5, 0.85, 1.0)
	material.emission_energy_multiplier = 0.4
	mesh.material = material
	block.mesh = mesh
	body.add_child(block)
	block.position = Vector3.UP * 1.0
	block.rotation.y = randf() * TAU
	block.scale = Vector3(0.2, 0.2, 0.2)
	Sound.play(&"rock_crack", body.global_position + Vector3.UP, 0.0)
	var tween := block.create_tween()
	tween.tween_property(block, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(seconds - 0.12, 0.05))
	tween.tween_callback(func() -> void:
		Vfx.burst(block.global_position, Color(0.75, 0.95, 1.0), 24, 6.0, 0.1, 0.6, -12.0, Vector3.UP, 120.0, true)
		Sound.play(&"rock_crack", block.global_position, -2.0))
	tween.tween_callback(block.queue_free)

## Water's hits soak the target: dripping water for `seconds` (refreshed by each hit).
func apply_wet(seconds: float) -> void:
	if seconds <= 0.0 or not _may_apply():
		return
	_broadcast(&"wet", seconds)
	wet_left = maxf(wet_left, seconds)
	_set_drips(true)

func is_wet() -> bool:
	return wet_left > 0.0

## Freezing dries them off (the water turned to ice).
func dry() -> void:
	if wet_left <= 0.0:
		return
	wet_left = 0.0
	_broadcast(&"dry", 0.0)
	_set_drips(false)

func _set_drips(on: bool) -> void:
	var owner_body := get_parent() as Node3D
	if owner_body == null:
		return
	if _drips == null:
		_drips = CPUParticles3D.new()
		_drips.amount = 18
		_drips.lifetime = 0.6
		_drips.local_coords = false
		_drips.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_drips.emission_box_extents = Vector3(0.3, 0.75, 0.3)
		_drips.direction = Vector3.DOWN
		_drips.spread = 8.0
		_drips.initial_velocity_min = 0.5
		_drips.initial_velocity_max = 1.2
		_drips.gravity = Vector3(0.0, -9.0, 0.0)
		_drips.scale_amount_min = 0.5
		_drips.scale_amount_max = 1.0
		Vfx.style_glow_particles(_drips, Color(0.45, 0.8, 1.0), 0.045)
		owner_body.add_child(_drips)
		_drips.position = Vector3.UP * 1.0
	_drips.emitting = on
	if on and not is_instance_valid(_drips_fx):
		_drips_fx = FlipbookFx.play(&"wet_drips", Vector3.ZERO, 2.0, owner_body)
	elif not on and is_instance_valid(_drips_fx):
		_drips_fx.stop()

## Quicksand and similar: slows the fighter's movement for a moment.
func apply_slow(factor: float, seconds: float) -> void:
	if seconds <= 0.0 or not _may_apply():
		return
	_broadcast(&"slow", seconds)
	var body := DamageService.find_movement(get_parent())
	if body != null:
		body.apply_slow(factor, seconds)

func add_static(source: Node, stacks: int, element: ElementDefinition) -> void:
	if stacks <= 0 or not _may_apply():
		return
	static_stacks += stacks
	_static_left = STATIC_FADE_SECONDS
	if element != null:
		_static_threshold = element.static_threshold
	if element != null and static_stacks >= element.static_threshold:
		static_stacks = 0
		_discharge(source, element)
	else:
		_broadcast(&"static", float(static_stacks))
	_show_static()

func add_dread(stacks: int, element: ElementDefinition) -> void:
	if stacks <= 0 or element == null or not _may_apply():
		return
	var before := dread_stacks
	dread_stacks = mini(dread_stacks + stacks, element.dread_max)
	_dread_left = DREAD_FADE_SECONDS
	_dread_threshold = element.dread_threshold
	_broadcast(&"dread", float(dread_stacks))
	if before < element.dread_threshold and dread_stacks >= element.dread_threshold:
		apply_blind(element.night_blind_seconds, true)
	_show_dread()

## Spends every Dread stack (Dread Mark, Nightfall's Eclipse) and returns how many there were.
## The host's count is the real one; clients only clear their mirror.
func consume_dread() -> int:
	var spent := dread_stacks
	dread_stacks = 0
	_broadcast(&"dread", 0.0)
	_show_dread()
	return spent

func _show_dread() -> void:
	var body := get_parent() as Node3D
	if body != null:
		FighterStatusIndicator.for_fighter(body).set_dread(dread_stacks, _dread_threshold)

## Darkness: the fighter can't see (a darkened screen for players, a lost target for the AI).
## Night-blind (pause_cooldowns) also freezes their cooldowns while it lasts.
func apply_blind(seconds: float, pause_cooldowns: bool = false) -> void:
	if seconds <= 0.0 or not _may_apply():
		return
	_broadcast(&"night_blind" if pause_cooldowns else &"blind", seconds)
	var body := get_parent() as Node3D
	if body == null:
		return
	var was_blind := is_blind(body)
	var until := GameClock.now_msec() + int(seconds * 1000.0)
	body.set_meta(&"blind_until", maxi(int(body.get_meta(&"blind_until", 0)), until))
	if pause_cooldowns:
		body.set_meta(&"cooldowns_paused_until", maxi(int(body.get_meta(&"cooldowns_paused_until", 0)), until))
	if not was_blind:
		ShadowFx.puff(body.global_position + Vector3.UP * 1.7, 18)

static func is_blind(body: Node) -> bool:
	return body != null and GameClock.now_msec() < int(body.get_meta(&"blind_until", 0))

static func cooldowns_paused(body: Node) -> bool:
	return body != null and GameClock.now_msec() < int(body.get_meta(&"cooldowns_paused_until", 0))

## Grasping Dark: held in place (can still act), unlike a stun.
func apply_root(seconds: float) -> void:
	if seconds <= 0.0 or not _may_apply():
		return
	_broadcast(&"root", seconds)
	var body := DamageService.find_movement(get_parent())
	if body != null:
		body.velocity = Vector3(0.0, minf(body.velocity.y, 0.0), 0.0)
		body.apply_slow(0.0, seconds)

## Static overload: a burst of arcs, bonus damage and a short stun.
func _discharge(source: Node, element: ElementDefinition) -> void:
	_broadcast(&"static_discharge", element.static_stun_seconds)
	var body := get_parent() as Node3D
	if body == null:
		return
	DamageService.apply_damage(body, element.static_discharge_damage, source if is_instance_valid(source) else null)
	var movement := DamageService.find_movement(body)
	if movement != null:
		movement.apply_knockback(Vector3.ZERO, element.static_stun_seconds)
	_discharge_effects()

func _discharge_effects() -> void:
	var body := get_parent() as Node3D
	if body == null:
		return
	var center := body.global_position + Vector3.UP * 1.0
	FlipbookFx.play(&"static_discharge", center, 2.4)
	Vfx.flash_light(center, Color(0.7, 0.65, 1.0), 5.0, 6.0, 0.2)
	Sound.play(&"zap", center, 4.0)
	# Runs on every peer (the host's discharge and its broadcast), so the owner's combo sees it.
	body.set_meta(&"attack_slow_until", GameClock.now_msec() + int(DISCHARGE_ATTACK_SLOW_SECONDS * 1000.0))
	FighterStatusIndicator.for_fighter(body).pop_static()
	static_stacks = 0
	_show_static()

## Crackling sparks on the target, denser with more stacks.
func _show_static() -> void:
	var body := get_parent() as Node3D
	if body == null:
		return
	if _static_sparks == null:
		_static_sparks = CPUParticles3D.new()
		_static_sparks.amount = 16
		_static_sparks.lifetime = 0.25
		_static_sparks.local_coords = false
		_static_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_static_sparks.emission_box_extents = Vector3(0.3, 0.8, 0.3)
		_static_sparks.spread = 180.0
		_static_sparks.initial_velocity_min = 1.5
		_static_sparks.initial_velocity_max = 3.0
		_static_sparks.gravity = Vector3.ZERO
		Vfx.style_glow_particles(_static_sparks, Color(0.75, 0.7, 1.0), 0.03)
		body.add_child(_static_sparks)
		_static_sparks.position = Vector3.UP * 0.9
	_static_sparks.emitting = static_stacks > 0
	if static_stacks > 0 and not is_instance_valid(_static_fx):
		_static_fx = FlipbookFx.play(&"overcharge_sparks", Vector3.UP * 0.95, 1.8, body)
	if is_instance_valid(_static_fx):
		if static_stacks <= 0:
			_static_fx.stop()
		else:
			_static_fx.scale = Vector3.ONE * lerpf(0.7, 1.15, float(static_stacks) / maxf(_static_threshold, 1.0))
	_static_sparks.amount = clampi(4 + static_stacks * 5, 4, 32)
	FighterStatusIndicator.for_fighter(body).set_static(static_stacks, _static_threshold)

## The first hit on a frozen fighter breaks the ice (Frostbind's payoff): returns true once.
func try_shatter() -> bool:
	if frozen_left <= 0.0:
		return false
	shatter()
	return true

func shatter() -> void:
	frozen_left = 0.0
	_broadcast(&"shatter", 0.0)
	if _ice_block != null and is_instance_valid(_ice_block):
		var where := _ice_block.global_position
		FlipbookFx.play(&"ice_burst", where, 3.2)
		Vfx.flash_light(where, Color(0.7, 0.9, 1.0), 4.0, 6.0, 0.25)
		Sound.play(&"rock_crack", where, 4.0)
		_ice_block.queue_free()
	_ice_block = null

## Online: replays a status the host applied (visuals and, on the owner, the stun).
func apply_networked(kind: StringName, seconds: float) -> void:
	_from_network = true
	match kind:
		&"burn":
			apply_burn(null, seconds, 0.0, 0.25)
		&"freeze":
			apply_freeze(seconds)
		&"wet":
			apply_wet(seconds)
		&"dry":
			dry()
		&"slow":
			apply_slow(0.35, seconds)
		&"shatter":
			shatter()
		&"static":
			static_stacks = int(seconds)
			_static_left = STATIC_FADE_SECONDS
			_show_static()
		&"static_discharge":
			_discharge_effects()
		&"dread":
			dread_stacks = int(seconds)
			_dread_left = DREAD_FADE_SECONDS
			_show_dread()
		&"blind":
			apply_blind(seconds)
		&"night_blind":
			apply_blind(seconds, true)
		&"root":
			apply_root(seconds)
	_from_network = false

## Clients never start statuses themselves; they wait for the host's word.
func _may_apply() -> bool:
	return _from_network or not HealthComponent.is_damage_blocked()

func _broadcast(kind: StringName, seconds: float) -> void:
	if _from_network or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var sync := get_parent().get_node_or_null("NetSync")
	if sync != null:
		sync.call("broadcast_status", kind, seconds)

func _process(delta: float) -> void:
	frozen_left = maxf(frozen_left - delta, 0.0)
	if wet_left > 0.0:
		wet_left -= delta
		if wet_left <= 0.0:
			_set_drips(false)
	if static_stacks > 0:
		_static_left -= delta
		if _static_left <= 0.0:
			static_stacks = 0
			_show_static()
	if dread_stacks > 0:
		_dread_left -= delta
		if _dread_left <= 0.0:
			dread_stacks = 0
			_show_dread()
	if not burning:
		return
	_burn_left -= delta
	_burn_tick_left -= delta
	var owner_body := get_parent() as Node3D
	if _burn_tick_left <= 0.0 and owner_body != null:
		_burn_tick_left += _burn_interval
		var source := _burn_source if is_instance_valid(_burn_source) else null
		if DamageService.apply_damage(owner_body, _burn_damage, source):
			Vfx.damage_number(owner_body.global_position + Vector3.UP * 1.7, _burn_damage, Color(1.0, 0.55, 0.2))
	var health := HealthComponent.find_on(owner_body)
	if _burn_left <= 0.0 or (health != null and not health.is_alive()):
		burning = false
		_set_flames(false)

func _set_flames(on: bool) -> void:
	var owner_body := get_parent() as Node3D
	if owner_body == null:
		return
	FighterStatusIndicator.for_fighter(owner_body).set_burning(on)
	if _flames == null:
		_flames = CPUParticles3D.new()
		_flames.amount = 26
		_flames.lifetime = 0.45
		_flames.local_coords = false
		_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_flames.emission_box_extents = Vector3(0.25, 0.7, 0.25)
		_flames.direction = Vector3.UP
		_flames.spread = 15.0
		_flames.initial_velocity_min = 1.0
		_flames.initial_velocity_max = 2.2
		_flames.gravity = Vector3(0.0, 2.0, 0.0)
		Vfx.style_glow_particles(_flames, Color(1.0, 0.4, 0.08), 0.07)
		owner_body.add_child(_flames)
		_flames.position = Vector3.UP * 0.9
	_flames.emitting = on
	if on and not is_instance_valid(_flames_fx):
		_flames_fx = FlipbookFx.play(&"flame_patch", Vector3.ZERO, 1.6, owner_body)
	elif not on and is_instance_valid(_flames_fx):
		_flames_fx.stop()
	if on:
		Sound.play(&"fire_burst", owner_body.global_position + Vector3.UP, -14.0, 0.2)
