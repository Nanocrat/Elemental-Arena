// The Hollow Colosseum's stone and bronze: painted grain projected from three sides over modelled blocks.
// Vertex colour r = this block's tone, g = random, b = grime (damp, sooty feet and joints).
shader_type spatial;
render_mode specular_disabled;
#include "res://shaders/valley/valley_light.gdshaderinc"

uniform sampler2D stone_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float texture_metres = 4.0;
uniform float tone_range = 0.9;
uniform vec3 grime_tint = vec3(0.55, 0.60, 0.60);
// 1 = green-grey lichen gathers under the skylight, 0 = none (the fighting floor, moving pieces).
uniform float lichen = 0.0;
// Level beds of paler and redder rock, for the living mountain.
uniform float strata = 0.0;

varying vec3 world_normal;
varying vec3 paint;
varying vec3 block;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The art is modelled in place, so its own coordinates keep the paint still when a block moves.
	paint = VERTEX;
	world_normal = NORMAL;
	block = COLOR.rgb;
}

void fragment() {
	vec3 blend = pow(abs(normalize(world_normal)), vec3(6.0));
	blend /= blend.x + blend.y + blend.z;
	vec3 p = paint / texture_metres + block.g * 5.0;
	vec3 colour = texture(stone_texture, p.zy).rgb * blend.x + texture(stone_texture, p.xz).rgb * blend.y + texture(stone_texture, p.xy).rgb * blend.z;
	colour *= 1.0 + (block.r - 0.5) * tone_range;
	colour *= mix(vec3(0.96, 0.99, 1.04), vec3(1.05, 1.0, 0.93), fract(block.g * 7.3));
	float level = paint.y + (texture(valley_noise, paint.xz * 0.012).g - 0.5) * 5.0;
	float bed = texture(valley_noise, vec2(level * 0.055, 0.37)).g * 0.65 + texture(valley_noise, vec2(level * 0.19, 0.71)).g * 0.35;
	vec3 beds = mix(vec3(0.66, 0.52, 0.52), vec3(1.0), smoothstep(0.40, 0.45, bed));
	beds = mix(beds, vec3(1.28, 1.20, 1.06), smoothstep(0.53, 0.57, bed));
	colour *= mix(vec3(1.0), beds, strata);
	float stain = texture(valley_noise, vec2((paint.x - paint.z) * 0.13, paint.y * 0.03)).g;
	float grime = clamp(block.b + (stain - 0.5) * 0.8 * step(0.001, block.b), 0.0, 1.0);
	colour *= mix(vec3(1.0), grime_tint, grime * 0.75);
	float patches = texture(valley_noise, paint.xz * 0.06 + paint.y * 0.03).g;
	float under_light = 1.0 - smoothstep(13.0, 27.0, length(paint.xz));
	colour = mix(colour, colour * vec3(0.72, 1.0, 0.58), smoothstep(0.5, 0.62, patches + world_normal.y * 0.06) * under_light * lichen);
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
