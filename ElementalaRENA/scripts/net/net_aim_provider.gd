class_name NetAimProvider
extends AimProvider
## Aim of a fighter another peer controls: the way its owner's guard points, or straight ahead of
## the streamed body (held shots turn the body to the aim). Pitch isn't sent. The base class would
## fall back to this machine's own camera.

const AIM_HEIGHT: float = 1.3

func get_aim_context(_screen_position: Vector2 = Vector2(-1.0, -1.0)) -> AimContext:
	var body := get_parent() as Node3D
	var sync := body.get_node_or_null("NetSync") as NetworkFighterSync
	return AimContext.new(body.global_position + Vector3.UP * AIM_HEIGHT, sync.get_facing() if sync != null else -body.global_basis.z)
