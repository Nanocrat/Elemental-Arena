// Butterflies over the flowers, moved entirely here: each wanders round its flower (the instance), claps its
// wings (they fold about x = 0) and flits up from fighters. Custom data: x = seed, y = which colour.
shader_type spatial;
render_mode cull_disabled, specular_disabled, skip_vertex_transform;
#include "valley_light.gdshaderinc"
#include "burn.gdshaderinc"

uniform vec4 pushers[8];     // fighters: xyz and reach

varying vec3 tint;

vec3 path(float t, float s) {
	return vec3(sin(t * 0.7 + s * 6.0) * 1.2 + sin(t * 1.9 + s * 20.0) * 0.4,
			0.75 + 0.32 * sin(t * 1.1 + s * 9.0) + 0.1 * sin(t * 4.7 + s * 31.0),
			cos(t * 0.6 + s * 13.0) * 1.2 + cos(t * 2.3 + s * 5.0) * 0.35);
}

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float kind = INSTANCE_CUSTOM.y;
	float t = TIME * (0.8 + seed * 0.4) + seed * 60.0;
	vec3 home = MODEL_MATRIX[3].xyz;
	vec3 here = home + path(t, seed);
	vec3 way = path(t + 0.08, seed) - path(t, seed);
	for (int i = 0; i < 8; i++) {
		vec3 off = here - pushers[i].xyz;
		float near = pushers[i].w > 0.0 ? 1.0 - smoothstep(0.6, 3.0, length(off.xz)) : 0.0;
		here += vec3(off.x, 0.0, off.z) / max(length(off.xz), 0.2) * near * 1.2 + vec3(0.0, near * 1.5, 0.0);
	}
	// Bursts of quick wing beats between short glides.
	float beat = smoothstep(-0.5, 0.1, sin(t * 2.1 + seed * 17.0));
	float fold = mix(0.35, 0.55 + 0.85 * sin(TIME * 27.0 + seed * 40.0), beat);
	vec3 v = vec3(sign(VERTEX.x) * abs(VERTEX.x) * cos(fold), VERTEX.y + abs(VERTEX.x) * sin(fold), VERTEX.z);
	vec3 ahead = normalize(vec3(way.x, way.y * 0.5, way.z) + 0.0001);
	vec3 right = normalize(cross(ahead, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(right, ahead);
	v *= length(MODEL_MATRIX[0].xyz) * (1.0 - burnt(home.xz).x);
	world_position = here + right * v.x + up * v.y - ahead * v.z;
	VERTEX = (VIEW_MATRIX * vec4(world_position, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 wing = kind < 0.3 ? vec3(1.0, 0.98, 0.92) : kind < 0.55 ? vec3(1.0, 0.80, 0.22) : kind < 0.8 ? vec3(0.42, 0.66, 1.0) : vec3(1.0, 0.45, 0.16);
	tint = COLOR.rgb * wing;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
