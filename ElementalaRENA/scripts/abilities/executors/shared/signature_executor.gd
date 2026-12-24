class_name SignatureExecutor
extends AbilityExecutor
## Shared by the signature moves (D89): the user's body, their enemies, clips, and what an AI should do next.

var move: SignatureDefinition
var body: CharacterMovement
var age: float = 0.0

## False when the cast can't start.
func ready_up(aim: AimContext) -> bool:
	move = definition as SignatureDefinition
	body = user as CharacterMovement
	return move != null and body != null and aim != null and body.is_inside_tree()

## What pressing on would do well right now, for the AI: &"recast", &"attack" or nothing.
func follow_up() -> StringName:
	return &""

func enemies(center: Vector3, radius: float) -> Array[Node3D]:
	return SteelMoves.enemies_near(body, center, radius)

func act(clip: StringName, speed: float = 1.0, full: bool = true) -> void:
	var rig := DuelFx.rig_of(body)
	if rig != null and clip != &"":
		rig.play_action(clip, speed, full)

func strike(target: Node3D, amount: float, push: Vector3, feel: float = 1.0) -> bool:
	return DamageService.apply_ability_hit(target, amount * damage_scale, body, push, move, move.hit_color, feel, move.freeze_seconds)

## Ground under `point`, or the point itself.
func ground(point: Vector3) -> Vector3:
	var hit := CombatQuery.ground_below(body, point + Vector3.UP, body, 1.0, 12.0)
	return hit.position if not hit.is_empty() else point

static func flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)

## True when `target` would turn a blow aside or slip it right now (every machine agrees).
static func refuses(target: Node3D) -> bool:
	var duel := Duelist.of(target)
	return duel != null and (duel.is_catching() or duel.is_evading())
