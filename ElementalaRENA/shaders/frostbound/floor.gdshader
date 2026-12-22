// Harbour ice, thick enough to fight on: calm slate-teal panes, white hairline cracks, and bubbles and deep cracks
// painted on a second layer that shifts with the view, so it looks clear without any screen refraction.
// Vertex colour r = drifted snow, g = rime round things that stand in it, b = cracks round thin ice, a = shade.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D ice_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D deep_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_colour : source_color = vec3(0.13, 0.21, 0.27);
uniform vec3 frost : source_color = vec3(0.62, 0.70, 0.75);
uniform vec3 sky_glint : source_color = vec3(0.52, 0.50, 0.56);

varying vec4 paint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	paint = COLOR;
}

void fragment() {
	vec2 at = world_position.xz;
	vec3 look = normalize(world_position - CAMERA_POSITION_WORLD);
	vec2 sink = look.xz / max(-look.y, 0.28);
	float cloud = texture(valley_noise, at * 0.05).g;
	float fine = texture(valley_noise, at * 0.31).b;
	vec4 ice = texture(ice_texture, at / 9.0);
	vec3 below = texture(deep_texture, (at + sink * 0.55) / 7.3).rgb;
	vec3 colour = ice.rgb * mix(0.76, 0.97, cloud);
	// Clear windows between the clouded patches: there the dark and the bubbles show.
	float clear = smoothstep(0.40, 0.62, 1.0 - cloud + (below.b - 0.5) * 0.35);
	colour = mix(colour, deep_colour, clear * mix(0.18, 0.42, 1.0 - below.b));
	colour = mix(colour, frost, below.g * 0.14 + below.r * 0.20 * clear * smoothstep(0.35, 0.6, fine));
	float crack = (1.0 - ice.a) * mix(0.35, 0.75, fine);
	// Stress cracks gather round the thin ice.
	float stress = texture(deep_texture, at / 3.1 + 0.37).g * smoothstep(0.15, 0.9, paint.b);
	colour = mix(colour, frost, max(crack * 0.42, stress * 0.5));
	colour = mix(colour, frost, smoothstep(0.55, 0.95, paint.g + (fine - 0.5) * 0.7) * 0.55);
	colour = mix(colour, frost * 1.05, smoothstep(0.80, 0.94, paint.b + (fine - 0.5) * 0.35) * 0.8);
	float drift = smoothstep(0.42, 0.52, paint.r + (fine - 0.5) * 0.35 + (cloud - 0.5) * 0.7);
	colour = mix(colour, texture(snow_texture, at / 4.0).rgb * 0.70, drift);
	// The beds of the basins, under the thin ice.
	colour = mix(colour, vec3(0.012, 0.030, 0.042), smoothstep(0.02, 0.35, -world_position.y));
	// A low sky mirrored at a shallow angle.
	float graze = pow(1.0 - clamp(-look.y, 0.0, 1.0), 5.0) * (1.0 - drift);
	ALBEDO = mix(colour, sky_glint, graze * 0.20) * paint.a;
	ROUGHNESS = 1.0;
}
