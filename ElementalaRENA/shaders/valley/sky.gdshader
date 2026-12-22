// Painted morning sky: blue to warm horizon, sun glow, and slow cumulus with lit tops and cool bellies.
shader_type sky;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.17, 0.44, 0.80);
uniform vec3 middle : source_color = vec3(0.48, 0.76, 0.93);
uniform vec3 horizon : source_color = vec3(0.98, 0.92, 0.78);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.93);
uniform vec3 cloud_shade : source_color = vec3(0.68, 0.78, 0.90);

float cover(vec2 p) {
	return textureLod(valley_noise, p * 0.11, 0.0).g * 0.66 + textureLod(valley_noise, p * 0.31 + 0.4, 0.0).g * 0.26 + textureLod(valley_noise, p * 0.7, 0.0).b * 0.1;
}

void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 colour = mix(mix(horizon, middle, smoothstep(0.0, 0.22, h)), top, smoothstep(0.15, 0.85, h));
	float sun = clamp(dot(EYEDIR, LIGHT0_DIRECTION), 0.0, 1.0);
	colour += LIGHT0_COLOR * (pow(sun, 8.0) * 0.12 + pow(sun, 90.0) * 0.35 + smoothstep(0.9992, 0.9995, sun) * 2.0);
	if (EYEDIR.y > 0.02) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.16) + TIME * vec2(0.006, 0.003);
		float c = cover(p);
		float body = smoothstep(0.52, 0.56, c) * smoothstep(0.03, 0.16, EYEDIR.y);
		float toward = cover(p + normalize(LIGHT0_DIRECTION.xz + 0.001) * 0.16);
		float lit = smoothstep(-0.03, 0.05, c - toward);
		colour = mix(colour, mix(cloud_shade, cloud_lit, lit), body * 0.94);
	}
	COLOR = colour;
}
