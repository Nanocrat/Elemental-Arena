shader_type canvas_item;
// The broad brush circle behind the chosen fighter (InkEnso): loaded with pigment where it lands
// at the upper left, running dry as it comes round, where single hairs of the brush show.

#include "ink_common.gdshaderinc"

uniform float size_px = 560.0;
uniform float painted = 1.0;
uniform vec4 pigment : source_color = vec4(0.91, 0.22, 0.11, 1.0);
const float START = -0.13;
const float SWEEP = 0.86;

void fragment() {
	vec2 p = (UV - 0.5) * size_px;
	float r = length(p);
	float turn = atan(p.x, -p.y) / TAU - START;
	turn = fract(turn);
	float middle = size_px * 0.405;
	float along = turn * TAU * middle;
	float len = SWEEP * TAU * middle;
	float front = painted * (len + 60.0);
	float off = r - middle - size_px * (0.012 - 0.030 * turn) - (noise(p / 120.0 + 3.0) - 0.5) * 8.0;
	float width = size_px * (0.052 + 0.014 * exp(-along / 90.0) + 0.010 * (noise(vec2(along / 130.0, 5.0)) - 0.5));
	// Each hair of the brush lifts off at its own point.
	float hair = floor(off / (size_px * 0.0105));
	float lift = len * (0.80 + 0.20 * hash(vec2(hair, 9.0)));
	float splay = 1.0 + 0.30 * smoothstep(0.72, 1.0, along / len);
	float rough = (noise(vec2(along / 11.0, off > 0.0 ? 11.0 : 23.0)) - 0.5) * 7.0 + (noise(vec2(along / 3.0, off > 0.0 ? 15.0 : 27.0)) - 0.5) * 3.0;
	float landed = along - (off / size_px + 0.06) * 150.0 - (noise(vec2(off / 5.0, 1.0)) - 0.5) * 26.0;
	float inside = min(width * splay + rough - abs(off), landed);
	float streaks = noise(vec2(along / 210.0, off / 3.4 + 40.0)) * 0.7 + noise(vec2(along / 46.0, off / 1.8 + 90.0)) * 0.3;
	float dry = 0.13 + 0.16 * smoothstep(0.25, 0.7, along / len) + 0.27 * smoothstep(0.66, 0.98, along / len);
	float ink_here = cover(inside) * smoothstep(dry - 0.06, dry + 0.06, streaks) * smoothstep(0.0, 14.0, lift - along);
	ink_here *= smoothstep(0.0, 34.0, front - along - 40.0 * noise(vec2(off / 4.0, 7.0)));
	float pool = 0.16 * exp(-along / 120.0) + 0.12 * exp(-max(inside, 0.0) / 3.0) + 0.14 * (noise(p / 60.0) - 0.5);
	COLOR = vec4(pigment.rgb * (1.0 - pool), ink_here * COLOR.a * undried(p + size_px, turn));
}
