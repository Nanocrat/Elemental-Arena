// The crown of water a breach throws up: tongues shoot out, hang, tear from their tips and fall. `age` 0-1.
// Vertex colour r = how far up its tongue, g = its own random, b = 0 outer ring / 1 inner.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform float age : hint_range(0.0, 1.0) = 1.0;
uniform vec3 body : source_color = vec3(0.20, 0.44, 0.54);
uniform vec3 foam : source_color = vec3(0.80, 0.88, 0.93);

varying vec3 tongue;

void vertex() {
	tongue = COLOR.rgb;
	float t = clamp(age * mix(1.0, 1.25, COLOR.g), 0.0, 1.0);
	float rise = smoothstep(0.0, 0.30, t) * (1.0 - t * t * 1.05);
	VERTEX.y = VERTEX.y * max(rise, 0.0) - 0.25 * t * t;
	VERTEX.xz *= mix(0.72, 1.22, 1.0 - (1.0 - t) * (1.0 - t)) + 0.18 * t * COLOR.r;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(valley_noise, vec2(tongue.g * 7.0 + world_position.x * 0.22 + world_position.z * 0.17, world_position.y * 0.16 - age * 0.35)).b;
	float torn = tongue.r * 0.55 + (n - 0.5) * 1.3 + smoothstep(0.25, 1.0, age) * 1.15;
	if (torn > 0.98) {
		discard;
	}
	float white = smoothstep(0.42, 0.50, torn) + smoothstep(0.55, 0.60, n) * 0.6;
	ALBEDO = mix(body, foam, clamp(white, 0.0, 1.0));
	ROUGHNESS = 1.0;
}
