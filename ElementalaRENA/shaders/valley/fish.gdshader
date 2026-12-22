// A swimming fish (ValleyFish): the body swings more toward the tail. Custom data: y = stroke phase, z = effort.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "valley_light.gdshaderinc"

varying vec3 tint;

void vertex() {
	float back = clamp((VERTEX.z + 0.26) / 0.58, 0.0, 1.0);
	float swing = sin(INSTANCE_CUSTOM.y - VERTEX.z * 8.0) * (0.012 + 0.10 * back * back) * (0.55 + INSTANCE_CUSTOM.z);
	VERTEX.x += swing;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR.rgb * mix(vec3(1.0), vec3(1.1, 0.92, 0.8), INSTANCE_CUSTOM.x);
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.8;
}
