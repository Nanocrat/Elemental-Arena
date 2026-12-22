// Distant ridges of the volcanic range, sinking into ember haze (r = distance, g = height), with lava on the nearest.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 near_colour : source_color = vec3(0.12, 0.10, 0.16);
uniform vec3 far_colour : source_color = vec3(0.20, 0.145, 0.21);
uniform vec3 haze : source_color = vec3(0.66, 0.34, 0.26);
uniform vec3 lava : source_color = vec3(1.0, 0.30, 0.06);
uniform vec3 sun_direction = vec3(0.45, 0.77, 0.46);

varying vec3 world_normal;
varying vec3 at;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = smoothstep(0.1, 0.55, dot(normalize(world_normal), sun_direction));
	vec3 colour = mix(near_colour, far_colour, COLOR.r) * mix(mix(0.70, 0.86, COLOR.r), 1.05, facing);
	colour = mix(colour, haze, (1.0 - smoothstep(0.05, 0.75, COLOR.g)) * mix(0.40, 0.75, COLOR.r));
	float round_way = atan(at.x, at.z) * 3.0 + (texture(valley_noise, vec2(at.y * 0.012, COLOR.r)).g - 0.5) * 0.55;
	float vein = 1.0 - smoothstep(0.004, 0.022, abs(fract(round_way) - 0.5) * (1.3 - COLOR.g));
	vein *= step(0.25, COLOR.r) * step(COLOR.r, 0.75) * smoothstep(0.25, 0.45, COLOR.g) * step(0.5, fract(sin(floor(round_way) * 12.9) * 4375.5));
	ALBEDO = mix(colour, lava, vein * 0.9);
}
