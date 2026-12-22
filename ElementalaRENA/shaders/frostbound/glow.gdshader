// Lamps and lit windows: the only warm light in the harbour. Vertex colour r = strength, g = phase.
shader_type spatial;
render_mode unshaded;

uniform vec3 warm : source_color = vec3(1.0, 0.714, 0.361);

varying vec2 lamp;

void vertex() {
	lamp = COLOR.rg;
}

void fragment() {
	float flicker = 0.94 + 0.06 * sin(TIME * 7.0 + lamp.y * 40.0) * sin(TIME * 2.3 + lamp.y * 17.0);
	ALBEDO = warm * mix(0.75, 1.45, lamp.x) * flicker;
}
