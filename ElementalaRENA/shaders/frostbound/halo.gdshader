// The soft glow round a lamp in frosty air: a card that faces the camera. Every corner of the mesh sits at the lamp;
// UV says which corner it is. Vertex colour r = size / 8 m, g = strength, b = how far its line swings.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;
#include "gale.gdshaderinc"

uniform vec3 warm : source_color = vec3(1.0, 0.56, 0.22);

varying float power;

void vertex() {
	vec3 lamp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lamp += swung(lamp, COLOR.b);
	vec3 seen = (VIEW_MATRIX * vec4(lamp, 1.0)).xyz;
	float far = length(seen);
	vec2 corner = (UV - 0.5) * COLOR.r * 8.0 * mix(1.0, 1.5, smoothstep(15.0, 70.0, far));
	// A little toward the camera, so the wall behind doesn't cut it.
	VERTEX = seen * (1.0 - min(0.6 / far, 0.5)) + vec3(corner, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	power = COLOR.g * smoothstep(1.5, 5.0, far) * (0.94 + 0.06 * sin(TIME * 5.0 + lamp.x * 7.0));
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float glow = pow(max(1.0 - r, 0.0), 2.4);
	ALBEDO = warm;
	ALPHA = glow * power;
}
