// Standing ice: glacier walls, pressure ridges, icicles, icebergs. Painted facets from three sides, deeper colour low
// down and in the folds, snow on whatever faces up. Vertex colour r = tone, g = random, b = how much snow lies on it.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D cliff_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile = 6.0;
uniform vec3 low_tint : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 high_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 body_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float top_height = 18.0;
// Light held inside thin pieces.
uniform float inner_light = 0.0;

varying vec3 world_normal;
varying vec4 block;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	block = COLOR;
}

void fragment() {
	vec3 face = pow(abs(world_normal), vec3(6.0));
	face /= face.x + face.y + face.z;
	vec3 p = world_position / tile;
	vec3 colour = texture(cliff_texture, p.zy).rgb * face.x + texture(cliff_texture, p.xz).rgb * face.y + texture(cliff_texture, p.xy).rgb * face.z;
	colour *= mix(0.80, 1.18, block.r) * body_tint;
	colour *= mix(low_tint, high_tint, clamp(world_position.y / top_height, 0.0, 1.0));
	float streak = texture(valley_noise, vec2((world_position.x - world_position.z) * 0.10, world_position.y * 0.016)).g;
	colour *= mix(0.84, 1.08, smoothstep(0.3, 0.65, streak));
	float speck = texture(valley_noise, world_position.xz * 0.35 + world_position.y * 0.2).b;
	float snow = smoothstep(0.50, 0.66, world_normal.y + (speck - 0.5) * 0.5) * smoothstep(0.15, 0.6, block.b);
	snow = max(snow, smoothstep(0.92, 0.98, block.b));
	colour = mix(colour, texture(snow_texture, world_position.xz / 4.0).rgb * mix(0.80, 1.12, clamp(world_position.y / top_height, 0.0, 1.0)), snow);
	ALBEDO = colour;
	EMISSION = colour * inner_light;
	ROUGHNESS = 1.0;
}
