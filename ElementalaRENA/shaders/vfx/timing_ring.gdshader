shader_type spatial;
// The closing ring of a timed press (TimingRing): a still mark and a brushed ring shrinking onto it.
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

// Radii as a share of the card's half width.
uniform float mark = 0.33;
uniform float ring = 1.0;
// 1 while a press would count.
uniform float now = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

float band(float away, float at, float width) {
	float soft = fwidth(away);
	return 1.0 - smoothstep(width - soft, width + soft, abs(away - at));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float away = length(p);
	float turn = atan(p.y, p.x);
	// The brush presses and lifts on its way round.
	float press = 0.75 + 0.25 * sin(turn + 0.8) + 0.12 * sin(turn * 5.0);
	vec3 ink = vec3(0.08, 0.09, 0.1);
	vec3 paper = vec3(0.99, 1.0, 0.99);
	vec3 hot = vec3(1.0, 0.78, 0.12);
	float under = max(band(away, mark, 0.034), band(away, ring, 0.046 * press + 0.012));
	float still_ring = band(away, mark, 0.016);
	float closing = band(away, ring, 0.03 * press);
	vec3 color = mix(ink, paper, still_ring);
	color = mix(color, mix(vec3(0.91, 0.22, 0.11), hot, now), closing);
	color = mix(color, hot, still_ring * now);
	ALBEDO = color;
	ALPHA = under * 0.95;
}
