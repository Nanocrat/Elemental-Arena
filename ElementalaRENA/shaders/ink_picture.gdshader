shader_type canvas_item;
// A map painted onto the paper (InkPicture): laid down in broad overlapping strokes from left to
// right, with torn ends, the photo turned into washes of colour with ink in its dark edges.

#include "ink_common.gdshaderinc"

uniform sampler2D picture : filter_linear_mipmap, repeat_disable;
uniform sampler2D before : filter_linear_mipmap, repeat_disable;
uniform vec2 size_px = vec2(560.0, 315.0);
uniform float painted = 1.0;
// How much of `before` is still under the new picture.
uniform float under = 0.0;
// 1: runs off every edge of the control. 0: torn edges inside it.
uniform float full = 0.0;
uniform vec4 ink : source_color = vec4(0.08, 0.09, 0.10, 1.0);
uniform vec4 paper : source_color = vec4(0.985, 0.98, 0.966, 1.0);
const float ROWS = 7.0;

vec3 washes(sampler2D from, vec2 uv, vec2 p) {
	// Dabs of the brush: every cell takes its colour from one bent place.
	vec2 bend = (vec2(noise(p / 13.0), noise(p / 13.0 + 40.0)) - 0.5) * 15.0 + (vec2(noise(p / 4.0 + 9.0), noise(p / 4.0 + 70.0)) - 0.5) * 5.0;
	vec2 at = uv + bend / size_px;
	vec2 step_uv = 2.6 / size_px;
	vec3 c = texture(from, at).rgb;
	vec3 blur = (texture(from, at + vec2(step_uv.x, 0.0)).rgb + texture(from, at - vec2(step_uv.x, 0.0)).rgb
		+ texture(from, at + vec2(0.0, step_uv.y)).rgb + texture(from, at - vec2(0.0, step_uv.y)).rgb) * 0.25;
	float across = dot(texture(from, uv + vec2(step_uv.x, 0.0)).rgb - texture(from, uv - vec2(step_uv.x, 0.0)).rgb, vec3(0.33));
	float down = dot(texture(from, uv + vec2(0.0, step_uv.y)).rgb - texture(from, uv - vec2(0.0, step_uv.y)).rgb, vec3(0.33));
	vec3 mixed = mix(c, blur, 0.6);
	float light = dot(mixed, vec3(0.3, 0.55, 0.15));
	mixed = mix(vec3(light), mixed, 0.92);
	mixed = mix(mixed, paper.rgb, 0.10 + 0.22 * smoothstep(0.55, 1.0, light));
	float lines = smoothstep(0.07, 0.24, length(vec2(across, down))) * (0.35 + 0.65 * noise(p / 6.0));
	mixed = mix(mixed, ink.rgb, lines * 0.62);
	return mixed * (0.95 + 0.10 * noise(vec2(p.x / 40.0, p.y / 3.0)));
}

void fragment() {
	vec2 p = UV * size_px;
	float lane = size_px.y / ROWS;
	float laid = 0.0;
	for (float row = 0.0; row < ROWS; row += 1.0) {
		float middle = (row + 0.5) * lane + (noise(vec2(p.x / 160.0, row * 3.0)) - 0.5) * lane * 0.5;
		float half_width = lane * 0.72 + (noise(vec2(p.x / 9.0, row + 20.0)) - 0.5) * 7.0;
		float start = mix((0.01 + 0.055 * hash(vec2(row, 3.0))) * size_px.x, -60.0, full);
		float stop = mix((0.93 + 0.06 * hash(vec2(row, 4.0))) * size_px.x, size_px.x + 60.0, full);
		float hairs = (noise(vec2(p.y / 2.6, row + 8.0)) - 0.5) * 44.0;
		float reach = mix(start - 30.0, stop, clamp(painted * 1.9 - row * 0.9 / ROWS, 0.0, 1.0));
		float inside = min(half_width - abs(p.y - middle), min(p.x - start + hairs * 0.5, reach - p.x + hairs));
		float streaks = noise(vec2(p.x / 120.0, p.y / 2.3 + 60.0));
		float dry = 0.30 * smoothstep(reach - 90.0, reach, p.x) + 0.18 * smoothstep(start + 40.0, start, p.x);
		laid = max(laid, cover(inside) * smoothstep(dry - 0.05, dry + 0.05, streaks + 0.02));
	}
	vec3 rgb = washes(picture, UV, p);
	float alpha = laid;
	if (under > 0.0) {
		vec3 old = washes(before, UV, p);
		rgb = mix(old, rgb, laid);
		// The old picture keeps the shape a finished one has.
		float torn = min(min(p.x - 0.04 * size_px.x, 0.955 * size_px.x - p.x), min(p.y - 6.0, size_px.y - 6.0 - p.y)) + (noise(p / vec2(9.0, 3.0)) - 0.5) * 22.0;
		alpha = max(laid, max(cover(torn), full) * under);
	}
	COLOR = vec4(rgb, alpha * COLOR.a);
}
