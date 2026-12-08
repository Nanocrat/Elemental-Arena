shader_type spatial;
// Painted terrain for the Valley floor and mountains: blends the hand-painted-style tileable
// textures (tools/blender/build_valley_textures.py) by vertex-colour weights, with the same
// two-tone cel lighting as ToonStyle.
//   COLOR.r = grass, COLOR.g = dirt (or snow when `snow_instead_of_dirt`), COLOR.b = rock,
//   COLOR.a = darkening (forest shade, damp ground).
// Rock is projected triplanar so cliffs don't stretch.

uniform sampler2D grass_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float ground_scale = 0.22;
uniform float rock_scale = 0.16;
uniform float rock_shade = 0.78;
uniform bool snow_instead_of_dirt = false;
uniform vec4 snow_color : source_color = vec4(0.9, 0.92, 0.98, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.5, 0.52, 0.68, 1.0);
uniform float shade_softness = 0.06;
// Far mountain rings fade toward the sky colour.
uniform vec4 haze_color : source_color = vec4(0.42, 0.5, 0.62, 1.0);
uniform float haze = 0.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec4 weights;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	weights = COLOR;
}

void fragment() {
	vec2 ground_uv = world_position.xz * ground_scale;
	vec3 grass = texture(grass_texture, ground_uv).rgb;
	vec3 second = snow_instead_of_dirt ? snow_color.rgb : texture(dirt_texture, ground_uv).rgb;
	vec3 blend = pow(abs(world_normal), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec3 p = world_position * rock_scale;
	vec3 rock = texture(rock_texture, p.zy).rgb * blend.x + texture(rock_texture, p.xz).rgb * blend.y + texture(rock_texture, p.xy).rgb * blend.z;
	rock *= rock_shade;  // cliffs a little darker than free-standing rocks
	float total = max(weights.r + weights.g + weights.b, 0.0001);
	vec3 colour = (grass * weights.r + second * weights.g + rock * weights.b) / total;
	ALBEDO = mix(colour * (1.0 - 0.45 * weights.a), haze_color.rgb, haze);
	ROUGHNESS = 1.0;
}

void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(0.5 - shade_softness, 0.5 + shade_softness, facing);
	if (LIGHT_IS_DIRECTIONAL) {
		lit *= smoothstep(0.3, 0.6, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade_tint.rgb * 0.55, vec3(1.0), lit);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * lit * ATTENUATION;
	}
}
