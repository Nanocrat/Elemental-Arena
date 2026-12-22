// Distant ridges, painted by distance and height into the morning haze (r = distance, g = height).
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec3 near_colour : source_color = vec3(0.33, 0.50, 0.42);
uniform vec3 far_colour : source_color = vec3(0.42, 0.58, 0.76);
uniform vec3 haze : source_color = vec3(0.90, 0.90, 0.84);
uniform vec3 sun_direction = vec3(0.45, 0.77, 0.46);

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float facing = smoothstep(0.1, 0.55, dot(normalize(world_normal), sun_direction));
	vec3 colour = mix(near_colour, far_colour, COLOR.r);
	colour *= mix(mix(0.72, 0.88, COLOR.r), 1.06, facing);
	// Snow on the highest range, haze pooling at every foot.
	colour = mix(colour, vec3(0.90, 0.95, 1.0) * mix(0.72, 1.0, facing), smoothstep(0.52, 0.60, COLOR.g) * step(0.75, COLOR.r));
	ALBEDO = mix(colour, haze, (1.0 - smoothstep(0.05, 0.75, COLOR.g)) * mix(0.45, 0.75, COLOR.r));
}
