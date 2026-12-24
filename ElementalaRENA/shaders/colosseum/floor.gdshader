// The fighting floor: one painted map of every stone (tools/blender/hollow_colosseum/textures.py) laid from
// above, with a fine grain that only shows close up. Kept calm and evenly lit so fighters read on it.
shader_type spatial;
render_mode specular_disabled;

// The cel light of valley_light.gdshaderinc, with one difference: the pool of sun has a soft rim.
uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 shade_tint : source_color = vec4(0.40, 0.50, 0.62, 1.0);
uniform vec3 spot = vec3(0.0);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform float radius = 11.0;
varying vec3 world_position;

uniform sampler2D floor_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grain_strength = 0.55;

varying vec3 paint;
varying vec3 up;
// How much of the sun's pool lies here, 0-1.
varying float pool;
// The dim floor round the pool.
uniform vec3 shade_paint = vec3(0.67, 0.81, 0.89);
uniform vec3 sun_paint = vec3(1.42, 1.30, 1.08);
uniform float fire_gain = 1.0;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	paint = VERTEX;             // modelled in place: a platform's top keeps its own stones when it rises
	up = NORMAL;
}

void fragment() {
	vec3 colour = texture(floor_map, paint.xz / 44.0 + 0.5).rgb;
	float fine = texture(grain, paint.xz / 2.6).g / 0.214;
	float broad = texture(valley_noise, paint.xz * 0.031).g;
	colour *= mix(1.0, fine, grain_strength) * mix(0.93, 1.07, smoothstep(0.35, 0.65, broad));
	colour = mix(texture(side_texture, (paint.xy + paint.zy) / 4.0).rgb * 0.8, colour, smoothstep(0.3, 0.6, up.y));
	// The light thins out before it meets the hard shadow of the roof, as a sun this far below its hole does.
	vec2 q = (world_position - sun_way * (world_position.y / sun_way.y) - spot).xz / radius;
	float ragged = (textureLod(valley_noise, world_position.xz * 0.045, 0.0).g - 0.5) * 0.3;
	pool = 1.0 - smoothstep(0.66, 0.98, length(q) + ragged);
	ALBEDO = colour * 0.80 * mix(shade_paint, vec3(1.0), pool);
	ROUGHNESS = 1.0;
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		// Only the sun comes through the hole; the cave's cool fill light reaches everywhere.
		float sun = smoothstep(0.990, 0.999, dot(LIGHT, normalize((VIEW_MATRIX * vec4(sun_way, 0.0)).xyz)));
		float rim = mix(1.0, pool, sun);
		float lit = smoothstep(0.0, 0.1, facing) * smoothstep(0.1, 0.9, ATTENUATION) * rim;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (lit * (0.66 + 0.34 * facing) * mix(vec3(1.0), sun_paint, sun) + shade_tint.rgb * 0.38 * (1.0 - lit));
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * smoothstep(0.0, 0.1, facing) * (0.66 + 0.34 * facing) * ATTENUATION * fire_gain;
	}
}
