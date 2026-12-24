// Snow mountains round the harbour, each range paler and closer to the haze. Flat facets: lit peach, shaded blue.
// Vertex colour r = distance, g = height, b = 1 snow / 0 bare rock, a = random.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec3 rock_lit : source_color = vec3(0.36, 0.30, 0.36);
uniform vec3 rock_shade : source_color = vec3(0.145, 0.175, 0.285);
uniform vec3 snow_lit : source_color = vec3(0.80, 0.66, 0.64);
uniform vec3 snow_shade : source_color = vec3(0.315, 0.375, 0.575);
uniform vec3 haze : source_color = vec3(0.46, 0.45, 0.59);
uniform vec3 sun_direction = vec3(0.546, 0.616, 0.567);

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float facing = dot(normalize(world_normal), sun_direction);
	float lit = smoothstep(0.42, 0.62, facing) * 0.85 + smoothstep(0.05, 0.45, facing) * 0.15;
	float soft = clamp(fwidth(COLOR.b), 0.004, 0.2);
	vec3 colour = mix(mix(rock_shade, rock_lit, lit), mix(snow_shade, snow_lit, lit), smoothstep(0.5 - soft, 0.5 + soft, COLOR.b));
	colour *= mix(0.975, 1.025, COLOR.a);
	// Air between: more of it far off and low down.
	float air = mix(0.20, 0.56, COLOR.r) + (1.0 - smoothstep(0.0, 0.65, COLOR.g)) * mix(0.55, 0.36, COLOR.r);
	ALBEDO = mix(colour, haze, clamp(air, 0.0, 0.94));
}
