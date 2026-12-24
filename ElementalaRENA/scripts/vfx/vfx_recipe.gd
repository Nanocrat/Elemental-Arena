class_name VfxRecipe
extends Resource
## An effect as data: a stack of VfxLayers played together by VfxPlayer (see
## Documentation/10 - Plans and Specs/specs/2026-12-22-vfx-revamp-design.md §4 for the layer recipe). Saved under
## resources/vfx/<element>/<name>.tres; `id` is that path without the extension ("fire/fireball").

@export var id: StringName = &""
@export var layers: Array[VfxLayer] = []
## Total life in seconds (0 = the end of the last layer). Looping effects run until stopped.
@export var life: float = 0.0
@export var loop: bool = false

## Seconds until the effect is over (looping effects: one cycle).
func duration() -> float:
	if life > 0.0:
		return life
	var end := 0.0
	for layer in layers:
		var layer_end := layer.start + layer.life
		if layer.kind == VfxLayer.Kind.PARTICLES:
			layer_end = layer.start + maxf(layer.life, layer.particle_lifetime + layer.trail_lifetime)
		end = maxf(end, layer_end)
	return end
