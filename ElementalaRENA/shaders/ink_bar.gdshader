shader_type canvas_item;
// One sumi-e brush stroke (InkBar): the brush lands at a slant and presses, the line swells and
// thins, then lifts off dry, with paper showing through the streaks ("flying white"). Texture is
// fixed in pixels, so only the lifting end moves when health changes. Under it: the stroke of
// health just lost (`trail`) and a pale stroke of paper for the full length.

#include "ink_common.gdshaderinc"

uniform vec2 size_px = vec2(400.0, 30.0);
// Room around the control for splashes and the paper edge.
uniform float bleed_px = 8.0;
uniform float fill = 1.0;
uniform float trail = 0.0;
// Fire's smouldering wound: burns from the health up to here until it is won back or lost.
uniform float ember = 0.0;
uniform float ember_pulse = 1.0;
uniform float flash = 0.0;
uniform float track = 0.5;
uniform bool mirrored = false;
// 1: a loaded brush that stays wet to the end, so words on the stroke can be read.
uniform float wet = 0.0;
uniform vec4 pigment : source_color = vec4(0.91, 0.22, 0.11, 1.0);
uniform vec4 wash : source_color = vec4(0.68, 0.72, 0.72, 1.0);
uniform vec4 paper : source_color = vec4(0.99, 1.0, 0.99, 1.0);

// The brush's path: a slight bow, never a ruler line.
float path(float x) {
	return size_px.y * (0.5 + 0.05 * sin(x / size_px.x * 3.6 + 0.4 + stroke_seed) + 0.05 * (noise(vec2(x / 70.0, 3.0)) - 0.5));
}

// How far inside the outline of a stroke `len` px long the pixel at `p` is (px, negative outside).
float outline(vec2 p, float len) {
	float h = size_px.y;
	if (len < 1.0) {
		return -100.0;
	}
	float squeeze = min(1.0, len / (h * 1.6));
	float y = p.y - path(p.x);
	// The slanted landing: the top of the stroke starts first.
	float from_start = p.x - (y / h + 0.42) * h * 0.55 * squeeze;
	float to_end = len - p.x - max(y, 0.0) * 0.5 * squeeze;
	float press = exp(-pow((from_start - h * 0.45) / (h * 0.55), 2.0));
	float half_width = h * (0.335 + 0.095 * press + 0.07 * (noise(vec2(p.x / 55.0, 7.0)) - 0.5));
	half_width *= sqrt(clamp(from_start / (h * 0.30 * squeeze), 0.0, 1.0));
	half_width *= mix(mix(0.30, 0.88, wet), 1.0, pow(clamp(to_end / (h * 1.9 * squeeze), 0.0, 1.0), 0.6));
	float side = y < 0.0 ? 11.0 : 23.0;
	// Bristles stay bristle-sized on a broad stroke, or its edge turns into spikes.
	float bristle = min(h, 44.0);
	float rough = (noise(vec2(p.x / 9.0, side)) - 0.5) * bristle * 0.085 + (noise(vec2(p.x / 2.2, side + 5.0)) - 0.5) * bristle * 0.05;
	return min(half_width + rough - abs(y), min(from_start, to_end) + 1.0);
}

// How much ink the brush left at `p`: solid where it was wet, streaks where it ran dry.
float ink_left(vec2 p, float len) {
	float h = size_px.y;
	float hair = h / 17.0;
	float y = p.y - path(p.x);
	float streaks = noise(vec2(p.x / (h * 3.2), y / hair + 40.0)) * 0.68 + noise(vec2(p.x / (h * 0.8), y / (hair * 0.7) + 90.0)) * 0.32;
	float dry = 0.17 + 0.10 * smoothstep(h * 2.0, h * 6.0, p.x);
	dry += 0.36 * smoothstep(len - min(h * 3.4, len * 0.5), len, p.x);
	dry += 0.10 * smoothstep(0.15, 0.40, abs(y) / h) * smoothstep(h, h * 3.0, p.x);
	dry *= 1.0 - 0.80 * wet;
	return smoothstep(dry - 0.07, dry + 0.07, streaks);
}

// Drops thrown off as the brush lands.
float drops(vec2 p) {
	float h = size_px.y;
	float inside = -100.0;
	for (float i = 0.0; i < 3.0; i += 1.0) {
		vec2 at = vec2(h * (0.1 + 2.2 * hash(vec2(i, 51.0))), h * (hash(vec2(i, 52.0)) > 0.5 ? 1.03 : -0.02) + (hash(vec2(i, 53.0)) - 0.5) * h * 0.16);
		inside = max(inside, h * (0.018 + 0.04 * hash(vec2(i, 54.0))) - length((p - at) * vec2(0.8, 1.0)));
	}
	return inside;
}

void fragment() {
	vec2 p = UV * (size_px + 2.0 * bleed_px) - bleed_px;
	if (mirrored) {
		p.x = size_px.x - p.x;
	}
	float health_px = fill * size_px.x;
	float health = outline(p, health_px);
	float lost = trail > fill ? outline(p, trail * size_px.x) : -100.0;
	float splash = health_px > size_px.y * 2.5 ? drops(p) : -100.0;

	vec4 color = vec4(paper.rgb, cover(outline(p, size_px.x)) * track);
	// The paper edge thins out with the ink, or the dry end would read as health.
	float health_end = smoothstep(health_px - min(size_px.y * 2.6, health_px * 0.4), health_px, p.x);
	color = mix(color, vec4(paper.rgb, 1.0), cover(health + 1.3) * mix(0.9, 0.25, health_end));
	color = mix(color, vec4(wash.rgb, 1.0), cover(lost) * ink_left(p, trail * size_px.x));
	if (ember > fill + 0.002) {
		float ember_px = ember * size_px.x;
		float burning = cover(outline(p, ember_px)) * smoothstep(health_px - size_px.y * 0.7, health_px - size_px.y * 0.35, p.x);
		// Live coal: bands of heat crawl toward the health, brightest at the far edge.
		float heat = noise(vec2(p.x / 13.0 + TIME * 2.4 * ember_pulse, p.y / 7.0)) * 0.6 + noise(vec2(p.x / 5.0 + TIME * 3.4 * ember_pulse, p.y / 4.0 + 9.0)) * 0.4;
		vec3 coal = mix(vec3(1.0, 0.42, 0.02), vec3(1.0, 0.9, 0.25), smoothstep(0.3, 0.7, heat + 0.18 * sin(TIME * 6.0) * ember_pulse));
		coal = mix(coal, vec3(1.0, 1.0, 0.8), smoothstep(ember_px - 7.0, ember_px - 2.0, p.x));
		coal = mix(coal, vec3(0.1, 0.05, 0.03), 1.0 - smoothstep(1.0, 3.0, abs(p.x - health_px - 1.0)));
		color = mix(color, vec4(coal, 1.0), burning * max(ink_left(p, ember_px), 0.85));
	}
	// Ink pools where the brush landed and along the wet edge.
	float pool = 0.22 * exp(-p.x / (size_px.y * 1.3)) + 0.16 * exp(-max(health, 0.0) / 1.6) + 0.22 * (noise(vec2(p.x / 38.0, p.y / 9.0)) - 0.5);
	vec3 painted = mix(pigment.rgb * (1.0 - pool), paper.rgb, flash * 0.7);
	color = mix(color, vec4(painted, 1.0), max(cover(health) * ink_left(p, health_px), cover(splash)));
	COLOR = vec4(color.rgb, color.a * COLOR.a * undried(p, p.x / size_px.x));
}
