// Light held in carved lines: the giants' eyes and signs, and the seams round the moving blocks.
// `power` per piece: 0 = a dark joint, 1 = a steady glow, higher = blazing before the floor moves.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec3 dark : source_color = vec3(0.27, 0.27, 0.26);
instance uniform vec3 colour : source_color = vec3(0.24, 0.95, 0.62);
instance uniform float power = 0.0;

void fragment() {
	ALBEDO = mix(dark, colour, min(power, 1.0)) * max(1.0, power);
}
