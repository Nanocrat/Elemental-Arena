shader_type canvas_item;
// One ability on the HUD (InkSlot): a blot of ink with the icon left in paper. While it recovers
// the blot is paper with an ink rim, and a pale wash spreads from the middle until it is ready.

#include "ink_common.gdshaderinc"

uniform float size_px = 62.0;
uniform float bleed_px = 8.0;
uniform float filled = 1.0;
uniform float swell = 0.0;
// Above 0: a ring of pigment outside the blot (the ability can be used again).
uniform float again = 0.0;
uniform bool has_icon = false;
uniform sampler2D icon : filter_linear_mipmap, repeat_disable;
uniform vec4 pigment : source_color = vec4(0.91, 0.22, 0.11, 1.0);
uniform vec4 ink : source_color = vec4(0.08, 0.09, 0.10, 1.0);
uniform vec4 paper : source_color = vec4(0.99, 1.0, 0.99, 1.0);
uniform vec4 wash : source_color = vec4(0.68, 0.72, 0.72, 1.0);

void fragment() {
	vec2 p = UV * (size_px + 2.0 * bleed_px) - bleed_px - size_px * 0.5;
	float r = length(p);
	vec2 way = p / max(r, 0.001);
	float edge = size_px * 0.5 - 2.5 + swell * 4.0;
	edge += (noise(way * 2.2 + 20.0) - 0.5) * size_px * 0.085 + (noise(way * 8.0 + 50.0) - 0.5) * size_px * 0.03;
	float inside = edge - r;
	vec4 color = vec4(paper.rgb, cover(inside + 1.7) * 0.92);
	if (filled >= 1.0) {
		vec3 body = mix(ink.rgb, ink.rgb * 2.4, noise(p / 13.0 + 70.0) * 0.6);
		color = mix(color, vec4(body, 1.0), cover(inside));
		if (has_icon) {
			vec2 at = p / (size_px * 0.70) + 0.5;
			vec4 painted = texture(icon, at);
			float left = smoothstep(0.26, 0.50, dot(painted.rgb, vec3(0.30, 0.55, 0.15)) * painted.a);
			left *= step(0.0, min(min(at.x, at.y), min(1.0 - at.x, 1.0 - at.y)));
			color.rgb = mix(color.rgb, paper.rgb, left);
		}
	} else {
		float spread = size_px * 0.42 * sqrt(clamp(filled, 0.0, 1.0)) + (noise(way * 3.0 + 90.0) - 0.5) * 4.0;
		color.rgb = mix(color.rgb, wash.rgb, cover(spread - r) * step(0.01, filled));
		float rim = 1.6 + 1.8 * noise(way * 1.6 + 130.0);
		color = mix(color, vec4(ink.rgb, 1.0), cover(inside) * (1.0 - cover(inside - rim)));
	}
	float ring = 1.6 - abs(r - edge - 4.5);
	color = mix(color, vec4(pigment.rgb, 1.0), cover(ring + 0.4) * again);
	COLOR = vec4(color.rgb, color.a * COLOR.a);
}
