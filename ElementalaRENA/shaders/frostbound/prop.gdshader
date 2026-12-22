// Everything made by hand: planks, timber, stone, iron, canvas, rope. Wood follows its UVs, the rest is projected.
// Vertex colour r = tone, g = random, b = how much snow lies on it, a = 1 plain .. 0 painted red.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D surface_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_uv = true;
uniform float tile = 3.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 red : source_color = vec3(0.46, 0.195, 0.16);
uniform vec3 rime : source_color = vec3(0.60, 0.66, 0.72);
// How far up from the ice the rime climbs, and how thick it is.
uniform float rime_height = 2.4;
uniform float rime_amount = 0.85;
// Buildings behind the quays start their rime at the quay's floor: a pale foot, so dark fighters stand out before them.
uniform float quay_line = 34.4;
uniform float quay_height = 2.5;
// Paint sticks to the piece instead of the world: for the anchors and booms.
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
	vec3 colour;
	if (use_uv) {
		colour = texture(surface_texture, UV).rgb;
	} else {
		vec3 face = pow(abs(world_normal), vec3(8.0));
		face /= face.x + face.y + face.z;
		vec3 p = paint / tile;
		colour = texture(surface_texture, p.zy).rgb * face.x + texture(surface_texture, p.xz).rgb * face.y + texture(surface_texture, p.xy).rgb * face.z;
	}
	colour *= mix(0.62, 1.38, block.r) * mix(vec3(0.95, 0.97, 1.05), vec3(1.06, 1.0, 0.95), block.g) * tint;
	float speck = texture(valley_noise, paint.xz * 0.45 + paint.y * 0.27).b;
	float wear = texture(valley_noise, vec2(paint.x + paint.z, paint.y * 1.6) * 0.21).g;
	float grain = dot(colour, vec3(0.33));
	colour = mix(colour, red * (0.50 + min(grain, 0.12) * 4.0), (1.0 - block.a) * smoothstep(0.30, 0.42, wear + speck * 0.18));
	// Frozen spray at the waterline, then snow on whatever faces up.
	float low = 1.0 - smoothstep(0.0, rime_height, world_position.y - quay_height * step(quay_line, abs(world_position.z)) + (speck - 0.5) * 1.6);
	colour = mix(colour, rime * mix(0.85, 1.1, speck), low * rime_amount);
	// Swept into broad drifts, with only their edges broken up: a floor must stay calm.
	float swept = texture(valley_noise, paint.xz * 0.075 + 0.6).g;
	float snow = smoothstep(0.46, 0.54, block.b + (swept - 0.48) * 1.5 + (speck - 0.5) * 0.22) * smoothstep(0.45, 0.65, world_normal.y);
	snow = max(snow, smoothstep(0.96, 0.99, block.b) * step(0.3, world_normal.y));
	colour = mix(colour, texture(snow_texture, paint.xz / 4.0).rgb * mix(0.72, 1.05, smoothstep(4.0, 10.0, world_position.y)), snow);
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
