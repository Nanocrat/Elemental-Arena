// Worn wool banners in the colours of the giant they hang beside: a striped border and its sign, faded and
// dusty, frayed and torn towards the hem, stirring in the draught. UV y runs 0 at the pole to 1 at the hem.
// Vertex colour r = element (Fire, Water, Earth, Air in quarters), g = random, b = how torn.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://shaders/valley/valley_light.gdshaderinc"

uniform vec3 thread : source_color = vec3(0.82, 0.67, 0.42);

varying vec3 block;

void vertex() {
	block = COLOR.rgb;
	VERTEX += NORMAL * sin(TIME * 1.1 - UV.y * 5.0 + block.g * 30.0) * 0.07 * UV.y;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return max(d.x, d.y);
}

float sign_of(vec2 p, float element) {
	if (element < 1.0) {                                         // a flame
		float body = max(abs(p.x + 0.12 * p.y) - 0.42 * sqrt(max(0.0, 1.0 - (p.y + 0.45) * (p.y + 0.45) * 1.1)) * smoothstep(-0.95, 0.1, -p.y + 0.35), abs(p.y) - 0.8);
		float heart = length((p - vec2(0.0, 0.42)) * vec2(1.5, 0.85)) - 0.22;
		return max(body, -heart);
	}
	if (element < 2.0) {                                         // three waves
		float d = 1.0;
		for (int i = -1; i <= 1; i++) {
			d = min(d, max(abs(p.y - float(i) * 0.48 - 0.13 * sin(p.x * 7.5)) - 0.11, abs(p.x) - 0.75));
		}
		return d;
	}
	if (element < 3.0) {                                         // a mountain within a mountain
		float outer = max(abs(p.x) - (p.y + 0.75) * 0.58, p.y - 0.65);
		float inner = max(abs(p.x) - (p.y + 0.15) * 0.5, p.y - 0.70);
		float core = max(abs(p.x) - (p.y - 0.2) * 0.5, p.y - 0.65);
		return min(max(outer, -inner), core);
	}
	float d = 1.0;                                               // three winds
	for (int i = -1; i <= 1; i++) {
		float y = p.y - float(i) * 0.46;
		d = min(d, box(vec2(p.x + 0.12 - 0.08 * float(i), y), vec2(0.58, 0.09)));
		d = min(d, max(abs(length(vec2(p.x - 0.42 - 0.08 * float(i), y + 0.14)) - 0.16) - 0.07, -p.x + 0.4));
	}
	return d;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);
	float weave = texture(valley_noise, UV * vec2(1.3, 2.6) + block.g).g;
	float fray = texture(valley_noise, vec2(UV.x * 1.9 + block.g, 0.3)).b;
	float rip = texture(valley_noise, vec2(UV.x * 0.7 + block.g * 3.0, UV.y * 0.16 + block.g)).g;
	if (UV.y > 0.985 - 0.07 * fray || rip > mix(0.80, 0.60, block.b * smoothstep(0.35, 1.0, UV.y))) {
		discard;
	}
	float element = block.r * 4.0;
	vec3 dye = element < 1.0 ? vec3(0.36, 0.045, 0.02) : element < 2.0 ? vec3(0.02, 0.095, 0.20) : element < 3.0 ? vec3(0.055, 0.135, 0.045) : vec3(0.40, 0.33, 0.22);
	vec3 sewn_dye = element < 3.0 ? thread : vec3(0.10, 0.16, 0.24);
	float soft = fwidth(p.x) * 1.5;
	float edge = smoothstep(soft, 0.0, abs(abs(p.x) - 0.84) - 0.035);
	float bands = smoothstep(0.004, 0.0, min(min(abs(p.y - 0.07), abs(p.y - 0.80)), abs(p.y - 0.84)) - 0.010) * step(abs(p.x), 0.88);
	float sewn = smoothstep(soft, -soft, sign_of(vec2(p.x * 1.45, (p.y - 0.42) * 4.4), element));
	vec3 colour = mix(dye, sewn_dye, clamp(edge + bands + sewn, 0.0, 1.0) * mix(0.55, 0.95, weave));
	colour = mix(colour, vec3(0.42, 0.34, 0.25), smoothstep(0.55, 0.75, rip) * 0.35 + 0.10);          // dust
	ALBEDO = colour * mix(0.74, 1.14, weave) * mix(1.0, 0.78, UV.y);
	ROUGHNESS = 1.0;
}
