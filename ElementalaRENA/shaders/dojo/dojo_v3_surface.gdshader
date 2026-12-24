// Every painted surface of the Grand Dojo v3: its texture, a tone per corner (vertex colour r, 0.5 = as painted,
// with the shade between carved parts baked in Blender), broad paint variation, the room's own light and shade,
// and worn polish on the floors. UV2 = (metres below its hook, phase) for whatever hangs; y = 0 means it doesn't.
shader_type spatial;
#include "dojo_v3_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
// How strongly large soft patches of warmer and cooler paint break up a wide surface.
uniform float patches : hint_range(0.0, 1.0) = 0.5;
uniform float polish : hint_range(0.0, 1.0) = 0.0;
// Paper with daylight behind it.
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_energy = 0.0;
// Cloth waves as well as swinging.
uniform float flutter = 0.0;
uniform float sway = 0.028;
// Lamps are brighter in the middle than at their edges.
uniform float lamp = 0.0;
// Tiled roofs seen from afar: 1 = settle to one even tone, so rows of tiles don't shimmer.
uniform float settle : hint_range(0.0, 1.0) = 0.0;
// Moss and rain on outdoor stone.
uniform float weather : hint_range(0.0, 1.0) = 0.0;
// Paint for the open air is mixed darker: the sun is set strong for the pools of light in the hall.
uniform float outdoors = 0.80;
uniform vec3 haze : source_color = vec3(1.0, 0.86, 0.68);

varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (UV2.y > 0.0) {
		vec3 off = swing(world_position, UV2.x, UV2.y, sway);
		if (flutter > 0.0) {
			float wave = sin(TIME * 2.1 + UV2.y * 20.0 - UV2.x * 1.9 + UV.x * 2.5) * smoothstep(0.0, 3.0, UV2.x);
			vec3 cross_way = world_normal * (world_normal.x + world_normal.z * 0.5 < 0.0 ? -1.0 : 1.0);      // both faces of the cloth move as one
			off += cross_way * wave * flutter;
		}
		VERTEX += (inverse(MODEL_MATRIX) * vec4(off, 0.0)).xyz;
		world_position += off;
	}
}

// 1 = open and light. Inside the hall it gets darker under the gallery, up in the roof and at the foot of the walls.
float room_shade(vec3 p, vec3 n) {
	if (max(abs(p.x), abs(p.z)) > 30.7 || p.y < -0.3) {
		return 1.0;
	}
	float out_from_floor = max(abs(p.x), p.z);
	float under = smoothstep(20.2, 26.5, out_from_floor) * (1.0 - smoothstep(9.0, 11.0, p.y));
	float shade = 1.0 - 0.40 * under;
	shade *= 1.0 - 0.38 * smoothstep(14.5, 25.0, p.y);
	shade *= mix(mix(0.74, 1.0, smoothstep(0.0, 1.6, p.y)), 1.0, smoothstep(0.4, 0.8, n.y));
	return shade;
}

void fragment() {
	vec3 colour = texture(albedo_texture, UV).rgb * tint * COLOR.r * 2.0;
	vec3 p = world_position;
	float away = length(VERTEX);
	float broad = texture(valley_noise, vec2(p.x + p.y * 0.6, p.z + p.y * 0.4) * 0.031).g;
	float close = texture(valley_noise, vec2(p.x - p.y * 0.5, p.z + p.y * 0.8) * 0.117).g;
	float n = smoothstep(0.25, 0.75, broad * 0.6 + close * 0.4);
	colour *= mix(vec3(1.0), mix(vec3(0.82, 0.84, 0.92), vec3(1.12, 1.07, 0.98), n), patches);
	if (weather > 0.0) {
		float damp = 1.0 - smoothstep(0.0, 1.3, p.y + 1.55 + (close - 0.5) * 1.2);
		float moss = smoothstep(0.50, 0.66, world_normal.y * 0.42 + (close - 0.5) * 1.3 + broad * 0.45 + damp * 0.16) * weather;
		colour = mix(colour, vec3(0.24, 0.31, 0.10) * (0.7 + close), moss * 0.85);
		colour *= mix(1.0, 0.8, damp * weather);
	}
	if (settle > 0.0) {
		float far = smoothstep(26.0, 75.0, away) * settle;
		vec3 even = textureLod(albedo_texture, UV, 9.0).rgb * tint;
		colour = mix(colour, even, far);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(normalize(vec3(sign(world_normal.x) * 0.35, 1.0, sign(world_normal.z) * 0.12)), 0.0)).xyz, far));
	}
	if (max(abs(p.x), abs(p.z)) > 30.7) {
		colour *= outdoors;
	}
	float shade = room_shade(p, world_normal);
	AO = shade * (0.86 + 0.14 * world_normal.y);
	AO_LIGHT_AFFECT = 0.0;
	gloss = 0.0;
	sharpness = 60.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (polish > 0.0) {
		// Lanes worn dull by feet between glossier boards, and a brighter, drier middle.
		float worn = smoothstep(0.25, 0.75, texture(valley_noise, p.xz * vec2(0.09, 0.035) + 0.21).g * 0.65 + close * 0.35);
		ROUGHNESS = mix(1.0, mix(0.11, 0.27, worn), polish);
		SPECULAR = polish * mix(0.95, 0.72, worn);
		gloss = polish * mix(0.55, 0.22, worn);
		sharpness = mix(420.0, 110.0, worn);
	}
	vec3 light_out = colour * glow * glow_energy;
	if (lamp > 0.0) {
		light_out *= mix(1.0, 0.55 + 0.75 * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5), lamp);
	}
	// A breath of sunlit haze down the length of the hall gives the big room its depth.
	float inside = step(max(abs(p.x), abs(p.z)), 31.0) * step(-0.2, p.y);
	float air = inside * smoothstep(12.0, 62.0, away) * 0.11;
	ALBEDO = colour * (1.0 - air);
	EMISSION = light_out + haze * air * 0.62;
}
