class_name ElementalHazard
extends Node3D
## Lingering ground effect (e.g. a burning patch) that damages enemies standing in it.

var _source: Node3D
var _radius: float = 1.0
var _tick_damage: float = 4.0
var _tick_interval: float = 0.3
var _duration: float = 2.0
var _color: Color = Color.ORANGE
var _age: float = 0.0
var _tick_left: float = 0.0
## Fire hazards draw a burning scorch (fire/scorch_patch, sized to the patch) instead of particles.
var _flames: VfxPlayer
## Fire hazards set grass alight (spreading grass fire).
var ignites_grass: bool = false
## The fire recipe this patch burns with (sized to its diameter); empty is the plain scorch.
var vfx_recipe: StringName = &""

func configure(source: Node3D, radius: float, tick_damage: float, tick_interval: float, duration: float, color: Color) -> void:
	_source = source
	_radius = radius
	_tick_damage = tick_damage
	_tick_interval = maxf(tick_interval, 0.05)
	_duration = duration
	_color = color

func _ready() -> void:
	add_to_group(&"hazards")
	if ignites_grass:
		var recipe := String(vfx_recipe) if vfx_recipe != &"" else "fire/scorch_patch"
		_flames = VfxSpawner.play(VfxSpawner.load_recipe(recipe), Transform3D.IDENTITY, _radius * 2.0, self)
		GrassFire.ignite_at(get_tree(), global_position, _source if is_instance_valid(_source) else null)
		Sound.play(&"fire_burst", global_position, -16.0, 0.2)
		return
	# Mist, dust or sparks hanging over exactly the ground that hurts.
	var family := Vfx.element_for(_color)
	_flames = VfxSpawner.play(VfxSpawner.load_recipe("%s/warn" % family), Transform3D.IDENTITY, _radius, self)
	VfxSpawner.play(VfxSpawner.load_recipe("%s/trail" % family), Transform3D(Basis(), Vector3.UP * 0.15), _radius, self)
	Sound.play(&"fire_burst", global_position, -16.0, 0.2)

func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= _duration or not is_instance_valid(_source):
		if is_instance_valid(_flames):
			_flames.stop(0.4)
		set_physics_process(false)
		get_tree().create_timer(0.6, false).timeout.connect(queue_free)
		return
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = _tick_interval
	var source := _source if is_instance_valid(_source) else null
	for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 0.6, _radius, source):
		DamageService.apply_hit(target, _tick_damage, source, Vector3.ZERO, 0.0, 0.0, 0.0, _color, 0.0)
