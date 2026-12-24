shader_type canvas_item;
// The handscroll behind every menu (InkLandscape): paper, a sun in the fighter's pigment, ranges
// of mountains in thinner and thinner ink the further off they are, mist between them, and a dark
// hill in front. `scroll` moves along the scroll, near things faster than far ones.

#include "ink_common.gdshaderinc"

uniform vec2 size_px = vec2(1280.0, 720.0);
uniform float scroll = 0.0;
// The view leans a little with the mouse (px at the nearest layer).
uniform vec2 sway = vec2(0.0);
// 0: the full picture. 1: pale enough to read over.
uniform float calm = 0.0;
// From 0 to 1 the picture is painted, from far to near.
uniform float painted = 1.0;
uniform vec2 sun = vec2(812.0, 268.0);
uniform float sun_radius = 132.0;
uniform vec4 pigment : source_color = vec4(0.91, 0.22, 0.11, 1.0);
uniform vec4 ink : source_color = vec4(0.08, 0.09, 0.10, 1.0);
uniform vec4 ground : source_color = vec4(0.985, 0.98, 0.966, 1.0);

float peaks(float x, float seed) {
	float broad = noise(vec2(x, seed));
	float ridge = 1.0 - abs(2.0 * noise(vec2(x * 2.3, seed + 4.0)) - 1.0);
	return broad * 0.55 + ridge * 0.30 + noise(vec2(x * 7.0, seed + 8.0)) * 0.10 + noise(vec2(x * 26.0, seed + 12.0)) * 0.035;
}

// One range: covers what is behind it with mist, then lays ink that is darkest along the ridge.
vec3 range(vec3 behind, vec2 p, float top, float reach, float strength, float seed, float shown) {
	float below = p.y - top;
	float ragged = (noise(vec2(p.x / 5.0, seed + 20.0)) - 0.5) * 5.0;
	float inside = smoothstep(-0.8, 0.8, below + ragged);
	// Texture strokes run down the slope.
	float strokes = noise(vec2(p.x / 9.0 + below * 0.03, below / 70.0 + seed)) * 0.6 + noise(vec2(p.x / 2.6 + below * 0.05, below / 26.0 + seed)) * 0.4;
	float body = exp(-max(below, 0.0) / reach);
	float edge = exp(-max(below, 0.0) / 9.0);
	float wash = body * (0.46 + 0.42 * strokes) + edge * 0.30 * smoothstep(0.25, 0.7, strokes);
	// The ink spreads into the paper as it is painted.
	float grain = noise(p / 46.0 + seed) * 0.7 + noise(p / 9.0 + seed) * 0.3;
	float wet = smoothstep(grain - 0.10, grain + 0.10, shown * 1.25);
	vec3 veiled = mix(behind, ground.rgb, inside * wet * 0.90 * mix(0.55, 1.0, body));
	vec3 tint = mix(ink.rgb, vec3(0.42, 0.50, 0.51), 0.55);
	return mix(veiled, tint, clamp(inside * wet * wash * strength, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * size_px;
	float h = size_px.y;
	vec3 color = ground.rgb;
	float far = clamp(painted * 2.2, 0.0, 1.0);
	float middle = clamp(painted * 2.2 - 0.45, 0.0, 1.0);
	float near = clamp(painted * 2.2 - 0.85, 0.0, 1.0);
	float strength = mix(1.0, 0.34, calm);

	// The sun: one turn of a loaded brush, its hairs showing.
	vec2 from_sun = p - sun + vec2(scroll * 0.10, 0.0) + sway * 0.12;
	float r = length(from_sun);
	vec2 way = from_sun / max(r, 0.001);
	float grown = sun_radius * (1.0 - pow(1.0 - far, 3.0));
	float rim = grown + (noise(way * 2.0 + 11.0) - 0.5) * 9.0 + (noise(way * 14.0 + 31.0) - 0.5) * 4.0;
	float hairs = noise(vec2(r / 2.4, atan(from_sun.y, from_sun.x) * 1.3 + 5.0)) * 0.6 + noise(from_sun / vec2(60.0, 8.0) + 70.0) * 0.4;
	float disc = smoothstep(-0.8, 0.8, rim - r) * smoothstep(0.10, 0.26, hairs + 0.12);
	float halo = exp(-max(r - grown, 0.0) / 90.0) * 0.10 * far;
	color = mix(color, pigment.rgb, halo * mix(1.0, 0.5, calm));
	color = mix(color, pigment.rgb * (0.93 + 0.12 * hairs), disc * mix(1.0, 0.16, calm));

	float x = p.x + sway.x * 0.2 + scroll * 0.16;
	color = range(color, p, h * 0.66 - h * 0.44 * peaks(x / 420.0 + 1.7, 2.0) + sway.y * 0.2, h * 0.17, 0.34 * strength, 2.0, far);
	x = p.x + sway.x * 0.4 + scroll * 0.30;
	color = range(color, p, h * 0.84 - h * 0.46 * peaks(x / 520.0 + 6.2, 5.0) + sway.y * 0.4, h * 0.20, 0.52 * strength, 5.0, middle);
	x = p.x + sway.x * 0.7 + scroll * 0.52;
	color = range(color, p, h * 1.02 - h * 0.40 * peaks(x / 460.0 + 3.1, 9.0) + sway.y * 0.7, h * 0.24, 0.70 * strength, 9.0, near);

	// Mist lies in the valleys and drifts.
	float mist = noise(vec2(p.x / 330.0 + TIME * 0.035 + scroll * 0.0012, p.y / 70.0)) * 0.6 + noise(vec2(p.x / 140.0 - TIME * 0.05, p.y / 36.0 + 9.0)) * 0.4;
	float band = smoothstep(0.42, 0.72, p.y / h) * (1.0 - smoothstep(0.86, 1.05, p.y / h));
	color = mix(color, ground.rgb, smoothstep(0.42, 0.78, mist) * band * 0.75);

	// The hill the fighter stands on.
	x = p.x + sway.x + scroll;
	float hill = h * 1.03 - h * 0.235 * exp(-pow((x - 905.0) / 330.0, 2.0));
	hill += (noise(vec2(x / 60.0, 3.0)) - 0.5) * 10.0 + (noise(vec2(x / 6.0, 4.0)) - 0.5) * 5.0 + sway.y;
	float below = p.y - hill;
	float dry = noise(vec2(x / 90.0, below / 3.4 + 50.0)) * 0.65 + noise(vec2(x / 22.0, below / 2.0 + 80.0)) * 0.35;
	float laid = cover(below) * smoothstep(0.17, 0.30, dry + clamp(below / 90.0, 0.0, 0.3));
	float swept = smoothstep(0.0, 60.0, near * (size_px.x + 900.0) - x + 200.0 * noise(vec2(p.y / 6.0, 2.0)));
	color = mix(color, mix(ink.rgb, ink.rgb * 2.0, noise(p / 30.0) * 0.5), laid * swept);

	// Paper: long fibres and a fine tooth.
	float fibre = noise(vec2(p.x / 60.0 + p.y / 9.0, p.y / 1.6)) * 0.5 + noise(p / 1.4) * 0.5;
	color *= 1.0 - 0.030 * (fibre - 0.3);
	vec2 off = UV - 0.5;
	color *= 1.0 - 0.10 * smoothstep(0.35, 0.75, length(off));
	COLOR = vec4(color, COLOR.a);
}
