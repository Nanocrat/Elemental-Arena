// Lamps and lit windows: the only warm light in the harbour. Vertex colour r = strength, g = phase, b = 1 for a
// window (UV 0-1 across it) or, on a line of lanterns (`swings`), how far it swings.
shader_type spatial;
render_mode unshaded;
#include "gale.gdshaderinc"

uniform vec3 warm : source_color = vec3(1.0, 0.70, 0.33);
uniform vec3 ember : source_color = vec3(0.93, 0.36, 0.10);
uniform bool swings = false;

varying vec3 lamp;

void vertex() {
	lamp = COLOR.rgb;
	if (swings) {
		VERTEX += swung((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, COLOR.b);
		lamp.b = 0.0;
	}
}

void fragment() {
	float flicker = 0.94 + 0.06 * sin(TIME * 7.0 + lamp.y * 40.0) * sin(TIME * 2.3 + lamp.y * 17.0);
	vec3 colour = warm * mix(0.95, 1.7, lamp.x);
	// Behind the panes: a lamp somewhere in the room, dimmer corners, frost creeping in from the frame.
	vec2 pane = UV - vec2(0.34 + 0.32 * fract(lamp.y * 7.0), 0.5);
	float far = clamp(length(pane * vec2(1.0, 1.15)) * 1.5, 0.0, 1.0);
	vec3 room = mix(warm * 1.55, ember * 0.85, smoothstep(0.05, 0.95, far));
	vec2 frame = abs(UV - 0.5) * 2.0;
	room = mix(room, vec3(0.62, 0.60, 0.62), smoothstep(0.80, 1.05, max(frame.x, frame.y)) * 0.55);
	ALBEDO = mix(colour, room * mix(0.75, 1.15, lamp.x), step(0.5, lamp.b)) * flicker;
}
