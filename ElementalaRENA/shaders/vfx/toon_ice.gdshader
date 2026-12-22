// The toon ice of standing crystals: the same light as shaders/toon.gdshader (keep the two alike),
// opened round fighters it stands in front of (vfx_clear_view.gdshaderinc).
shader_type spatial;
render_mode cull_back, specular_disabled;

#include "res://shaders/vfx/vfx_clear_view.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
// Shadow side colour multiplier (cool, slightly purple, like ink-wash shadows).
uniform vec4 shade_tint : source_color = vec4(0.48, 0.47, 0.62, 1.0);
uniform float shade_threshold : hint_range(0.0, 1.0) = 0.5;
uniform float shade_softness : hint_range(0.001, 0.5) = 0.04;
// A second, gentler band so forms don't look paper-flat.
uniform float mid_band : hint_range(0.0, 1.0) = 0.78;
uniform float mid_strength : hint_range(0.0, 0.5) = 0.12;
uniform float rim_amount : hint_range(0.0, 1.5) = 0.45;
uniform float rim_width : hint_range(0.0, 1.0) = 0.32;
uniform float spec_amount : hint_range(0.0, 2.0) = 0.35;
uniform float spec_size : hint_range(0.8, 1.0) = 0.965;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

// Breaks the edge of the opening into facets a few centimetres wide.
float facet(vec3 p) {
	return fract(sin(dot(floor(p * 14.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (clear_view_open(VERTEX, VIEW_MATRIX, facet(world)) > 0.5) {
		discard;
	}
	ALBEDO = albedo.rgb;
	ROUGHNESS = 1.0;
	EMISSION = emission_color.rgb * emission_energy;
}

void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, facing);
	// The sun: cast shadows snap to the same two tones and the shadow side keeps a cool fill.
	// Point/spot lights: same banding, but fading out with distance like a normal light.
	float reach = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		lit *= smoothstep(0.3, 0.6, ATTENUATION);
	} else {
		reach = ATTENUATION;
	}
	float band = 1.0 - mid_strength * (1.0 - smoothstep(mid_band - shade_softness, mid_band + shade_softness, facing)) * lit;
	// Lit areas stay flat-toned but grazing lights give a little less, so several lights
	// don't stack into a blown-out white. The shadow side gets a faint cool fill (the
	// environment's ambient light does the rest).
	float strength = 0.6 + 0.4 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 fill = LIGHT_IS_DIRECTIONAL ? shade_tint.rgb * 0.35 * (1.0 - lit) : vec3(0.0);
	vec3 tone = vec3(lit * strength) * band + fill;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * tone * reach;
	// Rim on the lit edge, and a small hard highlight.
	float rim = smoothstep(1.0 - rim_width, 1.0 - rim_width + 0.06, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * lit;
	vec3 half_vector = normalize(VIEW + LIGHT);
	float glint = smoothstep(spec_size, spec_size + 0.01, max(dot(NORMAL, half_vector), 0.0)) * lit;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * (rim * rim_amount + glint * spec_amount) * reach;
}
