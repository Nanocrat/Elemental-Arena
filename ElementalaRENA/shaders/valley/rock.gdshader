// Cliffs and stones: painted rock projected from three sides, layered bands, moss on upward faces
// and damp darkening near the water line. Vertex colour r = this block's tone, g = random.
shader_type spatial;
render_mode specular_disabled;
#include "valley_light.gdshaderinc"

uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float moss_amount = 1.0;
// Paint sticks to the piece instead of the world: for boulders and logs that move.
uniform bool carried = false;

varying vec3 world_normal;
varying vec3 paint;      // where the paint is projected from: the world, or the piece itself
varying vec3 block;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	paint = carried ? VERTEX : world_position;
	world_normal = carried ? NORMAL : world_normal;
	block = COLOR.rgb;
}

void fragment() {
	vec3 blend = pow(abs(world_normal), vec3(6.0));
	blend /= blend.x + blend.y + blend.z;
	vec3 p = paint / 5.0 + block.g * 3.0;
	vec3 colour = texture(rock_texture, p.zy).rgb * blend.x + texture(rock_texture, p.xz).rgb * blend.y + texture(rock_texture, p.xy).rgb * blend.z;
	float height = clamp(paint.y / 17.0, 0.0, 1.0);
	// Warm sunlit tops, cool feet, and a few broad strata across every block.
	colour *= mix(vec3(0.80, 0.86, 0.94), vec3(1.16, 1.08, 0.94), height * 0.7 + 0.15) * mix(0.74, 1.24, block.r) * mix(vec3(0.95, 0.98, 1.05), vec3(1.07, 1.0, 0.90), fract(block.g * 7.3));
	float stain = texture(valley_noise, vec2((paint.x - paint.z) * 0.11, paint.y * 0.018)).g;
	colour *= mix(0.88, 1.05, smoothstep(0.3, 0.65, stain));
	float band = texture(valley_noise, vec2(paint.y * 0.09, (paint.x + paint.z) * 0.006)).g;
	colour *= mix(0.9, 1.08, smoothstep(0.42, 0.58, band));
	float speck = texture(valley_noise, paint.xz * 0.35 + paint.y * 0.2).b;
	float patches = texture(valley_noise, vec2(paint.x + paint.z, paint.y * 1.6) * 0.045).g;
	float moss = smoothstep(0.5, 0.62, world_normal.y * 0.85 + (speck - 0.5) * 0.45 + (patches - 0.5) * 0.7) * moss_amount;
	vec3 green = texture(moss_texture, paint.xz / 5.0).rgb * vec3(0.80, 0.80, 0.70) * meadow_tint(paint);
	colour = mix(colour, green, moss);
	colour *= mix(0.6, 1.0, smoothstep(-0.55, 0.0, paint.y + (speck - 0.5) * 0.3));
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
