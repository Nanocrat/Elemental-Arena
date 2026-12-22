// Every painted surface of the Grand Dojo: its texture, a tone per piece (vertex colour r, 0.5 = as painted),
// broad hand-painted variation across the whole hall, and the game's two-tone light. Polished floors get a sheen.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
// How strongly large soft patches of warmer and cooler paint break up a wide surface.
uniform float patches : hint_range(0.0, 1.0) = 0.5;
uniform float polish : hint_range(0.0, 1.0) = 0.0;
// Paper with daylight behind it.
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_energy = 0.0;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 colour = texture(albedo_texture, UV).rgb * tint * COLOR.r * 2.0;
	vec3 p = world_position;
	float broad = texture(valley_noise, vec2(p.x + p.y * 0.6, p.z + p.y * 0.4) * 0.031).g;
	float close = texture(valley_noise, vec2(p.x - p.y * 0.5, p.z + p.y * 0.8) * 0.117).g;
	float n = smoothstep(0.25, 0.75, broad * 0.6 + close * 0.4);
	colour *= mix(vec3(1.0), mix(vec3(0.86, 0.88, 0.94), vec3(1.10, 1.06, 0.99), n), patches);
	ALBEDO = colour;
	EMISSION = colour * glow * glow_energy;
	ROUGHNESS = mix(1.0, 0.22 + 0.16 * (1.0 - n), polish);
	SPECULAR = polish * 0.6;
}
