// Basalt: painted rock projected from three sides, ash settled on upward faces, lava light on hot pieces.
// Vertex colour r = tone, g = random, b = heat, a = 1 plain .. 0 veined with bronze ore.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D ash_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 glow : source_color = vec3(1.0, 0.26, 0.05);
uniform vec3 ore : source_color = vec3(0.62, 0.45, 0.26);
uniform float eruption = 0.0;
// 0-1: the ore sparks (Lightning).
uniform float charge = 0.0;
// 0-1: still red-hot, cooling from the outside in (lava bombs).
uniform float ember = 0.0;
// Paint sticks to the piece instead of the world: for columns that fall.
uniform bool carried = false;

varying vec3 world_normal;
varying vec3 paint;
varying vec4 block;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	paint = carried ? VERTEX : world_position;
	block = COLOR;
}

void fragment() {
	vec3 face = pow(abs(world_normal), vec3(6.0));
	face /= face.x + face.y + face.z;
	vec3 p = paint / 4.5 + block.g * 3.0;
	vec3 colour = texture(rock_texture, p.zy).rgb * face.x + texture(rock_texture, p.xz).rgb * face.y + texture(rock_texture, p.xy).rgb * face.z;
	float height = clamp(paint.y / 20.0, 0.0, 1.0);
	colour *= mix(0.72, 1.22, block.r) * mix(vec3(0.94, 0.96, 1.08), vec3(1.10, 1.0, 0.96), fract(block.g * 7.3));
	colour *= mix(vec3(0.86, 0.84, 0.94), vec3(1.14, 1.06, 1.02), height);
	float stain = texture(valley_noise, vec2((paint.x - paint.z) * 0.11, paint.y * 0.02)).g;
	colour *= mix(0.86, 1.06, smoothstep(0.3, 0.65, stain));
	// Ash hangs round the foot of the cliffs: a paler backdrop, so dark fighters stand out.
	colour *= mix(1.45, 1.0, smoothstep(1.0, 8.0, world_position.y));
	float speck = texture(valley_noise, paint.xz * 0.4 + paint.y * 0.2).b;
	float dust = smoothstep(0.55, 0.75, world_normal.y + (speck - 0.5) * 0.5) * (1.0 - smoothstep(0.1, 0.6, block.b));
	colour = mix(colour, texture(ash_texture, paint.xz / 5.0).rgb * 0.94, dust * 0.85);
	// Ore: thin crooked bands climbing the stone.
	float bend = texture(valley_noise, vec2(paint.x + paint.z, paint.y * 0.7) * 0.13).g;
	float seam = 1.0 - smoothstep(0.012, 0.030, abs(fract(paint.y * 0.16 + (paint.x - paint.z) * 0.22 + bend * 1.6) - 0.5) * (0.55 + speck));
	seam *= smoothstep(0.35, 0.65, 1.0 - block.a) * (1.0 - face.y);
	colour = mix(colour, ore * mix(0.8, 1.25, speck), seam);
	// Lava light licks up the lowest metres of hot pieces.
	float lick = block.b * (1.0 - smoothstep(-0.7, 1.5 + eruption * 2.0, world_position.y)) * (0.85 + 0.15 * sin(TIME * 1.7 + paint.x));
	EMISSION = glow * lick * (0.13 + 0.4 * eruption) + vec3(0.62, 0.66, 1.5) * seam * charge * 2.0;
	float crack = texture(valley_noise, paint.xz * 0.21 + paint.y * 0.17).r;
	float hot = smoothstep(1.0 - ember, 1.25 - ember, crack * 0.75 + (1.0 - speck) * 0.45) * step(0.001, ember);
	EMISSION += mix(vec3(0.55, 0.03, 0.005), glow * 1.3, smoothstep(0.3, 0.7, crack)) * hot;
	ALBEDO = colour * (1.0 - hot) * (1.0 - 0.5 * ember);
	ROUGHNESS = 1.0;
}
