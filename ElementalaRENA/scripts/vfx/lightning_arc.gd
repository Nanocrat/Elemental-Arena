class_name LightningArc
extends Node3D
## A zap of lightning between two points: the PhotoCraft-drawn bolt strip (FlipbookFx "zap_arc",
## re-struck every frame and thinning out) stretched from `from` to `to` for `life` seconds.

## Spawns a zap in the current scene and returns it (it frees itself). `thickness` is the old tube
## radius; the drawn strip is sized from it. `_color` is kept for callers: drawn zaps use Lightning's tints.
static func strike(from: Vector3, to: Vector3, _color: Color = Color(0.7, 0.62, 1.0), life: float = 0.18, thickness: float = 0.05) -> Node3D:
	if from.distance_to(to) < 0.05:
		return null
	return FlipbookFx.play(&"zap_arc", (from + to) * 0.5, clampf(thickness * 30.0, 0.35, 4.0), null, to - from, maxf(life, 0.06))
