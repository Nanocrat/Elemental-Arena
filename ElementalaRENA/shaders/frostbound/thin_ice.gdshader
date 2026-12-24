// A thin sheet: paler and clearer than the floor, dark water showing through in windows, a white rim.
// Vertex colour r = 0 in the middle to 1 at the edge; UV = metres from the middle, so the paint moves with the sheet.
// `strain` 0-1 spreads cracks from the middle (whale, Fire); `grown` 0-1 is how far frost has closed the hole again.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"
#include "whale_shadow.gdshaderinc"

uniform sampler2D ice_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D deep_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 pale : source_color = vec3(0.215, 0.365, 0.430);
uniform vec3 water : source_color = vec3(0.063, 0.141, 0.180);
uniform vec3 rim : source_color = vec3(0.68, 0.76, 0.81);
uniform float strain = 0.0;
uniform float grown = 1.0;

varying float edge;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge = COLOR.r;
	UV.y = 1.0 - UV.y;                                             // glTF turned v round; back to metres
}

void fragment() {
	vec3 look = normalize(world_position - CAMERA_POSITION_WORLD);
	vec2 sink = look.xz / max(-look.y, 0.28);
	float fine = texture(valley_noise, UV * 0.33).b;
	if (edge + (fine - 0.5) * 0.30 < 1.0 - grown * 1.2) {
		discard;
	}
	float broad = texture(valley_noise, UV * 0.10 + 0.21).g;
	float under = texture(valley_noise, (UV + sink * 0.5) * 0.12 + vec2(TIME * 0.006, 0.0)).g;
	vec3 below = texture(deep_texture, (UV + sink * 0.25) / 4.6).rgb;
	float window = smoothstep(0.43, 0.53, under * 0.6 + broad * 0.4 + (below.b - 0.5) * 0.10) * (1.0 - smoothstep(0.72, 0.92, edge));
	vec3 colour = pale * mix(0.86, 1.04, broad) * mix(0.95, 1.03, below.b);
	colour = mix(colour, water, window * 0.76);
	if (whale_dark > 0.0) {
		colour = mix(colour, vec3(0.020, 0.045, 0.062), whale_shadow(world_position.xz + sink * 0.4) * 0.80);
	}
	float lines = max((1.0 - texture(ice_texture, UV / 5.0).a) * 0.8, below.g * 0.55);
	lines = max(lines, texture(deep_texture, UV / 2.4 + 0.5).g * smoothstep(0.0, 0.25, strain * 1.3 - edge * 0.9) * 1.3);
	colour = mix(colour, rim, lines * 0.75 + below.r * 0.35 * window);
	colour = mix(colour, rim, smoothstep(0.92, 0.96, edge + (fine - 0.5) * 0.16));
	// Frost flowers on ice that has just closed.
	float young = 1.0 - smoothstep(0.75, 1.0, grown);
	colour = mix(colour, rim, young * smoothstep(0.42, 0.62, fine) * 0.7);
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
