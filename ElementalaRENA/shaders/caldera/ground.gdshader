// Crater floor: basalt paving showing through drifts of ash (vertex colour r = how bare), with joints that
// glow near the lava (b = heat, a = shade). `eruption` 0-1 lights the joints further out.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D paving_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ash_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 glow : source_color = vec3(1.0, 0.24, 0.04);
uniform float eruption = 0.0;

varying vec4 weights;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	weights = COLOR;
}

void fragment() {
	vec2 at = world_position.xz;
	float fine = texture(valley_noise, at * 0.23).b;
	float cloud = texture(valley_noise, at * 0.06).g;
	vec4 paving = texture(paving_texture, at / 6.2);
	vec3 ash = texture(ash_texture, at / 7.5).rgb * mix(0.78, 0.94, cloud);
	// Ash lies in the joints first, then buries the stones; its edge follows the stones, not a soft fade.
	float bare = weights.r + (fine - 0.5) * 0.35 + (cloud - 0.5) * 0.3;
	float cover = 1.0 - smoothstep(0.46, 0.56, bare + (paving.a - 0.5) * 0.10);
	vec3 stone = paving.rgb * mix(vec3(1.10, 1.10, 1.18), vec3(1.26, 1.18, 1.13), cloud);
	stone = mix(stone, ash * 0.86, (1.0 - paving.a) * smoothstep(0.75, 0.55, bare) * 0.7);
	vec3 colour = mix(stone, ash, cover);
	// Scorched and dry by the lava.
	float heat = clamp(weights.b + eruption * 0.35 * smoothstep(0.0, 0.35, weights.b), 0.0, 1.0);
	colour *= mix(vec3(1.0), vec3(0.50, 0.42, 0.42), smoothstep(0.1, 0.9, heat));
	float steep = 1.0 - world_normal.y;
	vec3 wall = texture(rock_texture, vec2(at.x + at.y, world_position.y) / 4.0).rgb * 0.7;
	colour = mix(colour, wall, smoothstep(0.25, 0.45, steep));
	float breathe = 0.75 + 0.25 * sin(TIME * 1.3 + cloud * 9.0);
	float joint = (1.0 - paving.a) * smoothstep(0.35, 0.95, heat + (fine - 0.5) * 0.5) * (1.0 - cover) * (1.0 - smoothstep(0.25, 0.45, steep));
	EMISSION = glow * (joint * breathe * (1.1 + eruption) + 0.10 * heat * heat);
	ALBEDO = colour * mix(0.55, 1.0, weights.a);
	ROUGHNESS = 1.0;
}
