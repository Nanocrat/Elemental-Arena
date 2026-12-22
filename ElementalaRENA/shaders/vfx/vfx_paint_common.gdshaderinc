// The painted look shared by every effect: a shape field cut to a crisp edge, coloured by a ramp,
// on a thin dark backing so it reads on bright arenas, with a soft additive halo around it.
// Drawn premultiplied: the backing covers, the halo adds, in one pass.

#include "res://shaders/vfx/vfx_clear_view.gdshaderinc"

uniform sampler2D ramp : source_color, repeat_disable, filter_linear;
uniform vec4 backing : source_color = vec4(0.1, 0.02, 0.02, 0.7);
// How far outside the edge the backing reaches (in field units).
uniform float backing_width : hint_range(0.0, 0.45) = 0.2;
uniform vec4 halo : source_color = vec4(1.0, 0.32, 0.05, 1.0);
uniform float halo_strength = 0.5;
// Brightness of the hottest colour (above 1 blooms).
uniform float hot_boost = 1.6;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// 0 = a crisp painted edge; higher = softer (smoke, mist).
uniform float edge_soft : hint_range(0.0, 0.5) = 0.0;
uniform float heat_shift = 0.0;
// Seconds-free dissolve: how strongly the noise shapes it.
uniform float dissolve_noise = 1.0;

// `field`: 0.5 is the edge. `e`: 0 whole .. 1 gone.
vec4 vfx_paint(float field, float heat, float order, float glow, float e, float strength, float fade) {
	field -= max(0.0, e * (1.0 + dissolve_noise) - order * dissolve_noise);
	float aa = clamp(fwidth(field) * 0.75, 0.004, 0.25) + edge_soft;
	float cover = smoothstep(0.5 - aa, 0.5 + aa, field);
	float back = smoothstep(0.5 - backing_width - aa, 0.5 - backing_width * 0.4 + aa, field) * backing.a;
	float h = clamp(heat + heat_shift + (strength - 1.0) * 0.25, 0.0, 1.0);
	vec3 body = texture(ramp, vec2(h, 0.5)).rgb;
	body *= mix(1.0, hot_boost, smoothstep(0.62, 1.0, h));
	float alpha = max(cover, back) * opacity * fade;
	vec3 colour = mix(backing.rgb, body, cover / max(max(cover, back), 0.001)) * alpha;
	colour += halo.rgb * glow * halo_strength * (1.0 - cover) * (1.0 - e) * opacity * fade * strength;
	return vec4(colour, alpha);
}
