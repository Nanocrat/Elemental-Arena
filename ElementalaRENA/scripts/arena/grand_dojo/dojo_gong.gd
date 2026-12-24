class_name DojoGong
extends Node3D
## The altar gong of the Grand Dojo (INTERACT_Gong_01 marker). Strike it with any attack and it rings
## out a shockwave: every other fighter within RADIUS takes a little damage and is thrown back from the
## altar. Then it rests for COOLDOWN seconds. The gong owns a HealthComponent so attacks find it like
## any target (group "structures": no ultimate charge, no status effects); it never breaks.
## Online the host hears the strike and rings it for everyone; the shockwave's hits resolve on the
## host like any other hit.

const RADIUS: float = 9.0
const DAMAGE: float = 6.0
const KNOCKBACK: float = 11.0
const KNOCKUP: float = 5.0
const STUN: float = 0.45
const COOLDOWN: float = 10.0
## Frame size (x width, y height, z depth): an invisible collider until the prop replaces the greybox.
const SIZE: Vector3 = Vector3(3.4, 3.7, 0.5)

var _ready_at_msec: int = 0
var _health: HealthComponent

func _ready() -> void:
	add_to_group(&"structures")
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = SIZE
	shape.shape = box
	shape.position = Vector3(0.0, SIZE.y * 0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	_health = HealthComponent.new()
	_health.name = "HealthComponent"
	_health.maximum_health = 1000.0
	add_child(_health)
	_health.damaged.connect(_on_struck)

## True when the gong can ring again.
func is_ready_to_ring() -> bool:
	return GameClock.now_msec() >= _ready_at_msec

func _on_struck(_amount: float, source: Node) -> void:
	_health.reset_to_full.call_deferred()
	if not is_ready_to_ring():
		return
	var striker := DamageService.find_movement(source)
	_ring.rpc(striker.get_path() if striker != null else NodePath())

@rpc("authority", "call_local", "reliable")
func _ring(striker_path: NodePath) -> void:
	_ready_at_msec = GameClock.now_msec() + int(COOLDOWN * 1000.0)
	var centre := global_position + Vector3.UP * 1.9
	Vfx.ring(global_position + Vector3.UP * 0.2, RADIUS, Color(1.0, 0.85, 0.45), 0.5, 0.4)
	Vfx.burst(centre, Color(1.0, 0.82, 0.4), 28, 9.0, 0.1, 0.5, 0.0, Vector3.FORWARD, 180.0, true)
	Sound.play(&"nova", centre, 2.0, 0.0)
	if HealthComponent.is_damage_blocked():
		return  # online clients: the host resolves the shockwave's hits
	var striker := get_node_or_null(striker_path) if not striker_path.is_empty() else null
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter == striker:
			continue
		var away := fighter.global_position - global_position
		away.y = 0.0
		if away.length() > RADIUS:
			continue
		DamageService.apply_hit(fighter, DAMAGE, self, away, KNOCKBACK, KNOCKUP, STUN, Color(1.0, 0.85, 0.45), 1.2)
