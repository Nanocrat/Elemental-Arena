// Cel shading for the game's illustrated look: a crisp light/shadow split with cool tinted
// shadows (never flat black), a soft second band, a rim light on the lit edge and a small
// hard specular glint. Albedo can come from a colour, a texture and/or vertex colours.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
// World-projected texture (floors, walls, rocks) instead of the mesh UVs.
uniform bool use_triplanar = false;
uniform vec3 triplanar_scale = vec3(1.0);
uniform bool use_vertex_color = false;
uniform bool vertex_color_is_srgb = false;
// Shadow side colour multiplier (cool, slightly purple, like ink-wash shadows).
uniform vec4 shade_tint : source_color = vec4(0.48, 0.47, 0.62, 1.0);
uniform float shade_threshold : hint_range(0.0, 1.0) = 0.5;
uniform float shade_softness : hint_range(0.001, 0.5) = 0.04;
// A second, gentler band so forms don't look paper-flat.
uniform float mid_band : hint_range(0.0, 1.0) = 0.78;
uniform float mid_strength : hint_range(0.0, 0.5) = 0.12;
uniform float rim_amount : hint_range(0.0, 1.5) = 0.45;
uniform float rim_width : hint_range(0.0, 1.0) = 0.32;
uniform float spec_amount : hint_range(0.0, 2.0) = 0.35;
uniform float spec_size : hint_range(0.8, 1.0) = 0.965;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

varying vec3 tint;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	tint = vec3(1.0);
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (use_vertex_color) {
		tint = COLOR.rgb;
		if (vertex_color_is_srgb) {
			tint = pow(tint, vec3(2.2));
		}
	}
}

void fragment() {
	vec4 colour = albedo;
	if (use_texture && use_triplanar) {
		vec3 blend = pow(abs(world_normal), vec3(4.0));
		blend /= max(blend.x + blend.y + blend.z, 0.0001);
		vec3 p = world_position * triplanar_scale;
		colour *= texture(albedo_texture, p.zy) * blend.x + texture(albedo_texture, p.xz) * blend.y + texture(albedo_texture, p.xy) * blend.z;
	} else if (use_texture) {
		colour *= texture(albedo_texture, UV);
	}
	ALBEDO = colour.rgb * tint;
	ROUGHNESS = 1.0;
	EMISSION = emission_color.rgb * emission_energy;
}

void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, facing);
	// The sun: cast shadows snap to the same two tones and the shadow side keeps a cool fill.
	// Point/spot lights: same banding, but fading out with distance like a normal light.
	float reach = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		lit *= smoothstep(0.3, 0.6, ATTENUATION);
	} else {
		reach = ATTENUATION;
	}
	float band = 1.0 - mid_strength * (1.0 - smoothstep(mid_band - shade_softness, mid_band + shade_softness, facing)) * lit;
	// Lit areas stay flat-toned but grazing lights give a little less, so several lights
	// don't stack into a blown-out white. The shadow side gets a faint cool fill (the
	// environment's ambient light does the rest).
	float strength = 0.6 + 0.4 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 fill = LIGHT_IS_DIRECTIONAL ? shade_tint.rgb * 0.35 * (1.0 - lit) : vec3(0.0);
	vec3 tone = vec3(lit * strength) * band + fill;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * tone * reach;
	// Rim on the lit edge, and a small hard highlight.
	float rim = smoothstep(1.0 - rim_width, 1.0 - rim_width + 0.06, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * lit;
	vec3 half_vector = normalize(VIEW + LIGHT);
	float glint = smoothstep(spec_size, spec_size + 0.01, max(dot(NORMAL, half_vector), 0.0)) * lit;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * (rim * rim_amount + glint * spec_amount) * reach;
}
