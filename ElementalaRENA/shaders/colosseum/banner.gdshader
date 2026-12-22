// Worn wool banners: a striped border and a woven peak under a sun, frayed at the hem, stirring in the draught.
// Vertex colour r picks the dye.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://shaders/valley/valley_light.gdshaderinc"

uniform vec3 red : source_color = vec3(0.50, 0.17, 0.12);
uniform vec3 teal : source_color = vec3(0.13, 0.33, 0.32);
uniform vec3 thread : source_color = vec3(0.80, 0.64, 0.38);

varying vec3 block;

void vertex() {
	block = COLOR.rgb;
	float free = 1.0 - UV.y;
	VERTEX += NORMAL * sin(TIME * 1.1 + UV.y * 5.0 + block.r * 30.0) * 0.07 * free;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);
	float weave = texture(valley_noise, UV * vec2(1.3, 2.6) + block.r).g;
	if (p.y < 0.05 + 0.05 * texture(valley_noise, vec2(UV.x * 1.7 + block.r, 0.3)).b) discard;
	float edge = step(0.80, abs(p.x)) * step(abs(p.x), 0.88);
	float bands = step(abs(p.y - 0.20), 0.012) + step(abs(p.y - 0.25), 0.012) + step(abs(p.y - 0.93), 0.015);
	float peak = step(0.40, p.y) * step(p.y, 0.66 - abs(p.x) * 0.42) * (1.0 - step(0.47, p.y) * step(p.y, 0.59 - abs(p.x) * 0.42));
	float sun = step(length(vec2(p.x * 0.52, p.y - 0.77)), 0.065);
	float sewn = clamp(edge + bands * step(abs(p.x), 0.88) + peak * step(abs(p.x), 0.62) + sun, 0.0, 1.0);
	vec3 colour = mix(block.r < 0.5 ? red : teal, thread, sewn * mix(0.45, 0.95, weave));
	ALBEDO = colour * mix(0.72, 1.12, weave) * mix(0.75, 1.0, smoothstep(0.0, 0.5, p.y));
	ROUGHNESS = 1.0;
}
