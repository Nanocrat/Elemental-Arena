shader_type canvas_item;
// The ultimate (InkRing): an enso, one brush stroke painted clockwise from the top as the meter
// charges, dry at its moving end, around a disc of ink. When ready
// the disc takes the fighter's pigment and the ring breathes.

#include "ink_common.gdshaderinc"

uniform float size_px = 112.0;
uniform float bleed_px = 10.0;
uniform float charged = 0.0;
uniform bool ready = false;
uniform float breath = 0.0;
uniform vec4 pigment : source_color = vec4(0.91, 0.22, 0.11, 1.0);
uniform vec4 ink : source_color = vec4(0.08, 0.09, 0.10, 1.0);
uniform vec4 paper : source_color = vec4(0.99, 1.0, 0.99, 1.0);

void fragment() {
	vec2 p = UV * (size_px + 2.0 * bleed_px) - bleed_px - size_px * 0.5;
	float r = length(p);
	vec2 way = p / max(r, 0.001);
	float turn = atan(p.x, -p.y) / TAU;
	turn += step(turn, 0.0);
	float middle = size_px * 0.435;
	float along = turn * TAU * middle;
	float len = charged * TAU * middle;
	// The hand drifts inward as it goes round.
	float off = r - (middle + 2.0 - 4.0 * turn + (noise(way * 1.7 + 30.0) - 0.5) * 3.0);
	float width = size_px * (0.047 + 0.022 * exp(-along / 16.0) + 0.012 * (noise(vec2(along / 40.0, 5.0)) - 0.5));

	vec4 color = vec4(0.0);
	if (ready) {
		float glow = 1.0 - smoothstep(size_px * 0.40, size_px * 0.5 + bleed_px, r);
		color = vec4(pigment.rgb, glow * (0.25 + 0.35 * breath));
	}
	// The path still to paint.
	float path = cover(size_px * 0.030 - abs(off));
	color = mix(color, vec4(paper.rgb, 1.0), path * 0.45);
	if (charged > 0.004) {
		float rough = (noise(vec2(along / 7.0, off > 0.0 ? 11.0 : 23.0)) - 0.5) * 3.0;
		float taper = ready ? 1.0 : mix(0.35, 1.0, clamp((len - along) / 26.0, 0.0, 1.0));
		float landed = along - (off / size_px + 0.05) * 46.0;
		taper *= sqrt(clamp(landed / 13.0, 0.0, 1.0));
		float inside = min(width * taper + rough - abs(off), min(landed, len - along) + 1.0);
		float streaks = noise(vec2(along / 46.0, off / 1.1 + 40.0)) * 0.7 + noise(vec2(along / 13.0, off / 0.8 + 90.0)) * 0.3;
		float dry = 0.16 + 0.14 * turn + (ready ? 0.0 : 0.34 * smoothstep(len - min(50.0, len * 0.5), len, along));
		color = mix(color, vec4(paper.rgb, 1.0), cover(inside + 1.4) * 0.88);
		float pool = 0.18 * exp(-along / 22.0) + 0.14 * exp(-max(inside, 0.0) / 1.5);
		color = mix(color, vec4(pigment.rgb * (1.0 - pool), 1.0), cover(inside) * smoothstep(dry - 0.07, dry + 0.07, streaks));
	}
	float disc = size_px * 0.355 + (noise(way * 2.4 + 20.0) - 0.5) * 5.0 + (noise(way * 9.0 + 60.0) - 0.5) * 2.0 - r;
	color = mix(color, vec4(paper.rgb, 1.0), cover(disc + 1.5) * 0.9);
	vec3 body = ready ? pigment.rgb * (0.90 + 0.18 * noise(p / 18.0 + 70.0)) : mix(ink.rgb, ink.rgb * 2.4, noise(p / 18.0 + 70.0) * 0.6);
	color = mix(color, vec4(body, 1.0), cover(disc));
	COLOR = vec4(color.rgb, color.a * COLOR.a);
}
