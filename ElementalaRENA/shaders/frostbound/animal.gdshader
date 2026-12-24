// Seal, fox and guillemot, painted by vertex colour. UV x = 0 nose .. 1 tail, UV y = 1 where it moves most.
// `kind` 0 seal: `effort` hitches it along on its belly. 1 fox: `effort` is the trot. 2 bird: `effort` beats the wings,
// `folded` lays them along its back. `stride` is the phase, advanced by the script so speed changes never jump.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform int kind = 0;
instance uniform float effort = 0.0;
instance uniform float folded = 0.0;
instance uniform float stride = 0.0;

void vertex() {
	float lift = UV.y;
	if (kind == 0) {
		VERTEX.y *= 1.0 + 0.030 * sin(TIME * 1.5 + UV.x * 2.0) * step(0.2, UV.x);
		VERTEX.y += effort * 0.09 * max(sin(stride - UV.x * 4.5), 0.0);
		VERTEX.x += effort * 0.03 * sin(stride - UV.x * 5.0) + (1.0 - effort) * 0.05 * sin(TIME * 0.7) * smoothstep(0.25, 0.0, UV.x);
	} else if (kind == 1) {
		float pair = step(0.0, VERTEX.x * (UV.x - 0.45));
		float swing = sin(stride + pair * PI);
		VERTEX.z += lift * 0.11 * swing * effort;
		VERTEX.y += lift * max(cos(stride + pair * PI), 0.0) * 0.05 * effort + (1.0 - lift) * abs(sin(stride)) * 0.014 * effort;
		VERTEX.x += smoothstep(0.72, 1.0, UV.x) * 0.10 * sin(TIME * 1.7 + stride * 0.5);
	} else {
		float span = lift;
		VERTEX.y += span * span * 0.22 * sin(stride) * effort;
		VERTEX.z += span * 0.05 * cos(stride) * effort;
		VERTEX.z += span * folded * 0.10;
		VERTEX.x = mix(VERTEX.x, sign(VERTEX.x) * (0.045 + 0.012 * span), folded * step(0.001, span));
		VERTEX.y -= span * folded * 0.018;
	}
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
