// Grass blades: root colour matches the meadow below, tips catch the sun; bends with the gusts and
// is pressed aside by fighters. Lit with the ground's normal so blades and turf read as one surface.
shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
#include "valley_light.gdshaderinc"
#include "burn.gdshaderinc"

uniform vec3 root_colour : source_color = vec3(0.31, 0.47, 0.18);
uniform vec3 tip_colour : source_color = vec3(0.60, 0.73, 0.34);
uniform float blade_height = 0.4;
// xyz = where a fighter stands, w = how wide the grass parts (0 = unused).
uniform vec4 pushers[8];

varying vec3 blade;
varying vec3 up_normal;
varying float ember;

void vertex() {
	vec3 at = VERTEX;
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 fire = burnt(root.xz);
	float bend = UV.y * UV.y;
	vec2 wind = wind_at(root, COLOR.g);
	vec2 push = wind * 0.55 * blade_height * bend;
	float press = 0.0;
	for (int i = 0; i < 8; i++) {
		vec2 away = at.xz - pushers[i].xz;
		float near = (1.0 - smoothstep(0.15, max(pushers[i].w, 0.16), length(away))) * step(0.01, pushers[i].w) * (1.0 - smoothstep(0.4, 1.2, abs(root.y - pushers[i].y)));
		push += normalize(away + 0.001) * near * 0.45 * UV.y;
		press = max(press, near);
	}
	at.xz += push;
	at.y -= dot(push, push) * 0.6 + press * UV.y * blade_height * 0.45;
	at = mix(at, vec3(mix(at.x, root.x, 0.3), root.y + (at.y - root.y) * 0.22, mix(at.z, root.z, 0.3)), fire.x);  // shrivelled
	VERTEX = at;
	// Colour is worked out per blade corner: far cheaper than per pixel, and blades are tiny.
	blade = mix(root_colour, tip_colour, UV.y * (0.75 + 0.35 * clamp(wind.x * 1.2, 0.0, 1.0))) * meadow_tint(root);
	blade = mix(blade, vec3(0.055, 0.048, 0.045), max(fire.x, fire.y * 0.7 * (1.0 - UV.y)));
	ember = fire.y * UV.y * (0.6 + 0.4 * sin(TIME * 9.0 + root.x * 5.0 + root.z * 3.0));
	world_position = at;
	up_normal = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	NORMAL = up_normal;
	ALBEDO = blade;
	EMISSION = vec3(1.0, 0.34, 0.05) * ember * 1.4;
	ROUGHNESS = 1.0;
}
