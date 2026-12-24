// Koi: the valley's carp in white, vermilion, black and gold patches of their own (custom data: x = which fish,
// y = stroke phase, z = effort). The body swings more toward the tail, as in fish.gdshader.
shader_type spatial;
render_mode cull_disabled;
#include "dojo_v3_light.gdshaderinc"

varying vec3 body;
varying float kind;

void vertex() {
	float back = clamp((VERTEX.z + 0.26) / 0.58, 0.0, 1.0);
	VERTEX.x += sin(INSTANCE_CUSTOM.y - VERTEX.z * 8.0) * (0.012 + 0.10 * back * back) * (0.55 + INSTANCE_CUSTOM.z);
	body = VERTEX;
	kind = INSTANCE_CUSTOM.x;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(valley_noise, vec2(body.z * 0.55 + kind * 7.0, body.x * 0.8 + kind * 3.0)).g;
	float m = texture(valley_noise, vec2(body.z * 0.8 + kind * 11.0, body.x * 1.1 + 0.4)).g;
	vec3 base = kind < 0.62 ? vec3(0.95, 0.92, 0.84) : kind < 0.82 ? vec3(0.92, 0.56, 0.12) : vec3(0.86, 0.24, 0.07);
	vec3 patch_colour = kind < 0.62 ? vec3(0.88, 0.20, 0.05) : vec3(0.98, 0.84, 0.55);
	vec3 colour = mix(base, patch_colour, smoothstep(0.47, 0.50, n) * step(-0.02, body.y));
	colour = mix(colour, vec3(0.06, 0.06, 0.08), smoothstep(0.62, 0.64, m) * step(0.3, kind));
	ALBEDO = colour;
	gloss = 0.0;
	sharpness = 40.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
