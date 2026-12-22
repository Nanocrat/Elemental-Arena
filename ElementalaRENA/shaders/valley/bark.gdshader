// Bark along the limb UVs, with moss creeping over upward faces and up the shaded foot of the trunk.
shader_type spatial;
render_mode specular_disabled;
#include "valley_light.gdshaderinc"

uniform sampler2D bark_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float moss_amount = 1.0;
// Paint sticks to the piece instead of the world: for boulders and logs that move.
uniform bool carried = false;

varying vec3 world_normal;
varying vec3 paint;      // where the paint is projected from: the world, or the piece itself

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	paint = carried ? VERTEX : world_position;
	world_normal = carried ? NORMAL : world_normal;
}

void fragment() {
	vec3 bark = texture(bark_texture, UV).rgb * vec3(1.18, 1.12, 1.05);
	float speck = texture(valley_noise, paint.xz * 0.4 + paint.y * 0.31).b;
	float patches = texture(valley_noise, vec2(paint.x - paint.z, paint.y) * 0.07).g;
	float moss = smoothstep(0.55, 0.66, world_normal.y * 0.62 + (patches - 0.5) * 1.1 + (speck - 0.5) * 0.4 + 0.1 * (1.0 - smoothstep(0.0, 3.0, paint.y))) * moss_amount;
	vec3 green = texture(moss_texture, paint.xz / 4.0).rgb * vec3(0.8, 0.88, 0.62);
	ALBEDO = mix(bark, green * mix(0.8, 1.1, speck), moss);
	ROUGHNESS = 1.0;
}
