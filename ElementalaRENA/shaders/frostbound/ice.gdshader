// Standing ice: glacier walls, pressure ridges, icicles, icebergs, and the snow that lies on them. Painted from three
// sides with year bands running level through it; pale and frosted at the skin, deep blue and glowing in its cracks.
// Vertex colour r = tone, g = random, b = how much snow lies on it, a = 1 at the face .. 0 deep inside.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform sampler2D cliff_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile = 9.0;
uniform vec3 low_tint : source_color = vec3(0.68, 0.80, 0.86);
uniform vec3 high_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 body_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 deep : source_color = vec3(0.075, 0.215, 0.305);
uniform vec3 deep_glow : source_color = vec3(0.03, 0.27, 0.36);
uniform vec3 band : source_color = vec3(0.33, 0.45, 0.54);
uniform vec3 pale_band : source_color = vec3(0.72, 0.79, 0.84);
uniform float top_height = 17.0;
// Light held inside thin pieces.
uniform float inner_light = 0.0;
// Finer year bands for small blocks; `own_space` fixes the paint to a piece that flies.
uniform float band_scale = 1.0;
uniform bool own_space = false;

varying vec3 world_normal;
varying vec4 block;
varying vec3 painted_at;
varying vec3 painted_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	block = COLOR;
	painted_at = own_space ? VERTEX : world_position;
	painted_normal = own_space ? NORMAL : world_normal;
}

void fragment() {
	vec3 face = pow(abs(painted_normal), vec3(6.0));
	face /= face.x + face.y + face.z;
	vec3 p = painted_at / tile;
	vec3 colour = texture(cliff_texture, p.zy).rgb * face.x + texture(cliff_texture, p.xz).rgb * face.y + texture(cliff_texture, p.xy).rgb * face.z;
	float height = clamp(world_position.y / top_height, 0.0, 1.0);
	colour *= mix(0.72, 1.24, block.r) * body_tint * mix(low_tint, high_tint, height);
	// Year bands: level, wandering, uneven in width; the same ones run through every tower.
	float along = (painted_at.x - painted_at.z) * 0.010 * band_scale;
	float warp = texture(valley_noise, vec2(along * 1.7, 0.3)).g;
	float layer = texture(valley_noise, vec2(along * 0.35 + 0.1, painted_at.y * band_scale * 0.115 + warp * 0.10)).g;
	float seam = texture(valley_noise, vec2(along * 0.5 + 0.6, painted_at.y * band_scale * 0.36 + warp * 0.32)).b;
	colour = mix(colour, colour * band * 2.1, smoothstep(0.54, 0.62, layer) * 0.55 * (1.0 - face.y));
	colour *= 1.0 - 0.16 * smoothstep(0.60, 0.70, seam) * (1.0 - face.y);
	colour = mix(colour, pale_band, smoothstep(0.40, 0.33, layer) * 0.22 * (1.0 - face.y));
	// Into the ice.
	float sunk = 1.0 - block.a;
	colour = mix(colour, deep * mix(0.75, 1.3, block.r), smoothstep(0.05, 0.85, sunk));
	float speck = texture(valley_noise, world_position.xz * 0.35 + world_position.y * 0.2).b;
	float snow = smoothstep(0.50, 0.66, world_normal.y + (speck - 0.5) * 0.5) * smoothstep(0.15, 0.6, block.b);
	snow = max(snow, smoothstep(0.92, 0.98, block.b));
	colour = mix(colour, texture(snow_texture, world_position.xz / 5.0).rgb * mix(0.82, 1.10, height) * mix(0.90, 1.08, block.r), snow);
	ALBEDO = colour;
	EMISSION = colour * inner_light + deep_glow * 0.26 * mix(0.6, 1.3, block.r) * smoothstep(0.25, 1.0, sunk) * (1.0 - snow);
	ROUGHNESS = 1.0;
}
