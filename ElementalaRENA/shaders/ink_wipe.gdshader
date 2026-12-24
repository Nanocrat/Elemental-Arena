shader_type canvas_item;
// Broad strokes of paper laid across the whole screen, left to right and one after another
// (InkWipe), each led by a wet edge of ink. `covered` lays them down, `cleared` takes them off
// the same way.

#include "ink_common.gdshaderinc"

uniform vec2 size_px = vec2(1280.0, 720.0);
uniform float covered = 1.0;
uniform float cleared = 0.0;
uniform vec4 pigment : source_color = vec4(0.08, 0.09, 0.10, 1.0);
uniform vec4 paper : source_color = vec4(0.985, 0.98, 0.966, 1.0);
const float ROWS = 5.0;

// How far the front of stroke `row` has passed the pixel (px).
float passed(vec2 p, float row, float amount) {
	float turn = clamp(amount * 1.7 - row / ROWS * 0.7, 0.0, 1.0);
	float from = -260.0;
	float hairs = noise(vec2(p.y / 3.2, row + 4.0)) * 150.0 + noise(vec2(p.y / 26.0, row + 9.0)) * 90.0;
	return mix(from, size_px.x + 420.0, turn) - p.x - hairs;
}

void fragment() {
	vec2 p = UV * size_px;
	float lane = size_px.y / ROWS;
	float sheet = 0.0;
	float edge = 0.0;
	for (float row = 0.0; row < ROWS; row += 1.0) {
		float wobble = (noise(vec2(p.x / 190.0, row * 5.0)) - 0.5) * lane * 0.35 + (noise(vec2(p.x / 7.0, row + 30.0)) - 0.5) * 7.0;
		float inside = lane * 0.74 - abs(p.y - (row + 0.5) * lane - wobble);
		if (inside < 0.0) {
			continue;
		}
		float on = passed(p, row, covered);
		float gone = cleared > 0.0 ? passed(p, row, cleared) : -1000.0;
		float here = smoothstep(0.0, 6.0, on) * (1.0 - smoothstep(0.0, 6.0, gone));
		float streaks = noise(vec2(p.x / 160.0, p.y / 2.8 + 10.0));
		// Dry hairs behind the front only: further back the paper is solid.
		float dry = mix(0.42, -0.06, smoothstep(0.0, 150.0, on));
		here *= smoothstep(dry - 0.05, dry + 0.05, streaks);
		float wet = max(exp(-max(on, 0.0) / 46.0), cleared > 0.0 ? exp(-max(-gone, 0.0) / 46.0) : 0.0);
		if (here > sheet) {
			sheet = here;
			edge = wet;
		}
	}
	vec3 color = mix(paper.rgb * (1.0 - 0.02 * noise(p / 2.0)), pigment.rgb, smoothstep(0.25, 0.8, edge));
	COLOR = vec4(color, sheet * COLOR.a);
}
