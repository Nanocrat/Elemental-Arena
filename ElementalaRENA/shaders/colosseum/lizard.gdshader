// A lizard: its body snakes and its feet scurry while `run` is above 0; at rest it breathes and lifts its head.
// UV x = 0 nose .. 1 tail tip, UV y = 1 on the feet.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://shaders/valley/valley_light.gdshaderinc"

instance uniform float run = 0.0;
instance uniform float phase = 0.0;

void vertex() {
	float t = TIME * 26.0 + phase * 40.0;
	float along = UV.x;
	VERTEX.x += sin(along * 8.0 - t) * mix(0.018, 0.075, along) * run;
	VERTEX.x += sin(TIME * 0.7 + phase * 9.0) * 0.09 * along * along * (1.0 - run);
	float leg = sign(VERTEX.x) * sign(along - 0.3);
	VERTEX.z += sin(t + leg * 1.57) * 0.05 * UV.y * run;
	VERTEX.y += max(0.0, cos(t + leg * 1.57)) * 0.03 * UV.y * run;
	float nod = smoothstep(0.75, 1.0, sin(TIME * 1.1 + phase * 30.0)) * (1.0 - run);
	VERTEX.y += (1.0 - smoothstep(0.05, 0.28, along)) * (0.022 + 0.03 * nod * abs(sin(TIME * 9.0)));
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
