// Valley floor: meadow, earth path and river pebbles blended by vertex colour (r, g, b; a = shade),
// projected from above, with brush-shaped borders instead of soft fades.
shader_type spatial;
render_mode specular_disabled;
#include "valley_light.gdshaderinc"
#include "burn.gdshaderinc"

uniform sampler2D meadow_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebble_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec4 weights;
varying float steep;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	weights = COLOR;
	steep = 1.0 - normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	vec2 at = world_position.xz;
	float brush = texture(valley_noise, at * 0.21).b - 0.5 + (texture(valley_noise, at * 0.07).g - 0.5) * 0.6;
	float path = smoothstep(0.42, 0.58, weights.g + brush * 0.55);
	float pebble = smoothstep(0.45, 0.55, weights.b + brush * 0.45);
	vec3 meadow = texture(meadow_texture, at / 7.0).rgb * meadow_tint(world_position);
	// A darker, ragged turf lip where grass meets bare ground.
	float lip = smoothstep(0.24, 0.42, weights.g + brush * 0.55) + smoothstep(0.25, 0.45, weights.b + brush * 0.45);
	meadow *= 1.0 - 0.22 * min(lip, 1.0);
	vec3 colour = mix(meadow, texture(path_texture, at / 5.0).rgb, path);
	colour = mix(colour, texture(pebble_texture, at / 3.6).rgb * mix(vec3(0.95, 0.9, 0.82), vec3(0.62, 0.66, 0.64), smoothstep(-0.25, -0.75, world_position.y)), pebble);
	// Banks too steep for soil (behind the cliff rocks) show grey stone.
	colour = mix(colour, vec3(dot(colour, vec3(0.4))) * vec3(0.92, 0.88, 0.82), smoothstep(0.3, 0.5, steep));
	// Burnt turf: charred soil with ash flecks, embers crawling through it while it burns.
	vec2 fire = burnt(at) * (1.0 - max(path, pebble) * 0.7);
	float ash = texture(valley_noise, at * 0.9).b;
	colour = mix(colour, mix(vec3(0.075, 0.062, 0.055), vec3(0.24, 0.225, 0.21), smoothstep(0.55, 0.75, ash)), fire.x * 0.92);
	EMISSION = vec3(1.0, 0.30, 0.04) * fire.y * smoothstep(0.42, 0.62, texture(valley_noise, at * 0.55 + TIME * 0.02).b) * 1.6;
	ALBEDO = colour * mix(0.55, 1.0, weights.a);
	ROUGHNESS = 1.0;
}
