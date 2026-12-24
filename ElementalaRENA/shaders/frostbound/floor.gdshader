// Harbour ice, thick enough to fight on: calm slate-teal, with depth painted under it. Three things lie at three
// depths and slide against each other as you move: milky veils, trapped bubbles, and the planes of long fractures
// going down into the dark. Lamps stand mirrored in it. No screen refraction or reflections.
// Vertex colour r = drifted snow, g = rime round things that stand in it, b = cracks round thin ice, a = shade.
// frostbound_floor_map.png (96 x 96 m): r = long fractures (over 0.5 the seam, under it the plane going down beside it), g = wind-combed snow, b = lamplight, a = clear and dark.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"
#include "whale_shadow.gdshaderinc"

const int LAMPS = 16;

uniform sampler2D ice_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D deep_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 deep_colour : source_color = vec3(0.075, 0.165, 0.225);
uniform vec3 veil : source_color = vec3(0.395, 0.50, 0.55);
uniform vec3 frost : source_color = vec3(0.64, 0.72, 0.77);
uniform vec3 sky_glint : source_color = vec3(0.44, 0.45, 0.57);
uniform vec3 dusk_glint : source_color = vec3(0.80, 0.56, 0.52);
uniform vec3 lamp_colour : source_color = vec3(1.0, 0.56, 0.22);
uniform vec3 sun_direction = vec3(0.546, 0.616, 0.567);
// Where lamps and lit windows are, xyz = place, w = strength.
uniform vec4 lamps[LAMPS];
uniform int lamp_count = 0;
// 0 = still air; the squall drives snow snakes across the ice.
uniform float gale : hint_range(0.0, 1.0) = 0.0;
uniform vec2 wind = vec2(0.86, 0.5);

varying vec4 paint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	paint = COLOR;
}

void fragment() {
	vec2 at = world_position.xz;
	vec3 look = normalize(world_position - CAMERA_POSITION_WORLD);
	vec2 sink = look.xz / max(-look.y, 0.24);
	vec4 map = texture(floor_map, at / 96.0 + 0.5);
	float cloud = texture(valley_noise, at * 0.05).g;
	float fine = texture(valley_noise, at * 0.31).b;
	vec4 ice = texture(ice_texture, at / 9.0);
	// Deep down: dark water-clear ice, and milky veils hanging in it.
	float veils = texture(valley_noise, (at + sink * 1.5) * 0.038 + 0.17).g * 0.62 + texture(valley_noise, (at + sink * 1.1) * 0.10).g * 0.38;
	vec3 below = texture(deep_texture, (at + sink * 0.55) / 7.3).rgb;
	float clear = map.a;
	vec3 colour = ice.rgb * mix(0.80, 1.0, cloud);
	colour = mix(colour, deep_colour, clear * mix(0.30, 0.62, smoothstep(0.62, 0.40, veils)));
	colour = mix(colour, veil, smoothstep(0.50, 0.64, veils) * mix(0.22, 0.30, clear));
	colour = mix(colour, frost, below.g * 0.12 + below.r * 0.30 * clear * smoothstep(0.35, 0.6, fine));
	// The long fractures: a white seam on top, its plane slanting down into the ice behind it.
	colour = mix(colour, vec3(0.30, 0.48, 0.55), smoothstep(0.02, 0.48, map.r) * 0.30);
	float crack = (1.0 - ice.a) * mix(0.25, 0.65, fine);
	float stress = texture(deep_texture, at / 3.1 + 0.37).g * smoothstep(0.15, 0.9, paint.b);
	colour = mix(colour, frost, max(max(crack * 0.30, stress * 0.5), smoothstep(0.52, 0.95, map.r) * 0.55));
	colour = mix(colour, frost, smoothstep(0.55, 0.95, paint.g + (fine - 0.5) * 0.7) * 0.55);
	colour = mix(colour, frost * 1.05, smoothstep(0.80, 0.94, paint.b + (fine - 0.5) * 0.35) * 0.8);
	if (whale_dark > 0.0) {
		// Over the fractures and with a pale edge: the ice is dark already, and this is a warning.
		float shade = whale_shadow(at + sink * 0.25);
		colour = mix(colour, vec3(0.006, 0.014, 0.024), shade * 0.93);
		colour = mix(colour, vec3(0.42, 0.66, 0.72), smoothstep(0.35, 1.0, 4.0 * shade * (1.0 - shade)) * 0.34 * whale_dark);
	}
	// Snow: combed out by the wind, and drifted against the walls.
	vec3 white = texture(snow_texture, at / 4.0).rgb * 0.72;
	float drift = smoothstep(0.42, 0.56, paint.r + (fine - 0.5) * 0.30 + (cloud - 0.5) * 0.7);
	float combed = map.g * mix(0.45, 0.75, fine);
	if (gale > 0.01) {
		// Snow snakes: long low streams racing down the wind.
		vec2 run = vec2(dot(at, wind), dot(at, vec2(-wind.y, wind.x)));
		float snake = texture(valley_noise, vec2(run.x * 0.022 - TIME * 0.34, run.y * 0.16 + 0.05 * sin(run.x * 0.3 - TIME * 2.0))).g;
		combed = max(combed, smoothstep(0.52, 0.68, snake) * gale * 0.42);
	}
	float covered = max(drift, combed);
	colour = mix(colour, white, covered);
	// The beds of the basins, under the thin ice.
	float bed = smoothstep(0.02, 0.35, -world_position.y);
	colour = mix(colour, vec3(0.012, 0.030, 0.042), bed);
	float bare = (1.0 - covered) * (1.0 - bed);
	// A low sky mirrored at a shallow angle: blue, amber toward the sun.
	float graze = pow(1.0 - clamp(-look.y, 0.0, 1.0), 4.0) * bare;
	float dusk = pow(clamp(dot(normalize(look.xz), normalize(sun_direction.xz)) * 0.5 + 0.5, 0.0, 1.0), 5.0);
	colour = mix(colour, mix(sky_glint, dusk_glint, dusk), graze * mix(0.20, 0.26, dusk) * smoothstep(0.30, 0.04, -look.y) * mix(0.75, 1.15, cloud));
	ALBEDO = colour * paint.a;

	// Lamps stand in the ice as long soft streaks; light from the windows lies on it in pools.
	vec3 glow = lamp_colour * map.b * 0.055 * mix(0.8, 1.2, fine) * (1.0 - bed);
	float planar = max(length(look.xz), 0.001);
	vec2 ahead = look.xz / planar;
	float rise = -look.y / planar;
	float ripple = (cloud - 0.5) * 1.4 + (fine - 0.5) * 0.5;
	float streaks = 0.0;
	for (int i = 0; i < lamp_count; i++) {
		vec3 to = lamps[i].xyz - world_position;
		float far = max(length(to.xz), 0.5);
		float aside = to.x * ahead.y - to.z * ahead.x + ripple;
		float miss = atan(rise) - atan(to.y / far);
		streaks += step(0.0, dot(to.xz, ahead)) * lamps[i].w * exp(-aside * aside * 1.5 - miss * miss * 42.0) / (1.0 + far * 0.035);
	}
	glow += lamp_colour * min(streaks, 1.4) * bare * 0.62 * mix(0.55, 1.0, clear) * mix(0.5, 1.0, graze + 0.4);
	EMISSION = glow;
	ROUGHNESS = 1.0;
}
