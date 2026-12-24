// A maple leaf on the wind: each particle tumbles at its own pace and has its own autumn colour.
shader_type spatial;
render_mode cull_disabled;
#include "dojo_v3_light.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear;

varying float hue;
varying float fade;

void vertex() {
	float own = fract(float(INSTANCE_ID) * 0.618034);
	hue = own * own * 0.75;
	float a = TIME * (1.6 + own * 2.4) + own * 40.0;
	float b = TIME * (0.9 + own * 1.3) + own * 17.0;
	mat3 roll = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a), sin(a)), vec3(0.0, -sin(a), cos(a)));
	mat3 spin = mat3(vec3(cos(b), 0.0, -sin(b)), vec3(0.0, 1.0, 0.0), vec3(sin(b), 0.0, cos(b)));
	fade = smoothstep(0.0, 0.05, COLOR.a);
	VERTEX = spin * roll * VERTEX * fade;
	NORMAL = spin * roll * NORMAL;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = texture(leaf_texture, vec2(hue, 0.5)).rgb;
	gloss = 0.0;
	sharpness = 40.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
