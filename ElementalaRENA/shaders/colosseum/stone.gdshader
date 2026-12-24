// The Hollow Colosseum's stone and bronze: painted grain projected from three sides over modelled blocks.
// Vertex colour r = this block's tone, g = random, b = grime (damp, sooty feet and joints), a = open air
// (dark in hollows, baked in Blender). Daylight from the opening in the roof falls on whatever faces it.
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
// Moss on ledges higher than this (metres), thickest near the light.
uniform float moss_from = 100.0;
uniform vec3 hollow_tint = vec3(0.40, 0.37, 0.47);
uniform vec3 opening = vec3(0.0, 29.0, 0.0);
uniform vec3 daylight : source_color = vec3(0.72, 0.79, 0.90);
uniform float daylight_strength = 0.5;
// The giants stand out from the vault: a pale edge light, and their element's glow rising from the pedestal.
uniform float edge_light = 0.0;
// Index 2: pieces that also have a glowing surface use 0 and 1 for that one (glow.gdshader).
instance uniform vec3 accent : source_color, instance_index(2) = vec3(0.0);
// Smooths the light over the vault's many ledges, so it reads as a few broad beds.
uniform float calm = 0.0;
// Takes this much more of the braziers' light and as much less of the even light.
uniform float fire_lit = 1.0;

varying vec3 world_normal;
varying vec3 paint;
varying vec4 block;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The art is modelled in place, so its own coordinates keep the paint still when a block moves.
	paint = VERTEX;
	world_normal = NORMAL;
	block = COLOR;
	if (calm > 0.0) {
		world_normal = normalize(mix(NORMAL, normalize(vec3(0.0, 6.0, 0.0) - VERTEX), calm));
		NORMAL = world_normal;
		block.a = mix(block.a, 0.85, calm);
	}
}

void fragment() {
	vec3 blend = pow(abs(normalize(world_normal)), vec3(6.0));
	blend /= blend.x + blend.y + blend.z;
	vec3 p = paint / texture_metres + block.g * 5.0;
	vec3 colour = texture(stone_texture, p.zy).rgb * blend.x + texture(stone_texture, p.xz).rgb * blend.y + texture(stone_texture, p.xy).rgb * blend.z;
	colour *= 1.0 + (block.r - 0.5) * tone_range;
	colour *= mix(vec3(0.96, 0.99, 1.04), vec3(1.05, 1.0, 0.93), fract(block.g * 7.3));
	float level = paint.y + (texture(valley_noise, paint.xz * 0.012).g - 0.5) * 5.0;
	float bed = sin(level * 0.72);                                // a bed about every nine metres
	vec3 beds = mix(vec3(0.80, 0.69, 0.68), vec3(1.30, 1.18, 1.06), smoothstep(-0.12, 0.12, bed));
	// Large quiet shapes over the beds: broad cool shadows, and stretches where the banding fades out.
	float mass = texture(valley_noise, paint.xz * 0.017 + vec2(0.2, paint.y * 0.012)).g;
	float broad = texture(valley_noise, paint.zx * 0.026 - vec2(paint.y * 0.02, 0.4)).b;
	beds = mix(vec3(1.02, 0.92, 0.88), beds, smoothstep(0.38, 0.56, broad));
	beds *= mix(vec3(0.52, 0.51, 0.70), vec3(1.0, 0.95, 0.92), smoothstep(0.33, 0.66, mass));
	colour *= mix(vec3(1.0), beds, strata);
	float stain = texture(valley_noise, vec2((paint.x - paint.z) * 0.13, paint.y * 0.03)).g;
	float grime = clamp(block.b + (stain - 0.5) * 0.8 * step(0.001, block.b), 0.0, 1.0);
	colour *= mix(vec3(1.0), grime_tint, grime * 0.75);
	float patches = texture(valley_noise, paint.xz * 0.06 + paint.y * 0.03).g;
	float under_light = 1.0 - smoothstep(13.0, 27.0, length(paint.xz));
	colour = mix(colour, colour * vec3(0.72, 1.0, 0.58), smoothstep(0.5, 0.62, patches + world_normal.y * 0.06) * under_light * lichen);
	float ledge = smoothstep(0.55, 0.8, world_normal.y) * smoothstep(moss_from, moss_from + 0.6, world_position.y);
	colour = mix(colour, vec3(0.23, 0.33, 0.12) * (0.75 + 0.7 * patches), ledge * smoothstep(0.42, 0.52, patches + 0.1 * block.a) * 0.9);
	colour *= mix(hollow_tint, vec3(1.0), block.a);
	ALBEDO = colour * fire_lit;
	AO = 1.0 / fire_lit;
	vec3 to_opening = opening - world_position;
	float away = length(to_opening);
	float sky = clamp(dot(world_normal, to_opening / away) * 1.1 + 0.05, 0.0, 1.0);
	EMISSION = colour * daylight * (daylight_strength * sky * block.a * exp(-away * 0.034));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5) * smoothstep(-0.3, 0.6, world_normal.y);
	EMISSION += colour * daylight * edge * edge_light * block.a;
	vec3 inward = normalize(vec3(-world_position.x, -9.0, -world_position.z));
	EMISSION += accent * (0.25 + 0.75 * max(dot(world_normal, inward), 0.0)) * (1.0 - smoothstep(6.0, 15.0, world_position.y)) * block.a;
	ROUGHNESS = 1.0;
}
